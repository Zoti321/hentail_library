//! Source-specific classification proposals. No network lookup occurs here.
//! Only confirmed proposals admit dictionary names, together with their links.
use super::{
    catalog_in, catalogs_in, column, connection, execute, map_db_err, name, rows, strings,
    validate_single, ConnectionTrait, Deserialize, HentaiError, Serialize, TransactionTrait, Value,
};
use sea_orm::DatabaseTransaction;
use std::collections::BTreeSet;

type Result<T> = std::result::Result<T, HentaiError>;
fn invalid(reason: &str) -> HentaiError {
    HentaiError::validation(reason)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum Destination {
    Ignore,
    Author,
    Catalog(i64),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub enum Policy {
    Block,
    Fill,
    Append,
    Replace,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct SourceRule {
    pub source: String,
    pub field: String,
    pub target: Destination,
    pub policy: Policy,
    pub allow_create: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Proposal {
    pub comic_id: String,
    pub source: String,
    pub entry: String,
    pub field: String,
    pub names: Vec<String>,
    pub complete: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Plan {
    pub proposal: Proposal,
    pub rule: SourceRule,
    pub version: String,
    pub locked: bool,
    pub add: Vec<String>,
    pub remove: Vec<String>,
    pub missing: Vec<String>,
    pub create: Vec<String>,
    pub alias_hints: Vec<(String, String)>,
    identities: Vec<(String, i64)>,
}

fn serialize(value: &impl Serialize) -> Result<String> {
    serde_json::to_string(value).map_err(|e| HentaiError::validation(e.to_string()))
}

impl Destination {
    fn kind(self) -> Result<(&'static str, &'static str)> {
        match self {
            Self::Author => Ok(("author", "author_id")),
            Self::Catalog(_) => Ok(("chip", "chip_id")),
            Self::Ignore => Err(invalid("field ignored")),
        }
    }
}

/// Save one explicit source mapping and admission policy.
/// # Errors
/// Rejects invalid fields and nonexistent catalogs.
pub async fn configure(rule: &SourceRule) -> Result<()> {
    let db = connection()?;
    let (kind, catalog) = match rule.target {
        Destination::Ignore => ("ignore", None),
        Destination::Author => ("author", None),
        Destination::Catalog(id) => {
            catalog_in(&db, id).await?;
            ("catalog", Some(id))
        }
    };
    execute(&db,"INSERT INTO chip_source_rules(source,field,target,catalog_id,policy,allow_create) VALUES(?,?,?,?,?,?)
        ON CONFLICT(source,field) DO UPDATE SET target=excluded.target,catalog_id=excluded.catalog_id,policy=excluded.policy,allow_create=excluded.allow_create",
        vec![name(&rule.source)?.into(),name(&rule.field)?.into(),kind.into(),catalog.into(),serialize(&rule.policy)?.into(),rule.allow_create.into()]).await
}

async fn rules_in(db: &impl ConnectionTrait) -> Result<Vec<SourceRule>> {
    rows(
        db,
        "SELECT * FROM chip_source_rules ORDER BY source,field",
        vec![],
    )
    .await?
    .iter()
    .map(|r| {
        let target = match column::<String>(r, "target")?.as_str() {
            "catalog" => Destination::Catalog(column(r, "catalog_id")?),
            "author" => Destination::Author,
            _ => Destination::Ignore,
        };
        Ok(SourceRule {
            source: column(r, "source")?,
            field: column(r, "field")?,
            target,
            policy: serde_json::from_str(&column::<String>(r, "policy")?)
                .map_err(|_| invalid("invalid policy"))?,
            allow_create: column(r, "allow_create")?,
        })
    })
    .collect()
}

/// Read configured overrides. Unmapped semantics default to existing names.
/// # Errors
/// Returns persistence failures.
pub async fn rules() -> Result<Vec<SourceRule>> {
    rules_in(&connection()?).await
}

async fn effective(db: &impl ConnectionTrait, p: &Proposal) -> Result<SourceRule> {
    if let Some(rule) = rules_in(db)
        .await?
        .into_iter()
        .find(|r| r.source == p.source && r.field == p.field)
    {
        return Ok(rule);
    }
    let target = if p.field == "Author" {
        Destination::Author
    } else {
        catalogs_in(db)
            .await?
            .into_iter()
            .find(|c| c.semantic.as_deref() == Some(p.field.as_str()))
            .map_or(Destination::Ignore, |c| Destination::Catalog(c.id))
    };
    Ok(SourceRule {
        source: p.source.clone(),
        field: p.field.clone(),
        target,
        policy: Policy::Append,
        allow_create: false,
    })
}

async fn version(db: &impl ConnectionTrait, id: &str) -> Result<String> {
    strings(db,"SELECT p.version AS value FROM comic_profile p JOIN comics c USING(comic_id) WHERE p.comic_id=? AND c.deleted_at IS NULL",vec![id.into()]).await?.pop().ok_or_else(||invalid("Comic unavailable"))
}

async fn lookup(
    db: &impl ConnectionTrait,
    target: Destination,
    label: &str,
) -> Result<Option<i64>> {
    match target {
        Destination::Author => crate::author::find_author_id_by_name(db, label).await,
        Destination::Catalog(id) => rows(
            db,
            "SELECT id FROM metadata_chips WHERE catalog_id=? AND name=?",
            vec![id.into(), label.into()],
        )
        .await?
        .first()
        .map(|r| column(r, "id"))
        .transpose(),
        Destination::Ignore => Ok(None),
    }
}

async fn locked(db: &impl ConnectionTrait, target: Destination, id: &str) -> Result<bool> {
    let (query, values) = match target {
        Destination::Catalog(c) => (
            "SELECT 1 FROM comic_chip_locks WHERE comic_id=? AND catalog_id=?",
            vec![id.into(), c.into()],
        ),
        Destination::Author => (
            "SELECT 1 FROM comic_meta WHERE comic_id=? AND authors_locked<>0",
            vec![id.into()],
        ),
        Destination::Ignore => return Ok(false),
    };
    Ok(!rows(db, query, values).await?.is_empty())
}

fn source_keys(p: &Proposal) -> Vec<Value> {
    vec![
        p.source.clone().into(),
        p.entry.clone().into(),
        p.field.clone().into(),
        p.comic_id.clone().into(),
    ]
}

async fn current_links(
    db: &impl ConnectionTrait,
    target: Destination,
    p: &Proposal,
) -> Result<(usize, BTreeSet<String>)> {
    let (kind, key) = target.kind()?;
    let (dictionary, filter) = match target {
        Destination::Catalog(id) => ("metadata_chips", format!("AND m.catalog_id={id}")),
        _ => ("authors", String::new()),
    };
    let links=rows(db,&format!("SELECT m.name,s.entry FROM comic_{kind}s j JOIN {dictionary} m ON m.id=j.{key}
        LEFT JOIN {kind}_source_support s ON s.comic_id=j.comic_id AND s.{key}=j.{key} AND s.source=? AND s.entry=? AND s.field=?
        WHERE j.comic_id=? {filter} ORDER BY m.name"),source_keys(p)).await?;
    let mut owned = BTreeSet::new();
    for row in &links {
        if column::<Option<String>>(row, "entry")?.is_some() {
            owned.insert(column(row, "name")?);
        }
    }
    Ok((links.len(), owned))
}

/// Produce a dry run within the caller's batch transaction.
/// # Errors
/// Rejects missing identity, unavailable Comics and invalid dictionary reads.
pub async fn preview_in(db: &DatabaseTransaction, p: &Proposal) -> Result<Plan> {
    for key in [&p.source, &p.entry, &p.field] {
        if name(key)? != *key {
            return Err(invalid("invalid source identity"));
        }
    }
    let rule = effective(db, p).await?;
    let target = rule.target;
    let mut plan = Plan {
        proposal: p.clone(),
        rule,
        version: version(db, &p.comic_id).await?,
        locked: locked(db, target, &p.comic_id).await?,
        add: vec![],
        remove: vec![],
        missing: vec![],
        create: vec![],
        alias_hints: vec![],
        identities: vec![],
    };
    if plan.locked || target == Destination::Ignore || plan.rule.policy == Policy::Block {
        return Ok(plan);
    }
    let (count, owned) = current_links(db, target, p).await?;
    if plan.rule.policy == Policy::Fill && count > 0 {
        return Ok(plan);
    }
    let names = p
        .names
        .iter()
        .map(|s| s.trim().to_owned())
        .filter(|s| !s.is_empty())
        .collect::<BTreeSet<_>>();
    for label in &names {
        if let Some(id) = lookup(db, target, label).await? {
            plan.identities.push((label.clone(), id));
        } else {
            if let Destination::Catalog(c) = target {
                for candidate in strings(db,"SELECT m.name AS value FROM chip_aliases a JOIN metadata_chips m ON m.id=a.chip_id WHERE m.catalog_id=? AND a.name=? ORDER BY m.name",vec![c.into(),label.clone().into()]).await?{
                    plan.alias_hints.push((label.clone(),candidate));
                }
            }
            if !plan.rule.allow_create {
                plan.missing.push(label.clone());
                continue;
            }
            plan.create.push(label.clone());
        }
        if !owned.contains(label) {
            plan.add.push(label.clone());
        }
    }
    if plan.rule.policy == Policy::Replace
        && p.complete
        && plan.missing.is_empty()
        && !p.names.iter().any(|n| n.trim().is_empty())
    {
        plan.remove = owned.difference(&names).cloned().collect();
        for label in &plan.remove {
            if let Some(id) = lookup(db, target, label).await? {
                plan.identities.push((label.clone(), id));
            }
        }
    }
    Ok(plan)
}

/// Preview without writing any suggestions or history.
/// # Errors
/// Returns validation or storage failures.
pub async fn preview(p: &Proposal) -> Result<Plan> {
    let txn = connection()?.begin().await.map_err(|e| map_db_err(&e))?;
    let result = preview_in(&txn, p).await?;
    txn.rollback().await.map_err(|e| map_db_err(&e))?;
    Ok(result)
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum LinkChange {
    Add,
    Remove,
    Restore,
}

async fn resolve_link(
    db: &DatabaseTransaction,
    plan: &Plan,
    label: &str,
    change: LinkChange,
) -> Result<i64> {
    let dest = plan.rule.target;
    let id = match lookup(db, dest, label).await? {
        Some(id) => id,
        None if change == LinkChange::Add
            && plan.create.iter().any(|s| s == label)
            && plan.rule.allow_create =>
        {
            match dest {
                Destination::Author => crate::author::ensure_author_id(db, label).await?,
                Destination::Catalog(c) => {
                    execute(
                        db,
                        "INSERT INTO metadata_chips(catalog_id,name) VALUES(?,?)",
                        vec![c.into(), label.into()],
                    )
                    .await?;
                    lookup(db, dest, label)
                        .await?
                        .ok_or_else(|| invalid("chip creation failed"))?
                }
                Destination::Ignore => return Err(invalid("ignored field")),
            }
        }
        _ => return Err(invalid("dictionary changed")),
    };
    if plan.identities.iter().any(|(s, i)| s == label && *i != id) {
        return Err(invalid("dictionary identity changed"));
    }
    Ok(id)
}

async fn support(
    db: &DatabaseTransaction,
    plan: &Plan,
    label: &str,
    change: LinkChange,
) -> Result<()> {
    let p = &plan.proposal;
    let dest = plan.rule.target;
    let (kind, key) = dest.kind()?;
    let id = resolve_link(db, plan, label, change).await?;
    let pair = vec![p.comic_id.clone().into(), id.into()];
    let support = format!("{kind}_source_support");
    if change == LinkChange::Remove {
        let mut params = source_keys(p);
        params.push(id.into());
        let predicate = format!("source=? AND entry=? AND field=? AND comic_id=? AND {key}=?");
        let manual = rows(
            db,
            &format!("SELECT manual FROM {support} WHERE {predicate}"),
            params.clone(),
        )
        .await?
        .first()
        .map(|r| column::<bool>(r, "manual"))
        .transpose()?
        .ok_or_else(|| invalid("contribution changed"))?;
        execute(
            db,
            &format!("DELETE FROM {support} WHERE {predicate}"),
            params,
        )
        .await?;
        if !manual {
            let role = if dest == Destination::Author {
                "AND role=''"
            } else {
                ""
            };
            execute(
                db,
                &format!(
                    "DELETE FROM comic_{kind}s WHERE comic_id=? AND {key}=? {role}
              AND NOT EXISTS(SELECT 1 FROM {support} WHERE comic_id=? AND {key}=?)"
                ),
                [pair.clone(), pair].concat(),
            )
            .await?;
        }
    } else {
        // No support records on a pre-existing association means a legacy or
        // manual link. Carry that fact through all subsequent source changes.
        let attached = !rows(
            db,
            &format!("SELECT 1 FROM comic_{kind}s WHERE comic_id=? AND {key}=?"),
            pair.clone(),
        )
        .await?
        .is_empty();
        let manual = if attached {
            rows(
                db,
                &format!(
                    "SELECT max(manual) AS manual FROM {support} WHERE comic_id=? AND {key}=?"
                ),
                pair.clone(),
            )
            .await?
            .first()
            .map(|r| column::<Option<bool>>(r, "manual"))
            .transpose()?
            .flatten()
            .unwrap_or(true)
        } else {
            execute(
                db,
                &format!("INSERT INTO comic_{kind}s(comic_id,{key}) VALUES(?,?)"),
                pair,
            )
            .await?;
            false
        };
        execute(db,&format!("INSERT INTO {support}(comic_id,{key},source,entry,field,manual) VALUES(?,?,?,?,?,?)"),
          vec![p.comic_id.clone().into(),id.into(),p.source.clone().into(),p.entry.clone().into(),p.field.clone().into(),manual.into()]).await?;
    }
    Ok(())
}

async fn write(db: &DatabaseTransaction, plan: &Plan, undo: bool) -> Result<()> {
    let id = &plan.proposal.comic_id;
    let before = crate::resource_metadata::capture_before_in(db, id).await?;
    let (remove, add) = if undo {
        (&plan.add, &plan.remove)
    } else {
        (&plan.remove, &plan.add)
    };
    for label in remove {
        support(db, plan, label, LinkChange::Remove).await?;
    }
    for label in add {
        support(
            db,
            plan,
            label,
            if undo {
                LinkChange::Restore
            } else {
                LinkChange::Add
            },
        )
        .await?;
    }
    if let Destination::Catalog(c) = plan.rule.target {
        if catalog_in(db, c).await?.single_select {
            validate_single(db, c).await?;
        }
    }
    crate::comic::write::touch_comic(db, id).await?;
    crate::resource_metadata::record_change_in(db, id, before).await?;
    crate::search::refresh_search_docs_for_comic_ids(db, std::slice::from_ref(id)).await
}

#[derive(Clone, Copy)]
pub struct Review {
    pub approved: bool,
    pub reviewed_removals: bool,
}

/// Apply one reviewed field atomically with the caller's binding and batch.
/// The caller commits only after success and notifies after commit.
/// # Errors
/// Rejects unapproved, stale, conflicting or unreviewed removals.
pub async fn apply_in(
    db: &DatabaseTransaction,
    operation: &str,
    plan: &Plan,
    review: Review,
) -> Result<()> {
    name(operation)?;
    if !review.approved || (!plan.remove.is_empty() && !review.reviewed_removals) {
        return Err(invalid("explicit review required"));
    }
    let saved = serialize(plan)?;
    if let Some(row) = rows(
        db,
        "SELECT plan,undone FROM chip_source_history WHERE operation=?",
        vec![operation.into()],
    )
    .await?
    .first()
    {
        if column::<String>(row, "plan")? == saved && !column::<bool>(row, "undone")? {
            return Ok(());
        }
        return Err(invalid("operation already used"));
    }
    if preview_in(db, &plan.proposal).await? != *plan || plan.locked {
        return Err(invalid("proposal changed or locked"));
    }
    if plan.add.is_empty() && plan.remove.is_empty() {
        return Ok(());
    }
    write(db, plan, false).await?;
    let id = &plan.proposal.comic_id;
    execute(
        db,
        "INSERT INTO chip_source_history(operation,comic_id,plan,after_version) VALUES(?,?,?,?)",
        vec![
            operation.into(),
            id.clone().into(),
            saved.into(),
            version(db, id).await?.into(),
        ],
    )
    .await
}

/// Commit one classification proposal and retain conflict-aware undo evidence.
/// # Errors
/// Returns review, stale selection or database failures.
pub async fn apply(operation: &str, plan: &Plan, review: Review) -> Result<()> {
    crate::library_write::with_library_write(|| async {
        let txn = connection()?.begin().await.map_err(|e| map_db_err(&e))?;
        apply_in(&txn, operation, plan, review).await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}

/// Retract a committed operation without deleting global dictionary entries.
/// # Errors
/// Refuses stale histories, changed locks and missing dictionary identities.
pub async fn undo(operation: &str) -> Result<()> {
    crate::library_write::with_library_write(|| async {
        let txn = connection()?.begin().await.map_err(|e| map_db_err(&e))?;
        let history = rows(
            &txn,
            "SELECT * FROM chip_source_history WHERE operation=? AND undone=0",
            vec![operation.into()],
        )
        .await?;
        let row = history
            .first()
            .ok_or_else(|| invalid("unknown operation"))?;
        let plan: Plan = serde_json::from_str(&column::<String>(row, "plan")?)
            .map_err(|_| invalid("invalid source history"))?;
        let id = &plan.proposal.comic_id;
        if column::<String>(row, "comic_id")? != *id
            || version(&txn, id).await? != column::<String>(row, "after_version")?
            || locked(&txn, plan.rule.target, id).await?
        {
            return Err(invalid("target changed after import"));
        }
        write(&txn, &plan, true).await?;
        execute(
            &txn,
            "UPDATE chip_source_history SET undone=1 WHERE operation=?",
            vec![operation.into()],
        )
        .await?;
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        crate::revision::notify_committed();
        Ok(())
    })
    .await
}
