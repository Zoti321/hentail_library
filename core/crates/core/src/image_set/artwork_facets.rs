//! Artwork metadata chip writes and Image set write-through cache (ADR-0079/0096).

use std::collections::{BTreeSet, HashSet};

use sea_orm::{
    ConnectionTrait, DatabaseTransaction, EntityTrait, Statement, TransactionTrait, Value,
};

use crate::db::{connection, map_db_err};
use crate::entity::artworks;
use crate::error::HentaiError;
use crate::library_write::with_library_write;
use crate::named_facet::{
    load_image_set_named_facet, replace_image_set_named_facet, replace_owner_named_facet,
    JunctionNamedFacet,
};

use super::artwork::require_artwork;
use super::set_access::require_set;

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct ArtworkFacetsDto {
    pub tags: Vec<String>,
    pub parodies: Vec<String>,
    pub characters: Vec<String>,
}

#[derive(Debug, Clone, Default)]
pub struct UpdateArtworkFacetsDto {
    pub tags: Option<Vec<String>>,
    pub parodies: Option<Vec<String>>,
    pub characters: Option<Vec<String>>,
}

/// Gets the artwork facets.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn get_artwork_facets(
    library_id: &str,
    artwork_id: &str,
) -> Result<ArtworkFacetsDto, HentaiError> {
    let db = connection()?;
    let _ = require_artwork(&db, library_id, artwork_id).await?;
    Ok(ArtworkFacetsDto {
        tags: load_artwork_named_facet(&db, JunctionNamedFacet::Tag, artwork_id).await?,
        parodies: load_artwork_named_facet(&db, JunctionNamedFacet::Parody, artwork_id).await?,
        characters: load_artwork_named_facet(&db, JunctionNamedFacet::Character, artwork_id)
            .await?,
    })
}

/// Updates the artwork facets.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn update_artwork_facets(
    library_id: &str,
    artwork_id: &str,
    patch: UpdateArtworkFacetsDto,
) -> Result<(), HentaiError> {
    with_library_write(|| async {
        let db = connection()?;
        let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
        let artwork = require_artwork(&txn, library_id, artwork_id).await?;
        require_set(&txn, library_id, &artwork.image_set_id).await?;
        for (facet, names) in [
            (JunctionNamedFacet::Tag, &patch.tags),
            (JunctionNamedFacet::Parody, &patch.parodies),
            (JunctionNamedFacet::Character, &patch.characters),
        ] {
            if let Some(names) = names {
                replace_artwork_named_facet(&txn, facet, artwork_id, names).await?;
            }
        }
        refresh_image_set_facet_cache(&txn, &artwork.image_set_id).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Rebuild `image_set_{tags,parodies,characters}` as the union of non–Artwork-trashed Artworks.
pub(crate) async fn refresh_image_set_facet_cache(
    txn: &DatabaseTransaction,
    image_set_id: &str,
) -> Result<(), HentaiError> {
    txn.execute(Statement::from_sql_and_values(
        sea_orm::DatabaseBackend::Sqlite,
        "DELETE FROM image_set_chips WHERE image_set_id=?",
        [image_set_id.into()],
    ))
    .await
    .map_err(|e| map_db_err(&e))?;
    txn.execute(Statement::from_sql_and_values(sea_orm::DatabaseBackend::Sqlite,
        "INSERT OR IGNORE INTO image_set_chips SELECT a.image_set_id,j.chip_id FROM artworks a JOIN artwork_chips j ON j.artwork_id=a.artwork_id WHERE a.image_set_id=? AND a.trashed=0",[image_set_id.into()])).await.map_err(|e|map_db_err(&e))?;
    for facet in [
        JunctionNamedFacet::Tag,
        JunctionNamedFacet::Parody,
        JunctionNamedFacet::Character,
    ] {
        let names = union_artwork_facet_names(txn, facet, image_set_id).await?;
        replace_image_set_named_facet(txn, facet, image_set_id, &names).await?;
    }
    Ok(())
}

/// Delete Artwork rows (junction rows cascade) and refresh the T/P/C cache of each affected set.
pub(crate) async fn delete_artworks_refreshing_cache(
    txn: &DatabaseTransaction,
    artwork_ids: &[String],
) -> Result<(), HentaiError> {
    let mut set_ids = HashSet::new();
    for id in artwork_ids {
        if let Some(row) = artworks::Entity::find_by_id(id.as_str())
            .one(txn)
            .await
            .map_err(|e| map_db_err(&e))?
        {
            set_ids.insert(row.image_set_id);
        }
        artworks::Entity::delete_by_id(id.as_str())
            .exec(txn)
            .await
            .map_err(|e| map_db_err(&e))?;
    }
    for set_id in &set_ids {
        refresh_image_set_facet_cache(txn, set_id).await?;
    }
    Ok(())
}

/// Copies all stable chip bindings; conflicting single selections abort the caller's transaction.
pub(crate) async fn merge_artwork_facet_bindings(
    txn: &DatabaseTransaction,
    target_artwork_id: &str,
    source_artwork_ids: &[String],
) -> Result<(), HentaiError> {
    let snapshot = snapshot_artwork_facets(txn, source_artwork_ids).await?;
    write_artwork_facets(txn, target_artwork_id, snapshot).await
}

/// Stable IDs read before regrouping can delete the source Artworks.
pub(crate) type ArtworkFacetSnapshot = BTreeSet<i64>;

pub(crate) async fn snapshot_artwork_facets(
    txn: &DatabaseTransaction,
    artwork_ids: &[String],
) -> Result<ArtworkFacetSnapshot, HentaiError> {
    let mut chips = BTreeSet::new();
    for id in artwork_ids {
        let rows = txn
            .query_all(Statement::from_sql_and_values(
                sea_orm::DatabaseBackend::Sqlite,
                "SELECT chip_id FROM artwork_chips WHERE artwork_id=?",
                [id.clone().into()],
            ))
            .await
            .map_err(|e| map_db_err(&e))?;
        for row in rows {
            chips.insert(row.try_get_by_index::<i64>(0).map_err(|e| map_db_err(&e))?);
        }
    }
    Ok(chips)
}

pub(crate) async fn write_artwork_facets(
    txn: &DatabaseTransaction,
    artwork_id: &str,
    snapshot: ArtworkFacetSnapshot,
) -> Result<(), HentaiError> {
    for chip_id in snapshot {
        txn.execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "INSERT OR IGNORE INTO artwork_chips(artwork_id,chip_id) VALUES(?,?)",
            [artwork_id.into(), chip_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    }
    let conflict = txn
        .query_one(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT m.catalog_id FROM artwork_chips j
         JOIN metadata_chips m ON m.id=j.chip_id
         JOIN chip_catalogs c ON c.id=m.catalog_id
         WHERE j.artwork_id=? AND c.single_select=1
         GROUP BY m.catalog_id HAVING COUNT(*)>1 LIMIT 1",
            [artwork_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    if conflict.is_some() {
        return Err(HentaiError::validation("single-select conflict"));
    }
    Ok(())
}

/// Deletes Artworks left without pages after their image rows were removed (page rows cascade).
pub(crate) async fn prune_empty_artworks(txn: &DatabaseTransaction) -> Result<(), HentaiError> {
    let rows = txn
        .query_all(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            "SELECT a.artwork_id FROM artworks a              WHERE NOT EXISTS (SELECT 1 FROM artwork_pages p WHERE p.artwork_id = a.artwork_id)"
                .to_string(),
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let ids = rows
        .into_iter()
        .map(|row| {
            row.try_get_by_index::<String>(0)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
        })
        .collect::<Result<Vec<_>, _>>()?;
    delete_artworks_refreshing_cache(txn, &ids).await
}

pub(crate) async fn replace_artwork_named_facet<C: ConnectionTrait>(
    db: &C,
    facet: JunctionNamedFacet,
    artwork_id: &str,
    names: &[String],
) -> Result<(), HentaiError> {
    replace_owner_named_facet(
        db,
        facet,
        facet.artwork_junction_table(),
        "artwork_id",
        artwork_id,
        names,
    )
    .await
}

pub(crate) async fn load_artwork_named_facet<C: ConnectionTrait>(
    db: &C,
    facet: JunctionNamedFacet,
    artwork_id: &str,
) -> Result<Vec<String>, HentaiError> {
    let junction = facet.artwork_junction_table();
    let name_col = facet.junction_name_column();
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT {name_col} FROM {junction} WHERE artwork_id = ? ORDER BY {name_col} ASC"
            ),
            [Value::String(Some(Box::new(artwork_id.to_string())))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    names_from_rows(rows)
}

async fn union_artwork_facet_names<C: ConnectionTrait>(
    db: &C,
    facet: JunctionNamedFacet,
    image_set_id: &str,
) -> Result<Vec<String>, HentaiError> {
    let junction = facet.artwork_junction_table();
    let name_col = facet.junction_name_column();
    let rows = db
        .query_all(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            format!(
                "SELECT DISTINCT j.{name_col} AS name \
                 FROM {junction} j \
                 INNER JOIN artworks a ON a.artwork_id = j.artwork_id \
                 WHERE a.image_set_id = ? AND a.trashed = 0 \
                 ORDER BY j.{name_col} ASC"
            ),
            [Value::String(Some(Box::new(image_set_id.to_string())))],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    names_from_rows(rows)
}

fn names_from_rows(rows: Vec<sea_orm::QueryResult>) -> Result<Vec<String>, HentaiError> {
    rows.into_iter()
        .map(|row| {
            row.try_get_by_index::<String>(0)
                .map_err(|e| HentaiError::db_query_failed(e.to_string(), None))
        })
        .collect()
}

/// Read-back helper used by tests asserting set cache equals Artwork union.
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn get_image_set_facet_cache(
    image_set_id: &str,
) -> Result<ArtworkFacetsDto, HentaiError> {
    let db = connection()?;
    Ok(ArtworkFacetsDto {
        tags: load_image_set_named_facet(&db, JunctionNamedFacet::Tag, image_set_id).await?,
        parodies: load_image_set_named_facet(&db, JunctionNamedFacet::Parody, image_set_id).await?,
        characters: load_image_set_named_facet(&db, JunctionNamedFacet::Character, image_set_id)
            .await?,
    })
}
