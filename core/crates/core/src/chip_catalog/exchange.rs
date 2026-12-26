//! Portable dictionaries contain definitions only. Backups add scoped memberships.
use super::{
    catalogs_in, chips_in, column, connection, execute, map_db_err, name, rows, validate_single,
    ChipAlias, ChipCatalog, ConnectionTrait, Deserialize, HentaiError, Serialize, TransactionTrait,
};
use sea_orm::DatabaseTransaction;
use std::collections::{BTreeMap, BTreeSet};

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub struct Dictionary {
    version: u32,
    catalogs: Vec<ChipCatalog>,
    chips: Vec<Entry>,
}
#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
struct Entry {
    id: i64,
    catalog_id: i64,
    name: String,
    description: String,
    aliases: Vec<ChipAlias>,
}
#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
pub struct Archive {
    dictionary: Dictionary,
    comics: BTreeMap<String, Vec<i64>>,
    locks: BTreeMap<String, Vec<i64>>,
    artworks: BTreeMap<String, Vec<i64>>,
}
#[derive(Default)]
pub(crate) struct Mapping {
    catalogs: BTreeMap<i64, i64>,
    chips: BTreeMap<i64, i64>,
}

async fn definitions(db: &impl ConnectionTrait) -> Result<Dictionary, HentaiError> {
    Ok(Dictionary {
        version: 1,
        catalogs: catalogs_in(db).await?,
        chips: chips_in(db, None)
            .await?
            .into_iter()
            .map(|m| Entry {
                id: m.id,
                catalog_id: m.catalog_id,
                name: m.name,
                description: m.description,
                aliases: m.aliases,
            })
            .collect(),
    })
}

/// Export the global vocabulary without resource identities.
/// # Errors
/// Returns database failures.
pub async fn export_dictionary() -> Result<Dictionary, HentaiError> {
    let txn = connection()?.begin().await.map_err(|e| map_db_err(&e))?;
    definitions(&txn).await
}
fn mapped(map: &BTreeMap<i64, i64>, id: i64) -> Result<i64, HentaiError> {
    map.get(&id)
        .copied()
        .ok_or_else(|| HentaiError::validation("unknown dictionary reference"))
}
async fn last_id(txn: &DatabaseTransaction) -> Result<i64, HentaiError> {
    column(
        &rows(txn, "SELECT last_insert_rowid() AS id", vec![]).await?[0],
        "id",
    )
}
async fn install(
    txn: &DatabaseTransaction,
    d: &Dictionary,
    restore: bool,
) -> Result<Mapping, HentaiError> {
    if d.version != 1 {
        return Err(HentaiError::validation("unsupported dictionary version"));
    }
    let mut mapping = Mapping::default();
    let mut local = catalogs_in(txn).await?;
    let mut used = BTreeSet::new();
    for c in &d.catalogs {
        let label = name(&c.name)?;
        let found = local.iter().find(|v| match &c.semantic {
            Some(key) => v.semantic.as_ref() == Some(key),
            None => v.semantic.is_none() && v.name == label && !used.contains(&v.id),
        });
        let is_new = found.is_none();
        let id = if let Some(found) = found {
            found.id
        } else {
            if c.semantic.is_some() {
                return Err(HentaiError::validation("invalid semantic"));
            }
            let preferred = (c.id > 0 && !local.iter().any(|v| v.id == c.id)).then_some(c.id);
            execute(
                txn,
                "INSERT INTO chip_catalogs(id,name) VALUES(?,?)",
                vec![preferred.into(), label.clone().into()],
            )
            .await?;
            let id = last_id(txn).await?;
            local.push(ChipCatalog { id, ..c.clone() });
            id
        };
        if !used.insert(id) || mapping.catalogs.insert(c.id, id).is_some() {
            return Err(HentaiError::validation("duplicate classification"));
        }
        if restore || is_new {
            execute(txn,"UPDATE chip_catalogs SET name=?,icon=?,color=?,sort_order=?,visible=?,single_select=? WHERE id=?",vec![label.into(),c.icon.clone().into(),c.color.clone().into(),c.sort_order.into(),c.visible.into(),c.single_select.into(),id.into()]).await?;
            if !restore && c.single_select {
                validate_single(txn, id).await?;
            }
        }
    }
    install_entries(txn, &d.chips, &mut mapping, restore).await?;
    Ok(mapping)
}

async fn install_entries(
    txn: &DatabaseTransaction,
    entries: &[Entry],
    mapping: &mut Mapping,
    restore: bool,
) -> Result<(), HentaiError> {
    for m in entries {
        let cat = mapped(&mapping.catalogs, m.catalog_id)?;
        let label = name(&m.name)?;
        let existing = rows(
            txn,
            "SELECT id FROM metadata_chips WHERE catalog_id=? AND name=?",
            vec![cat.into(), label.clone().into()],
        )
        .await?;
        let id = if let Some(row) = existing.first() {
            column(row, "id")?
        } else {
            let preferred = (m.id > 0
                && rows(
                    txn,
                    "SELECT 1 FROM metadata_chips WHERE id=?",
                    vec![m.id.into()],
                )
                .await?
                .is_empty())
            .then_some(m.id);
            execute(
                txn,
                "INSERT INTO metadata_chips(id,catalog_id,name,description) VALUES(?,?,?,?)",
                vec![
                    preferred.into(),
                    cat.into(),
                    label.into(),
                    m.description.clone().into(),
                ],
            )
            .await?;
            last_id(txn).await?
        };
        if mapping.chips.insert(m.id, id).is_some() {
            return Err(HentaiError::validation("duplicate chip identity"));
        }
        if restore {
            execute(
                txn,
                "UPDATE metadata_chips SET description=? WHERE id=?",
                vec![m.description.clone().into(), id.into()],
            )
            .await?;
            execute(
                txn,
                "DELETE FROM chip_aliases WHERE chip_id=?",
                vec![id.into()],
            )
            .await?;
        }
        for alias in &m.aliases {
            execute(
                txn,
                "INSERT OR IGNORE INTO chip_aliases(chip_id,name) VALUES(?,?)",
                vec![id.into(), name(&alias.name)?.into()],
            )
            .await?;
        }
    }
    Ok(())
}

/// Import definitions, or a legacy list of names into one classification.
/// # Errors
/// Rejects malformed input or invalid catalog IDs without partial writes.
pub async fn import_dictionary(
    payload: serde_json::Value,
    catalog_id: Option<i64>,
) -> Result<(), HentaiError> {
    crate::library_write::with_library_write(|| async {
        let txn = connection()?.begin().await.map_err(|e| map_db_err(&e))?;
        if let Some(values) = payload.get("tags").unwrap_or(&payload).as_array() {
            let cat = catalogs_in(&txn)
                .await?
                .into_iter()
                .find(|c| catalog_id.map_or(c.semantic.as_deref() == Some("Tag"), |id| id == c.id))
                .ok_or_else(|| HentaiError::validation("unknown catalog"))?;
            for value in values {
                let label = value
                    .as_str()
                    .ok_or_else(|| HentaiError::validation("expected a list of names"))?
                    .trim();
                if !label.is_empty() {
                    execute(
                        &txn,
                        "INSERT OR IGNORE INTO metadata_chips(catalog_id,name) VALUES(?,?)",
                        vec![cat.id.into(), label.into()],
                    )
                    .await?;
                }
            }
        } else {
            let dict: Dictionary = serde_json::from_value(payload)
                .map_err(|e| HentaiError::validation(e.to_string()))?;
            install(&txn, &dict, false).await?;
        }
        crate::search::reindex_all_search_docs(&txn).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

pub(crate) async fn archive(
    db: &impl ConnectionTrait,
    library: Option<&str>,
    ids: &[String],
    orphans: bool,
) -> Result<Archive, HentaiError> {
    let mut a = Archive {
        dictionary: definitions(db).await?,
        comics: BTreeMap::new(),
        locks: BTreeMap::new(),
        artworks: BTreeMap::new(),
    };
    let selected: BTreeSet<_> = ids.iter().collect();
    for (dest, query) in [
        (
            &mut a.comics,
            "SELECT comic_id AS owner,chip_id AS id FROM comic_chips",
        ),
        (
            &mut a.locks,
            "SELECT comic_id AS owner,catalog_id AS id FROM comic_chip_locks",
        ),
    ] {
        for row in rows(db, query, vec![]).await? {
            let owner: String = column(&row, "owner")?;
            if selected.contains(&owner) {
                dest.entry(owner).or_default().push(column(&row, "id")?);
            }
        }
    }
    for r in rows(db,"SELECT a.artwork_id,j.chip_id FROM artworks a LEFT JOIN artwork_chips j USING(artwork_id) WHERE ?1 IS NULL OR a.library_id=?1",vec![library.into()]).await?{
 let entries=a.artworks.entry(column(&r,"artwork_id")?).or_default();
 if let Some(id)=column::<Option<i64>>(&r,"chip_id")?{entries.push(id);}
 }
    if !orphans {
        let used: BTreeSet<_> = a
            .comics
            .values()
            .chain(a.artworks.values())
            .flatten()
            .copied()
            .collect();
        a.dictionary.chips.retain(|c| used.contains(&c.id));
    }
    Ok(a)
}
async fn restore_owner(
    txn: &DatabaseTransaction,
    table: &str,
    key: &str,
    id: &str,
    values: Option<&Vec<i64>>,
    map: &Mapping,
) -> Result<(), HentaiError> {
    for cat in map.catalogs.values() {
        execute(txn,&format!("DELETE FROM {table} WHERE {key}=? AND chip_id IN(SELECT id FROM metadata_chips WHERE catalog_id=?)"),vec![id.into(),(*cat).into()]).await?;
    }
    for chip in values.into_iter().flatten() {
        execute(
            txn,
            &format!("INSERT INTO {table}({key},chip_id) VALUES(?,?)"),
            vec![id.into(), mapped(&map.chips, *chip)?.into()],
        )
        .await?;
    }
    Ok(())
}
impl Archive {
    pub(crate) async fn restore(
        &self,
        txn: &DatabaseTransaction,
        targets: &BTreeMap<String, String>,
    ) -> Result<(), HentaiError> {
        let map = install(txn, &self.dictionary, true).await?;
        for (from, to) in targets {
            restore_owner(
                txn,
                "comic_chips",
                "comic_id",
                to,
                self.comics.get(from),
                &map,
            )
            .await?;
            for cat in map.catalogs.values() {
                execute(
                    txn,
                    "DELETE FROM comic_chip_locks WHERE comic_id=? AND catalog_id=?",
                    vec![to.clone().into(), (*cat).into()],
                )
                .await?;
            }
            for lock in self.locks.get(from).into_iter().flatten() {
                execute(
                    txn,
                    "INSERT INTO comic_chip_locks VALUES(?,?)",
                    vec![to.clone().into(), mapped(&map.catalogs, *lock)?.into()],
                )
                .await?;
            }
        }
        for (id, chips) in &self.artworks {
            if !rows(
                txn,
                "SELECT 1 FROM artworks WHERE artwork_id=?",
                vec![id.clone().into()],
            )
            .await?
            .is_empty()
            {
                restore_owner(txn, "artwork_chips", "artwork_id", id, Some(chips), &map).await?;
            }
        }
        for c in catalogs_in(txn).await?.iter().filter(|c| c.single_select) {
            validate_single(txn, c.id).await?;
        }
        super::refresh(txn, vec![]).await
    }
}
