use crate::error::HentaiError;
use crate::resource_metadata::{read_comic_info, MetadataSnapshot, EXTENSION_VERSION};

/// Parse a user-import Provider envelope: `ComicInfo` XML or version-1 extension JSON.
///
/// Fail closed on malformed or unsupported payloads (ADR-0075).
///
/// # Errors
/// Returns validation when UTF-8/XML/JSON is malformed or the extension version is unsupported.
pub fn parse_metadata_provider_envelope(bytes: &[u8]) -> Result<MetadataSnapshot, HentaiError> {
    let text = std::str::from_utf8(bytes)
        .map_err(|_| HentaiError::validation("Metadata Provider envelope is not valid UTF-8"))?;
    let trimmed = text.trim_start();
    if trimmed.is_empty() {
        return Err(HentaiError::validation(
            "Metadata Provider envelope is empty",
        ));
    }
    if trimmed.starts_with('<') {
        return read_comic_info(trimmed);
    }
    if trimmed.starts_with('{') {
        return snapshot_from_extension_json(trimmed);
    }
    Err(HentaiError::validation(
        "Unsupported Metadata Provider envelope (expected ComicInfo XML or extension JSON)",
    ))
}

fn snapshot_from_extension_json(raw: &str) -> Result<MetadataSnapshot, HentaiError> {
    let value: serde_json::Value = serde_json::from_str(raw)
        .map_err(|_| HentaiError::validation("Malformed Metadata Provider extension envelope"))?;
    let version = value
        .get("version")
        .and_then(serde_json::Value::as_u64)
        .ok_or_else(|| {
            HentaiError::validation("Metadata Provider extension envelope missing version")
        })?;
    if version != u64::from(EXTENSION_VERSION) {
        return Err(HentaiError::validation(
            "Unsupported Metadata Provider extension envelope version",
        ));
    }
    if !value
        .get("fields")
        .is_some_and(serde_json::Value::is_object)
    {
        return Err(HentaiError::validation(
            "Metadata Provider extension envelope missing fields object",
        ));
    }
    // Strict: require a parseable envelope, then project known fields.
    Ok(MetadataSnapshot::default().with_extension(raw))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn comic_info_xml_parses() {
        let snap = parse_metadata_provider_envelope(
            br#"<?xml version="1.0"?><ComicInfo><Title>T</Title></ComicInfo>"#,
        )
        .unwrap();
        assert_eq!(snap.title, "T");
    }

    #[test]
    fn extension_json_parses_version_one() {
        let snap = parse_metadata_provider_envelope(
            br#"{"version":1,"fields":{"title":"J","tags":["x"]}}"#,
        )
        .unwrap();
        assert_eq!(snap.title, "J");
        assert_eq!(snap.tags, vec!["x".to_owned()]);
    }

    #[test]
    fn unsupported_version_fails_closed() {
        assert!(parse_metadata_provider_envelope(br#"{"version":9,"fields":{}}"#).is_err());
    }
}
