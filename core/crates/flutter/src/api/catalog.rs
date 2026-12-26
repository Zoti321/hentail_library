use super::init::HentaiErrorDto;
use hentai_core::{
    catalog::{self, Edit, Target},
    HentaiError,
};

fn target(id: String, series: bool) -> Target {
    if series {
        Target::Series(id)
    } else {
        Target::Comic(id)
    }
}

#[flutter_rust_bridge::frb]
pub async fn read_catalog_profile_frb(id: String, series: bool) -> Result<String, HentaiErrorDto> {
    let profile = catalog::read(&target(id, series)).await?;
    serde_json::to_string(&profile)
        .map_err(|error| HentaiError::validation(error.to_string()).into())
}
#[flutter_rust_bridge::frb]
pub async fn read_catalog_cover_frb(
    id: String,
    series: bool,
) -> Result<Option<Vec<u8>>, HentaiErrorDto> {
    catalog::cover(&target(id, series))
        .await
        .map_err(Into::into)
}
#[flutter_rust_bridge::frb]
pub async fn save_catalog_profile_frb(
    id: String,
    series: bool,
    version: String,
    patch: String,
    cover: Option<Vec<u8>>,
) -> Result<(), HentaiErrorDto> {
    let mut edit: Edit =
        serde_json::from_str(&patch).map_err(|error| HentaiError::validation(error.to_string()))?;
    edit.cover = cover;
    catalog::save(&target(id, series), &version, &edit)
        .await
        .map_err(Into::into)
}
