//! Thin asynchronous platform OCR transport. Reports and all write decisions stay in Rust.
use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Duration;

use hentai_core::publication_date_recognition as core;
use hentai_core::resource::ResourcePageImage;
use serde::{de::DeserializeOwned, Serialize};
use tokio::sync::oneshot;

use super::init::HentaiErrorDto;
use crate::frb_generated::StreamSink;

#[derive(Debug, Clone)]
pub struct PublicationDateOcrEventDto {
    pub request_json: Option<String>,
    pub image_bytes: Vec<u8>,
    pub report_json: Option<String>,
}

type PendingResults = Mutex<HashMap<String, oneshot::Sender<core::OcrPageResult>>>;
static PENDING: OnceLock<PendingResults> = OnceLock::new();
fn pending() -> &'static PendingResults {
    PENDING.get_or_init(Mutex::default)
}
fn error(message: &str) -> HentaiErrorDto {
    hentai_core::HentaiError::validation(message).into()
}
fn decode<T: DeserializeOwned>(json: &str) -> Result<T, HentaiErrorDto> {
    serde_json::from_str(json).map_err(|cause| error(&cause.to_string()))
}
fn encode(value: &impl Serialize) -> Result<String, HentaiErrorDto> {
    serde_json::to_string(value).map_err(|cause| error(&cause.to_string()))
}

struct PlatformOcr {
    availability: core::OcrAvailability,
    sink: StreamSink<PublicationDateOcrEventDto>,
}

#[flutter_rust_bridge::frb]
pub async fn publication_date_comic_scope_frb(comic_id: String) -> Result<String, HentaiErrorDto> {
    let comic = hentai_core::find_comic_by_id(&comic_id)
        .await
        .map_err(HentaiErrorDto::from)?
        .ok_or_else(|| error("Comic unavailable"))?;
    let library = hentai_core::list_libraries()
        .await
        .map_err(HentaiErrorDto::from)?
        .into_iter()
        .find(|library| library.library_id == comic.library_id)
        .ok_or_else(|| error("Library unavailable"))?;
    encode(
        &serde_json::json!({"library_id":library.library_id,"supported":library.kind=="local" && library.catalog_kind=="comic"}),
    )
}

#[async_trait::async_trait]
impl core::OfflineOcr for PlatformOcr {
    async fn availability(&self) -> core::OcrAvailability {
        self.availability.clone()
    }
    async fn recognize(
        &self,
        identity: core::OcrRequestIdentity,
        image: ResourcePageImage,
        cancel: Arc<AtomicBool>,
    ) -> core::OcrPageResult {
        let failure = |detail: String| core::OcrPageResult::Failed {
            identity: identity.clone(),
            detail,
        };
        let Ok(key) = serde_json::to_string(&identity) else {
            return failure("Cannot encode OCR request".into());
        };
        let (sender, mut receiver) = oneshot::channel();
        if let Ok(mut pending) = pending().lock() {
            pending.insert(key.clone(), sender);
        } else {
            return failure("OCR transport unavailable".into());
        }
        let event = PublicationDateOcrEventDto {
            request_json: Some(key.clone()),
            image_bytes: image.encoded_bytes,
            report_json: None,
        };
        if self.sink.add(event).is_err() {
            if let Ok(mut pending) = pending().lock() {
                pending.remove(&key);
            }
            return failure("OCR request stream closed".into());
        }
        loop {
            tokio::select! {
                result = &mut receiver => return result.unwrap_or_else(|_|failure("OCR response channel closed".into())),
                () = tokio::time::sleep(Duration::from_millis(50)) => {
                    if cancel.load(Ordering::Acquire) {
                        if let Ok(mut pending) = pending().lock() { pending.remove(&key); }
                        return core::OcrPageResult::Cancelled {identity};
                    }
                }
            }
        }
    }
}

#[flutter_rust_bridge::frb]
pub async fn start_publication_date_recognition_frb(
    config_json: String,
) -> Result<String, HentaiErrorDto> {
    encode(
        &core::start_recognition_task(decode(&config_json)?)
            .await
            .map_err(HentaiErrorDto::from)?,
    )
}
#[flutter_rust_bridge::frb]
pub async fn publication_date_report_frb(task_id: String) -> Result<String, HentaiErrorDto> {
    encode(
        &core::recognition_report(&task_id)
            .await
            .map_err(HentaiErrorDto::from)?,
    )
}
#[flutter_rust_bridge::frb]
pub async fn list_publication_date_reports_frb() -> Result<Vec<String>, HentaiErrorDto> {
    core::list_recognition_reports()
        .await
        .map_err(HentaiErrorDto::from)?
        .iter()
        .map(encode)
        .collect()
}
#[flutter_rust_bridge::frb]
pub async fn cancel_publication_date_recognition_frb(
    task_id: String,
) -> Result<(), HentaiErrorDto> {
    core::cancel_recognition_task(&task_id)
        .await
        .map_err(HentaiErrorDto::from)
}
#[flutter_rust_bridge::frb]
pub async fn retry_publication_date_recognition_frb(
    task_id: String,
    comic_ids: Vec<String>,
) -> Result<String, HentaiErrorDto> {
    encode(
        &core::retry_recognition_entries(&task_id, comic_ids)
            .await
            .map_err(HentaiErrorDto::from)?,
    )
}
#[flutter_rust_bridge::frb]
pub async fn review_publication_date_recognition_frb(
    decisions_json: String,
) -> Result<String, HentaiErrorDto> {
    encode(
        &core::review_recognition_entries(decode(&decisions_json)?)
            .await
            .map_err(HentaiErrorDto::from)?,
    )
}
#[flutter_rust_bridge::frb]
pub async fn run_publication_date_recognition_frb(
    task_id: String,
    availability_json: String,
    sink: StreamSink<PublicationDateOcrEventDto>,
) -> Result<(), HentaiErrorDto> {
    let engine = PlatformOcr {
        availability: decode(&availability_json)?,
        sink,
    };
    let report = core::run_recognition_task(&task_id, &engine, Arc::new(AtomicBool::new(false)))
        .await
        .map_err(HentaiErrorDto::from)?;
    engine
        .sink
        .add(PublicationDateOcrEventDto {
            request_json: None,
            image_bytes: Vec::new(),
            report_json: Some(encode(&report)?),
        })
        .map_err(|cause| error(&cause.to_string()))
}
#[flutter_rust_bridge::frb]
pub fn submit_publication_date_ocr_frb(result_json: String) -> Result<bool, HentaiErrorDto> {
    let result: core::OcrPageResult = decode(&result_json)?;
    let identity = match &result {
        core::OcrPageResult::Recognized(observation) => &observation.identity,
        core::OcrPageResult::Failed { identity, .. }
        | core::OcrPageResult::Cancelled { identity } => identity,
    };
    let key = encode(identity)?;
    let sender = pending()
        .lock()
        .map_err(|cause| error(&cause.to_string()))?
        .remove(&key);
    Ok(sender.is_some_and(|sender| sender.send(result).is_ok()))
}

/// Resolve evidence independently of Reader, rejecting changed or unavailable sources.
#[flutter_rust_bridge::frb]
pub async fn load_publication_date_evidence_frb(
    task_id: String,
    comic_id: String,
    attempt: i64,
    page_ordinal: usize,
) -> Result<Vec<u8>, HentaiErrorDto> {
    core::load_recognition_evidence(&task_id, &comic_id, attempt, page_ordinal)
        .await
        .map(|image| image.encoded_bytes)
        .map_err(HentaiErrorDto::from)
}
