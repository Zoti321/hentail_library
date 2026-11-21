use sea_orm::entity::prelude::*;

/// Deferred Image set library observation (ADR-0068): loose image or whole image archive.
#[derive(Clone, Debug, PartialEq, Eq, DeriveEntityModel)]
#[sea_orm(table_name = "unclassified_resources")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub library_id: String,
    #[sea_orm(primary_key, auto_increment = false)]
    pub relative_path: String,
    /// `loose_image` | `zip` | `rar` | `sevenz`
    pub kind: String,
    pub observed_size: i64,
    pub observed_modified_ms: i64,
    /// Set when the path lies under a first-level Image set directory.
    pub image_set_id: Option<String>,
    pub created_at: i64,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}
