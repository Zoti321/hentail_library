//! Versioned JSON transport for stable metadata identities. All validation and
//! transactions stay in Core; transport decoding never executes arbitrary SQL.
use super::init::HentaiErrorDto;
use hentai_core::chip_catalog::{self as core, scraping, selection};
use serde::{Deserialize, Serialize};

#[derive(Debug, Deserialize)]
#[serde(tag = "operation", deny_unknown_fields)]
enum Request {
    SourceRules,
    ConfigureSource {
        rule: scraping::SourceRule,
    },
    PreviewSource {
        proposal: scraping::Proposal,
    },
    ApplySource {
        operation_id: String,
        plan: Box<scraping::Plan>,
        approved: bool,
        reviewed_removals: bool,
    },
    UndoSource {
        operation_id: String,
    },
    BrowseRedirects,
    OwnerChips {
        kind: String,
        id: String,
        show_r18: bool,
    },
    UpdateArtwork {
        library_id: String,
        artwork_id: String,
        catalogs: Vec<selection::ComicCatalogDraft>,
    },
    ExportDictionary,
    ImportDictionary {
        payload: serde_json::Value,
        catalog_id: Option<i64>,
    },
    ListCatalogs,
    ListChips {
        catalog_id: Option<i64>,
    },
    QueryChips {
        catalog_id: Option<i64>,
        sort: core::MetadataChipSort,
        unused_only: bool,
    },
    ReorderCatalogs {
        catalog_ids: Vec<i64>,
    },
    ResolveLegacy {
        semantic: String,
        name: String,
    },
    CreateCatalog {
        name: String,
    },
    ChipResources {
        chip_id: i64,
        #[serde(default)]
        show_r18: bool,
    },
    UpdateCatalog {
        #[serde(default)]
        singles: Vec<core::ChipSingleResolution>,
        catalog: core::ChipCatalog,
    },
    PreviewCatalog {
        catalog: core::ChipCatalog,
    },
    CreateChip {
        catalog_id: i64,
        name: String,
        description: String,
        aliases: Vec<core::ChipAlias>,
    },
    UpdateChip {
        id: i64,
        name: String,
        description: String,
        aliases: Vec<core::ChipAlias>,
    },
    PreviewOperation {
        change: core::ChipOperation,
    },
    ApplyOperation {
        change: core::ChipOperation,
        confirmed: bool,
        descriptions: Vec<core::ChipDescriptionResolution>,
        singles: Vec<core::ChipSingleResolution>,
    },
    SetLock {
        comic_id: String,
        catalog_id: i64,
        locked: bool,
    },
    SelectionLibraryId {
        comic_id: String,
    },
    ReadSelection {
        library_id: String,
        comic_ids: Vec<String>,
    },
    PreviewDrafts {
        library_id: String,
        baseline: Vec<selection::ComicChipSnapshot>,
        drafts: Vec<selection::ComicChipDraft>,
    },
    ApplyDrafts {
        library_id: String,
        baseline: Vec<selection::ComicChipSnapshot>,
        drafts: Vec<selection::ComicChipDraft>,
        confirmed: bool,
    },
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Envelope {
    version: u32,
    request: Request,
}

fn encode(value: &impl Serialize) -> Result<String, HentaiErrorDto> {
    serde_json::to_string(&serde_json::json!({"version":1,"result":value}))
        .map_err(|e| hentai_core::HentaiError::validation(e.to_string()).into())
}

/// Stable metadata transport version 1. Omission and explicit empty values are
/// preserved by serde before invoking the same APIs used by Core integration tests.
#[flutter_rust_bridge::frb]
pub async fn chip_catalog_request_frb(request_json: String) -> Result<String, HentaiErrorDto> {
    let envelope: Envelope = serde_json::from_str(&request_json)
        .map_err(|e| hentai_core::HentaiError::validation(e.to_string()))?;
    if envelope.version != 1 {
        return Err(
            hentai_core::HentaiError::validation("unsupported chip contract version").into(),
        );
    }
    match envelope.request {
        Request::SourceRules => encode(&scraping::rules().await?),
        Request::ConfigureSource { rule } => encode(&scraping::configure(&rule).await?),
        Request::PreviewSource { proposal } => encode(&scraping::preview(&proposal).await?),
        Request::ApplySource {
            operation_id,
            plan,
            approved,
            reviewed_removals,
        } => encode(
            &scraping::apply(
                &operation_id,
                &plan,
                scraping::Review {
                    approved,
                    reviewed_removals,
                },
            )
            .await?,
        ),
        Request::UndoSource { operation_id } => encode(&scraping::undo(&operation_id).await?),
        Request::BrowseRedirects => encode(&core::chip_browse_redirects().await?),
        Request::OwnerChips { kind, id, show_r18 } => {
            encode(&core::owner_chips(&kind, &id, show_r18).await?)
        }
        Request::UpdateArtwork {
            library_id,
            artwork_id,
            catalogs,
        } => encode(&core::update_artwork_chips(&library_id, &artwork_id, catalogs).await?),
        Request::ExportDictionary => encode(&core::export_dictionary().await?),
        Request::ImportDictionary {
            payload,
            catalog_id,
        } => encode(&core::import_dictionary(payload, catalog_id).await?),
        Request::ListCatalogs => encode(&core::list_chip_catalogs().await?),
        Request::ListChips { catalog_id } => encode(&core::list_metadata_chips(catalog_id).await?),
        Request::QueryChips {
            catalog_id,
            sort,
            unused_only,
        } => encode(&core::query_metadata_chips(catalog_id, sort, unused_only).await?),
        Request::ReorderCatalogs { catalog_ids } => {
            encode(&core::reorder_chip_catalogs(catalog_ids).await?)
        }
        Request::ResolveLegacy { semantic, name } => {
            encode(&core::resolve_legacy_chip(semantic, name).await?)
        }
        Request::CreateCatalog { name } => encode(&core::create_chip_catalog(name).await?),
        Request::ChipResources { chip_id, show_r18 } => {
            encode(&core::chip_resources(chip_id, show_r18).await?)
        }
        Request::UpdateCatalog { catalog, singles } => {
            encode(&core::resolve_catalog_update(catalog, singles).await?)
        }
        Request::PreviewCatalog { catalog } => {
            encode(&core::preview_chip_catalog_update(catalog).await?)
        }
        Request::CreateChip {
            catalog_id,
            name,
            description,
            aliases,
        } => encode(&core::create_metadata_chip(catalog_id, name, description, aliases).await?),
        Request::UpdateChip {
            id,
            name,
            description,
            aliases,
        } => encode(&core::update_metadata_chip(id, name, description, aliases).await?),
        Request::PreviewOperation { change } => {
            encode(&core::preview_chip_operation(change).await?)
        }
        Request::ApplyOperation {
            change,
            confirmed,
            descriptions,
            singles,
        } => encode(&core::apply_chip_operation(change, confirmed, descriptions, singles).await?),
        Request::SetLock {
            comic_id,
            catalog_id,
            locked,
        } => encode(&core::set_comic_chip_lock(comic_id, catalog_id, locked).await?),
        Request::SelectionLibraryId { comic_id } => {
            encode(&selection::selection_library_id(&comic_id).await?)
        }
        Request::ReadSelection {
            library_id,
            comic_ids,
        } => encode(&selection::read_comic_chip_selection(library_id, comic_ids).await?),
        Request::PreviewDrafts {
            library_id,
            baseline,
            drafts,
        } => encode(&selection::preview_comic_chip_drafts(library_id, baseline, drafts).await?),
        Request::ApplyDrafts {
            library_id,
            baseline,
            drafts,
            confirmed,
        } => encode(
            &selection::apply_comic_chip_drafts(library_id, baseline, drafts, confirmed).await?,
        ),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn eight_comic_preview_round_trips_through_frb_envelope() {
        let fixture: serde_json::Value = serde_json::from_str(include_str!(
            "../../../../tests/fixtures/chip_eight_preview.json"
        ))
        .expect("fixture");
        let preview: selection::ComicChipPreview =
            serde_json::from_value(fixture.clone()).expect("Core result");
        assert_eq!(preview.changes.len(), 4);
        let mapped: serde_json::Value =
            serde_json::from_str(&encode(&preview).expect("FRB response")).expect("JSON");
        assert_eq!(mapped["result"], fixture);
    }
    #[test]
    fn decode_preserves_clear_omission_and_per_comic_values() {
        let json = r#"{"version":1,"request":{"operation":"PreviewDrafts","library_id":"lib","baseline":[],"drafts":[{"comic_id":"a","catalogs":[{"catalog_id":3,"chip_ids":[]}],"description":"","published_at":"Clear"},{"comic_id":"b","catalogs":[],"author_ids":[]}]}}"#;
        let envelope = serde_json::from_str::<Envelope>(json).expect("valid contract");
        let Request::PreviewDrafts { drafts, .. } = envelope.request else {
            panic!("wrong request");
        };
        assert_eq!(drafts[0].description.as_deref(), Some(""));
        assert!(drafts[0].author_ids.is_none());
        assert!(drafts[1].description.is_none());
        assert_eq!(drafts[1].author_ids, Some(vec![]));
        let result = encode(&drafts).expect("response");
        let decoded: serde_json::Value = serde_json::from_str(&result).expect("json");
        assert_eq!(decoded["result"][0]["published_at"], "Clear");
    }
}
