use super::{
    catalog_in, column, connection, execute, map_db_err, rows, selection::ComicCatalogDraft,
    HentaiError, Serialize, TransactionTrait,
};
use std::collections::BTreeSet;

#[derive(Debug, Serialize)]
pub struct OwnerChip {
    pub chip_id: i64,
    pub count: i64,
}

/// Returns visible memberships, aggregated across an author's visible comics.
/// # Errors
/// Rejects an unknown owner type and database errors.
pub async fn owner_chips(
    kind: &str,
    id: &str,
    show_r18: bool,
) -> Result<Vec<OwnerChip>, HentaiError> {
    let query=match kind {
 "Home"=>"SELECT chip_id,COUNT(*) AS count FROM (SELECT j.chip_id FROM comic_chips j JOIN comics c USING(comic_id) JOIN comic_meta m USING(comic_id) WHERE c.deleted_at IS NULL AND (?1 OR m.content_rating<>'r18') UNION ALL SELECT j.chip_id FROM artwork_chips j JOIN artworks a USING(artwork_id) JOIN image_sets s USING(image_set_id) WHERE a.trashed=0 AND s.deleted_at IS NULL) GROUP BY chip_id",
 "Comic"=>"SELECT j.chip_id,1 AS count FROM comic_chips j JOIN comics c USING(comic_id) JOIN comic_meta m USING(comic_id) WHERE c.comic_id=?1 AND c.deleted_at IS NULL AND (?2 OR m.content_rating<>'r18')",
 "Author"=>"SELECT j.chip_id,COUNT(*) AS count FROM comic_chips j JOIN comics c USING(comic_id) JOIN comic_meta m USING(comic_id) JOIN comic_authors ca USING(comic_id) WHERE ca.author_id=?1 AND c.deleted_at IS NULL AND (?2 OR m.content_rating<>'r18') GROUP BY j.chip_id",
 "Artwork"=>"SELECT j.chip_id,1 AS count FROM artwork_chips j JOIN artworks a USING(artwork_id) JOIN image_sets s USING(image_set_id) WHERE a.artwork_id=?1 AND a.trashed=0 AND s.deleted_at IS NULL",
 "ImageSet"=>"SELECT j.chip_id,1 AS count FROM image_set_chips j JOIN image_sets s USING(image_set_id) WHERE s.image_set_id=?1 AND s.deleted_at IS NULL",
 _=>return Err(HentaiError::validation("invalid chip owner")),
 };
    let mut params = if kind == "Home" {
        vec![show_r18.into()]
    } else {
        vec![id.into()]
    };
    if matches!(kind, "Comic" | "Author") {
        params.push(show_r18.into());
    }
    rows(
        &connection()?,
        &format!("{query} ORDER BY count DESC,chip_id"),
        params,
    )
    .await?
    .iter()
    .map(|r| {
        Ok(OwnerChip {
            chip_id: column(r, "chip_id")?,
            count: column(r, "count")?,
        })
    })
    .collect()
}

/// Replace only the submitted artwork categories and their parent union.
/// # Errors
/// Rejects trashed or unrelated artwork, duplicate categories and invalid selections.
pub async fn update_artwork_chips(
    library: &str,
    id: &str,
    catalogs: Vec<ComicCatalogDraft>,
) -> Result<(), HentaiError> {
    crate::library_write::with_library_write(||async{
 let txn=connection()?.begin().await.map_err(|e|map_db_err(&e))?;
 let owners=rows(&txn,"SELECT a.image_set_id FROM artworks a JOIN image_sets s USING(image_set_id) WHERE a.library_id=? AND a.artwork_id=? AND a.trashed=0 AND s.deleted_at IS NULL",vec![library.into(),id.into()]).await?;
 let set:String=column(owners.first().ok_or_else(||HentaiError::validation("artwork not available"))?,"image_set_id")?;
 let mut seen=BTreeSet::new();
 for draft in catalogs{
 let catalog=catalog_in(&txn,draft.catalog_id).await?;
 if !seen.insert(catalog.id) || (catalog.single_select && draft.chip_ids.len()>1){return Err(HentaiError::validation("invalid artwork selection"));}
 execute(&txn,"DELETE FROM artwork_chips WHERE artwork_id=? AND chip_id IN (SELECT id FROM metadata_chips WHERE catalog_id=?)",vec![id.into(),catalog.id.into()]).await?;
 for chip in draft.chip_ids{
 if rows(&txn,"SELECT 1 FROM metadata_chips WHERE catalog_id=? AND id=?",vec![catalog.id.into(),chip.into()]).await?.is_empty(){return Err(HentaiError::validation("chip outside catalog"));}
 execute(&txn,"INSERT INTO artwork_chips(artwork_id,chip_id) VALUES(?,?)",vec![id.into(),chip.into()]).await?;
 }
 }
 crate::image_set::refresh_image_set_facet_cache(&txn,&set).await?;
 txn.commit().await.map_err(|e|map_db_err(&e))?;
 crate::revision::notify_committed();Ok(())
 }).await
}
