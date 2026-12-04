use sea_orm::entity::prelude::*;

/// User-resolved ambiguous content-digest migration pairs (ADR-0073).
#[derive(Clone, Debug, PartialEq, Eq, DeriveEntityModel)]
#[sea_orm(table_name = "path_migration_candidates")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub library_id: String,
    pub resource_type: String,
    pub digest: String,
    #[sea_orm(primary_key, auto_increment = false)]
    pub from_comic_id: String,
    #[sea_orm(primary_key, auto_increment = false)]
    pub to_comic_id: String,
    /// `pending` | `confirmed` | `rejected`
    pub status: String,
    pub updated_at: i64,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}
