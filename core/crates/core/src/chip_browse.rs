//! Shared identity predicates for comics and visible Artwork aggregates.
use sea_orm::Value;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
pub enum ChipMatch {
    Any,
    All,
    Exclude,
    Unassigned,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ChipFilter {
    pub catalog_id: i64,
    pub mode: ChipMatch,
    pub chip_ids: Vec<i64>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq, Eq)]
pub struct ChipBrowse {
    pub filters: Vec<ChipFilter>,
    pub group_catalog_id: Option<i64>,
}

#[derive(Clone, Copy)]
pub(crate) enum Owner {
    Comic,
    ImageSet,
}
impl Owner {
    fn keys(self) -> (&'static str, &'static str, &'static str) {
        match self {
            Self::Comic => ("comic_chips", "comic_id", "c"),
            Self::ImageSet => ("image_set_chips", "image_set_id", "s"),
        }
    }
}
impl ChipBrowse {
    pub(crate) fn predicates(
        &self,
        owner: Owner,
        parts: &mut Vec<String>,
        values: &mut Vec<Value>,
    ) {
        let (table, key, alias) = owner.keys();
        for filter in &self.filters {
            let mut ids = filter.chip_ids.clone();
            ids.sort_unstable();
            ids.dedup();
            if ids.is_empty() && filter.mode != ChipMatch::Unassigned {
                continue;
            }
            let mut bound=format!("FROM {table} j JOIN metadata_chips chip ON chip.id=j.chip_id WHERE j.{key}={alias}.{key} AND chip.catalog_id=?");
            values.push(filter.catalog_id.into());
            if filter.mode != ChipMatch::Unassigned {
                let ph = vec!["?"; ids.len()].join(",");
                bound.push_str(" AND j.chip_id IN (");
                bound.push_str(&ph);
                bound.push(')');
                values.extend(ids.iter().copied().map(Value::from));
            }
            parts.push(match filter.mode {
                ChipMatch::Any => format!("EXISTS (SELECT 1 {bound})"),
                ChipMatch::Exclude | ChipMatch::Unassigned => {
                    format!("NOT EXISTS (SELECT 1 {bound})")
                }
                ChipMatch::All => format!("(SELECT count(*) {bound})={}", ids.len()),
            });
        }
    }
    pub(crate) fn group_join(&self, owner: Owner) -> String {
        let (table, key, alias) = owner.keys();
        self.group_catalog_id.map_or_else(String::new,|id|
    format!(" LEFT JOIN (SELECT j.{key},chip.name FROM {table} j JOIN metadata_chips chip ON chip.id=j.chip_id WHERE chip.catalog_id={id}) cg ON cg.{key}={alias}.{key}"))
    }
    pub(crate) fn group_column(&self) -> &'static str {
        if self.group_catalog_id.is_some() {
            "cg.name"
        } else {
            "NULL"
        }
    }
}
