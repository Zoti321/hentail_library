//! FRB surface for Comic user collections (ADR-0076 / #675).

use hentai_core::{
    add_comic_collection_members as core_add_members,
    create_comic_collection as core_create, delete_comic_collection as core_delete,
    get_comic_collection as core_get, list_comic_collections as core_list,
    remove_comic_collection_members as core_remove_members,
    rename_comic_collection as core_rename,
    reorder_comic_collection_members as core_reorder_members,
    ComicCollectionDto as CoreCollection,
};

use super::init::HentaiErrorDto;

#[derive(Debug, Clone)]
pub struct ComicCollectionFrbDto {
    pub collection_id: String,
    pub library_id: String,
    pub name: String,
    pub member_comic_ids: Vec<String>,
}

impl From<CoreCollection> for ComicCollectionFrbDto {
    fn from(value: CoreCollection) -> Self {
        Self {
            collection_id: value.collection_id,
            library_id: value.library_id,
            name: value.name,
            member_comic_ids: value.member_comic_ids,
        }
    }
}

#[flutter_rust_bridge::frb]
pub async fn list_comic_collections_frb(
    library_id: String,
) -> Result<Vec<ComicCollectionFrbDto>, HentaiErrorDto> {
    core_list(&library_id)
        .await
        .map(|rows| rows.into_iter().map(ComicCollectionFrbDto::from).collect())
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn get_comic_collection_frb(
    library_id: String,
    collection_id: String,
) -> Result<ComicCollectionFrbDto, HentaiErrorDto> {
    core_get(&library_id, &collection_id)
        .await
        .map(ComicCollectionFrbDto::from)
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn create_comic_collection_frb(
    library_id: String,
    name: String,
) -> Result<ComicCollectionFrbDto, HentaiErrorDto> {
    core_create(&library_id, &name)
        .await
        .map(ComicCollectionFrbDto::from)
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn rename_comic_collection_frb(
    library_id: String,
    collection_id: String,
    name: String,
) -> Result<(), HentaiErrorDto> {
    core_rename(&library_id, &collection_id, &name)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn delete_comic_collection_frb(
    library_id: String,
    collection_id: String,
) -> Result<(), HentaiErrorDto> {
    core_delete(&library_id, &collection_id)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn add_comic_collection_members_frb(
    library_id: String,
    collection_id: String,
    comic_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_add_members(&library_id, &collection_id, &comic_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn remove_comic_collection_members_frb(
    library_id: String,
    collection_id: String,
    comic_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_remove_members(&library_id, &collection_id, &comic_ids)
        .await
        .map_err(HentaiErrorDto::from)
}

#[flutter_rust_bridge::frb]
pub async fn reorder_comic_collection_members_frb(
    library_id: String,
    collection_id: String,
    ordered_ids: Vec<String>,
) -> Result<(), HentaiErrorDto> {
    core_reorder_members(&library_id, &collection_id, &ordered_ids)
        .await
        .map_err(HentaiErrorDto::from)
}
