use sea_orm::entity::prelude::*;

#[derive(Clone, Debug, PartialEq, Eq, DeriveEntityModel)]
#[sea_orm(table_name = "artwork_pages")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub artwork_id: String,
    #[sea_orm(primary_key, auto_increment = false)]
    pub image_set_image_id: String,
    pub sort_order: i64,
    pub trashed: bool,
    pub trashed_at: Option<i64>,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}
