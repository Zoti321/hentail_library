use sea_orm::entity::prelude::*;

#[derive(Clone, Debug, PartialEq, Eq, DeriveEntityModel)]
#[sea_orm(table_name = "artwork_links")]
pub struct Model {
    #[sea_orm(primary_key, auto_increment = false)]
    pub artwork_id: String,
    #[sea_orm(primary_key, auto_increment = false)]
    pub sort_order: i64,
    pub url: String,
}

#[derive(Copy, Clone, Debug, EnumIter, DeriveRelation)]
pub enum Relation {}

impl ActiveModelBehavior for ActiveModel {}
