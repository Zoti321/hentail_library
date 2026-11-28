/// Whether Resource metadata embedding can write this `resource_type` on this build.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MetadataWriteCapability {
    Supported,
    Unsupported,
}

/// Explicit write capability matrix for Resource metadata embedding (ADR-0057/0075).
#[must_use]
pub fn metadata_write_capability(resource_type: &str) -> MetadataWriteCapability {
    match resource_type {
        "dir" | "zip" | "cbz" | "sevenz" | "cb7" | "epub" | "pdf" => {
            MetadataWriteCapability::Supported
        }
        // RAR/CBR writing is unavailable; see docs/engineering/rar-metadata-writing.md.
        _ => MetadataWriteCapability::Unsupported,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matrix_matches_prepare_formats() {
        for supported in ["dir", "zip", "cbz", "sevenz", "cb7", "epub", "pdf"] {
            assert_eq!(
                metadata_write_capability(supported),
                MetadataWriteCapability::Supported
            );
        }
        for unsupported in ["rar", "cbr", "txt", ""] {
            assert_eq!(
                metadata_write_capability(unsupported),
                MetadataWriteCapability::Unsupported
            );
        }
    }
}
