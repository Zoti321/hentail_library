//! Process-local Library sync plans. Only candidate decisions survive eviction (ADR-0090).
use super::candidate_plan::{
    review_items, scan_comic_library_items, sync_ambiguous_candidates_for_plan,
};
use super::scanner::{EnumeratedResource, ScanItem};
use super::{
    cancel_sync, create_sync_handle, LibrarySyncCandidatePlanDto, SyncHandle, SyncLibraryPhaseDto,
    SyncLibraryProgressDto, SyncScanMode,
};
use crate::db::{connection, map_db_err};
use crate::error::HentaiError;
use crate::library::{find_library_by_id, is_image_set_catalog, list_libraries, LibraryDto};
use crate::library_write::with_library_write;
use crate::probe::library_probe::{probe_enumerate, scan_item_location_key, ProbeEnumerateOutcome};
use sea_orm::{ConnectionTrait, Statement, TransactionTrait};
use std::collections::HashMap;
use std::sync::{
    atomic::{AtomicU64, Ordering},
    Arc, LazyLock, Mutex, MutexGuard,
};
use std::time::{Duration, Instant};
use tokio::sync::OnceCell;

const TTL: Duration = Duration::from_mins(30);
#[derive(Clone, Copy)]
pub(super) struct ReviewedPlan<'a> {
    id: &'a str,
    revision: i64,
}
impl ReviewedPlan<'_> {
    pub(super) async fn validate(
        self,
        db: &impl ConnectionTrait,
        library: &str,
    ) -> Result<(), HentaiError> {
        check_revision(db, library, self.revision).await?;
        self.ensure_current(library)
    }
    pub(super) fn ensure_current(self, library: &str) -> Result<(), HentaiError> {
        lookup(library, self.id)?.artifact()?;
        Ok(())
    }
}
struct Artifact {
    items: Vec<ScanItem>,
    skipped: Vec<EnumeratedResource>,
    revision: i64,
    ready: Instant,
}
struct Generation {
    id: String,
    mode: SyncScanMode,
    handle: SyncHandle,
    result: OnceCell<Result<Artifact, HentaiError>>,
}
// Both modes reconcile the same candidate rows. Switching modes supersedes the old generation.
type Plans = HashMap<String, Arc<Generation>>;
fn plans() -> MutexGuard<'static, Plans> {
    static PLANS: LazyLock<Mutex<Plans>> = LazyLock::new(Mutex::default);
    PLANS
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}
fn stale() -> HentaiError {
    HentaiError::validation("sync_plan_stale")
}
fn lookup(library: &str, id: &str) -> Result<Arc<Generation>, HentaiError> {
    plans()
        .get(library)
        .filter(|g| g.id == id)
        .cloned()
        .ok_or_else(stale)
}
impl Generation {
    fn artifact(&self) -> Result<&Artifact, HentaiError> {
        let data = self
            .result
            .get()
            .ok_or_else(stale)?
            .as_ref()
            .map_err(Clone::clone)?;
        if self.handle.is_cancelled() || data.ready.elapsed() >= TTL {
            return Err(stale());
        }
        Ok(data)
    }
}

/// Reserve a generation before any asynchronous credential or discovery work.
#[must_use]
pub fn start_library_sync_plan(library: &str, mode: SyncScanMode) -> String {
    static NEXT: AtomicU64 = AtomicU64::new(1);
    let mut cache = plans();
    if let Some(old) = cache.get(library) {
        if old.mode == mode && old.result.get().is_none() {
            return old.id.clone();
        }
        cancel_sync(&old.handle);
    }
    let id = NEXT.fetch_add(1, Ordering::Relaxed).to_string();
    cache.insert(
        library.to_owned(),
        Arc::new(Generation {
            id: id.clone(),
            mode,
            handle: create_sync_handle(),
            result: OnceCell::new(),
        }),
    );
    id
}

/// Cancel or discard only the caller's generation, including late expiry callbacks.
pub fn discard_library_sync_plan(library: &str, id: &str) {
    let mut cache = plans();
    if cache.get(library).is_some_and(|g| g.id == id) {
        remove(&mut cache, library);
    }
}
fn remove(cache: &mut Plans, library: &str) {
    if let Some(old) = cache.remove(library) {
        cancel_sync(&old.handle);
    }
}
pub(super) fn invalidate(library: &str) {
    remove(&mut plans(), library);
}

/// # Errors
/// Returns a scan, cancellation, catalog conflict or candidate refresh error.
pub async fn generate_library_sync_plan(
    library: &str,
    id: &str,
    password: Option<&str>,
) -> Result<(), HentaiError> {
    let generation = lookup(library, id)?;
    generation
        .result
        .get_or_init(|| async {
            let data = discover(library, &generation, password).await?;
            let library = library.to_owned();
            let id = id.to_owned();
            tokio::spawn(async move {
                tokio::time::sleep(TTL).await;
                discard_library_sync_plan(&library, &id);
            });
            Ok(data)
        })
        .await
        .as_ref()
        .map_err(Clone::clone)?;
    lookup(library, id)?;
    Ok(())
}

async fn discover(
    library: &str,
    g: &Generation,
    password: Option<&str>,
) -> Result<Artifact, HentaiError> {
    let db = connection()?;
    let revision = catalog_revision(&db, library).await?;
    let lib = find_library_by_id(library).await?.ok_or_else(stale)?;
    if is_image_set_catalog(&lib.catalog_kind) {
        return Err(HentaiError::validation("仅漫画库支持同步计划"));
    }
    let mut skipped = vec![];
    let items =
        scan_comic_library_items(&db, &lib, g.mode, &g.handle, password, &mut skipped).await?;
    let (_, analysis) =
        super::plan::build_scan_replace_plan_with_analysis(&db, items.clone(), library).await?;
    with_library_write(|| async {
        lookup(library, &g.id)?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        check_revision(&txn, library, revision).await?;
        sync_ambiguous_candidates_for_plan(&txn, library, &analysis).await?;
        lookup(library, &g.id)?;
        txn.commit().await.map_err(|e| map_db_err(&e))
    })
    .await?;
    Ok(Artifact {
        items,
        skipped,
        revision,
        ready: Instant::now(),
    })
}

/// # Errors
/// Refuses a missing or stale generation. Re-project decisions from the catalog on every open.
pub async fn read_library_sync_plan(
    library: &str,
    id: &str,
) -> Result<LibrarySyncCandidatePlanDto, HentaiError> {
    let g = lookup(library, id)?;
    let data = g.artifact()?;
    let db = connection()?;
    check_revision(&db, library, data.revision).await?;
    let review = review_items(&db, library, &data.items).await?;
    ReviewedPlan {
        id,
        revision: data.revision,
    }
    .validate(&db, library)
    .await?;
    Ok(review)
}

/// # Errors
/// Refuses stale observations, pending decisions, cancelled or superseded plans.
pub async fn apply_library_sync_plan(
    library: &str,
    id: &str,
    mode: SyncScanMode,
    handle: SyncHandle,
    password: Option<&str>,
    mut emit: impl FnMut(SyncLibraryProgressDto),
) -> Result<(), HentaiError> {
    let g = lookup(library, id)?;
    let data = g.artifact()?;
    if g.mode != mode {
        return Err(stale());
    }
    let db = connection()?;
    let lib = find_library_by_id(library).await?.ok_or_else(stale)?;
    check_revision(&db, library, data.revision).await?;
    if !matches_observations(&lib, password, &handle, data).await? {
        discard_library_sync_plan(library, id);
        return Err(stale());
    }
    let mut scoped = |mut event: SyncLibraryProgressDto| {
        event.current_library_id = Some(library.to_owned());
        emit(event);
    };
    let result = with_library_write(|| async {
        lookup(library, id)?.artifact()?;
        check_revision(&db, library, data.revision).await?;
        super::orchestrator::finish_scan_write(
            &db,
            &handle,
            &lib,
            data.items.clone(),
            lib.kind != "remote",
            &mut scoped,
            Some(ReviewedPlan {
                id,
                revision: data.revision,
            }),
        )
        .await
    })
    .await?;
    discard_library_sync_plan(library, id);
    if let Some(mut done) = result {
        done.phase = SyncLibraryPhaseDto::Done;
        done.queued_library_ids = Some(vec![]);
        scoped(done);
    }
    Ok(())
}

async fn matches_observations(
    lib: &LibraryDto,
    password: Option<&str>,
    handle: &SyncHandle,
    data: &Artifact,
) -> Result<bool, HentaiError> {
    let excluded = list_libraries()
        .await?
        .into_iter()
        .filter(|l| l.library_id != lib.library_id)
        .map(|l| l.root_path)
        .collect::<Vec<_>>();
    let ProbeEnumerateOutcome::Ok(current) = probe_enumerate(lib, password, &excluded, handle)?
    else {
        return Ok(false);
    };
    let mut baseline: HashMap<_, _> = data
        .items
        .iter()
        .map(|i| {
            (
                scan_item_location_key(lib, i),
                (i.resource_type.as_str(), i.observed_stat),
            )
        })
        .collect();
    baseline.extend(data.skipped.iter().map(|o| {
        (
            o.location_key.clone(),
            (o.resource_type.as_str(), Some((o.modified_ms, o.size))),
        )
    }));
    Ok(!handle.is_cancelled()
        && current.into_iter().all(|o| {
            baseline.remove(&o.location_key)
                == Some((&o.resource_type, Some((o.modified_ms, o.size))))
        })
        && baseline.is_empty())
}

async fn catalog_revision(db: &impl ConnectionTrait, library: &str) -> Result<i64, HentaiError> {
    db.query_one(Statement::from_sql_and_values(
        db.get_database_backend(),
        "SELECT revision FROM library_catalog_revisions WHERE library_id = ?",
        [library.into()],
    ))
    .await
    .map_err(|e| map_db_err(&e))?
    .ok_or_else(stale)?
    .try_get("", "revision")
    .map_err(|e| map_db_err(&e))
}
async fn check_revision(
    db: &impl ConnectionTrait,
    library: &str,
    expected: i64,
) -> Result<(), HentaiError> {
    if catalog_revision(db, library).await? != expected {
        return Err(stale());
    }
    Ok(())
}
