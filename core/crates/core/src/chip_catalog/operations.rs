use std::collections::{BTreeMap, BTreeSet};

use super::{
    capture_all, catalog_in, catalogs_in, chips_in, column, connection, execute, map_db_err,
    refresh, rows, validate_single, ConnectionTrait, Deserialize, HentaiError, MetadataChip,
    Serialize, TransactionTrait,
};

#[derive(Debug, Clone, Serialize)]
pub struct ChipRedirects {
    pub catalogs: BTreeMap<i64, i64>,
    pub chips: BTreeMap<i64, i64>,
}

/// Resolve previously saved filter and grouping identities after merges.
/// # Errors
/// Returns storage errors if the identity history cannot be read.
pub async fn chip_browse_redirects() -> Result<ChipRedirects, HentaiError> {
    async fn read(
        db: &impl ConnectionTrait,
        table: &str,
    ) -> Result<BTreeMap<i64, i64>, HentaiError> {
        rows(db, &format!("SELECT old_id,target_id FROM {table}"), vec![])
            .await?
            .iter()
            .map(|row| Ok((column(row, "old_id")?, column(row, "target_id")?)))
            .collect()
    }
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let redirects = ChipRedirects {
        catalogs: read(&txn, "chip_catalog_redirects").await?,
        chips: read(&txn, "chip_redirects").await?,
    };
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    Ok(redirects)
}

async fn redirect(
    db: &impl ConnectionTrait,
    table: &str,
    source: i64,
    target: i64,
) -> Result<(), HentaiError> {
    execute(
        db,
        &format!("UPDATE {table} SET target_id=? WHERE target_id=?"),
        vec![target.into(), source.into()],
    )
    .await?;
    execute(
        db,
        &format!("INSERT INTO {table}(old_id,target_id) VALUES(?,?)"),
        vec![source.into(), target.into()],
    )
    .await
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub enum ChipOperation {
    Move {
        chip_ids: Vec<i64>,
        target_catalog_id: i64,
    },
    Merge {
        source_ids: Vec<i64>,
        target_id: i64,
    },
    MergeCatalog {
        source_id: i64,
        target_id: i64,
    },
    DeleteChips {
        chip_ids: Vec<i64>,
    },
    DeleteCatalog {
        catalog_id: i64,
    },
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChipIdentityChange {
    pub old_id: i64,
    /// None means deletion; equal old/new IDs mean a move retaining identity.
    pub new_id: Option<i64>,
    pub target_catalog_id: Option<i64>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ChipDescriptionConflict {
    pub source_id: i64,
    pub target_id: i64,
    pub source_description: String,
    pub target_description: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ChipSingleConflict {
    pub owner_kind: String,
    pub owner_id: String,
    pub catalog_id: i64,
    pub chip_ids: Vec<i64>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct ChipOperationPreview {
    pub identity_changes: Vec<ChipIdentityChange>,
    pub affected_comic_ids: Vec<String>,
    pub affected_artwork_ids: Vec<String>,
    pub description_conflicts: Vec<ChipDescriptionConflict>,
    pub single_conflicts: Vec<ChipSingleConflict>,
    pub requires_confirmation: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ChipDescriptionResolution {
    pub source_id: i64,
    pub target_id: i64,
    pub description: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ChipSingleResolution {
    pub owner_kind: String,
    pub owner_id: String,
    pub catalog_id: i64,
    pub keep_chip_id: i64,
}

struct Plan {
    preview: ChipOperationPreview,
    delete_catalog: Option<i64>,
    chips: Vec<MetadataChip>,
}

fn required(chips: &[MetadataChip], id: i64) -> Result<&MetadataChip, HentaiError> {
    chips
        .iter()
        .find(|c| c.id == id)
        .ok_or_else(|| HentaiError::validation("chip not found"))
}

async fn plan(db: &impl ConnectionTrait, operation: &ChipOperation) -> Result<Plan, HentaiError> {
    let (chips, changes, delete_catalog) = operation_changes(db, operation).await?;
    let catalogs = catalogs_in(db).await?;
    let mut preview = ChipOperationPreview {
        identity_changes: changes,
        ..Default::default()
    };
    let mut descriptions = chips
        .iter()
        .map(|c| (c.id, c.description.clone()))
        .collect::<BTreeMap<_, _>>();
    for change in &preview.identity_changes {
        let source = required(&chips, change.old_id)?;
        if let Some(target_id) = change.new_id.filter(|id| *id != change.old_id) {
            let target_description = descriptions.get(&target_id).cloned().unwrap_or_default();
            if !source.description.is_empty()
                && !target_description.is_empty()
                && source.description != target_description
            {
                preview.description_conflicts.push(ChipDescriptionConflict {
                    source_id: source.id,
                    target_id,
                    source_description: source.description.clone(),
                    target_description: target_description.clone(),
                });
            }
            if target_description.is_empty() {
                descriptions.insert(target_id, source.description.clone());
            }
            preview.requires_confirmation = true;
        }
    }
    for (kind, table, owner) in [
        ("Comic", "comic_chips", "comic_id"),
        ("Artwork", "artwork_chips", "artwork_id"),
    ] {
        let mut after = BTreeMap::<(String, i64), BTreeSet<i64>>::new();
        let mut affected = BTreeSet::new();
        for r in rows(
            db,
            &format!("SELECT {owner} AS owner_id,chip_id FROM {table}"),
            vec![],
        )
        .await?
        {
            let owner_id: String = column(&r, "owner_id")?;
            let id: i64 = column(&r, "chip_id")?;
            let existing = required(&chips, id)?;
            let change = preview.identity_changes.iter().find(|c| c.old_id == id);
            if preview
                .identity_changes
                .iter()
                .any(|c| c.old_id == id || c.new_id == Some(id))
            {
                affected.insert(owner_id.clone());
            }
            if let Some(c) = change {
                if c.new_id.is_none() {
                    preview.requires_confirmation = true;
                }
            }
            if let Some((chip, catalog)) = change.map_or(Some((id, existing.catalog_id)), |c| {
                c.new_id.zip(c.target_catalog_id)
            }) {
                after.entry((owner_id, catalog)).or_default().insert(chip);
            }
        }
        for ((owner_id, catalog), ids) in after {
            if ids.len() > 1 && catalogs.iter().any(|c| c.id == catalog && c.single_select) {
                preview.single_conflicts.push(ChipSingleConflict {
                    owner_kind: kind.into(),
                    owner_id,
                    catalog_id: catalog,
                    chip_ids: ids.into_iter().collect(),
                });
            }
        }
        if kind == "Comic" {
            preview.affected_comic_ids = affected.into_iter().collect();
        } else {
            preview.affected_artwork_ids = affected.into_iter().collect();
        }
    }
    if delete_catalog.is_some() && !preview.identity_changes.is_empty() {
        preview.requires_confirmation = true;
    }
    preview.requires_confirmation |= !preview.single_conflicts.is_empty();
    Ok(Plan {
        preview,
        delete_catalog,
        chips,
    })
}

/// Read-only impact analysis, including trashed associations and single conflicts.
/// # Errors
/// Returns validation or database failures.
pub async fn preview_chip_operation(
    operation: ChipOperation,
) -> Result<ChipOperationPreview, HentaiError> {
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    let result = plan(&txn, &operation).await?.preview;
    txn.rollback().await.map_err(|e| map_db_err(&e))?;
    Ok(result)
}

/// Recompute and atomically commit a confirmed operation, retaining destination
/// identities and taking the union of lock protection across moved associations.
/// # Errors
/// Returns unresolved conflict, validation or database failures without partial writes.
pub async fn apply_chip_operation(
    operation: ChipOperation,
    confirmed: bool,
    descriptions: Vec<ChipDescriptionResolution>,
    singles: Vec<ChipSingleResolution>,
) -> Result<ChipOperationPreview, HentaiError> {
    if singles
        .iter()
        .map(|r| (&r.owner_kind, &r.owner_id, r.catalog_id))
        .collect::<BTreeSet<_>>()
        .len()
        != singles.len()
        || descriptions
            .iter()
            .map(|r| (r.source_id, r.target_id))
            .collect::<BTreeSet<_>>()
            .len()
            != descriptions.len()
    {
        return Err(HentaiError::validation("duplicate conflict resolution"));
    }
    crate::library_write::with_library_write(||async {
        let db=connection()?; let txn=db.begin().await.map_err(|e|map_db_err(&e))?;
        let plan=plan(&txn,&operation).await?;
        if plan.preview.requires_confirmation && !confirmed {return Err(HentaiError::validation("impact confirmation required"));}
        for conflict in &plan.preview.description_conflicts {
            if !descriptions.iter().any(|r|r.source_id==conflict.source_id && r.target_id==conflict.target_id) {return Err(HentaiError::validation("description conflict requires resolution"));}
        }
        for conflict in &plan.preview.single_conflicts {
            if !singles.iter().any(|r|r.owner_kind==conflict.owner_kind && r.owner_id==conflict.owner_id && r.catalog_id==conflict.catalog_id && conflict.chip_ids.contains(&r.keep_chip_id)) {return Err(HentaiError::validation("single-select conflict requires resolution"));}
        }
        let captured=capture_all(&txn).await?;
        if let ChipOperation::MergeCatalog{source_id,target_id}=&operation {
            redirect(&txn,"chip_catalog_redirects",*source_id,*target_id).await?;
            execute(&txn,"INSERT OR IGNORE INTO comic_chip_locks SELECT comic_id,? FROM comic_chip_locks WHERE catalog_id=?",vec![(*target_id).into(),(*source_id).into()]).await?;
        }
        for change in &plan.preview.identity_changes {
            let source=required(&plan.chips,change.old_id)?;
            if let Some(target_id)=change.new_id {
                let target_catalog=change.target_catalog_id.ok_or_else(||HentaiError::validation("missing destination"))?;
                execute(&txn,"INSERT OR IGNORE INTO comic_chip_locks SELECT DISTINCT j.comic_id,? FROM comic_chips j JOIN comic_chip_locks l ON l.comic_id=j.comic_id WHERE j.chip_id=? AND l.catalog_id=?",vec![target_catalog.into(),source.id.into(),source.catalog_id.into()]).await?;
                if target_id==source.id {
                    execute(&txn,"UPDATE metadata_chips SET catalog_id=? WHERE id=?",vec![target_catalog.into(),source.id.into()]).await?;
                    continue;
                }
                redirect(&txn,"chip_redirects",source.id,target_id).await?;
                for (table,owner) in [("comic_chips","comic_id"),("artwork_chips","artwork_id"),("series_chips","series_id")] {
                    execute(&txn,&format!("INSERT OR IGNORE INTO {table}({owner},chip_id) SELECT {owner},? FROM {table} WHERE chip_id=?"),vec![target_id.into(),source.id.into()]).await?;
                }
                execute(&txn,"INSERT OR IGNORE INTO chip_aliases SELECT ?,name FROM chip_aliases WHERE chip_id=?",vec![target_id.into(),source.id.into()]).await?;
                execute(&txn,"INSERT OR IGNORE INTO chip_aliases VALUES(?,?)",vec![target_id.into(),source.name.clone().into()]).await?;
                let description=descriptions.iter().find(|r|r.source_id==source.id && r.target_id==target_id).map(|r|r.description.clone());
                if let Some(description)=description {execute(&txn,"UPDATE metadata_chips SET description=? WHERE id=?",vec![description.into(),target_id.into()]).await?;}
                else {execute(&txn,"UPDATE metadata_chips SET description=? WHERE id=? AND description=''",vec![source.description.clone().into(),target_id.into()]).await?;}
            }
            execute(&txn,"DELETE FROM metadata_chips WHERE id=?",vec![source.id.into()]).await?;
        }
        for resolution in &singles {
            if !plan.preview.single_conflicts.iter().any(|c|c.owner_kind==resolution.owner_kind && c.owner_id==resolution.owner_id && c.catalog_id==resolution.catalog_id && c.chip_ids.contains(&resolution.keep_chip_id)) {return Err(HentaiError::validation("unexpected single resolution"));}
            let (table,owner)=if resolution.owner_kind=="Comic" {("comic_chips","comic_id")} else {("artwork_chips","artwork_id")};
            execute(&txn,&format!("DELETE FROM {table} WHERE {owner}=? AND chip_id<>? AND chip_id IN (SELECT id FROM metadata_chips WHERE catalog_id=?)"),vec![resolution.owner_id.clone().into(),resolution.keep_chip_id.into(),resolution.catalog_id.into()]).await?;
        }
        if let Some(id)=plan.delete_catalog {execute(&txn,"DELETE FROM chip_catalogs WHERE id=?",vec![id.into()]).await?;}
        for c in catalogs_in(&txn).await?.iter().filter(|c|c.single_select) {validate_single(&txn,c.id).await?;}
        refresh(&txn,captured).await?;
        txn.commit().await.map_err(|e|map_db_err(&e))?; crate::revision::notify_committed(); Ok(plan.preview)
    }).await
}

async fn operation_changes(
    db: &impl ConnectionTrait,
    operation: &ChipOperation,
) -> Result<(Vec<MetadataChip>, Vec<ChipIdentityChange>, Option<i64>), HentaiError> {
    let chips = chips_in(db, None).await?;
    let mut changes = Vec::new();
    let mut delete_catalog = None;
    let mut add_move = |id: i64, target: i64| -> Result<(), HentaiError> {
        let source = required(&chips, id)?;
        if source.catalog_id == target {
            return Ok(());
        }
        let existing = chips
            .iter()
            .find(|c| c.catalog_id == target && c.name == source.name);
        changes.push(ChipIdentityChange {
            old_id: id,
            new_id: Some(existing.map_or(id, |c| c.id)),
            target_catalog_id: Some(target),
        });
        Ok(())
    };
    match operation {
        ChipOperation::Move {
            chip_ids,
            target_catalog_id,
        } => {
            catalog_in(db, *target_catalog_id).await?;
            for id in chip_ids.iter().copied().collect::<BTreeSet<_>>() {
                add_move(id, *target_catalog_id)?;
            }
        }
        ChipOperation::MergeCatalog {
            source_id,
            target_id,
        } => {
            let source = catalog_in(db, *source_id).await?;
            catalog_in(db, *target_id).await?;
            if source.semantic.is_some() || source_id == target_id {
                return Err(HentaiError::validation("invalid catalog merge source"));
            }
            for c in chips.iter().filter(|c| c.catalog_id == *source_id) {
                add_move(c.id, *target_id)?;
            }
            delete_catalog = Some(*source_id);
        }
        ChipOperation::Merge {
            source_ids,
            target_id,
        } => {
            let target = required(&chips, *target_id)?;
            for id in source_ids.iter().copied().collect::<BTreeSet<_>>() {
                let source = required(&chips, id)?;
                if id == *target_id || source.catalog_id != target.catalog_id {
                    return Err(HentaiError::validation(
                        "merge requires distinct chips in one catalog",
                    ));
                }
                changes.push(ChipIdentityChange {
                    old_id: id,
                    new_id: Some(*target_id),
                    target_catalog_id: Some(target.catalog_id),
                });
            }
        }
        ChipOperation::DeleteChips { chip_ids } => {
            for id in chip_ids.iter().copied().collect::<BTreeSet<_>>() {
                required(&chips, id)?;
                changes.push(ChipIdentityChange {
                    old_id: id,
                    new_id: None,
                    target_catalog_id: None,
                });
            }
        }
        ChipOperation::DeleteCatalog { catalog_id } => {
            if catalog_in(db, *catalog_id).await?.semantic.is_some() {
                return Err(HentaiError::validation(
                    "built-in catalog cannot be deleted",
                ));
            }
            delete_catalog = Some(*catalog_id);
            for c in chips.iter().filter(|c| c.catalog_id == *catalog_id) {
                changes.push(ChipIdentityChange {
                    old_id: c.id,
                    new_id: None,
                    target_catalog_id: None,
                });
            }
        }
    }
    deduplicate_moves(&chips, &mut changes)?;
    Ok((chips, changes, delete_catalog))
}

fn deduplicate_moves(
    chips: &[MetadataChip],
    changes: &mut [ChipIdentityChange],
) -> Result<(), HentaiError> {
    // Several selected source catalogs may contain the same name. Allocate no
    // new identity: the first retained ID becomes the shared destination.
    let mut destination = BTreeMap::<(i64, String), i64>::new();
    for c in changes {
        if c.new_id == Some(c.old_id) {
            let key = (
                c.target_catalog_id
                    .ok_or_else(|| HentaiError::validation("missing destination"))?,
                required(chips, c.old_id)?.name.clone(),
            );
            c.new_id = Some(*destination.entry(key).or_insert(c.old_id));
        }
    }
    Ok(())
}
