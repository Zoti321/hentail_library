//! Replaceable offline OCR boundary; Rust owns attempts, reports and metadata truth.
use crate::resource::ResourcePage;
use serde::{Deserialize, Serialize};
pub mod dates;
pub mod workflow;
pub use workflow::*;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OcrProvenance {
    pub backend: String,
    pub backend_version: String,
    pub model: Option<String>,
    pub model_version: Option<String>,
    pub model_sha256: Option<String>,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum OcrAvailability {
    Ready(OcrProvenance),
    ModelMissing {
        detail: String,
    },
    Downloading {
        downloaded_bytes: u64,
        total_bytes: Option<u64>,
    },
    Unsupported {
        detail: String,
    },
    Failed {
        detail: String,
    },
}
/// Identity copied verbatim into results. Different attempts cannot accept late results.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct OcrRequestIdentity {
    pub task_id: String,
    pub attempt_id: String,
    pub comic_id: String,
    pub source_revision: String,
    pub page: ResourcePage,
    pub image_sha256: String,
}
/// Pixel coordinates with top-left origin in the input image, x right, y down.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct OcrRegion {
    pub left: f64,
    pub top: f64,
    pub right: f64,
    pub bottom: f64,
}
/// Affine transform from OCR input pixel coordinates to original Page pixels.
/// x' = a*x + c*y + tx; y' = b*x + d*y + ty. Records crop/rotation preprocessing.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct OcrImageTransform {
    pub a: f64,
    pub b: f64,
    pub c: f64,
    pub d: f64,
    pub tx: f64,
    pub ty: f64,
}
impl OcrImageTransform {
    #[must_use]
    pub fn map_point(self, x: f64, y: f64) -> (f64, f64) {
        (
            self.a * x + self.c * y + self.tx,
            self.b * x + self.d * y + self.ty,
        )
    }
}
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct OcrTextBlock {
    pub raw_text: String,
    /// None means the backend did not provide region geometry.
    pub region: Option<OcrRegion>,
    /// Backend-specific, uncalibrated. Never synthesized or an auto-apply criterion.
    pub confidence: Option<f64>,
}
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct OcrObservation {
    /// Actual engine quality failures retain evidence but prohibit automatic application.
    #[serde(default)]
    pub quality_warnings: Vec<String>,
    pub identity: OcrRequestIdentity,
    pub provenance: OcrProvenance,
    /// None means the backend cannot provide raw page text, not an empty recognition.
    pub raw_text: Option<String>,
    pub blocks: Vec<OcrTextBlock>,
    pub input_width: u32,
    pub input_height: u32,
    pub input_to_page: OcrImageTransform,
}
impl OcrObservation {
    /// Validates backend evidence without inventing geometry or calibrating confidence.
    /// # Errors
    /// Rejects invalid image dimensions, non-finite or singular transforms,
    /// out-of-input bounds and non-finite backend confidence.
    pub fn validate(&self) -> Result<(), crate::HentaiError> {
        let invalid =
            || crate::HentaiError::validation("Invalid OCR observation geometry or confidence");
        let t = self.input_to_page;
        if self.input_width == 0
            || self.input_height == 0
            || ![t.a, t.b, t.c, t.d, t.tx, t.ty]
                .iter()
                .all(|value| value.is_finite())
            || !(t.a * t.d - t.b * t.c).is_finite()
            || t.a * t.d - t.b * t.c == 0.0
        {
            return Err(invalid());
        }
        for block in &self.blocks {
            if block.confidence.is_some_and(|value| !value.is_finite()) {
                return Err(invalid());
            }
            if let Some(r) = block.region {
                if ![r.left, r.top, r.right, r.bottom]
                    .iter()
                    .all(|value| value.is_finite())
                    || r.left < 0.0
                    || r.top < 0.0
                    || r.right <= r.left
                    || r.bottom <= r.top
                    || r.right > f64::from(self.input_width)
                    || r.bottom > f64::from(self.input_height)
                {
                    return Err(invalid());
                }
                for (x, y) in [
                    (r.left, r.top),
                    (r.right, r.top),
                    (r.right, r.bottom),
                    (r.left, r.bottom),
                ] {
                    let (x, y) = t.map_point(x, y);
                    if !x.is_finite() || !y.is_finite() {
                        return Err(invalid());
                    }
                }
            }
        }
        Ok(())
    }
}
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub enum OcrPageResult {
    Recognized(Box<OcrObservation>),
    Cancelled {
        identity: OcrRequestIdentity,
    },
    Failed {
        identity: OcrRequestIdentity,
        detail: String,
    },
}
impl OcrPageResult {
    #[must_use]
    pub fn matches_request(&self, expected: &OcrRequestIdentity) -> bool {
        let actual = match self {
            Self::Recognized(observation) => &observation.identity,
            Self::Cancelled { identity } | Self::Failed { identity, .. } => identity,
        };
        actual == expected
    }
}
/// Deterministic test engines and platform composition roots implement this boundary.
/// A Flutter/native adapter can dispatch the request asynchronously and submit the
/// serializable result later; no UI object belongs in Rust domain state.
#[async_trait::async_trait]
pub trait OfflineOcr: Send + Sync {
    async fn availability(&self) -> OcrAvailability;
    async fn recognize(
        &self,
        identity: OcrRequestIdentity,
        image: crate::resource::ResourcePageImage,
        cancel: std::sync::Arc<std::sync::atomic::AtomicBool>,
    ) -> OcrPageResult;
}
