use crate::error::HentaiError;
use crate::metadata_lock::ComicMetaField;
use crate::resource_metadata::{
    read_comic_info_with_extension, MetadataSnapshot, EXTENSION_VERSION,
};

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
        return read_provider_comic_info(trimmed);
    }
    if trimmed.starts_with('{') {
        return snapshot_from_extension_json(MetadataSnapshot::default(), trimmed);
    }
    Err(HentaiError::validation(
        "Unsupported Metadata Provider envelope (expected ComicInfo XML or extension JSON)",
    ))
}

pub(crate) fn read_provider_comic_info(xml: &str) -> Result<MetadataSnapshot, HentaiError> {
    read_comic_info_with_extension(xml, snapshot_from_extension_json)
}

fn snapshot_from_extension_json(
    base: MetadataSnapshot,
    raw: &str,
) -> Result<MetadataSnapshot, HentaiError> {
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
    let fields = value
        .get("fields")
        .and_then(serde_json::Value::as_object)
        .ok_or_else(|| {
            HentaiError::validation("Metadata Provider extension envelope missing fields object")
        })?;
    let mut projected =
        serde_json::to_value(base).map_err(|err| HentaiError::validation(err.to_string()))?;
    for field in ComicMetaField::ALL {
        if let Some(value) = fields.get(field.as_str()) {
            if field == ComicMetaField::ContentRating
                && !matches!(value.as_str(), Some("unknown" | "safe" | "r18"))
            {
                return Err(HentaiError::validation("Invalid Provider content rating"));
            }
            let key = if field == ComicMetaField::Languages {
                "language"
            } else {
                field.as_str()
            };
            projected[key] = value.clone();
        }
    }
    serde_json::from_value(projected)
        .map_err(|err| HentaiError::validation(format!("Malformed Provider fields: {err}")))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::resource_metadata::read_comic_info;

    #[test]
    fn xml_provider_extensions_are_strict_and_keep_standard_fallbacks() {
        let wrap = |extension: &str| {
            format!(
            "<ComicInfo><Title>Standard</Title><Writer>Author</Writer><app:Metadata xmlns:app=\"{}\"><![CDATA[{extension}]]></app:Metadata></ComicInfo>",
            crate::resource_metadata::EXTENSION_NAMESPACE
        )
        };
        for extension in [
            "not JSON",
            r#"{"version":9,"fields":{}}"#,
            r#"{"version":1,"fields":{"tags":["valid",3]}}"#,
        ] {
            let xml = wrap(extension);
            assert!(parse_metadata_provider_envelope(xml.as_bytes()).is_err());
            // Ordinary embedded metadata keeps its established tolerant fallback.
            assert_eq!(read_comic_info(&xml).unwrap().title, "Standard");
        }
        let xml = wrap(r#"{"version":1,"fields":{"title":"Override"}}"#);
        let snapshot = parse_metadata_provider_envelope(xml.as_bytes()).unwrap();
        assert_eq!(snapshot.title, "Override");
        assert_eq!(snapshot.authors, ["Author"]);
    }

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

    #[test]
    fn malformed_known_fields_reject_the_whole_envelope() {
        for (field, value) in [
            ("title", serde_json::json!(12)),
            ("description", serde_json::json!([])),
            ("published_at", serde_json::json!("tomorrow")),
            ("content_rating", serde_json::json!(true)),
            ("authors", serde_json::json!(["valid", 3])),
            ("tags", serde_json::json!("tag")),
            ("languages", serde_json::json!(["en"])),
            ("parodies", serde_json::json!({})),
            ("characters", serde_json::json!([null])),
        ] {
            let mut fields = serde_json::Map::new();
            fields.insert(
                "title".into(),
                serde_json::json!("Must not partially import"),
            );
            fields.insert(field.into(), value);
            let payload = serde_json::json!({"version":1,"fields":fields});
            assert!(
                parse_metadata_provider_envelope(payload.to_string().as_bytes()).is_err(),
                "malformed {field} must reject the complete envelope"
            );
        }
    }

    #[test]
    fn sparse_nullable_fields_and_unknown_extensions_remain_compatible() {
        let snapshot = parse_metadata_provider_envelope(
            br#"{"version":1,"fields":{"title":"T","languages":"Esperanto","description":null,"published_at":null,"tags":[],"future":{"x":1}}}"#,
        ).unwrap();
        assert_eq!(snapshot.title, "T");
        assert_eq!(snapshot.language.as_deref(), Some("Esperanto"));
        assert_eq!(snapshot.description, None);
        assert_eq!(snapshot.published_at, None);
        assert!(snapshot.tags.is_empty());
        assert!(parse_metadata_provider_envelope(
            br#"{"version":1,"fields":{"content_rating":"invalid"}}"#
        )
        .is_err());
    }
}
