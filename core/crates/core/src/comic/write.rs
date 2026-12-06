use sea_orm::{ActiveModelTrait, ConnectionTrait, Set, TransactionTrait};

use crate::author::replace_comic_authors;
use crate::comic::dto::{now_ms, serialize_languages};
use crate::db::{connection, map_db_err};
use crate::entity::{comic_meta, comics};
use crate::error::HentaiError;
use crate::metadata_lock::{ComicAutoLocks, ComicMetaField};
use crate::named_facet::{replace_comic_named_facet, JunctionNamedFacet};
use crate::util::{compute_sort_key, decode_basic_html_entities};

#[derive(Debug, Clone, Default)]
pub struct UpdateComicUserMetaDto {
    pub title: Option<String>,
    pub content_rating: Option<String>,
    pub description: Option<String>,
    /// Milliseconds since epoch, or `-1` to clear stored value.
    pub published_at: Option<i64>,
    pub authors: Option<Vec<String>>,
    pub tags: Option<Vec<String>>,
    pub languages: Option<Vec<String>>,
    pub parodies: Option<Vec<String>>,
    pub characters: Option<Vec<String>>,
}

/// Partial patch for Comic metadata field locks (`None` = leave unchanged).
#[derive(Debug, Clone, Default)]
pub struct SetComicMetaLocksDto {
    pub title: Option<bool>,
    pub description: Option<bool>,
    pub published_at: Option<bool>,
    pub content_rating: Option<bool>,
    pub authors: Option<bool>,
    pub tags: Option<bool>,
    pub languages: Option<bool>,
    pub parodies: Option<bool>,
    pub characters: Option<bool>,
}

impl UpdateComicUserMetaDto {
    /// Whether this write sets `field`; a written field is auto-locked (ADR-0007).
    #[must_use]
    pub fn is_written(&self, field: ComicMetaField) -> bool {
        match field {
            ComicMetaField::Title => self.title.is_some(),
            ComicMetaField::Description => self.description.is_some(),
            ComicMetaField::PublishedAt => self.published_at.is_some(),
            ComicMetaField::ContentRating => self.content_rating.is_some(),
            ComicMetaField::Authors => self.authors.is_some(),
            ComicMetaField::Tags => self.tags.is_some(),
            ComicMetaField::Languages => self.languages.is_some(),
            ComicMetaField::Parodies => self.parodies.is_some(),
            ComicMetaField::Characters => self.characters.is_some(),
        }
    }
}

impl SetComicMetaLocksDto {
    #[must_use]
    pub fn any(&self) -> bool {
        ComicMetaField::ALL
            .iter()
            .any(|field| self.patch(*field).is_some())
    }

    /// `Some(locked)` when this patch sets `field`'s lock, `None` when it leaves it unchanged.
    #[must_use]
    pub fn patch(&self, field: ComicMetaField) -> Option<bool> {
        match field {
            ComicMetaField::Title => self.title,
            ComicMetaField::Description => self.description,
            ComicMetaField::PublishedAt => self.published_at,
            ComicMetaField::ContentRating => self.content_rating,
            ComicMetaField::Authors => self.authors,
            ComicMetaField::Tags => self.tags,
            ComicMetaField::Languages => self.languages,
            ComicMetaField::Parodies => self.parodies,
            ComicMetaField::Characters => self.characters,
        }
    }
}

/// Write one ADR-0007 lock column. Exhaustive over the field table: adding a field makes this
/// (and the DTO accessors above) fail to compile until the new lock column is wired.
fn apply_comic_lock(active: &mut comic_meta::ActiveModel, field: ComicMetaField, locked: bool) {
    match field {
        ComicMetaField::Title => active.title_locked = Set(locked),
        ComicMetaField::Description => active.description_locked = Set(locked),
        ComicMetaField::PublishedAt => active.published_at_locked = Set(locked),
        ComicMetaField::ContentRating => active.content_rating_locked = Set(locked),
        ComicMetaField::Authors => active.authors_locked = Set(locked),
        ComicMetaField::Tags => active.tags_locked = Set(locked),
        ComicMetaField::Languages => active.languages_locked = Set(locked),
        ComicMetaField::Parodies => active.parodies_locked = Set(locked),
        ComicMetaField::Characters => active.characters_locked = Set(locked),
    }
}

/// Performs the comic.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn touch_comic<C: ConnectionTrait>(db: &C, comic_id: &str) -> Result<(), HentaiError> {
    let active = comics::ActiveModel {
        comic_id: Set(comic_id.to_string()),
        last_updated_at: Set(now_ms()),
        ..Default::default()
    };
    active.update(db).await.map_err(|e| map_db_err(&e))?;
    Ok(())
}

/// Updates the comic user meta.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn update_comic_user_meta(
    comic_id: &str,
    meta: UpdateComicUserMetaDto,
) -> Result<(), HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    update_comic_user_meta_in(&txn, comic_id, meta).await?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(())
}

/// [`update_comic_user_meta`] body for callers that own the transaction (ADR-0026).
pub(crate) async fn update_comic_user_meta_in<C: ConnectionTrait>(
    db: &C,
    comic_id: &str,
    meta: UpdateComicUserMetaDto,
) -> Result<(), HentaiError> {
    // A written field is auto-locked; the field table decides which fields and locks exist.
    if meta
        .languages
        .as_ref()
        .is_some_and(|values| values.len() > 1)
    {
        return Err(HentaiError::validation(
            "Language accepts at most one value",
        ));
    }
    let writeback_before = crate::resource_metadata::capture_before_in(db, comic_id).await?;
    let auto_locks = ComicAutoLocks::from_written(|field| meta.is_written(field));
    let mut meta_touched = false;
    if auto_locks.any() {
        let mut active = comic_meta::ActiveModel {
            comic_id: Set(comic_id.to_string()),
            ..Default::default()
        };
        if let Some(title) = meta.title {
            let decoded = decode_basic_html_entities(&title);
            active.title_sort_key = Set(compute_sort_key(&decoded));
            active.title = Set(decoded);
        }
        if let Some(content_rating) = meta.content_rating {
            active.content_rating = Set(content_rating);
        }
        if let Some(description) = meta.description {
            active.description = Set(if description.is_empty() {
                None
            } else {
                Some(description)
            });
        }
        if let Some(published_at) = meta.published_at {
            active.published_at = Set(if published_at < 0 {
                None
            } else {
                Some(published_at)
            });
        }
        if let Some(languages) = meta.languages {
            active.languages = Set(serialize_languages(&languages));
        }
        for field in auto_locks.written() {
            apply_comic_lock(&mut active, field, true);
        }
        active.update(db).await.map_err(|e| map_db_err(&e))?;
        meta_touched = true;
    }
    if let Some(authors) = meta.authors {
        replace_comic_authors(db, comic_id, &authors).await?;
        meta_touched = true;
    }
    if let Some(tags) = meta.tags {
        replace_comic_named_facet(db, JunctionNamedFacet::Tag, comic_id, &tags).await?;
        meta_touched = true;
    }
    if let Some(parodies) = meta.parodies {
        replace_comic_named_facet(db, JunctionNamedFacet::Parody, comic_id, &parodies).await?;
        meta_touched = true;
    }
    if let Some(characters) = meta.characters {
        replace_comic_named_facet(db, JunctionNamedFacet::Character, comic_id, &characters).await?;
        meta_touched = true;
    }
    if meta_touched {
        touch_comic(db, comic_id).await?;
        crate::resource_metadata::record_change_in(db, comic_id, writeback_before).await?;
        crate::search::refresh_comic_search_doc_by_id(db, comic_id).await?;
        crate::search::refresh_series_search_docs_for_comic(db, comic_id).await?;
    }
    Ok(())
}

/// Sets the comic meta locks.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn set_comic_meta_locks(
    comic_id: &str,
    locks: SetComicMetaLocksDto,
) -> Result<(), HentaiError> {
    if !locks.any() {
        return Ok(());
    }
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let mut active = comic_meta::ActiveModel {
        comic_id: Set(comic_id.to_string()),
        ..Default::default()
    };
    for field in ComicMetaField::ALL {
        if let Some(locked) = locks.patch(field) {
            apply_comic_lock(&mut active, field, locked);
        }
    }
    active.update(&txn).await.map_err(|e| map_db_err(&e))?;
    touch_comic(&txn, comic_id).await?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    crate::revision::notify_committed();
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A DTO that writes exactly `field`.
    fn dto_writing(field: ComicMetaField) -> UpdateComicUserMetaDto {
        let mut meta = UpdateComicUserMetaDto::default();
        match field {
            ComicMetaField::Title => meta.title = Some("title".to_string()),
            ComicMetaField::Description => meta.description = Some("description".to_string()),
            ComicMetaField::PublishedAt => meta.published_at = Some(0),
            ComicMetaField::ContentRating => meta.content_rating = Some("safe".to_string()),
            ComicMetaField::Authors => meta.authors = Some(vec!["author".to_string()]),
            ComicMetaField::Tags => meta.tags = Some(vec!["tag".to_string()]),
            ComicMetaField::Languages => meta.languages = Some(vec!["ja".to_string()]),
            ComicMetaField::Parodies => meta.parodies = Some(vec!["parody".to_string()]),
            ComicMetaField::Characters => meta.characters = Some(vec!["character".to_string()]),
        }
        meta
    }

    /// Every variant reports itself written; the field table (its `ALL` order and `from_written`
    /// round-trip) is covered by `metadata_lock::auto_lock`'s own tests.
    #[test]
    fn is_written_reports_exactly_the_written_field() {
        for field in ComicMetaField::ALL {
            let meta = dto_writing(field);
            assert!(meta.is_written(field), "{field:?} 应视为已写入");
        }
        let empty = UpdateComicUserMetaDto::default();
        assert!(!ComicMetaField::ALL
            .iter()
            .any(|field| empty.is_written(*field)));
    }

    #[test]
    fn lock_patch_reports_only_the_set_lock() {
        let empty = SetComicMetaLocksDto::default();
        assert!(!empty.any());
        assert!(ComicMetaField::ALL
            .iter()
            .all(|field| empty.patch(*field).is_none()));

        for field in ComicMetaField::ALL {
            let mut locks = SetComicMetaLocksDto::default();
            match field {
                ComicMetaField::Title => locks.title = Some(false),
                ComicMetaField::Description => locks.description = Some(false),
                ComicMetaField::PublishedAt => locks.published_at = Some(false),
                ComicMetaField::ContentRating => locks.content_rating = Some(false),
                ComicMetaField::Authors => locks.authors = Some(false),
                ComicMetaField::Tags => locks.tags = Some(false),
                ComicMetaField::Languages => locks.languages = Some(false),
                ComicMetaField::Parodies => locks.parodies = Some(false),
                ComicMetaField::Characters => locks.characters = Some(false),
            }
            assert!(locks.any());
            assert_eq!(locks.patch(field), Some(false));
            assert_eq!(
                ComicMetaField::ALL
                    .iter()
                    .filter(|candidate| locks.patch(**candidate).is_some())
                    .count(),
                1
            );
        }
    }
}
