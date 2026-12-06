use sea_orm::entity::prelude::*;

/// Continuity evidence for Image set content-verified Path migration (ADR-0074).
#[derive(Clone, Debug, PartialEq, Eq, DeriveEntityModel)]
#[sea_orm(table_name = "image_set_content_fingerprints")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub image_set_id: String,
    pub digest: String,
    pub loose_count: i32,
    pub total_size: i64,
    pub max_modified_ms: i64,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}
