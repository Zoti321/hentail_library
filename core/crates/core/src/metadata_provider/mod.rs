//! Metadata Provider anti-corruption port (ADR-0075).
//!
//! Embedded Resource adapters remain in `resource_metadata` / `resource::parse`.
//! This module owns sidecar discovery, user-import envelopes, write capability,
//! and applying Provider snapshots through Metadata field locks.

mod apply;
mod capability;
mod envelope;
mod sidecar;

pub use apply::apply_comic_metadata_provider;
pub use capability::{metadata_write_capability, MetadataWriteCapability};
pub use envelope::parse_metadata_provider_envelope;
pub(crate) use sidecar::apply_sidecar_to_parsed;
