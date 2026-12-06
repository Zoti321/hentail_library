//! Remote `WebDAV` Library root remapping (`ADR-0077`).

use sea_orm::{ActiveModelTrait, Set, TransactionTrait};

use crate::db::{connection, map_db_err};
use crate::entity::libraries;
use crate::error::HentaiError;
use crate::library::dto::{model_to_dto, LibraryDto, KIND_REMOTE};
use crate::library::local_root_update::migrate_library_root_rows_with;
use crate::library::remote_access::remote_password_for;
use crate::library_write::with_library_write;
use crate::reader::clear_reader_sessions;
use crate::resource::access::{ResourceAccess, WebDavResourceAccess};

/// Update a Remote library root; remaps Comics/Series when the new root is reachable.
pub(crate) async fn update_remote_library_root(
    model: libraries::Model,
    root: &str,
    username: &str,
    allow_http: bool,
) -> Result<LibraryDto, HentaiError> {
    if model.kind != KIND_REMOTE {
        return Err(HentaiError::validation(
            "仅 Remote library 可更新 WebDAV 根",
        ));
    }
    with_library_write(|| update_remote_library_root_locked(model, root, username, allow_http))
        .await
}

async fn update_remote_library_root_locked(
    model: libraries::Model,
    root: &str,
    username: &str,
    allow_http: bool,
) -> Result<LibraryDto, HentaiError> {
    let old_root = model.root_path.clone();
    let library_id = model.library_id.clone();
    let password = remote_password_for(&library_id).unwrap_or_default();
    let access = WebDavResourceAccess::connect(root, username, &password).ok();
    let should_migrate = access.as_ref().is_some_and(|a| a.list(root).is_ok());

    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    if should_migrate {
        if let Some(access) = access.as_ref() {
            migrate_library_root_rows_with(&txn, &library_id, &old_root, root, access).await?;
        }
    }
    let mut active: libraries::ActiveModel = model.into();
    active.root_path = Set(root.to_string());
    active.username = Set(username.to_string());
    active.allow_http = Set(i32::from(allow_http));
    let updated = active.update(&txn).await.map_err(|e| map_db_err(&e))?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    clear_reader_sessions();
    Ok(model_to_dto(updated))
}
