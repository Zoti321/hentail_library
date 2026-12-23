use hentai_core::{
    self, cancel_sync as core_cancel_sync, confirm_path_migration as core_confirm_path_migration,
    create_sync_handle as core_create_sync_handle,
    reject_path_migration as core_reject_path_migration,
    set_remote_library_credentials as core_set_remote_credentials, sync::artifact,
    sync_library as core_sync_library, LibrarySyncCandidatePlanDto as CoreCandidatePlan,
    RemoteLibraryCredential as CoreRemoteCredential, SyncHandle as CoreHandle,
    SyncLibraryPhaseDto as CorePhase, SyncLibraryProgressDto as CoreProgress,
    SyncLibraryRouteDto as CoreRoute, SyncPlanAmbiguousDto as CoreAmbiguousDto,
    SyncPlanAmbiguousPairDto as CoreAmbiguousPairDto, SyncPlanComicRefDto as CoreComicRefDto,
    SyncPlanMigrationDto as CoreMigrationDto, SyncScanMode as CoreScanMode,
};

use super::init::HentaiErrorDto;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ResourceFormatCategoryDto {
    Folder,
    Pdf,
    Epub,
    Archive,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SyncLibraryPhaseDto {
    ClearingLibrary,
    Scanning,
    WritingDb,
    GeneratingThumbnails,
    Done,
    Failed,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SyncScanModeDto {
    Incremental,
    Full,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SyncLibraryRouteDto {
    NoRootsNoop,
    NoRootsCleared,
    WithRoots,
}

#[derive(Debug, Clone, Default)]
pub struct LibrarySyncCountsDto {
    pub dir: i32,
    pub zip: i32,
    pub cbz: i32,
    pub epub: i32,
    pub cbr: i32,
    pub rar: i32,
    pub cb7: i32,
    pub sevenz: i32,
    pub pdf: i32,
}

#[derive(Debug, Clone)]
pub struct SyncLibraryProgressDto {
    pub current_library_id: Option<String>,
    pub queued_library_ids: Option<Vec<String>>,
    pub phase: SyncLibraryPhaseDto,
    pub route: SyncLibraryRouteDto,
    pub current_path: Option<String>,
    pub accepted_total: i32,
    pub counts: LibrarySyncCountsDto,
    pub removed_count: Option<i32>,
    pub added_count: Option<i32>,
    pub kept_count: Option<i32>,
    pub migrated_count: Option<i32>,
    pub thumbnail_total: Option<i32>,
    pub thumbnail_done: Option<i32>,
    pub thumbnail_failed_count: Option<i32>,
    pub error_message: Option<String>,
}

#[derive(Debug, Clone)]
pub struct RemoteLibraryCredentialDto {
    pub library_id: String,
    pub password: String,
}

#[derive(Debug, Clone)]
pub struct SyncPlanComicRefDto {
    pub comic_id: String,
    pub path: String,
}

#[derive(Debug, Clone)]
pub struct SyncPlanMigrationDto {
    pub from_comic_id: String,
    pub to_comic_id: String,
    pub from_path: String,
    pub to_path: String,
    pub resource_type: String,
    pub digest: String,
}

#[derive(Debug, Clone)]
pub struct SyncPlanAmbiguousPairDto {
    pub from_comic_id: String,
    pub to_comic_id: String,
    pub from_path: String,
    pub to_path: String,
    pub status: String,
}

#[derive(Debug, Clone)]
pub struct SyncPlanAmbiguousDto {
    pub resource_type: String,
    pub digest: String,
    pub pairs: Vec<SyncPlanAmbiguousPairDto>,
}

#[derive(Debug, Clone)]
pub struct LibrarySyncCandidatePlanDto {
    pub library_id: String,
    pub adds: Vec<SyncPlanComicRefDto>,
    pub removes: Vec<SyncPlanComicRefDto>,
    pub eligible_migrations: Vec<SyncPlanMigrationDto>,
    pub ambiguous_migrations: Vec<SyncPlanAmbiguousDto>,
    pub confirmed_migrations: Vec<SyncPlanMigrationDto>,
}

pub struct SyncHandleDto {
    pub(crate) inner: CoreHandle,
}

#[flutter_rust_bridge::frb(sync)]
pub fn create_sync_handle_frb() -> SyncHandleDto {
    SyncHandleDto {
        inner: core_create_sync_handle(),
    }
}

#[flutter_rust_bridge::frb(sync)]
pub fn set_remote_library_credentials_frb(credentials: Vec<RemoteLibraryCredentialDto>) {
    core_set_remote_credentials(
        credentials
            .into_iter()
            .map(|c| CoreRemoteCredential {
                library_id: c.library_id,
                password: c.password,
            })
            .collect(),
    );
}

#[flutter_rust_bridge::frb(sync)]
pub fn cancel_sync_frb(handle: &SyncHandleDto) {
    core_cancel_sync(&handle.inner);
}

#[flutter_rust_bridge::frb]
pub async fn sync_library_frb(
    handle: SyncHandleDto,
    scan_mode: SyncScanModeDto,
    sync_all: bool,
    target_library_id: Option<String>,
    credentials: Vec<RemoteLibraryCredentialDto>,
    plan_id: Option<String>,
    sink: crate::frb_generated::StreamSink<SyncLibraryProgressDto>,
) {
    let core_credentials: Vec<_> = credentials
        .into_iter()
        .map(|c| CoreRemoteCredential {
            library_id: c.library_id,
            password: c.password,
        })
        .collect();
    let emit = |progress| {
        let _ = sink.add(map_progress(progress));
    };
    let result = if let Some(id) = plan_id {
        let Some(library) = target_library_id.as_deref().filter(|_| !sync_all) else {
            let _ = sink.add(failed_progress("sync_plan_stale".to_owned()));
            return;
        };
        let password = core_credentials
            .iter()
            .find(|c| c.library_id == library)
            .map(|c| c.password.as_str());
        artifact::apply_library_sync_plan(
            library,
            &id,
            map_scan_mode(scan_mode),
            handle.inner,
            password,
            emit,
        )
        .await
    } else {
        core_sync_library(
            handle.inner,
            map_scan_mode(scan_mode),
            sync_all,
            target_library_id.as_deref(),
            core_credentials,
            emit,
        )
        .await
    };
    if let Err(error) = result {
        let dto = HentaiErrorDto::from(error);
        let _ = sink.add(failed_progress(dto.message));
    }
}

#[flutter_rust_bridge::frb(sync)]
pub fn start_library_sync_plan_frb(library_id: String, scan_mode: SyncScanModeDto) -> String {
    artifact::start_library_sync_plan(&library_id, map_scan_mode(scan_mode))
}

#[flutter_rust_bridge::frb(sync)]
pub fn discard_library_sync_plan_frb(library_id: String, plan_id: String) {
    artifact::discard_library_sync_plan(&library_id, &plan_id);
}

#[flutter_rust_bridge::frb]
pub async fn generate_library_sync_plan_frb(
    library_id: String,
    plan_id: String,
    password: Option<String>,
) -> Result<(), HentaiErrorDto> {
    artifact::generate_library_sync_plan(&library_id, &plan_id, password.as_deref())
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn read_library_sync_plan_frb(
    library_id: String,
    plan_id: String,
) -> Result<LibrarySyncCandidatePlanDto, HentaiErrorDto> {
    artifact::read_library_sync_plan(&library_id, &plan_id)
        .await
        .map(map_candidate_plan)
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn confirm_path_migration_frb(
    library_id: String,
    from_comic_id: String,
    to_comic_id: String,
) -> Result<(), HentaiErrorDto> {
    core_confirm_path_migration(&library_id, &from_comic_id, &to_comic_id)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn reject_path_migration_frb(
    library_id: String,
    from_comic_id: String,
    to_comic_id: String,
) -> Result<(), HentaiErrorDto> {
    core_reject_path_migration(&library_id, &from_comic_id, &to_comic_id)
        .await
        .map_err(HentaiErrorDto::from)
}

fn map_candidate_plan(plan: CoreCandidatePlan) -> LibrarySyncCandidatePlanDto {
    LibrarySyncCandidatePlanDto {
        library_id: plan.library_id,
        adds: plan.adds.into_iter().map(map_comic_ref).collect(),
        removes: plan.removes.into_iter().map(map_comic_ref).collect(),
        eligible_migrations: plan
            .eligible_migrations
            .into_iter()
            .map(map_migration)
            .collect(),
        ambiguous_migrations: plan
            .ambiguous_migrations
            .into_iter()
            .map(map_ambiguous)
            .collect(),
        confirmed_migrations: plan
            .confirmed_migrations
            .into_iter()
            .map(map_migration)
            .collect(),
    }
}

fn map_comic_ref(r: CoreComicRefDto) -> SyncPlanComicRefDto {
    SyncPlanComicRefDto {
        comic_id: r.comic_id,
        path: r.path,
    }
}

fn map_migration(m: CoreMigrationDto) -> SyncPlanMigrationDto {
    SyncPlanMigrationDto {
        from_comic_id: m.from_comic_id,
        to_comic_id: m.to_comic_id,
        from_path: m.from_path,
        to_path: m.to_path,
        resource_type: m.resource_type,
        digest: m.digest,
    }
}

fn map_ambiguous(group: CoreAmbiguousDto) -> SyncPlanAmbiguousDto {
    SyncPlanAmbiguousDto {
        resource_type: group.resource_type,
        digest: group.digest,
        pairs: group.pairs.into_iter().map(map_ambiguous_pair).collect(),
    }
}

fn map_ambiguous_pair(p: CoreAmbiguousPairDto) -> SyncPlanAmbiguousPairDto {
    SyncPlanAmbiguousPairDto {
        from_comic_id: p.from_comic_id,
        to_comic_id: p.to_comic_id,
        from_path: p.from_path,
        to_path: p.to_path,
        status: p.status,
    }
}

fn map_scan_mode(mode: SyncScanModeDto) -> CoreScanMode {
    match mode {
        SyncScanModeDto::Incremental => CoreScanMode::Incremental,
        SyncScanModeDto::Full => CoreScanMode::Full,
    }
}

fn map_progress(p: CoreProgress) -> SyncLibraryProgressDto {
    SyncLibraryProgressDto {
        current_library_id: p.current_library_id,
        queued_library_ids: p.queued_library_ids,
        phase: map_phase(p.phase),
        route: map_route(p.route),
        current_path: p.current_path,
        accepted_total: p.accepted_total,
        counts: LibrarySyncCountsDto {
            dir: p.counts.dir,
            zip: p.counts.zip,
            cbz: p.counts.cbz,
            epub: p.counts.epub,
            cbr: p.counts.cbr,
            rar: p.counts.rar,
            cb7: p.counts.cb7,
            sevenz: p.counts.sevenz,
            pdf: p.counts.pdf,
        },
        removed_count: p.removed_count,
        added_count: p.added_count,
        kept_count: p.kept_count,
        migrated_count: p.migrated_count,
        thumbnail_total: p.thumbnail_total,
        thumbnail_done: p.thumbnail_done,
        thumbnail_failed_count: p.thumbnail_failed_count,
        error_message: p.error_message,
    }
}

fn failed_progress(message: String) -> SyncLibraryProgressDto {
    SyncLibraryProgressDto {
        current_library_id: None,
        queued_library_ids: Some(Vec::new()),
        phase: SyncLibraryPhaseDto::Failed,
        route: SyncLibraryRouteDto::WithRoots,
        current_path: None,
        accepted_total: 0,
        counts: LibrarySyncCountsDto::default(),
        removed_count: None,
        added_count: None,
        kept_count: None,
        migrated_count: None,
        thumbnail_total: None,
        thumbnail_done: None,
        thumbnail_failed_count: None,
        error_message: Some(message),
    }
}

fn map_phase(p: CorePhase) -> SyncLibraryPhaseDto {
    match p {
        CorePhase::ClearingLibrary => SyncLibraryPhaseDto::ClearingLibrary,
        CorePhase::Scanning => SyncLibraryPhaseDto::Scanning,
        CorePhase::WritingDb => SyncLibraryPhaseDto::WritingDb,
        CorePhase::GeneratingThumbnails => SyncLibraryPhaseDto::GeneratingThumbnails,
        CorePhase::Done => SyncLibraryPhaseDto::Done,
        CorePhase::Failed => SyncLibraryPhaseDto::Failed,
    }
}

fn map_route(r: CoreRoute) -> SyncLibraryRouteDto {
    match r {
        CoreRoute::NoRootsNoop => SyncLibraryRouteDto::NoRootsNoop,
        CoreRoute::NoRootsCleared => SyncLibraryRouteDto::NoRootsCleared,
        CoreRoute::WithRoots => SyncLibraryRouteDto::WithRoots,
    }
}
