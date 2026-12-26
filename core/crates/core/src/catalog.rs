use crate::metadata_lock::CatalogField;
use crate::{connection, db::map_db_err, util::compute_sort_key, HentaiError};
use sea_orm::{
    ConnectionTrait, DatabaseBackend, DatabaseTransaction, Statement, TransactionTrait, Value,
};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

type Result<T> = std::result::Result<T, HentaiError>;

fn invalid(message: &str) -> HentaiError {
    HentaiError::validation(message)
}
fn sql(query: impl Into<String>, args: impl IntoIterator<Item = Value>) -> Statement {
    Statement::from_sql_and_values(DatabaseBackend::Sqlite, query, args)
}

#[derive(Debug, Clone, Serialize, PartialEq, Eq)]
pub enum Target {
    Comic(String),
    Series(String),
}
impl Target {
    fn parts(&self) -> (&'static str, &str) {
        match self {
            Self::Comic(id) => ("comic", id),
            Self::Series(id) => ("series", id),
        }
    }
}
#[derive(Debug, Serialize, Deserialize, Clone, PartialEq, Eq)]
#[serde(deny_unknown_fields)]
pub struct Credit {
    pub name: String,
    pub role: String,
}
#[derive(Debug, Serialize)]
pub struct Profile {
    pub target: Target,
    pub version: String,
    pub title: String,
    pub original: String,
    pub chinese: String,
    pub volume: String,
    pub preference: String,
    pub aliases: Vec<String>,
    pub description: String,
    pub published_at: Option<i64>,
    pub authors: Vec<Credit>,
    pub tags: BTreeMap<String, String>,
    pub locks: BTreeSet<String>,
    pub has_cover: bool,
}
impl Profile {
    #[must_use]
    pub fn display_title(&self) -> String {
        display_title(
            &self.title,
            &self.chinese,
            &self.original,
            &self.preference,
            &self.volume,
            matches!(self.target, Target::Comic(_)),
        )
    }
}
static VOLUME: std::sync::OnceLock<Option<regex::Regex>> = std::sync::OnceLock::new();
fn display_title(
    title: &str,
    chinese: &str,
    original: &str,
    preference: &str,
    volume: &str,
    comic: bool,
) -> String {
    let choices = match preference {
        "display" => [title, original, chinese],
        "original" => [original, chinese, title],
        _ => [chinese, original, title],
    };
    let base = choices
        .into_iter()
        .find(|item| !item.is_empty())
        .unwrap_or(title);
    if !comic {
        return base.into();
    }

    let pattern = VOLUME.get_or_init(|| {
        regex::Regex::new(r"(?i)(?:第 *[0-9]+ *[卷巻]|vol(?:ume)?[.]? *[0-9]+|[0-9]+ *[卷巻])").ok()
    });
    let suffix = if volume.is_empty() {
        pattern
            .as_ref()
            .and_then(|matcher| matcher.find(title))
            .map_or("", |found| found.as_str())
    } else {
        volume
    };
    if suffix.is_empty()
        || base.contains(suffix)
        || pattern
            .as_ref()
            .is_some_and(|matcher| matcher.is_match(base))
    {
        base.into()
    } else {
        format!("{base} {suffix}")
    }
}
#[derive(Default, Debug, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Edit {
    pub title: Option<String>,
    pub original: Option<String>,
    pub chinese: Option<String>,
    pub aliases: Option<Vec<String>>,
    pub volume: Option<String>,
    pub preference: Option<String>,
    pub description: Option<String>,
    pub published_at: Option<i64>,
    pub authors: Option<Vec<Credit>>,
    pub tags: Option<Vec<String>>,
    pub create_tags: bool,
    pub locks: BTreeMap<String, bool>,
    #[serde(skip)]
    pub cover: Option<Vec<u8>>,
}
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Mode {
    Manual,
    Suggestion,
}

pub(crate) async fn browse_titles(
    db: &impl ConnectionTrait,
    series: bool,
    ids: &[String],
) -> Result<BTreeMap<String, String>> {
    let (kind, source, fields) = if series {
        ("series", "series", "name,'' AS volume")
    } else {
        ("comic", "comic_meta", "title AS name,volume")
    };
    let query=format!("SELECT {kind}_id AS id,{fields},chinese,original,preference FROM {kind}_profile JOIN {source} USING({kind}_id) WHERE {kind}_id IN (SELECT value FROM json_each(?)) AND (chinese IS NOT NULL OR original IS NOT NULL OR volume IS NOT NULL)");
    let mut titles = BTreeMap::new();
    for row in db
        .query_all(sql(query, [json(&ids)?.into()]))
        .await
        .map_err(|error| map_db_err(&error))?
    {
        let get = |column: &str| {
            row.try_get::<Option<String>>("", column)
                .map(Option::unwrap_or_default)
                .map_err(|error| map_db_err(&error))
        };
        titles.insert(
            get("id")?,
            display_title(
                &get("name")?,
                &get("chinese")?,
                &get("original")?,
                &get("preference")?,
                &get("volume")?,
                !series,
            ),
        );
    }
    Ok(titles)
}

#[doc = "# Errors
The target is missing, trashed, or its snapshot cannot be read."]
pub async fn read(target: &Target) -> Result<Profile> {
    let txn = connection()?
        .begin()
        .await
        .map_err(|error| map_db_err(&error))?;
    let profile = read_in(&txn, target).await?;
    txn.commit().await.map_err(|error| map_db_err(&error))?;
    Ok(profile)
}
#[doc = "# Errors
The transaction cannot resolve a visible target or decode its metadata."]
pub async fn read_in(db: &DatabaseTransaction, target: &Target) -> Result<Profile> {
    let (kind, id) = target.parts();
    let fields=match target {
 Target::Comic(_)=>"p.volume,m.title,m.title_locked,m.description,m.description_locked,m.published_at,m.published_at_locked,m.authors_locked,m.tags_locked FROM comic_profile p JOIN comic_meta m USING(comic_id) JOIN comics c USING(comic_id) WHERE c.deleted_at IS NULL AND p.comic_id=?",
 Target::Series(_)=>"'' AS volume,m.name AS title,m.name_locked,p.description,p.published_at FROM series_profile p JOIN series m USING(series_id) WHERE p.series_id=?"};
    let row=db.query_one(sql(format!("SELECT p.version,p.original,p.chinese,p.aliases,p.preference,p.locks,p.cover IS NOT NULL AS has_cover,{fields}"),[id.into()])).await.map_err(|error|map_db_err(&error))?.ok_or_else(||invalid("Missing catalog target"))?;
    let strings = |column: &str| -> Result<Vec<String>> {
        serde_json::from_str(
            &row.try_get::<String>("", column)
                .map_err(|error| map_db_err(&error))?,
        )
        .map_err(|_| invalid("Invalid profile list"))
    };
    let mut locks: BTreeSet<_> = strings("locks")?.into_iter().collect();
    for field in CatalogField::ALL {
        if let Some(column) = field.lock_column(matches!(target, Target::Series(_))) {
            if row
                .try_get::<bool>("", column)
                .map_err(|error| map_db_err(&error))?
            {
                locks.insert(field.key().into());
            }
        }
    }
    let mut authors = vec![];
    for credit in db.query_all(sql(format!("SELECT name,role FROM {kind}_authors JOIN authors ON author_id=id WHERE {kind}_id=? ORDER BY name"),[id.into()])).await.map_err(|error|map_db_err(&error))? {authors.push(Credit{name:credit.try_get("","name").map_err(|error|map_db_err(&error))?,role:credit.try_get("","role").map_err(|error|map_db_err(&error))?});}
    let mut tags = BTreeMap::new();
    for tag in db
        .query_all(sql(
            format!("SELECT tag_name,association FROM {kind}_tags WHERE {kind}_id=?"),
            [id.into()],
        ))
        .await
        .map_err(|error| map_db_err(&error))?
    {
        tags.insert(
            tag.try_get("", "tag_name")
                .map_err(|error| map_db_err(&error))?,
            tag.try_get("", "association")
                .map_err(|error| map_db_err(&error))?,
        );
    }
    let string = |column: &str| {
        row.try_get::<Option<String>>("", column)
            .map(Option::unwrap_or_default)
            .map_err(|error| map_db_err(&error))
    };
    Ok(Profile {
        target: target.clone(),
        version: string("version")?,
        title: string("title")?,
        original: string("original")?,
        chinese: string("chinese")?,
        volume: string("volume")?,
        preference: string("preference")?,
        description: string("description")?,
        published_at: row
            .try_get("", "published_at")
            .map_err(|error| map_db_err(&error))?,
        has_cover: row
            .try_get("", "has_cover")
            .map_err(|error| map_db_err(&error))?,
        aliases: strings("aliases")?,
        locks,
        authors,
        tags,
    })
}
#[doc = "# Errors
The dictionary query failed. Missing names return None."]
pub async fn lookup_tag(db: &impl ConnectionTrait, name: &str) -> Result<Option<String>> {
    db.query_one(sql(
        "SELECT name FROM tags WHERE name=? COLLATE BINARY",
        [name.trim().into()],
    ))
    .await
    .map_err(|error| map_db_err(&error))?
    .map(|row| row.try_get("", "name").map_err(|error| map_db_err(&error)))
    .transpose()
}
#[doc = "# Errors
The stored override could not be read."]
pub async fn cover(target: &Target) -> Result<Option<Vec<u8>>> {
    let (kind, id) = target.parts();
    connection()?
        .query_one(sql(
            format!("SELECT cover FROM {kind}_profile WHERE {kind}_id=? AND cover IS NOT NULL"),
            [id.into()],
        ))
        .await
        .map_err(|error| map_db_err(&error))?
        .map(|row| row.try_get("", "cover").map_err(|error| map_db_err(&error)))
        .transpose()
}
pub(crate) async fn use_reader_cover(db: &DatabaseTransaction, target: &Target) -> Result<()> {
    let (kind, id) = target.parts();
    let updated = db
        .execute(sql(
            format!(
                "UPDATE {kind}_profile SET cover=NULL, version=hex(randomblob(16)),
         locks=CASE WHEN EXISTS (SELECT 1 FROM json_each(locks) WHERE value=?)
                    THEN locks ELSE json_insert(locks,'$[#]',?) END
         WHERE {kind}_id=?"
            ),
            [
                CatalogField::Cover.key().into(),
                CatalogField::Cover.key().into(),
                id.into(),
            ],
        ))
        .await
        .map_err(|error| map_db_err(&error))?;
    if updated.rows_affected() != 1 {
        return Err(invalid("Missing catalog target"));
    }
    Ok(())
}

impl Edit {
    async fn normalized_changes(
        &self,
        db: &DatabaseTransaction,
        current: &Profile,
    ) -> Result<Self> {
        let text = |input: &Option<String>, stored: &str| {
            input
                .as_deref()
                .map(str::trim)
                .filter(|value| *value != stored.trim())
                .map(str::to_owned)
        };
        let names = |values: &Vec<String>| crate::metadata_lock::normalize_names(values);
        let tags = self.tags.as_ref().map(names).filter(|values| {
            values.len() != current.tags.len()
                || values.iter().any(|name| !current.tags.contains_key(name))
        });
        let authors = self
            .authors
            .as_ref()
            .map(|values| {
                let mut credits: Vec<_> = values
                    .iter()
                    .map(|credit| Credit {
                        name: credit.name.trim().into(),
                        role: credit.role.trim().into(),
                    })
                    .collect();
                credits.sort_by(|left, right| left.name.cmp(&right.name));
                credits
            })
            .filter(|values| *values != current.authors);
        let cover = match &self.cover {
            None => None,
            Some(bytes) if bytes.is_empty() => current.has_cover.then(Vec::new),
            Some(bytes) => {
                let image = crate::thumbnail::encode_thumbnail_jpeg(bytes)?
                    .ok_or_else(|| invalid("Invalid cover"))?;
                let (kind, id) = current.target.parts();
                let same = current.has_cover
                    && db
                        .query_one(sql(
                            format!("SELECT 1 FROM {kind}_profile WHERE {kind}_id=? AND cover=?"),
                            [id.into(), image.as_slice().into()],
                        ))
                        .await
                        .map_err(|error| map_db_err(&error))?
                        .is_some();
                (!same).then_some(image)
            }
        };
        Ok(Self {
            title: text(&self.title, &current.title),
            original: text(&self.original, &current.original),
            chinese: text(&self.chinese, &current.chinese),
            volume: text(&self.volume, &current.volume),
            description: text(&self.description, &current.description),
            preference: text(&self.preference, &current.preference),
            aliases: self
                .aliases
                .as_ref()
                .map(names)
                .filter(|values| *values != current.aliases),
            published_at: self
                .published_at
                .filter(|value| (*value != -1).then_some(*value) != current.published_at),
            tags,
            authors,
            cover,
            create_tags: self.create_tags,
            locks: self.locks.clone(),
        })
    }

    fn changes(&self) -> impl Iterator<Item = (CatalogField, bool)> + '_ {
        let empty = |value: &String| value.trim().is_empty();
        CatalogField::ALL.into_iter().filter_map(move |field| {
            let clear = match field {
                CatalogField::Title => self.title.as_ref().map(empty),
                CatalogField::Original => self.original.as_ref().map(empty),
                CatalogField::Chinese => self.chinese.as_ref().map(empty),
                CatalogField::Volume => self.volume.as_ref().map(empty),
                CatalogField::Description => self.description.as_ref().map(empty),
                CatalogField::PublishedAt => self.published_at.map(|value| value == -1),
                CatalogField::Aliases => self.aliases.as_ref().map(Vec::is_empty),
                CatalogField::Authors => self.authors.as_ref().map(Vec::is_empty),
                CatalogField::Tags => self.tags.as_ref().map(Vec::is_empty),
                CatalogField::Cover => self.cover.as_ref().map(Vec::is_empty),
                CatalogField::Preference => self.preference.as_ref().map(empty),
            }?;
            Some((field, clear))
        })
    }
    #[doc = "# Errors
The patch contains unsupported fields, invalid values or protected suggestions."]
    pub fn validate(&self, current: &Profile, mode: Mode) -> Result<()> {
        let external = mode == Mode::Suggestion;
        if self
            .preference
            .as_deref()
            .is_some_and(|value| !matches!(value, "display" | "original" | "chinese"))
            || (external
                && (!self.locks.is_empty() || self.preference.is_some() || self.volume.is_some()))
        {
            return Err(invalid("Unsupported preference or protected edit"));
        }
        let series = matches!(current.target, Target::Series(_));
        if self.locks.keys().any(|key| {
            !CatalogField::ALL
                .iter()
                .any(|field| field.supported(series) && field.lockable() && field.key() == key)
        }) {
            return Err(invalid("Unsupported field"));
        }
        for (field, empty) in self.changes() {
            if !field.supported(series)
                || (field == CatalogField::Title && empty)
                || (external && (empty || current.locks.contains(field.key())))
            {
                return Err(invalid("Unsupported, empty or locked proposal"));
            }
        }
        for names in [&self.aliases, &self.tags].into_iter().flatten() {
            if crate::metadata_lock::normalize_names(names).len() != names.len() {
                return Err(invalid("Empty or duplicate name"));
            }
        }
        if let Some(credits) = &self.authors {
            let mut names = BTreeSet::new();
            for credit in credits {
                if credit.name.trim().is_empty() || !names.insert(credit.name.trim()) {
                    return Err(invalid("Invalid author"));
                }
            }
        }
        Ok(())
    }
}

#[doc = "# Errors
The edit is stale, invalid or failed to commit. Only committed edits notify observers."]
pub async fn save(target: &Target, version: &str, edit: &Edit) -> Result<()> {
    let txn = connection()?
        .begin()
        .await
        .map_err(|error| map_db_err(&error))?;
    if let Err(error) = apply_in(&txn, target, version, edit, Mode::Manual).await {
        txn.rollback().await.map_err(|error| map_db_err(&error))?;
        return Err(error);
    }
    txn.commit().await.map_err(|error| map_db_err(&error))?;
    crate::revision::notify_committed();
    Ok(())
}
fn json(value: &impl Serialize) -> Result<String> {
    serde_json::to_string(value).map_err(|_| invalid("Invalid catalog field"))
}
#[doc = "# Errors
Invalid or stale changes roll back to a savepoint. The caller owns the outer commit and notification."]
pub async fn apply_in(
    txn: &DatabaseTransaction,
    target: &Target,
    version: &str,
    edit: &Edit,
    mode: Mode,
) -> Result<()> {
    let db = txn.begin().await.map_err(|error| map_db_err(&error))?;
    match write_profile(&db, target, version, edit, mode).await {
        Ok(()) => db.commit().await.map_err(|error| map_db_err(&error)),
        Err(error) => {
            db.rollback().await.map_err(|error| map_db_err(&error))?;
            Err(error)
        }
    }
}

async fn write_profile(
    db: &DatabaseTransaction,
    target: &Target,
    version: &str,
    edit: &Edit,
    mode: Mode,
) -> Result<()> {
    let (kind, id) = target.parts();
    let current = read_in(db, target).await?;
    if current.version != version {
        return Err(invalid("Stale catalog edit"));
    }
    edit.validate(&current, mode)?;
    let edit = &edit.normalized_changes(db, &current).await?;
    let mut locks = current.locks.clone();
    for (field, locked) in &edit.locks {
        if *locked {
            locks.insert(field.clone());
        } else {
            locks.remove(field);
        }
    }
    if locks == current.locks && edit.changes().next().is_none() {
        return Ok(());
    }
    if mode == Mode::Manual {
        locks.extend(
            edit.changes()
                .filter(|(field, _)| field.lockable())
                .map(|(field, _)| field.key().to_owned()),
        );
    }
    let title = edit.title.as_deref().unwrap_or(&current.title);
    let description = edit.description.as_deref().unwrap_or(&current.description);
    let date = match edit.published_at {
        None => current.published_at,
        Some(-1) => None,
        value => value,
    };
    write_relations(db, kind, id, edit, &current).await?;
    let locked = |field: &str| Value::from(locks.contains(field));
    match target {
        Target::Comic(_) => {
            db.execute(sql("UPDATE comic_meta SET title=?,title_sort_key=?,description=NULLIF(?,''),published_at=?,title_locked=?,description_locked=?,published_at_locked=?,authors_locked=?,tags_locked=? WHERE comic_id=?",[title.into(),compute_sort_key(title).into(),description.into(),date.into(),locked("title"),locked("description"),locked("published_at"),locked("authors"),locked("tags"),id.into()])).await.map_err(|error|map_db_err(&error))?;
            db.execute(sql(
                "UPDATE comic_profile SET volume=? WHERE comic_id=?",
                [
                    edit.volume
                        .as_deref()
                        .map_or(current.volume.as_str(), str::trim)
                        .into(),
                    id.into(),
                ],
            ))
            .await
            .map_err(|error| map_db_err(&error))?;
            crate::search::refresh_comic_search_doc_by_id(db, id).await?;
            crate::search::refresh_series_search_docs_for_comic(db, id).await?;
        }
        Target::Series(_) => {
            db.execute(sql(
                "UPDATE series SET name=?,name_sort_key=?,name_locked=? WHERE series_id=?",
                [
                    title.into(),
                    compute_sort_key(title).into(),
                    locked("title"),
                    id.into(),
                ],
            ))
            .await
            .map_err(|error| map_db_err(&error))?;
            db.execute(sql(
                "UPDATE series_profile SET description=?,published_at=? WHERE series_id=?",
                [description.into(), date.into(), id.into()],
            ))
            .await
            .map_err(|error| map_db_err(&error))?;
            crate::search::upsert_series_search_doc(db, id).await?;
        }
    }
    for field in CatalogField::ALL {
        if field
            .lock_column(matches!(target, Target::Series(_)))
            .is_some()
        {
            locks.remove(field.key());
        }
    }
    let aliases = edit.aliases.as_ref().unwrap_or(&current.aliases);
    db.execute(sql(format!("UPDATE {kind}_profile SET original=?,chinese=?,aliases=?,preference=?,locks=?,version=hex(randomblob(16)) WHERE {kind}_id=?"),[edit.original.as_deref().map_or(current.original.as_str(), str::trim).into(),edit.chinese.as_deref().map_or(current.chinese.as_str(), str::trim).into(),json(&aliases)?.into(),edit.preference.as_ref().unwrap_or(&current.preference).into(),json(&locks)?.into(),id.into()])).await.map_err(|error|map_db_err(&error))?;
    Ok(())
}

async fn write_relations(
    db: &DatabaseTransaction,
    kind: &str,
    id: &str,
    edit: &Edit,
    current: &Profile,
) -> Result<()> {
    if let Some(names) = &edit.tags {
        for name in names {
            if !current.tags.contains_key(name) {
                if edit.create_tags {
                    db.execute(sql(
                        "INSERT OR IGNORE INTO tags(name) VALUES(?)",
                        [name.into()],
                    ))
                    .await
                    .map_err(|error| map_db_err(&error))?;
                } else if lookup_tag(db, name).await?.is_none() {
                    return Err(invalid("Unknown tag"));
                }
                db.execute(sql(
                    format!("INSERT INTO {kind}_tags({kind}_id,tag_name) VALUES(?,?)"),
                    [id.into(), name.into()],
                ))
                .await
                .map_err(|error| map_db_err(&error))?;
            }
        }
        for name in current.tags.keys().filter(|name| !names.contains(name)) {
            db.execute(sql(
                format!("DELETE FROM {kind}_tags WHERE {kind}_id=? AND tag_name=?"),
                [id.into(), name.into()],
            ))
            .await
            .map_err(|error| map_db_err(&error))?;
        }
    }
    if let Some(authors) = &edit.authors {
        db.execute(sql(
            format!("DELETE FROM {kind}_authors WHERE {kind}_id=?"),
            [id.into()],
        ))
        .await
        .map_err(|error| map_db_err(&error))?;
        for credit in authors {
            let author_id = crate::author::ensure_author_id(db, credit.name.trim()).await?;
            db.execute(sql(
                format!("INSERT INTO {kind}_authors({kind}_id,author_id,role) VALUES(?,?,?)"),
                [id.into(), author_id.into(), credit.role.trim().into()],
            ))
            .await
            .map_err(|error| map_db_err(&error))?;
        }
    }
    if let Some(bytes) = &edit.cover {
        let image = (!bytes.is_empty()).then(|| bytes.clone());
        db.execute(sql(
            format!("UPDATE {kind}_profile SET cover=? WHERE {kind}_id=?"),
            [image.into(), id.into()],
        ))
        .await
        .map_err(|error| map_db_err(&error))?;
    }
    Ok(())
}
