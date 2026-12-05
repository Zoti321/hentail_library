//! Root-loose content digests for Image set Path migration (ADR-0074).

use sea_orm::{ConnectionTrait, Statement};
use sha2::{Digest, Sha256};
use std::collections::HashMap;

use crate::db::map_db_err;
use crate::error::HentaiError;
use crate::resource::{local_access, ResourceAccess};
use crate::sync::{fingerprint, SyncHandle};
use crate::util::natural_sort::compare_filename_natural;

use super::discovery::SetObs;

#[derive(Clone, Debug)]
pub(crate) struct SetDigestObs {
    pub digest: Option<String>,
    pub loose_count: i32,
    pub total_size: i64,
    pub max_modified_ms: i64,
}

#[derive(Clone, Debug)]
pub(crate) struct StoredSetFingerprint {
    pub digest: String,
    pub loose_count: i32,
    pub total_size: i64,
    pub max_modified_ms: i64,
}

pub(crate) async fn load_set_fingerprints(
    db: &impl ConnectionTrait,
    library_id: &str,
) -> Result<HashMap<String, StoredSetFingerprint>, HentaiError> {
    db.query_all(Statement::from_sql_and_values(
        db.get_database_backend(),
        "SELECT f.* FROM image_set_content_fingerprints f
         JOIN image_sets s ON s.image_set_id = f.image_set_id
         WHERE s.library_id = ?",
        [library_id.into()],
    ))
    .await
    .map_err(|e| map_db_err(&e))?
    .into_iter()
    .map(|row| {
        Ok((
            row.try_get("", "image_set_id")
                .map_err(|e| map_db_err(&e))?,
            StoredSetFingerprint {
                digest: row.try_get("", "digest").map_err(|e| map_db_err(&e))?,
                loose_count: row.try_get("", "loose_count").map_err(|e| map_db_err(&e))?,
                total_size: row.try_get("", "total_size").map_err(|e| map_db_err(&e))?,
                max_modified_ms: row
                    .try_get("", "max_modified_ms")
                    .map_err(|e| map_db_err(&e))?,
            },
        ))
    })
    .collect()
}

/// Capture digests outside the write transaction. `false` means cancellation.
pub(crate) async fn prepare_image_set_content_fingerprints(
    db: &impl ConnectionTrait,
    library_id: &str,
    root: &str,
    sets: &[SetObs],
    handle: &SyncHandle,
) -> Result<Option<HashMap<String, SetDigestObs>>, HentaiError> {
    let stored = load_set_fingerprints(db, library_id).await?;
    let access = local_access();
    let mut out = HashMap::new();
    for set in sets {
        if handle.is_cancelled() {
            return Ok(None);
        }
        if !set.complete {
            continue;
        }
        let prior_id = super::ids::image_set_id(library_id, &set.relative_path);
        let observed = observation_stats(set, access, root)?;
        let cached = stored.get(&prior_id).filter(|old| {
            observed.0 == old.loose_count
                && observed.1 == old.total_size
                && observed.2 == old.max_modified_ms
        });
        let digest = match cached {
            Some(old) => Some(old.digest.clone()),
            None => loose_set_content_digest(access, root, set, handle)?,
        };
        if handle.is_cancelled() {
            return Ok(None);
        }
        out.insert(
            set.relative_path.clone(),
            SetDigestObs {
                digest,
                loose_count: observed.0,
                total_size: observed.1,
                max_modified_ms: observed.2,
            },
        );
    }
    Ok(Some(out))
}

fn observation_stats(
    set: &SetObs,
    access: &dyn ResourceAccess,
    root: &str,
) -> Result<(i32, i64, i64), HentaiError> {
    let mut total_size = 0i64;
    let mut max_modified_ms = 0i64;
    for rel in &set.loose {
        let path = join_root(root, rel);
        let stat = access
            .stat(&path)?
            .ok_or_else(|| HentaiError::validation("Fingerprint source disappeared"))?;
        total_size = total_size.saturating_add(crate::util::u64_to_i64(stat.size));
        max_modified_ms = max_modified_ms.max(stat.modified_ms);
    }
    Ok((
        crate::util::usize_to_i32(set.loose.len()),
        total_size,
        max_modified_ms,
    ))
}

fn join_root(root: &str, relative: &str) -> String {
    if relative.is_empty() {
        root.to_string()
    } else {
        format!("{root}/{relative}")
    }
}

fn loose_set_content_digest(
    access: &dyn ResourceAccess,
    root: &str,
    set: &SetObs,
    handle: &SyncHandle,
) -> Result<Option<String>, HentaiError> {
    let mut loose = set.loose.clone();
    loose.sort_by(|a, b| compare_filename_natural(a, b).then_with(|| a.cmp(b)));
    if loose
        .windows(2)
        .any(|pair| compare_filename_natural(&pair[0], &pair[1]).is_eq())
    {
        return Ok(None);
    }
    if loose.is_empty() {
        return Ok(None);
    }
    let mut hasher = Sha256::new();
    hasher.update(crate::util::usize_to_u64(loose.len()).to_le_bytes());
    let mut observations = Vec::new();
    for rel in &loose {
        let path = join_root(root, rel);
        observations.push(access.stat(&path)?);
        let Some(digest) = fingerprint::hash_file(access, &path, handle)? else {
            return Ok(None);
        };
        hasher.update(digest);
    }
    let mut after = set.loose.clone();
    after.sort_by(|a, b| compare_filename_natural(a, b).then_with(|| a.cmp(b)));
    if loose != after {
        return Err(HentaiError::validation(
            "Fingerprint set changed while reading",
        ));
    }
    for (rel, observed) in loose.iter().zip(observations) {
        let path = join_root(root, rel);
        if access.stat(&path)? != observed {
            return Err(HentaiError::validation(
                "Fingerprint page changed while reading",
            ));
        }
    }
    Ok(Some(format!("sha256-pages-v1:{:x}", hasher.finalize())))
}

pub(crate) async fn store_set_fingerprint(
    db: &impl ConnectionTrait,
    image_set_id: &str,
    observed: &SetDigestObs,
) -> Result<(), HentaiError> {
    if let Some(digest) = &observed.digest {
        db.execute(Statement::from_sql_and_values(
            db.get_database_backend(),
            "INSERT INTO image_set_content_fingerprints (image_set_id, digest, loose_count, total_size, max_modified_ms)
             VALUES (?, ?, ?, ?, ?)
             ON CONFLICT(image_set_id) DO UPDATE SET
               digest = excluded.digest,
               loose_count = excluded.loose_count,
               total_size = excluded.total_size,
               max_modified_ms = excluded.max_modified_ms",
            vec![
                image_set_id.into(),
                digest.clone().into(),
                observed.loose_count.into(),
                observed.total_size.into(),
                observed.max_modified_ms.into(),
            ],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    } else {
        db.execute(Statement::from_sql_and_values(
            db.get_database_backend(),
            "DELETE FROM image_set_content_fingerprints WHERE image_set_id = ?",
            [image_set_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    }
    Ok(())
}
