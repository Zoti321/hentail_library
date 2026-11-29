use sea_orm::entity::prelude::*;

/// Unclassified archive ingest session (ADR-0079 / #682). One session per archive path.
#[derive(Clone, Debug, PartialEq, Eq, DeriveEntityModel)]
#[sea_orm(table_name = "image_set_ingest_sessions")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub session_id: String,
    pub library_id: String,
    pub source_relative_path: String,
    pub target_image_set_id: String,
    /// `in_progress` | `completed`
    pub state: String,
    pub source_retired: bool,
    pub created_at: i64,
    pub updated_at: i64,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}
