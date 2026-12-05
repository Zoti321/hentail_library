//! Unclassified image archive ingest into Image set roots (ADR-0079 / #682).

use std::collections::{HashMap, HashSet};
use std::fs::File;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::{LazyLock, Mutex, MutexGuard, PoisonError};

use sea_orm::{
    ActiveModelTrait, ColumnTrait, ConnectionTrait, DatabaseTransaction, EntityTrait, QueryFilter,
    QueryOrder, Set, TransactionTrait,
};
use sha2::{Digest, Sha256};

use crate::db::{connection, map_db_err};
use crate::entity::{
    artwork_pages, image_set_images, image_set_ingest_sessions, image_sets, unclassified_resources,
};
use crate::error::HentaiError;
use crate::formats::{
    is_comic_image_name, list_rar_member_names, list_sevenz_member_names, sort_archive_entry_names,
    visit_rar_members, visit_sevenz_members,
};
use crate::library_write::with_library_write;
use crate::util::millis_now;

use super::dimensions::probe_image_file;
use super::dto::CarrierKind;
use super::ids::{image_set_image_id, ingest_session_id};
use super::mutation::{
    require_library, require_mutation_library, resolve_under_root, unlink_committed_files,
};
use super::set_access::require_set;

const CHUNK: usize = 400;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ImageSetIngestSessionDto {
    pub session_id: String,
    pub library_id: String,
    pub source_relative_path: String,
    pub target_image_set_id: String,
    pub state: String,
    pub source_retired: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ImageSetIngestReportLineDto {
    /// Archive member basename (directories stripped).
    pub name: String,
    /// `extracted` | `already_present` | `skipped_non_image` | `skipped_collision` | `blocked_by_trash`
    pub outcome: String,
    pub image_set_image_id: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ImageSetIngestReportDto {
    pub session_id: String,
    pub lines: Vec<ImageSetIngestReportLineDto>,
}

/// Opens (or resumes) the ingest session for an Unclassified archive. Library-root archives need an
/// explicit `target_image_set_id`; under-set archives default to their set.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn start_image_set_ingest(
    library_id: &str,
    source_relative_path: &str,
    target_image_set_id: Option<&str>,
) -> Result<ImageSetIngestSessionDto, HentaiError> {
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        if let Some(existing) =
            find_session_by_source(&txn, library_id, source_relative_path).await?
        {
            if target_image_set_id.is_some_and(|id| id != existing.target_image_set_id) {
                return Err(HentaiError::validation(
                    "该压缩包已绑定其他目标图集，请先完成或重开原会话".to_string(),
                ));
            }
            return Ok(session_dto(existing));
        }
        let source = require_unclassified_archive(&txn, library_id, source_relative_path).await?;
        let target = match target_image_set_id {
            Some(id) => id.to_string(),
            None => source
                .image_set_id
                .ok_or_else(|| HentaiError::validation("库根压缩包须指定目标图集".to_string()))?,
        };
        require_writable_target(&txn, library_id, &target).await?;
        let now = millis_now();
        let row = image_set_ingest_sessions::ActiveModel {
            session_id: Set(ingest_session_id(library_id, source_relative_path, now)),
            library_id: Set(library_id.to_string()),
            source_relative_path: Set(source_relative_path.to_string()),
            target_image_set_id: Set(target),
            state: Set("in_progress".to_string()),
            source_retired: Set(false),
            created_at: Set(now),
            updated_at: Set(now),
        };
        let saved = row.insert(&txn).await.map_err(|e| map_db_err(&e))?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(session_dto(saved))
    })
    .await
}

/// Extracts image members into the target Image set root; idempotent per path+content.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn run_image_set_ingest(
    library_id: &str,
    session_id: &str,
) -> Result<ImageSetIngestReportDto, HentaiError> {
    with_library_write(|| async {
        let _running = RunRegistration::new(session_id);
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let session = require_session(&txn, library_id, session_id).await?;
        if session.state != "in_progress" {
            return Err(HentaiError::validation(
                "仅进行中的会话可执行 ingest".to_string(),
            ));
        }
        let lib = require_mutation_library(&txn, library_id).await?;
        let set = require_writable_target(&txn, library_id, &session.target_image_set_id).await?;
        let source =
            require_unclassified_archive(&txn, library_id, &session.source_relative_path).await?;
        let archive = resolve_under_root(&lib.root_path, &session.source_relative_path)?;
        let members = list_archive_members(&source.kind, &archive)?;

        let (mut lines, mut pending) =
            plan_ingest_members(library_id, &set.relative_path, &lib.root_path, members)?;

        let ids: Vec<String> = pending.values().map(|p| p.id.clone()).collect();
        let (existing, trashed) = owned_state(&txn, &ids).await?;
        pending.retain(|_, p| {
            let blocked = existing.contains(&p.id) && trashed.contains(&p.id);
            if blocked {
                lines[p.line].outcome = "blocked_by_trash".to_string();
            }
            !blocked
        });

        // One pass over the archive: each member is read once, file I/O happens here, and catalog
        // rows are inserted after the pass inside this transaction.
        let wanted: HashSet<String> = pending.keys().cloned().collect();
        let mut to_insert = Vec::new();
        visit_archive_members(
            &source.kind,
            &archive,
            |member| wanted.contains(member) && !is_cancelled(session_id),
            |member, bytes| {
                let Some(p) = pending.remove(member) else {
                    return Ok(());
                };
                let has_row = existing.contains(&p.id);
                let (outcome, needs_row) = if p.dest.exists() {
                    let same = file_digest(&p.dest)? == sha256_hex(&bytes);
                    match (same, has_row) {
                        // Same content but no row: the file was written before a lost commit.
                        (true, false) => ("already_present", true),
                        (true, true) => ("already_present", false),
                        (false, _) => ("skipped_collision", false),
                    }
                } else {
                    write_new_file(&p.dest, &bytes)?;
                    ("extracted", !has_row)
                };
                lines[p.line].outcome = outcome.to_string();
                if needs_row {
                    to_insert.push(p);
                }
                Ok(())
            },
        )?;
        if is_cancelled(session_id) {
            for p in pending.values() {
                lines[p.line].outcome = "cancelled".to_string();
                lines[p.line].image_set_image_id = None;
            }
        }
        for p in to_insert {
            insert_extracted_image(
                &txn,
                library_id,
                &set.image_set_id,
                &p.carrier,
                &p.name,
                &p.dest,
                &p.id,
            )
            .await?;
        }

        super::auto_catalog_unowned_images(&txn, library_id).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(ImageSetIngestReportDto {
            session_id: session_id.to_string(),
            lines,
        })
    })
    .await
}

/// Requests cancellation of a running ingest; it takes effect at the next member boundary (ADR-0079 §23).
/// The session stays `in_progress` and already-extracted files are kept.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn cancel_image_set_ingest(
    library_id: &str,
    session_id: &str,
) -> Result<ImageSetIngestSessionDto, HentaiError> {
    let db = connection()?;
    let row = require_session(&db, library_id, session_id).await?;
    if let Some(flag) = running_ingests().get_mut(session_id) {
        *flag = true;
        Ok(session_dto(row))
    } else {
        Err(HentaiError::validation("ingest 会话未在运行".to_string()))
    }
}

/// Lists a library's ingest sessions in one state (e.g. `in_progress`), most recently updated first.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn list_image_set_ingest_sessions(
    library_id: &str,
    state: &str,
) -> Result<Vec<ImageSetIngestSessionDto>, HentaiError> {
    let db = connection()?;
    let rows = image_set_ingest_sessions::Entity::find()
        .filter(image_set_ingest_sessions::Column::LibraryId.eq(library_id))
        .filter(image_set_ingest_sessions::Column::State.eq(state))
        .order_by_desc(image_set_ingest_sessions::Column::UpdatedAt)
        .all(&db)
        .await
        .map_err(|e| map_db_err(&e))?;
    Ok(rows.into_iter().map(session_dto).collect())
}

/// User intent: extraction is finished for this session (full extraction not required).
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn complete_image_set_ingest(
    library_id: &str,
    session_id: &str,
) -> Result<ImageSetIngestSessionDto, HentaiError> {
    update_session(library_id, session_id, |row| {
        if row.state != "in_progress" {
            return Err(HentaiError::validation(
                "仅进行中的会话可标记完成".to_string(),
            ));
        }
        row.state = "completed".to_string();
        Ok(())
    })
    .await
}

/// Reopens a completed session while the source archive still exists.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn reopen_image_set_ingest(
    library_id: &str,
    session_id: &str,
) -> Result<ImageSetIngestSessionDto, HentaiError> {
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let lib = require_library(&txn, library_id).await?;
        let mut row = require_session(&txn, library_id, session_id).await?;
        if row.source_retired {
            return Err(HentaiError::validation(
                "源压缩包已退役，无法重开".to_string(),
            ));
        }
        if row.state != "completed" {
            return Err(HentaiError::validation("仅已完成的会话可重开".to_string()));
        }
        if !resolve_under_root(&lib.root_path, &row.source_relative_path)?.is_file() {
            return Err(HentaiError::validation(
                "源压缩包已不存在，无法重开".to_string(),
            ));
        }
        row.state = "in_progress".to_string();
        let saved = touch_session(&txn, row).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(session_dto(saved))
    })
    .await
}

/// Deletes the source archive after completion; requires explicit confirmation and mutation gate.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn retire_image_set_ingest_source(
    library_id: &str,
    session_id: &str,
    confirm: bool,
) -> Result<ImageSetIngestSessionDto, HentaiError> {
    if !confirm {
        return Err(HentaiError::validation(
            "删除源压缩包须明确确认".to_string(),
        ));
    }
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let lib = require_mutation_library(&txn, library_id).await?;
        let mut row = require_session(&txn, library_id, session_id).await?;
        if row.state != "completed" {
            return Err(HentaiError::validation(
                "仅已完成的会话可删除源压缩包".to_string(),
            ));
        }
        if row.source_retired {
            return Ok(session_dto(row));
        }
        let archive = resolve_under_root(&lib.root_path, &row.source_relative_path)?;
        let unlink = if archive.is_file() {
            vec![archive]
        } else {
            Vec::new()
        };
        row.source_retired = true;
        let saved = touch_session(&txn, row).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        unlink_committed_files(&unlink)?;
        Ok(session_dto(saved))
    })
    .await
}

async fn update_session(
    library_id: &str,
    session_id: &str,
    apply: impl FnOnce(&mut image_set_ingest_sessions::Model) -> Result<(), HentaiError>,
) -> Result<ImageSetIngestSessionDto, HentaiError> {
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let mut row = require_session(&txn, library_id, session_id).await?;
        apply(&mut row)?;
        let saved = touch_session(&txn, row).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(session_dto(saved))
    })
    .await
}

async fn touch_session(
    txn: &DatabaseTransaction,
    row: image_set_ingest_sessions::Model,
) -> Result<image_set_ingest_sessions::Model, HentaiError> {
    let active = image_set_ingest_sessions::ActiveModel {
        session_id: Set(row.session_id.clone()),
        state: Set(row.state.clone()),
        source_retired: Set(row.source_retired),
        updated_at: Set(millis_now()),
        ..row.into()
    };
    active.update(txn).await.map_err(|e| map_db_err(&e))
}

fn session_dto(row: image_set_ingest_sessions::Model) -> ImageSetIngestSessionDto {
    ImageSetIngestSessionDto {
        session_id: row.session_id,
        library_id: row.library_id,
        source_relative_path: row.source_relative_path,
        target_image_set_id: row.target_image_set_id,
        state: row.state,
        source_retired: row.source_retired,
    }
}

fn line(
    name: &str,
    outcome: &str,
    image_set_image_id: Option<String>,
) -> ImageSetIngestReportLineDto {
    ImageSetIngestReportLineDto {
        name: name.to_string(),
        outcome: outcome.to_string(),
        image_set_image_id,
    }
}

static RUNNING_INGESTS: LazyLock<Mutex<HashMap<String, bool>>> =
    LazyLock::new(|| Mutex::new(HashMap::new()));

fn running_ingests() -> MutexGuard<'static, HashMap<String, bool>> {
    RUNNING_INGESTS
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
}

fn is_cancelled(session_id: &str) -> bool {
    running_ingests().get(session_id).copied().unwrap_or(false)
}

/// Registers a session as running (cancel target); removed on any exit from `run_image_set_ingest`.
struct RunRegistration(String);

impl RunRegistration {
    fn new(session_id: &str) -> Self {
        running_ingests().insert(session_id.to_string(), false);
        Self(session_id.to_string())
    }
}

impl Drop for RunRegistration {
    fn drop(&mut self) {
        running_ingests().remove(&self.0);
    }
}

struct PendingImage {
    line: usize,
    name: String,
    carrier: String,
    dest: PathBuf,
    id: String,
}

fn plan_ingest_members(
    library_id: &str,
    set_relative_path: &str,
    library_root: &str,
    members: Vec<String>,
) -> Result<
    (
        Vec<ImageSetIngestReportLineDto>,
        HashMap<String, PendingImage>,
    ),
    HentaiError,
> {
    let mut lines = Vec::with_capacity(members.len());
    let mut pending = HashMap::new();
    for member in members {
        let name = leaf_name(&member).to_string();
        if !is_comic_image_name(&name) {
            lines.push(line(&name, "skipped_non_image", None));
            continue;
        }
        let carrier = format!("{set_relative_path}/{name}");
        let dest = resolve_under_root(library_root, &carrier)?;
        let id = image_set_image_id(library_id, &carrier, "");
        pending.insert(
            member,
            PendingImage {
                line: lines.len(),
                name: name.clone(),
                carrier,
                dest,
                id: id.clone(),
            },
        );
        lines.push(line(&name, "", Some(id)));
    }
    Ok((lines, pending))
}

fn visit_archive_members(
    kind: &str,
    archive: &Path,
    wants: impl Fn(&str) -> bool,
    mut visit: impl FnMut(&str, Vec<u8>) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    match kind {
        "zip" => {
            let file = File::open(archive)
                .map_err(|e| HentaiError::validation(format!("zip 打开失败: {e}")))?;
            let mut zip = zip::ZipArchive::new(file)
                .map_err(|e| HentaiError::validation(format!("zip 解析失败: {e}")))?;
            for i in 0..zip.len() {
                let mut entry = zip
                    .by_index(i)
                    .map_err(|e| HentaiError::validation(format!("zip 条目读取失败: {e}")))?;
                if entry.is_dir() || !wants(entry.name()) {
                    continue;
                }
                let name = entry.name().to_string();
                let mut buf = Vec::new();
                entry
                    .read_to_end(&mut buf)
                    .map_err(|e| HentaiError::validation(format!("zip 解压失败: {e}")))?;
                visit(&name, buf)?;
            }
            Ok(())
        }
        "rar" => visit_rar_members(archive, wants, visit),
        "sevenz" => visit_sevenz_members(archive, wants, visit),
        _ => Err(HentaiError::validation(
            "暂不支持该压缩格式 ingest".to_string(),
        )),
    }
}

fn leaf_name(member: &str) -> &str {
    member.rsplit(['/', '\\']).next().unwrap_or(member)
}

fn sha256_hex(bytes: &[u8]) -> String {
    format!("{:x}", Sha256::digest(bytes))
}

fn file_digest(path: &Path) -> Result<String, HentaiError> {
    let bytes = std::fs::read(path).map_err(|e| {
        HentaiError::validation(format!("读取已存在文件失败: {}: {e}", path.display()))
    })?;
    Ok(sha256_hex(&bytes))
}

fn write_new_file(dest: &Path, bytes: &[u8]) -> Result<(), HentaiError> {
    let mut file = File::create_new(dest)
        .map_err(|e| HentaiError::validation(format!("写入图片失败: {}: {e}", dest.display())))?;
    file.write_all(bytes)
        .map_err(|e| HentaiError::validation(format!("写入图片失败: {}: {e}", dest.display())))
}

async fn insert_extracted_image(
    txn: &DatabaseTransaction,
    library_id: &str,
    image_set_id: &str,
    carrier: &str,
    name: &str,
    dest: &Path,
    id: &str,
) -> Result<(), HentaiError> {
    let max_order = image_set_images::Entity::find()
        .filter(image_set_images::Column::ImageSetId.eq(image_set_id))
        .order_by_desc(image_set_images::Column::SortOrder)
        .one(txn)
        .await
        .map_err(|e| map_db_err(&e))?
        .map_or(0, |r| r.sort_order.saturating_add(1));
    let (width, height) = match probe_image_file(dest) {
        Some((w, h)) => (i32::try_from(w).ok(), i32::try_from(h).ok()),
        None => (None, None),
    };
    let row = image_set_images::ActiveModel {
        image_set_image_id: Set(id.to_string()),
        library_id: Set(library_id.to_string()),
        image_set_id: Set(image_set_id.to_string()),
        carrier_relative_path: Set(carrier.to_string()),
        member_path: Set(String::new()),
        carrier_kind: Set(CarrierKind::Loose.as_str().to_string()),
        name: Set(name.to_string()),
        sort_order: Set(max_order),
        width: Set(width),
        height: Set(height),
    };
    row.insert(txn).await.map_err(|e| map_db_err(&e))?;
    Ok(())
}

/// Ids already catalogued, and those owned by a trashed page (both read in chunks).
async fn owned_state<C: ConnectionTrait>(
    db: &C,
    ids: &[String],
) -> Result<(HashSet<String>, HashSet<String>), HentaiError> {
    let mut existing = HashSet::new();
    let mut trashed = HashSet::new();
    for chunk in ids.chunks(CHUNK) {
        existing.extend(
            image_set_images::Entity::find()
                .filter(image_set_images::Column::ImageSetImageId.is_in(chunk.to_vec()))
                .all(db)
                .await
                .map_err(|e| map_db_err(&e))?
                .into_iter()
                .map(|r| r.image_set_image_id),
        );
        trashed.extend(
            artwork_pages::Entity::find()
                .filter(artwork_pages::Column::ImageSetImageId.is_in(chunk.to_vec()))
                .filter(artwork_pages::Column::Trashed.eq(true))
                .all(db)
                .await
                .map_err(|e| map_db_err(&e))?
                .into_iter()
                .map(|r| r.image_set_image_id),
        );
    }
    Ok((existing, trashed))
}

async fn find_session_by_source<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    source_relative_path: &str,
) -> Result<Option<image_set_ingest_sessions::Model>, HentaiError> {
    image_set_ingest_sessions::Entity::find()
        .filter(image_set_ingest_sessions::Column::LibraryId.eq(library_id))
        .filter(image_set_ingest_sessions::Column::SourceRelativePath.eq(source_relative_path))
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))
}

async fn require_session<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    session_id: &str,
) -> Result<image_set_ingest_sessions::Model, HentaiError> {
    let row = image_set_ingest_sessions::Entity::find_by_id(session_id)
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::validation("ingest 会话不存在".to_string()))?;
    if row.library_id != library_id {
        return Err(HentaiError::validation("ingest 会话不属于该库".to_string()));
    }
    Ok(row)
}

async fn require_unclassified_archive<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    relative_path: &str,
) -> Result<unclassified_resources::Model, HentaiError> {
    let row = unclassified_resources::Entity::find()
        .filter(unclassified_resources::Column::LibraryId.eq(library_id))
        .filter(unclassified_resources::Column::RelativePath.eq(relative_path))
        .one(db)
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::validation("仅支持未分类压缩包 ingest".to_string()))?;
    if !matches!(row.kind.as_str(), "zip" | "rar" | "sevenz") {
        return Err(HentaiError::validation(
            "仅支持未分类压缩包 ingest".to_string(),
        ));
    }
    Ok(row)
}

async fn require_writable_target<C: ConnectionTrait>(
    db: &C,
    library_id: &str,
    image_set_id: &str,
) -> Result<image_sets::Model, HentaiError> {
    let set = require_set(db, library_id, image_set_id).await?;
    if set.deleted_at.is_some() {
        return Err(HentaiError::validation(
            "目标图集已移入回收站，请先恢复".to_string(),
        ));
    }
    Ok(set)
}

fn list_archive_members(kind: &str, archive: &Path) -> Result<Vec<String>, HentaiError> {
    match kind {
        "zip" => {
            let file = File::open(archive)
                .map_err(|e| HentaiError::validation(format!("zip 打开失败: {e}")))?;
            let mut zip = zip::ZipArchive::new(file)
                .map_err(|e| HentaiError::validation(format!("zip 解析失败: {e}")))?;
            let mut names = Vec::new();
            for i in 0..zip.len() {
                let entry = zip
                    .by_index(i)
                    .map_err(|e| HentaiError::validation(format!("zip 条目读取失败: {e}")))?;
                if !entry.is_dir() {
                    names.push(entry.name().to_string());
                }
            }
            Ok(sort_archive_entry_names(names))
        }
        "rar" => list_rar_member_names(archive),
        "sevenz" => list_sevenz_member_names(archive),
        _ => Err(HentaiError::validation(
            "暂不支持该压缩格式 ingest".to_string(),
        )),
    }
}
