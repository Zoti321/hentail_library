//! Durable recognition attempts and reviewed conditional metadata commits.
use super::{OcrAvailability, OcrObservation, OcrPageResult, OcrRequestIdentity, OfflineOcr};
use crate::db::{connection, map_db_err};
use crate::error::HentaiError;
use crate::resource::{LocalTailPages, PageReadLimits};
use sea_orm::{
    ConnectionTrait, DatabaseBackend, DatabaseTransaction, Statement, TransactionTrait, Value,
};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeSet, HashMap};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, OnceLock};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RecognitionTaskConfig {
    pub request_id: String,
    pub library_id: String,
    /// None captures every currently eligible Comic; Some captures only these IDs.
    pub comic_ids: Option<Vec<String>>,
    pub trailing_pages: usize,
    pub require_confirmation: bool,
}
impl RecognitionTaskConfig {
    #[must_use]
    pub fn new(request_id: String, library_id: String, comic_ids: Option<Vec<String>>) -> Self {
        Self {
            request_id,
            library_id,
            comic_ids,
            trailing_pages: 10,
            require_confirmation: true,
        }
    }
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum RecognitionOutcome {
    Unfinished,
    ReviewNeeded,
    Consistent,
    Conflict,
    Unresolved,
    NotFound,
    Failed,
    Stale,
    Applied,
    Rejected,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum RecognitionTaskState {
    Pending,
    Running,
    Complete,
    Cancelled,
    Interrupted,
}
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecognitionSnapshot {
    pub comic_id: String,
    pub library_id: String,
    pub path: String,
    pub resource_type: String,
    pub published_at: Option<i64>,
    pub date_locked: bool,
    pub metadata_version: i64,
    pub updated_at: i64,
}
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecognitionAttemptResult {
    /// Zero identifies legacy reports which merged OCR warnings into errors.
    #[serde(default)]
    pub classification_version: u32,
    pub provenance: super::OcrProvenance,
    pub rule_version: String,
    pub observations: Vec<OcrObservation>,
    pub source_revision: String,
    pub extraction: super::dates::DateExtraction,
    pub outcome: RecognitionOutcome,
    pub errors: Vec<String>,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum RecognitionExecution {
    Pending,
    Complete,
    Partial,
    Failed,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum RecognitionExtraction {
    CandidatesFound,
    Unresolved,
    NotFound,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum AutoApplyBlocker {
    Unfinished,
    ExecutionErrors,
    QualityWarnings,
    MissingCompleteFirstPublicationDate,
    ExistingDate,
    FieldLocked,
}
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecognitionWarning {
    pub page: crate::resource::ResourcePage,
    pub detail: String,
}
/// Versioned read projection; never rewrites the evidence or historical decisions.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecognitionAssessment {
    pub version: u32,
    pub execution: RecognitionExecution,
    pub extraction: RecognitionExtraction,
    pub outcome: RecognitionOutcome,
    pub warnings: Vec<RecognitionWarning>,
    pub errors: Vec<String>,
    pub auto_apply_eligible: bool,
    pub auto_apply_blockers: Vec<AutoApplyBlocker>,
}

fn candidate_outcome(
    snapshot: &RecognitionSnapshot,
    observations: &[OcrObservation],
    extraction: &super::dates::DateExtraction,
    errors: &[String],
) -> RecognitionOutcome {
    let dates = extraction
        .candidates
        .iter()
        .filter(|candidate| candidate.status != super::dates::CandidateStatus::Excluded)
        .filter_map(|candidate| candidate.timestamp_ms)
        .collect::<BTreeSet<_>>();
    if dates.len() == 1 {
        let date = dates.first().copied();
        if snapshot.published_at.is_some() {
            if snapshot.published_at.and_then(super::dates::timestamp_date)
                == date.and_then(super::dates::timestamp_date)
            {
                RecognitionOutcome::Consistent
            } else {
                RecognitionOutcome::Conflict
            }
        } else {
            RecognitionOutcome::ReviewNeeded
        }
    } else if !dates.is_empty() {
        RecognitionOutcome::ReviewNeeded
    } else if !errors.is_empty() {
        RecognitionOutcome::Failed
    } else if extraction.candidates.is_empty()
        && observations
            .iter()
            .any(|observation| observation.raw_text.is_some() || !observation.blocks.is_empty())
    {
        RecognitionOutcome::NotFound
    } else {
        RecognitionOutcome::Unresolved
    }
}

fn assess(
    snapshot: &RecognitionSnapshot,
    result: Option<&RecognitionAttemptResult>,
) -> RecognitionAssessment {
    let mut assessment = RecognitionAssessment {
        version: 2,
        execution: RecognitionExecution::Pending,
        extraction: RecognitionExtraction::Unresolved,
        outcome: RecognitionOutcome::Unfinished,
        warnings: Vec::new(),
        errors: Vec::new(),
        auto_apply_eligible: false,
        auto_apply_blockers: Vec::new(),
    };
    let Some(result) = result else {
        assessment
            .auto_apply_blockers
            .push(AutoApplyBlocker::Unfinished);
        return assessment;
    };
    assessment.warnings = result
        .observations
        .iter()
        .flat_map(|observation| {
            observation
                .quality_warnings
                .iter()
                .map(|detail| RecognitionWarning {
                    page: observation.identity.page.clone(),
                    detail: detail.clone(),
                })
        })
        .collect();
    assessment.errors.clone_from(&result.errors);
    if result.classification_version == 0 {
        // Legacy writers copied every quality warning into errors. Remove only
        // one exact corresponding occurrence; all other diagnostics stay hard.
        for warning in &assessment.warnings {
            if let Some(index) = assessment
                .errors
                .iter()
                .position(|error| error == &warning.detail)
            {
                assessment.errors.remove(index);
            }
        }
    }
    assessment.execution = if assessment.errors.is_empty() {
        RecognitionExecution::Complete
    } else if result.observations.is_empty() {
        RecognitionExecution::Failed
    } else {
        RecognitionExecution::Partial
    };
    assessment.extraction = if result.extraction.candidates.iter().any(|candidate| {
        candidate.timestamp_ms.is_some()
            && candidate.status != super::dates::CandidateStatus::Excluded
    }) {
        RecognitionExtraction::CandidatesFound
    } else if result.extraction.candidates.is_empty() {
        RecognitionExtraction::NotFound
    } else {
        RecognitionExtraction::Unresolved
    };
    assessment.outcome = candidate_outcome(
        snapshot,
        &result.observations,
        &result.extraction,
        &assessment.errors,
    );
    let blockers = &mut assessment.auto_apply_blockers;
    if !assessment.errors.is_empty() {
        blockers.push(AutoApplyBlocker::ExecutionErrors);
    }
    if !assessment.warnings.is_empty() {
        blockers.push(AutoApplyBlocker::QualityWarnings);
    }
    if result.extraction.automatic_date.is_none() {
        blockers.push(AutoApplyBlocker::MissingCompleteFirstPublicationDate);
    }
    if snapshot.published_at.is_some() {
        blockers.push(AutoApplyBlocker::ExistingDate);
    }
    if snapshot.date_locked {
        blockers.push(AutoApplyBlocker::FieldLocked);
    }
    assessment.auto_apply_eligible = blockers.is_empty();
    assessment
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum RecognitionReviewAction {
    Accept { candidate_index: usize },
    Correct { date: String },
    Reject,
}
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RecognitionDecision {
    pub decision_id: String,
    pub task_id: String,
    pub comic_id: String,
    pub attempt: i64,
    pub action: RecognitionReviewAction,
    /// Per-entry permission; safe bulk acceptance always leaves this false.
    pub allow_overwrite: bool,
}
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecognitionReceipt {
    pub decision: RecognitionDecision,
    pub outcome: RecognitionOutcome,
    pub error: Option<String>,
}
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecognitionApplyFailure {
    pub decision_id: String,
    pub comic_id: String,
    pub error: String,
}
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecognitionApplyBatch {
    pub receipts: Vec<RecognitionReceipt>,
    pub failures: Vec<RecognitionApplyFailure>,
}
static ACTIVE: OnceLock<Mutex<HashMap<String, Arc<AtomicBool>>>> = OnceLock::new();
#[derive(Clone, Copy)]
enum ApplyMode {
    ManualSingle,
    ManualBatch,
    AutomaticSingle,
    AutomaticBatch,
}
impl ApplyMode {
    fn automatic(self) -> bool {
        matches!(self, Self::AutomaticSingle | Self::AutomaticBatch)
    }
    fn cross_comic(self) -> bool {
        matches!(self, Self::ManualBatch | Self::AutomaticBatch)
    }
}
struct ActiveRun(String);
fn active_task(task_id: &str) -> bool {
    ACTIVE
        .get()
        .and_then(|active| active.lock().ok())
        .is_some_and(|active| active.contains_key(task_id))
}
fn runtime_cancelled(task_id: &str) -> bool {
    ACTIVE
        .get()
        .and_then(|active| active.lock().ok())
        .and_then(|active| active.get(task_id).cloned())
        .is_some_and(|cancel| cancel.load(Ordering::Acquire))
}
impl Drop for ActiveRun {
    fn drop(&mut self) {
        if let Some(active) = ACTIVE.get() {
            if let Ok(mut active) = active.lock() {
                active.remove(&self.0);
            }
        }
    }
}
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecognitionEntry {
    pub assessment: RecognitionAssessment,
    pub snapshot: RecognitionSnapshot,
    pub attempt: i64,
    pub result: Option<RecognitionAttemptResult>,
    pub outcome: RecognitionOutcome,
    pub decisions: Vec<RecognitionReceipt>,
}
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecognitionReport {
    pub task_id: String,
    pub config: RecognitionTaskConfig,
    pub state: RecognitionTaskState,
    pub entries: Vec<RecognitionEntry>,
}
fn sql(query: impl Into<String>, values: impl IntoIterator<Item = Value>) -> Statement {
    Statement::from_sql_and_values(DatabaseBackend::Sqlite, query, values)
}
fn encode(value: &impl Serialize) -> Result<String, HentaiError> {
    serde_json::to_string(value).map_err(|e| HentaiError::validation(e.to_string()))
}
fn decode<T: serde::de::DeserializeOwned>(value: &str) -> Result<T, HentaiError> {
    serde_json::from_str(value).map_err(|e| HentaiError::validation(e.to_string()))
}
async fn execute(
    db: &impl ConnectionTrait,
    query: &str,
    values: Vec<Value>,
) -> Result<u64, HentaiError> {
    Ok(db
        .execute(sql(query, values))
        .await
        .map_err(|e| map_db_err(&e))?
        .rows_affected())
}
async fn begin_recognition_write() -> Result<DatabaseTransaction, HentaiError> {
    let txn = connection()?.begin().await.map_err(|e| map_db_err(&e))?;
    // SeaORM's SQLite transaction API starts DEFERRED and does not expose
    // BEGIN IMMEDIATE. Make the first statement a write to reserve the writer
    // before snapshot reads; otherwise a concurrent thumbnail/sync writer can
    // cause SQLITE_BUSY when this read transaction later upgrades. WHERE 0
    // changes no rows and fires no row triggers. Call only for short report or
    // conditional metadata transactions, never Page I/O or OCR.
    // See sqlite.org/lang_transaction.html, sections 2.1 and 2.2.
    execute(
        &txn,
        "UPDATE publication_date_tasks SET task_id=task_id WHERE 0",
        vec![],
    )
    .await?;
    Ok(txn)
}
async fn snapshot(
    db: &impl ConnectionTrait,
    id: &str,
    library_id: &str,
) -> Result<RecognitionSnapshot, HentaiError> {
    let row = db.query_one(sql("SELECT c.*,m.published_at,m.published_at_locked,v.version FROM comics c JOIN comic_meta m USING(comic_id) JOIN publication_date_versions v USING(comic_id) JOIN libraries l USING(library_id) WHERE c.comic_id=? AND c.library_id=? AND c.deleted_at IS NULL AND l.kind='local' AND l.catalog_kind='comic'",[id.into(),library_id.into()])).await.map_err(|e| map_db_err(&e))?.ok_or_else(|| HentaiError::validation("Local Comic is unavailable"))?;
    Ok(RecognitionSnapshot {
        comic_id: id.into(),
        library_id: library_id.into(),
        path: row.try_get("", "path").map_err(|e| map_db_err(&e))?,
        resource_type: row
            .try_get("", "resource_type")
            .map_err(|e| map_db_err(&e))?,
        published_at: row
            .try_get("", "published_at")
            .map_err(|e| map_db_err(&e))?,
        date_locked: row
            .try_get("", "published_at_locked")
            .map_err(|e| map_db_err(&e))?,
        metadata_version: row.try_get("", "version").map_err(|e| map_db_err(&e))?,
        updated_at: row
            .try_get("", "last_updated_at")
            .map_err(|e| map_db_err(&e))?,
    })
}
/// Freeze targets once; duplicate request keys return the same report.
/// # Errors
/// Rejects invalid configuration, unavailable scope and reuse of a key with another request.
pub async fn start_recognition_task(
    mut config: RecognitionTaskConfig,
) -> Result<RecognitionReport, HentaiError> {
    if config.request_id.trim().is_empty() || config.trailing_pages == 0 {
        return Err(HentaiError::validation(
            "Request identity and positive trailing Page count are required",
        ));
    }
    if let Some(ids) = &mut config.comic_ids {
        ids.sort();
        ids.dedup();
    }
    let txn = begin_recognition_write().await?;
    if let Some(row) = txn
        .query_one(sql(
            "SELECT config FROM publication_date_tasks WHERE task_id=?",
            [config.request_id.clone().into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?
    {
        let existing: RecognitionTaskConfig = decode(
            &row.try_get::<String>("", "config")
                .map_err(|e| map_db_err(&e))?,
        )?;
        if existing != config {
            return Err(HentaiError::validation(
                "Request identity already belongs to another configuration",
            ));
        }
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        return recognition_report(&config.request_id).await;
    }
    let library = txn
        .query_one(sql(
            "SELECT 1 FROM libraries WHERE library_id=? AND kind='local' AND catalog_kind='comic'",
            [config.library_id.clone().into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    if library.is_none() {
        return Err(HentaiError::validation(
            "Publication date recognition requires a Local Comic library",
        ));
    }
    let ids = if let Some(ids) = &config.comic_ids {
        ids.clone()
    } else {
        txn.query_all(sql("SELECT comic_id FROM comics WHERE library_id=? AND deleted_at IS NULL ORDER BY comic_id",[config.library_id.clone().into()])).await.map_err(|e|map_db_err(&e))?.into_iter().map(|r|r.try_get::<String>("","comic_id").map_err(|e|map_db_err(&e))).collect::<Result<Vec<_>,_>>()?
    };
    execute(
        &txn,
        "INSERT INTO publication_date_tasks(task_id,config,state) VALUES(?,?,'Pending')",
        vec![config.request_id.clone().into(), encode(&config)?.into()],
    )
    .await?;
    for id in ids {
        let snap = snapshot(&txn, &id, &config.library_id).await?;
        execute(&txn,"INSERT INTO publication_date_attempts(task_id,comic_id,attempt,snapshot) VALUES(?,?,1,?)",vec![config.request_id.clone().into(),id.into(),encode(&snap)?.into()]).await?;
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    recognition_report(&config.request_id).await
}
/// Read immutable attempt history and separate human decisions. Never resumes work.
/// # Errors
/// Returns an error when the report is absent or persistence cannot be read.
pub async fn recognition_report(task_id: &str) -> Result<RecognitionReport, HentaiError> {
    let db = connection()?;
    let task = db
        .query_one(sql(
            "SELECT config,state FROM publication_date_tasks WHERE task_id=?",
            [task_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::validation("Recognition report not found"))?;
    let config = decode(
        &task
            .try_get::<String>("", "config")
            .map_err(|e| map_db_err(&e))?,
    )?;
    let state = decode(&format!(
        "\"{}\"",
        task.try_get::<String>("", "state")
            .map_err(|e| map_db_err(&e))?
    ))?;
    let rows = db
        .query_all(sql(
            "SELECT * FROM publication_date_attempts WHERE task_id=? ORDER BY comic_id,attempt",
            [task_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?;
    let mut entries = Vec::new();
    for row in rows {
        let snap: RecognitionSnapshot = decode(
            &row.try_get::<String>("", "snapshot")
                .map_err(|e| map_db_err(&e))?,
        )?;
        let attempt = row
            .try_get::<i64>("", "attempt")
            .map_err(|e| map_db_err(&e))?;
        let result = row
            .try_get::<Option<String>>("", "result")
            .map_err(|e| map_db_err(&e))?
            .map(|r| decode::<RecognitionAttemptResult>(&r))
            .transpose()?;
        let decisions=db.query_all(sql("SELECT decision,outcome,error FROM publication_date_decisions WHERE task_id=? AND comic_id=? AND attempt=? ORDER BY rowid",[task_id.into(),snap.comic_id.clone().into(),attempt.into()])).await.map_err(|e|map_db_err(&e))?.into_iter().map(|r|Ok(RecognitionReceipt {decision:decode(&r.try_get::<String>("","decision").map_err(|e|map_db_err(&e))?)?,outcome:decode(&r.try_get::<String>("","outcome").map_err(|e|map_db_err(&e))?)?,error:r.try_get("","error").map_err(|e|map_db_err(&e))?})).collect::<Result<Vec<_>,HentaiError>>()?;
        let assessment = assess(&snap, result.as_ref());
        let outcome = decisions
            .last()
            .map_or_else(|| assessment.outcome.clone(), |r| r.outcome.clone());
        entries.push(RecognitionEntry {
            assessment,
            snapshot: snap,
            attempt,
            result,
            outcome,
            decisions,
        });
    }
    Ok(RecognitionReport {
        task_id: task_id.into(),
        config,
        state,
        entries,
    })
}
/// List saved reports without starting recognition or changing metadata.
/// # Errors
/// Returns persistence errors.
pub async fn list_recognition_reports() -> Result<Vec<RecognitionReport>, HentaiError> {
    let ids = connection()?
        .query_all(sql(
            "SELECT task_id FROM publication_date_tasks ORDER BY rowid DESC",
            [],
        ))
        .await
        .map_err(|e| map_db_err(&e))?
        .into_iter()
        .map(|r| r.try_get("", "task_id").map_err(|e| map_db_err(&e)))
        .collect::<Result<Vec<String>, _>>()?;
    let mut reports = Vec::with_capacity(ids.len());
    for id in ids {
        reports.push(recognition_report(&id).await?);
    }
    Ok(reports)
}
/// Stop scheduling and committing; completed observations and writes remain durable.
/// # Errors
/// Returns persistence errors.
pub async fn cancel_recognition_task(task_id: &str) -> Result<(), HentaiError> {
    if let Some(active) = ACTIVE.get() {
        if let Ok(active) = active.lock() {
            if let Some(cancel) = active.get(task_id) {
                cancel.store(true, Ordering::Release);
            }
        }
    }
    execute(&connection()?,"UPDATE publication_date_tasks SET cancelled=1,state='Cancelled' WHERE task_id=? AND state IN ('Pending','Running')",vec![task_id.into()]).await?;
    execute(&connection()?,"UPDATE publication_date_attempts SET queued=0 WHERE task_id=? AND result IS NULL AND EXISTS(SELECT 1 FROM publication_date_tasks WHERE task_id=? AND state='Cancelled')",vec![task_id.into(),task_id.into()]).await?;
    Ok(())
}
async fn cancelled(task_id: &str) -> Result<bool, HentaiError> {
    Ok(connection()?
        .query_one(sql(
            "SELECT cancelled FROM publication_date_tasks WHERE task_id=?",
            [task_id.into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?
        .ok_or_else(|| HentaiError::validation("Task unavailable"))?
        .try_get::<i64>("", "cancelled")
        .map_err(|e| map_db_err(&e))?
        != 0)
}
fn latest_entries(report: &RecognitionReport) -> Vec<&RecognitionEntry> {
    let mut seen = BTreeSet::new();
    report
        .entries
        .iter()
        .rev()
        .filter(|e| seen.insert(e.snapshot.comic_id.as_str()))
        .collect()
}
async fn collect_observations(
    task_id: &str,
    entry: &RecognitionEntry,
    count: usize,
    engine: &dyn OfflineOcr,
    provenance: &super::OcrProvenance,
    cancel: Arc<AtomicBool>,
) -> Result<(Vec<OcrObservation>, Vec<String>, String), HentaiError> {
    let mut observations = Vec::new();
    let mut errors = Vec::new();
    let mut source_revision = String::new();
    let path = entry.snapshot.path.clone();
    let kind = entry.snapshot.resource_type.clone();
    let n = count;
    let token = cancel.clone();
    let open = tokio::task::spawn_blocking(move || {
        LocalTailPages::open(&path, &kind, n, PageReadLimits::default(), &token)
    })
    .await
    .map_err(|e| HentaiError::validation(e.to_string()))?;
    match open {
        Err(e) => errors.push(e.to_string()),
        Ok(mut pages) => {
            source_revision = pages.source_revision().to_string();
            for _ in pages.page_ordinals() {
                if cancel.load(Ordering::Acquire) || cancelled(task_id).await? {
                    cancel_recognition_task(task_id).await?;
                    break;
                }
                let token = cancel.clone();
                let (returned, image) = tokio::task::spawn_blocking(move || {
                    let image = pages.read_next(&token);
                    (pages, image)
                })
                .await
                .map_err(|e| HentaiError::validation(e.to_string()))?;
                pages = returned;
                match image {
                    Err(e) => errors.push(e.to_string()),
                    Ok(None) => break,
                    Ok(Some(image)) => {
                        let identity = OcrRequestIdentity {
                            task_id: task_id.into(),
                            attempt_id: format!(
                                "{task_id}:{}:{}",
                                entry.snapshot.comic_id, entry.attempt
                            ),
                            comic_id: entry.snapshot.comic_id.clone(),
                            source_revision: source_revision.clone(),
                            page: image.page.clone(),
                            image_sha256: image.image_sha256.clone(),
                        };
                        let result = engine
                            .recognize(identity.clone(), image, cancel.clone())
                            .await;
                        if !result.matches_request(&identity) {
                            errors.push("Late or mismatched OCR result".into());
                            continue;
                        }
                        match result {
                            OcrPageResult::Recognized(observation)
                                if &observation.provenance == provenance =>
                            {
                                if let Err(error) = observation.validate() {
                                    errors.push(error.to_string());
                                } else {
                                    // Quality diagnostics remain attached to their immutable observation.
                                    observations.push(*observation);
                                }
                            }
                            OcrPageResult::Recognized(_) => {
                                errors.push("OCR backend/model changed during attempt".into());
                            }
                            OcrPageResult::Failed { detail, .. } => errors.push(detail),
                            OcrPageResult::Cancelled { .. } => {
                                cancel_recognition_task(task_id).await?;
                                break;
                            }
                        }
                    }
                }
            }
            let token = cancel.clone();
            if let Err(e) = tokio::task::spawn_blocking(move || pages.revalidate(&token))
                .await
                .map_err(|e| HentaiError::validation(e.to_string()))?
            {
                errors.push(e.to_string());
            }
        }
    }

    Ok((observations, errors, source_revision))
}
fn classify_attempt(
    entry: &RecognitionEntry,
    observations: &[OcrObservation],
    extraction: &super::dates::DateExtraction,
    errors: &[String],
) -> RecognitionOutcome {
    candidate_outcome(&entry.snapshot, observations, extraction, errors)
}

fn attempt_result(
    provenance: super::OcrProvenance,
    observations: Vec<OcrObservation>,
    errors: Vec<String>,
    source_revision: String,
    extraction: super::dates::DateExtraction,
    outcome: RecognitionOutcome,
) -> RecognitionAttemptResult {
    RecognitionAttemptResult {
        classification_version: 2,
        provenance,
        rule_version: super::dates::RULE_VERSION.into(),
        observations,
        errors,
        source_revision,
        extraction,
        outcome,
    }
}
async fn automatically_apply(
    task_id: &str,
    report: &RecognitionReport,
    entry: &RecognitionEntry,
    result: &RecognitionAttemptResult,
    changed: u64,
) -> Result<(), HentaiError> {
    if changed == 1
        && !report.config.require_confirmation
        && assess(&entry.snapshot, Some(result)).auto_apply_eligible
        && !entry.snapshot.date_locked
    {
        if let Some(index) = result
            .extraction
            .candidates
            .iter()
            .position(|c| c.timestamp_ms == result.extraction.automatic_date)
        {
            let decision = RecognitionDecision {
                decision_id: format!(
                    "auto:{task_id}:{}:{}",
                    entry.snapshot.comic_id, entry.attempt
                ),
                task_id: task_id.into(),
                comic_id: entry.snapshot.comic_id.clone(),
                attempt: entry.attempt,
                action: RecognitionReviewAction::Accept {
                    candidate_index: index,
                },
                allow_overwrite: false,
            };
            // An individual apply failure must not discard the remaining captured targets.
            // The durable prediction remains available for explicit manual retry.
            if let Err(error) = review_entry(
                decision.clone(),
                if latest_entries(report).len() > 1 {
                    ApplyMode::AutomaticBatch
                } else {
                    ApplyMode::AutomaticSingle
                },
            )
            .await
            {
                tracing::warn!(%error,"Automatic recognition apply failed; evidence retained for review");
                record_receipt(
                    &connection()?,
                    decision,
                    RecognitionOutcome::Failed,
                    Some(error.to_string()),
                )
                .await?;
            }
        }
    }
    Ok(())
}
/// Drive one bounded serial task with a replaceable offline recognizer.
/// OCR and file work never span a database write transaction or Library write lock.
/// # Errors
/// Rejects a non-ready engine; individual Resource/recognition failures remain in the report.
pub async fn run_recognition_task(
    task_id: &str,
    engine: &dyn OfflineOcr,
    cancel: Arc<AtomicBool>,
) -> Result<RecognitionReport, HentaiError> {
    let OcrAvailability::Ready(provenance) = engine.availability().await else {
        return Err(HentaiError::validation("OCR models are not ready"));
    };
    let report = recognition_report(task_id).await?;
    if execute(&connection()?,"UPDATE publication_date_tasks SET state='Running' WHERE task_id=? AND state='Pending' AND cancelled=0",vec![task_id.into()]).await?==0 {return Ok(report);}
    ACTIVE
        .get_or_init(|| Mutex::new(HashMap::new()))
        .lock()
        .map_err(|_| HentaiError::validation("Recognition cancellation registry unavailable"))?
        .insert(task_id.into(), cancel.clone());
    let _active = ActiveRun(task_id.into());
    // Read attempts after claiming the run, so an explicit retry racing the claim cannot
    // leave the worker processing an obsolete pre-claim attempt list.
    let report = recognition_report(task_id).await?;
    let queued=connection()?.query_all(sql("SELECT comic_id,attempt FROM publication_date_attempts WHERE task_id=? AND queued=1 AND result IS NULL",[task_id.into()])).await.map_err(|e|map_db_err(&e))?.into_iter().map(|r|Ok((r.try_get::<String>("","comic_id").map_err(|e|map_db_err(&e))?,r.try_get::<i64>("","attempt").map_err(|e|map_db_err(&e))?))).collect::<Result<BTreeSet<_>,HentaiError>>()?;
    for entry in latest_entries(&report)
        .into_iter()
        .filter(|entry| queued.contains(&(entry.snapshot.comic_id.clone(), entry.attempt)))
    {
        if cancel.load(Ordering::Acquire) || cancelled(task_id).await? {
            cancel_recognition_task(task_id).await?;
            break;
        }
        if entry.result.is_some() {
            continue;
        }
        let (observations, errors, source_revision) = collect_observations(
            task_id,
            entry,
            report.config.trailing_pages,
            engine,
            &provenance,
            cancel.clone(),
        )
        .await?;
        if cancel.load(Ordering::Acquire) || cancelled(task_id).await? {
            cancel_recognition_task(task_id).await?;
            break;
        }
        let extraction = super::dates::extract_publication_dates(&observations);
        let outcome = classify_attempt(entry, &observations, &extraction, &errors);
        let result = attempt_result(
            provenance.clone(),
            observations,
            errors,
            source_revision,
            extraction,
            outcome,
        );
        let changed=execute(&connection()?,"UPDATE publication_date_attempts SET result=? WHERE task_id=? AND comic_id=? AND attempt=? AND result IS NULL AND attempt=(SELECT MAX(attempt) FROM publication_date_attempts WHERE task_id=? AND comic_id=?) AND EXISTS(SELECT 1 FROM publication_date_tasks WHERE task_id=? AND state='Running' AND cancelled=0)",vec![encode(&result)?.into(),task_id.into(),entry.snapshot.comic_id.clone().into(),entry.attempt.into(),task_id.into(),entry.snapshot.comic_id.clone().into(),task_id.into()]).await?;
        automatically_apply(task_id, &report, entry, &result, changed).await?;
    }
    execute(
        &connection()?,
        "UPDATE publication_date_tasks SET state='Complete' WHERE task_id=? AND state='Running'",
        vec![task_id.into()],
    )
    .await?;
    recognition_report(task_id).await
}
/// Explicitly retry only failed/unfinished latest attempts; old evidence remains immutable.
/// # Errors
/// Rejects active tasks and invalid IDs.
pub async fn retry_recognition_entries(
    task_id: &str,
    comic_ids: Vec<String>,
) -> Result<RecognitionReport, HentaiError> {
    if comic_ids.is_empty() {
        return Err(HentaiError::validation(
            "Select unfinished or failed entries to retry",
        ));
    }
    let report = recognition_report(task_id).await?;
    if report.state == RecognitionTaskState::Running || active_task(task_id) {
        return Err(HentaiError::validation(
            "Cancel the running task before retrying",
        ));
    }
    let requested = comic_ids.into_iter().collect::<BTreeSet<_>>();
    let db = connection()?;
    let txn = db.begin().await.map_err(|e| map_db_err(&e))?;
    if execute(&txn,"UPDATE publication_date_tasks SET state='Pending',cancelled=0 WHERE task_id=? AND state<>'Running'",vec![task_id.into()]).await?==0 {
        return Err(HentaiError::validation("Task started before retry could claim it"));
    }
    for id in requested {
        let entry = latest_entries(&report)
            .into_iter()
            .find(|e| e.snapshot.comic_id == id)
            .ok_or_else(|| HentaiError::validation("Comic does not belong to this report"))?;
        if !matches!(
            entry.outcome,
            RecognitionOutcome::Failed | RecognitionOutcome::Unfinished | RecognitionOutcome::Stale
        ) && !matches!(
            entry.assessment.execution,
            RecognitionExecution::Partial | RecognitionExecution::Failed
        ) {
            return Err(HentaiError::validation(
                "Only failed, stale or unfinished entries may be retried",
            ));
        }
        let snap = snapshot(&txn, &id, &report.config.library_id).await?;
        execute(&txn,"INSERT INTO publication_date_attempts(task_id,comic_id,attempt,snapshot) VALUES(?,?,?,?)",vec![task_id.into(),id.into(),(entry.attempt+1).into(),encode(&snap)?.into()]).await?;
    }
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    recognition_report(task_id).await
}
async fn existing_receipt(
    db: &impl ConnectionTrait,
    decision: &RecognitionDecision,
) -> Result<Option<RecognitionReceipt>, HentaiError> {
    let Some(row) = db
        .query_one(sql(
            "SELECT decision,outcome,error FROM publication_date_decisions WHERE decision_id=?",
            [decision.decision_id.clone().into()],
        ))
        .await
        .map_err(|e| map_db_err(&e))?
    else {
        return Ok(None);
    };
    let recorded: RecognitionDecision = decode(
        &row.try_get::<String>("", "decision")
            .map_err(|e| map_db_err(&e))?,
    )?;
    if recorded != *decision {
        return Err(HentaiError::validation(
            "Decision identity was already used for different evidence or action",
        ));
    }
    Ok(Some(RecognitionReceipt {
        decision: recorded,
        outcome: decode(
            &row.try_get::<String>("", "outcome")
                .map_err(|e| map_db_err(&e))?,
        )?,
        error: row.try_get("", "error").map_err(|e| map_db_err(&e))?,
    }))
}
async fn record_receipt(
    db: &impl ConnectionTrait,
    decision: RecognitionDecision,
    outcome: RecognitionOutcome,
    error: Option<String>,
) -> Result<RecognitionReceipt, HentaiError> {
    execute(db,"INSERT INTO publication_date_decisions(decision_id,task_id,comic_id,attempt,decision,outcome,error) VALUES(?,?,?,?,?,?,?)",vec![decision.decision_id.clone().into(),decision.task_id.clone().into(),decision.comic_id.clone().into(),decision.attempt.into(),encode(&decision)?.into(),encode(&outcome)?.into(),error.clone().into()]).await?;
    Ok(RecognitionReceipt {
        decision,
        outcome,
        error,
    })
}
async fn source_matches(entry: &RecognitionEntry, count: usize) -> bool {
    let Some(result) = &entry.result else {
        return false;
    };
    let path = entry.snapshot.path.clone();
    let kind = entry.snapshot.resource_type.clone();
    let result = result.clone();
    tokio::task::spawn_blocking(move || {
        let token = AtomicBool::new(false);
        let mut pages =
            LocalTailPages::open(&path, &kind, count, PageReadLimits::default(), &token)?;
        if pages.source_revision() != result.source_revision {
            return Ok::<_, HentaiError>(false);
        }
        let mut matched = 0;
        for _ in pages.page_ordinals() {
            let Some(image) = pages.read_next(&token)? else {
                break;
            };
            for obs in &result.observations {
                if obs.identity.page == image.page {
                    if obs.identity.image_sha256 != image.image_sha256 {
                        return Ok(false);
                    }
                    matched += 1;
                }
            }
        }
        pages.revalidate(&token)?;
        Ok(matched == result.observations.len())
    })
    .await
    .ok()
    .and_then(Result::ok)
    .unwrap_or(false)
}
/// Reopen an original evidence Page only when its Resource revision and image digest match.
/// Uses an independent Resource handle and never opens or mutates a Read session.
/// # Errors
/// Reports unavailable/changed source, missing observations and Resource errors explicitly.
pub async fn load_recognition_evidence(
    task_id: &str,
    comic_id: &str,
    attempt: i64,
    page_ordinal: usize,
) -> Result<crate::resource::ResourcePageImage, HentaiError> {
    let report = recognition_report(task_id).await?;
    let entry = report
        .entries
        .iter()
        .find(|e| e.snapshot.comic_id == comic_id && e.attempt == attempt)
        .ok_or_else(|| HentaiError::validation("Evidence attempt is unavailable"))?;
    let current = snapshot(&connection()?, comic_id, &entry.snapshot.library_id).await?;
    if current.path != entry.snapshot.path || current.resource_type != entry.snapshot.resource_type
    {
        return Err(HentaiError::validation(
            "Evidence Comic identity has changed",
        ));
    }
    let result = entry
        .result
        .as_ref()
        .ok_or_else(|| HentaiError::validation("Evidence attempt is unfinished"))?;
    let observation = result
        .observations
        .iter()
        .find(|o| o.identity.page.ordinal == page_ordinal)
        .ok_or_else(|| HentaiError::validation("Page has no retained OCR observation"))?
        .clone();
    let path = entry.snapshot.path.clone();
    let kind = entry.snapshot.resource_type.clone();
    let count = report.config.trailing_pages;
    tokio::task::spawn_blocking(move || {
        let cancel = AtomicBool::new(false);
        let mut pages =
            LocalTailPages::open(&path, &kind, count, PageReadLimits::default(), &cancel)?;
        if pages.source_revision() != observation.identity.source_revision {
            return Err(HentaiError::validation("Evidence source has changed"));
        }
        while let Some(image) = pages.read_next(&cancel)? {
            if image.page.ordinal == page_ordinal {
                if image.page != observation.identity.page
                    || image.image_sha256 != observation.identity.image_sha256
                {
                    return Err(HentaiError::validation("Evidence Page has changed"));
                }
                pages.revalidate(&cancel)?;
                return Ok(image);
            }
        }
        Err(HentaiError::validation("Evidence Page is unavailable"))
    })
    .await
    .map_err(|e| HentaiError::validation(e.to_string()))?
}
/// Apply or reject exactly the evidence revision reviewed by the caller.
/// Receipt, metadata and ordinary embedding intent commit in one SQLite transaction.
/// Source validation precedes SQLite and cannot be atomic with filesystem changes.
/// # Errors
/// Rejects missing evidence, invalid corrections, duplicate identities with changed payload,
/// and overwrites without explicit per-entry permission.
pub async fn review_recognition_entry(
    decision: RecognitionDecision,
) -> Result<RecognitionReceipt, HentaiError> {
    review_entry(decision, ApplyMode::ManualSingle).await
}
fn reviewed_date(
    decision: &RecognitionDecision,
    entry: &RecognitionEntry,
    result: &RecognitionAttemptResult,
) -> Result<Option<i64>, HentaiError> {
    let date = match &decision.action {
        RecognitionReviewAction::Reject => None,
        RecognitionReviewAction::Correct { date } => Some(super::dates::validate_date(date)?),
        RecognitionReviewAction::Accept { candidate_index } => Some(
            result
                .extraction
                .candidates
                .get(*candidate_index)
                .and_then(|c| c.timestamp_ms)
                .ok_or_else(|| {
                    HentaiError::validation("Choose a complete representable date or correct it")
                })?,
        ),
    };
    if date.is_some()
        && (entry.snapshot.published_at.is_some() || entry.snapshot.date_locked)
        && !decision.allow_overwrite
    {
        // Equal canonical dates are safe no-ops, including locked existing dates.
        if entry
            .snapshot
            .published_at
            .and_then(super::dates::timestamp_date)
            != date.and_then(super::dates::timestamp_date)
        {
            return Err(HentaiError::validation(
                "Existing or locked dates require per-entry overwrite permission",
            ));
        }
    }
    Ok(date)
}
async fn review_entry(
    decision: RecognitionDecision,
    mode: ApplyMode,
) -> Result<RecognitionReceipt, HentaiError> {
    if decision.decision_id.trim().is_empty() {
        return Err(HentaiError::validation("Decision identity is required"));
    }
    let db = connection()?;
    if let Some(receipt) = existing_receipt(&db, &decision).await? {
        return Ok(receipt);
    }
    let report = recognition_report(&decision.task_id).await?;
    let entry = report
        .entries
        .iter()
        .find(|e| e.snapshot.comic_id == decision.comic_id && e.attempt == decision.attempt)
        .ok_or_else(|| HentaiError::validation("Reviewed attempt is unavailable"))?;
    let latest = latest_entries(&report)
        .into_iter()
        .find(|e| e.snapshot.comic_id == decision.comic_id)
        .is_some_and(|e| e.attempt == decision.attempt);
    let result = entry
        .result
        .as_ref()
        .ok_or_else(|| HentaiError::validation("Attempt has not completed"))?;
    let date = reviewed_date(&decision, entry, result)?;
    let source_valid = if date.is_some() {
        source_matches(entry, report.config.trailing_pages).await
    } else {
        true
    };
    if mode.automatic() && runtime_cancelled(&decision.task_id) {
        cancel_recognition_task(&decision.task_id).await?;
    }
    // Expensive source verification above must finish before entering the Library write seam.
    let _guard = if mode.cross_comic() {
        Some(crate::library_write::LibraryWriteGuard::try_acquire()?)
    } else {
        None
    };
    let txn = begin_recognition_write().await?;
    if let Some(receipt) = existing_receipt(&txn, &decision).await? {
        txn.commit().await.map_err(|e| map_db_err(&e))?;
        return Ok(receipt);
    }
    let current_attempt=txn.query_one(sql("SELECT MAX(attempt) AS latest FROM publication_date_attempts WHERE task_id=? AND comic_id=?",[decision.task_id.clone().into(),decision.comic_id.clone().into()])).await.map_err(|e|map_db_err(&e))?.and_then(|r|r.try_get::<i64>("","latest").ok());
    let mut outcome = if !latest || current_attempt != Some(decision.attempt) || !source_valid {
        RecognitionOutcome::Stale
    } else if date.is_none() {
        RecognitionOutcome::Rejected
    } else {
        RecognitionOutcome::Applied
    };
    if outcome == RecognitionOutcome::Applied {
        let s = &entry.snapshot;
        let rows=execute(&txn,"UPDATE comic_meta SET published_at=published_at WHERE comic_id=? AND published_at IS ? AND published_at_locked=? AND EXISTS(SELECT 1 FROM comics c JOIN libraries l USING(library_id) JOIN publication_date_versions v USING(comic_id) WHERE c.comic_id=comic_meta.comic_id AND c.library_id=? AND c.path=? AND c.resource_type=? AND c.deleted_at IS NULL AND c.last_updated_at=? AND v.version=? AND l.kind='local' AND l.catalog_kind='comic') AND EXISTS(SELECT 1 FROM publication_date_tasks WHERE task_id=? AND (?=0 OR cancelled=0))",vec![s.comic_id.clone().into(),s.published_at.into(),s.date_locked.into(),s.library_id.clone().into(),s.path.clone().into(),s.resource_type.clone().into(),s.updated_at.into(),s.metadata_version.into(),decision.task_id.clone().into(),mode.automatic().into()]).await?;
        if rows == 0 {
            outcome = RecognitionOutcome::Stale;
        } else if s.published_at.and_then(super::dates::timestamp_date)
            == date.and_then(super::dates::timestamp_date)
        {
            outcome = RecognitionOutcome::Consistent;
        } else {
            crate::comic::write::update_comic_user_meta_in(
                &txn,
                &s.comic_id,
                crate::UpdateComicUserMetaDto {
                    published_at: date,
                    ..Default::default()
                },
            )
            .await?;
        }
    }
    let changed = outcome == RecognitionOutcome::Applied;
    let receipt = record_receipt(&txn, decision, outcome, None).await?;
    txn.commit().await.map_err(|e| map_db_err(&e))?;
    if changed {
        crate::revision::notify_committed();
    }
    Ok(receipt)
}
/// Cross-Comic apply uses the existing fail-fast Library write seam and one transaction per entry.
/// # Errors
/// Returns Library busy initially; individual command failures retain prior committed receipts.
pub async fn review_recognition_entries(
    decisions: Vec<RecognitionDecision>,
) -> Result<RecognitionApplyBatch, HentaiError> {
    let single = if let [decision] = decisions.as_slice() {
        latest_entries(&recognition_report(&decision.task_id).await?).len() == 1
    } else {
        false
    };
    // Fail fast before any expensive reads; reacquire only for each short metadata commit.
    if !single {
        drop(crate::library_write::LibraryWriteGuard::try_acquire()?);
    }
    let mut batch = RecognitionApplyBatch {
        receipts: Vec::new(),
        failures: Vec::new(),
    };
    for decision in decisions {
        let id = decision.decision_id.clone();
        let comic_id = decision.comic_id.clone();
        match review_entry(
            decision,
            if single {
                ApplyMode::ManualSingle
            } else {
                ApplyMode::ManualBatch
            },
        )
        .await
        {
            Ok(receipt) => batch.receipts.push(receipt),
            Err(error) => batch.failures.push(RecognitionApplyFailure {
                decision_id: id,
                comic_id,
                error: error.to_string(),
            }),
        }
    }
    Ok(batch)
}
