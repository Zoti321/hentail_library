use sea_orm::entity::prelude::*;

#[derive(Clone, Debug, PartialEq, Eq, DeriveEntityModel)]
#[sea_orm(table_name = "media_observations")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub resource_key: String,
    pub library_id: String,
    pub resource_kind: String,
    pub accessibility: String,
    pub observed_modified_ms: Option<i64>,
    pub observed_size: Option<i64>,
    pub catalog_modified_ms: Option<i64>,
    pub catalog_size: Option<i64>,
    pub last_checked_at: i64,
    pub last_error_code: Option<String>,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}
