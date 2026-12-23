#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]
mod common;
use hentai_core::publication_date_recognition::*;
use hentai_core::{connection, create_local_library, init_db_at_path};
use sea_orm::{ConnectionTrait, DatabaseBackend, Statement};
use std::collections::HashMap;
use std::sync::{
    atomic::{AtomicBool, Ordering},
    Arc, Mutex,
};

fn provenance() -> OcrProvenance {
    OcrProvenance {
        backend: "deterministic-test".into(),
        backend_version: "1".into(),
        model: None,
        model_version: None,
        model_sha256: None,
    }
}
struct Engine {
    texts: HashMap<String, String>,
    seen: Mutex<Vec<(String, usize)>>,
    cancel_after: usize,
    late: bool,
    warning: bool,
}
impl Engine {
    fn new(text: &str) -> Self {
        Self {
            texts: HashMap::from([("*".into(), text.into())]),
            seen: Mutex::new(Vec::new()),
            cancel_after: usize::MAX,
            late: false,
            warning: false,
        }
    }
}
#[async_trait::async_trait]
impl OfflineOcr for Engine {
    async fn availability(&self) -> OcrAvailability {
        OcrAvailability::Ready(provenance())
    }
    async fn recognize(
        &self,
        mut identity: OcrRequestIdentity,
        image: hentai_core::resource::ResourcePageImage,
        cancel: Arc<AtomicBool>,
    ) -> OcrPageResult {
        let count = {
            let mut seen = self.seen.lock().unwrap();
            seen.push((identity.comic_id.clone(), identity.page.ordinal));
            seen.len()
        };
        if count >= self.cancel_after {
            cancel.store(true, Ordering::Release);
        }
        if self.late {
            identity.attempt_id = "previous-attempt".into();
        }
        OcrPageResult::Recognized(
            OcrObservation {
                quality_warnings: if self.warning {
                    vec!["Uncertain artwork region".into()]
                } else {
                    Vec::new()
                },
                raw_text: self
                    .texts
                    .get(&identity.comic_id)
                    .or_else(|| self.texts.get("*"))
                    .cloned(),
                identity,
                provenance: provenance(),
                blocks: Vec::new(),
                input_width: image.width,
                input_height: image.height,
                input_to_page: OcrImageTransform {
                    a: 1.,
                    b: 0.,
                    c: 0.,
                    d: 1.,
                    tx: 0.,
                    ty: 0.,
                },
            }
            .into(),
        )
    }
}
async fn fixture(root: &std::path::Path, ids: &[&str], pages: usize) -> RecognitionTaskConfig {
    init_db_at_path(root.join("report.sqlite")).await.unwrap();
    let library = create_local_library(&root.join("library").to_string_lossy(), None)
        .await
        .unwrap();
    let db = connection().unwrap();
    for id in ids {
        let path = root.join("library").join(id);
        std::fs::create_dir_all(&path).unwrap();
        for index in 0..pages {
            image::RgbImage::new(8, 8)
                .save(path.join(format!("{index:03}.png")))
                .unwrap();
        }
        db.execute(Statement::from_sql_and_values(DatabaseBackend::Sqlite,
            "INSERT INTO comics(comic_id,path,resource_type,resource_size,created_at,last_updated_at,library_id) VALUES (?,?,'dir',0,1,1,?)",[(*id).into(),path.to_string_lossy().into_owned().into(),library.library_id.clone().into()])).await.unwrap();
        db.execute(Statement::from_sql_and_values(DatabaseBackend::Sqlite,"INSERT INTO comic_meta(comic_id,title,content_rating,page_count) VALUES (?,?,'unknown',?)",[(*id).into(),(*id).into(),i32::try_from(pages).unwrap().into()])).await.unwrap();
    }
    RecognitionTaskConfig::new("request".into(), library.library_id, None)
}
fn accept(report: &RecognitionReport, id: &str, key: &str) -> RecognitionDecision {
    let entry = report
        .entries
        .iter()
        .rev()
        .find(|e| e.snapshot.comic_id == id)
        .unwrap();
    RecognitionDecision {
        decision_id: key.into(),
        task_id: report.task_id.clone(),
        comic_id: id.into(),
        attempt: entry.attempt,
        action: RecognitionReviewAction::Accept { candidate_index: 0 },
        allow_overwrite: false,
    }
}

#[test]
#[allow(clippy::too_many_lines)]
fn reviewed_ocr_dates_embed_in_zip_cbz_and_epub_without_changing_pages() {
    common::with_global_db(|| {
        use hentai_core::resource_metadata::{process_next, set_enabled, status_for_comic};
        use std::io::{Read, Write};
        let root = tempfile::tempdir().unwrap().keep();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            let ids = ["zip", "cbz", "epub2", "epub3"];
            let config = fixture(&root, &ids, 1).await;
            let mut paths = Vec::new();
            for id in ids {
                let extension = if id.starts_with("epub") { "epub" } else { id };
                let path = root.join("library").join(format!("{id}.{extension}"));
                let mut writer = zip::ZipWriter::new(std::fs::File::create(&path).unwrap());
                let options = zip::write::SimpleFileOptions::default()
                    .compression_method(zip::CompressionMethod::Stored);
                if extension == "epub" {
                    let version = if id == "epub2" { "2.0" } else { "3.0" };
                    for (member, text) in [
                        ("mimetype", "application/epub+zip".to_owned()),
                        ("META-INF/container.xml", "<container><rootfiles><rootfile full-path='book.opf'/></rootfiles></container>".to_owned()),
                        ("book.opf", format!("<package xmlns='http://www.idpf.org/2007/opf' version='{version}' unique-identifier='uid'><metadata xmlns:dc='http://purl.org/dc/elements/1.1/'><dc:identifier id='uid'>preserved-id</dc:identifier><dc:title>Synthetic</dc:title><dc:language>en</dc:language></metadata><manifest><item id='page' href='001.png' media-type='image/png'/></manifest><spine><itemref idref='page'/></spine></package>")),
                    ] {
                        writer.start_file(member, options).unwrap();
                        writer.write_all(text.as_bytes()).unwrap();
                    }
                }
                let image = std::fs::read(root.join("library").join(id).join("000.png")).unwrap();
                writer.start_file("001.png", options).unwrap();
                writer.write_all(&image).unwrap();
                writer.start_file("preserved.txt", options).unwrap();
                writer.write_all(b"unrelated original member").unwrap();
                writer.finish().unwrap();
                connection().unwrap().execute(Statement::from_sql_and_values(DatabaseBackend::Sqlite,
                    "UPDATE comics SET path=?,resource_type=? WHERE comic_id=?",
                    [path.to_string_lossy().into_owned().into(), extension.into(), id.into()])).await.unwrap();
                paths.push((id, path, image));
            }
            set_enabled(&config.library_id, true).await.unwrap();
            for _ in &paths { assert!(process_next().await.unwrap()); }
            assert!(!process_next().await.unwrap());
            let originals: Vec<_> = paths.iter().map(|(_, path, _)| std::fs::read(path).unwrap()).collect();
            start_recognition_task(config).await.unwrap();
            let report = run_recognition_task("request", &Engine::new("First published: 2024-02-29"),
                Arc::new(AtomicBool::new(false))).await.unwrap();
            assert_eq!(report.entries.len(), 4);
            for (index, (id, path, image)) in paths.iter().enumerate() {
                assert_eq!(std::fs::read(path).unwrap(), originals[index], "report must not write source");
                let before = status_for_comic(id).await.unwrap().unwrap();
                let command = accept(&report, id, &format!("accept-{id}"));
                assert_eq!(review_recognition_entry(command.clone()).await.unwrap().outcome, RecognitionOutcome::Applied);
                let pending = status_for_comic(id).await.unwrap().unwrap();
                assert_eq!(pending.state, "pending");
                assert_eq!(pending.revision, before.revision + 1);
                assert!(process_next().await.unwrap());
                assert!(!process_next().await.unwrap());
                let completed = status_for_comic(id).await.unwrap().unwrap();
                assert_eq!(completed.state, "completed", "{:?}", completed.error);
                assert_eq!(completed.applied_revision, pending.revision);
                let parsed = hentai_core::resource::parse_file(path).unwrap().unwrap();
                assert_eq!(hentai_core::resource::parsed_to_comic(&parsed).published_at, Some(1_709_164_800_000));
                let comic = hentai_core::find_comic_by_id(id).await.unwrap().unwrap();
                assert_eq!(comic.published_at, Some(1_709_164_800_000));
                assert!(comic.locks.published_at);
                let embedded = std::fs::read(path).unwrap();
                let mut archive = zip::ZipArchive::new(std::io::Cursor::new(&embedded)).unwrap();
                let mut actual_image = Vec::new();
                archive.by_name("001.png").unwrap().read_to_end(&mut actual_image).unwrap();
                assert_eq!(&actual_image, image);
                let mut original = String::new();
                archive.by_name("preserved.txt").unwrap().read_to_string(&mut original).unwrap();
                assert_eq!(original, "unrelated original member");
                assert_eq!(review_recognition_entry(command).await.unwrap().outcome, RecognitionOutcome::Applied);
                assert_eq!(status_for_comic(id).await.unwrap().unwrap(), completed);
                assert!(!process_next().await.unwrap());
                assert_eq!(std::fs::read(path).unwrap(), embedded, "replay must not rewrite archive");
            }
        });
    });
}

#[test]
fn start_freezes_targets_deduplicates_and_defaults_to_report_only() {
    common::with_global_db(|| {
        let temp = tempfile::tempdir().unwrap().keep();
        let runtime = tokio::runtime::Runtime::new().unwrap();
        runtime.block_on(async {
            init_db_at_path(temp.join("report.sqlite")).await.unwrap();
            let library = create_local_library(&temp.to_string_lossy(), None).await.unwrap();
            let db = connection().unwrap();
            db.execute(Statement::from_sql_and_values(DatabaseBackend::Sqlite,
                "INSERT INTO comics(comic_id,path,resource_type,resource_size,created_at,last_updated_at,library_id) VALUES ('one',?,'dir',0,1,1,?)", [temp.to_string_lossy().into_owned().into(),library.library_id.clone().into()])).await.unwrap();
            db.execute_unprepared("INSERT INTO comic_meta(comic_id,title,content_rating,page_count) VALUES ('one','One','unknown',1)").await.unwrap();
            let config = RecognitionTaskConfig::new("request-1".into(),library.library_id,Some(vec!["one".into(),"one".into()]));
            let report = start_recognition_task(config.clone()).await.unwrap();
            assert!(report.config.require_confirmation);
            assert_eq!(report.entries.len(),1);
            assert_eq!(report.entries[0].outcome,RecognitionOutcome::Unfinished);
            assert_eq!(start_recognition_task(config).await.unwrap().task_id,report.task_id);
            assert!(hentai_core::find_comic_by_id("one").await.unwrap().unwrap().published_at.is_none());
        });
    });
}

struct HeldRecognition {
    engine: Engine,
    entered: tokio::sync::Notify,
    release: tokio::sync::Notify,
}

async fn sync_ocr_test_library(library_id: &str) {
    hentai_core::sync_library(
        hentai_core::create_sync_handle(),
        hentai_core::SyncScanMode::Full,
        false,
        Some(library_id),
        vec![],
        |_| {},
    )
    .await
    .unwrap();
}

#[async_trait::async_trait]
impl OfflineOcr for HeldRecognition {
    async fn availability(&self) -> OcrAvailability {
        self.engine.availability().await
    }

    async fn recognize(
        &self,
        identity: OcrRequestIdentity,
        image: hentai_core::resource::ResourcePageImage,
        cancel: Arc<AtomicBool>,
    ) -> OcrPageResult {
        self.entered.notify_one();
        self.release.notified().await;
        self.engine.recognize(identity, image, cancel).await
    }
}

#[test]
fn task_capture_waits_for_an_existing_sqlite_writer_before_reading_snapshot() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            let config = fixture(&root, &["one"], 1).await;
            let database = root.join("report.sqlite");
            let (held_sender, held_receiver) = tokio::sync::oneshot::channel();
            let (release_sender, release_receiver) = std::sync::mpsc::channel();
            let writer = tokio::task::spawn_blocking(move || {
                let connection = rusqlite::Connection::open(database).unwrap();
                connection.execute_batch("BEGIN IMMEDIATE").unwrap();
                held_sender.send(()).unwrap();
                release_receiver
                    .recv_timeout(std::time::Duration::from_secs(10))
                    .unwrap();
                connection.execute_batch("COMMIT").unwrap();
            });
            held_receiver.await.unwrap();
            let mut start = tokio::spawn(start_recognition_task(config));
            // A RESERVED writer still permits reads. A deferred read-first
            // capture therefore fails its later upgrade instead of waiting.
            let early =
                tokio::time::timeout(std::time::Duration::from_millis(200), &mut start).await;
            release_sender.send(()).unwrap();
            writer.await.unwrap();
            let waited = early.is_err();
            let captured = match early {
                Ok(result) => result.unwrap().unwrap(),
                Err(_) => start.await.unwrap().unwrap(),
            };
            assert!(
                waited,
                "Task capture must reserve the writer before snapshot reads"
            );
            assert_eq!(captured.state, RecognitionTaskState::Pending);
            assert_eq!(captured.entries.len(), 1);
            assert_eq!(captured.entries[0].snapshot.comic_id, "one");
            assert_eq!(
                recognition_report("request").await.unwrap().entries.len(),
                1
            );
            let comic = hentai_core::find_comic_by_id("one").await.unwrap().unwrap();
            assert!(comic.published_at.is_none());
            assert!(!comic.locks.published_at);
        });
    });
}

#[test]
fn conditional_review_waits_for_an_existing_sqlite_writer_without_losing_receipt() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            let config = fixture(&root, &["one"], 1).await;
            start_recognition_task(config).await.unwrap();
            let report = run_recognition_task(
                "request",
                &Engine::new("First published: 2024-02-29"),
                Arc::new(AtomicBool::new(false)),
            )
            .await
            .unwrap();
            let command = accept(&report, "one", "reserved-writer-review");
            let database = root.join("report.sqlite");
            let (held_sender, held_receiver) = tokio::sync::oneshot::channel();
            let (release_sender, release_receiver) = std::sync::mpsc::channel();
            let writer = tokio::task::spawn_blocking(move || {
                let connection = rusqlite::Connection::open(database).unwrap();
                connection.execute_batch("BEGIN IMMEDIATE").unwrap();
                held_sender.send(()).unwrap();
                release_receiver
                    .recv_timeout(std::time::Duration::from_secs(10))
                    .unwrap();
                connection.execute_batch("COMMIT").unwrap();
            });
            held_receiver.await.unwrap();
            let mut review = tokio::spawn(review_recognition_entry(command.clone()));
            let early =
                tokio::time::timeout(std::time::Duration::from_millis(200), &mut review).await;
            release_sender.send(()).unwrap();
            writer.await.unwrap();
            let waited = early.is_err();
            let receipt = match early {
                Ok(result) => result.unwrap().unwrap(),
                Err(_) => review.await.unwrap().unwrap(),
            };
            assert!(
                waited,
                "Conditional review must acquire the writer before reading its commit snapshot"
            );
            assert_eq!(receipt.outcome, RecognitionOutcome::Applied);
            let comic = hentai_core::find_comic_by_id("one").await.unwrap().unwrap();
            assert_eq!(comic.published_at, Some(1_709_164_800_000));
            assert!(comic.locks.published_at);
            assert_eq!(
                review_recognition_entry(command).await.unwrap().outcome,
                RecognitionOutcome::Applied
            );
            assert_eq!(
                recognition_report("request").await.unwrap().entries[0]
                    .decisions
                    .len(),
                1
            );
        });
    });
}

#[test]
fn whole_library_task_excludes_comic_imported_while_ocr_is_running() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            init_db_at_path(root.join("report.sqlite")).await.unwrap();
            let library_root = root.join("library");
            let original = library_root.join("original");
            std::fs::create_dir_all(&original).unwrap();
            image::RgbImage::new(8, 8)
                .save(original.join("001.png"))
                .unwrap();
            let library = create_local_library(&library_root.to_string_lossy(), None)
                .await
                .unwrap();
            sync_ocr_test_library(&library.library_id).await;
            let original_id = hentai_core::resource::comic_id_for_path(&original.to_string_lossy());
            let config = RecognitionTaskConfig::new(
                "frozen-import".into(),
                library.library_id.clone(),
                None,
            );
            let captured = start_recognition_task(config).await.unwrap();
            assert_eq!(captured.entries.len(), 1);
            assert_eq!(captured.entries[0].snapshot.comic_id, original_id);
            let engine = Arc::new(HeldRecognition {
                engine: Engine::new("First published: 2024-02-29"),
                entered: tokio::sync::Notify::new(),
                release: tokio::sync::Notify::new(),
            });
            let running_engine = engine.clone();
            let run = tokio::spawn(async move {
                run_recognition_task(
                    "frozen-import",
                    running_engine.as_ref(),
                    Arc::new(AtomicBool::new(false)),
                )
                .await
            });
            tokio::time::timeout(
                std::time::Duration::from_secs(10),
                engine.entered.notified(),
            )
            .await
            .unwrap();
            assert_eq!(
                recognition_report("frozen-import").await.unwrap().state,
                RecognitionTaskState::Running
            );
            let late = library_root.join("late-import");
            std::fs::create_dir(&late).unwrap();
            image::RgbImage::new(8, 8)
                .save(late.join("001.png"))
                .unwrap();
            // Import through ordinary production Library sync while OCR is
            // outstanding, rather than inserting a report snapshot in a fixture.
            tokio::time::timeout(
                std::time::Duration::from_secs(10),
                sync_ocr_test_library(&library.library_id),
            )
            .await
            .unwrap();
            let late_id = hentai_core::resource::comic_id_for_path(&late.to_string_lossy());
            assert!(hentai_core::find_comic_by_id(&late_id)
                .await
                .unwrap()
                .is_some());
            engine.release.notify_one();
            let report = tokio::time::timeout(std::time::Duration::from_secs(10), run)
                .await
                .unwrap()
                .unwrap()
                .unwrap();
            assert_eq!(report.state, RecognitionTaskState::Complete);
            assert_eq!(report.entries.len(), 1);
            assert_eq!(report.entries[0].snapshot.comic_id, original_id);
            assert_eq!(
                *engine.engine.seen.lock().unwrap(),
                vec![(original_id.clone(), 0)]
            );
            let imported = hentai_core::find_comic_by_id(&late_id)
                .await
                .unwrap()
                .unwrap();
            assert!(imported.published_at.is_none());
            let next = start_recognition_task(RecognitionTaskConfig::new(
                "next-library-task".into(),
                library.library_id,
                None,
            ))
            .await
            .unwrap();
            assert_eq!(next.entries.len(), 2);
            assert!(next
                .entries
                .iter()
                .any(|entry| entry.snapshot.comic_id == late_id));
        });
    });
}

#[test]
fn report_only_ocr_preserves_active_reader_and_persisted_history_progress() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        tokio::runtime::Runtime::new().unwrap().block_on(async {
            let config = fixture(&root, &["reading", "unread"], 4).await;
            let read_at = hentai_core::now_ms();
            hentai_core::record_reading(&hentai_core::ReadingHistoryDto {
                comic_id: "reading".into(),
                title: "reading".into(),
                last_read_time_ms: read_at,
                page_index: Some(2),
                page_count: Some(4),
            })
            .await
            .unwrap();
            let before = hentai_core::get_reading_by_comic_id("reading")
                .await
                .unwrap()
                .unwrap();
            assert!(hentai_core::get_reading_by_comic_id("unread")
                .await
                .unwrap()
                .is_none());
            let path = root.join("library/reading");
            let active = "reading";
            hentai_core::reader::open_reader(active, &path.to_string_lossy(), "dir").unwrap();
            let reader_before = hentai_core::reader::session_path_and_type(active).unwrap();
            start_recognition_task(config).await.unwrap();
            let report = run_recognition_task(
                "request",
                &Engine::new("First published: 2024-02-29"),
                Arc::new(AtomicBool::new(false)),
            )
            .await
            .unwrap();
            assert_eq!(report.state, RecognitionTaskState::Complete);
            assert!(report
                .entries
                .iter()
                .all(|entry| entry.outcome == RecognitionOutcome::ReviewNeeded));
            let after = hentai_core::get_reading_by_comic_id("reading")
                .await
                .unwrap()
                .unwrap();
            assert_eq!(after.comic_id, before.comic_id);
            assert_eq!(after.title, before.title);
            assert_eq!(after.last_read_time_ms, before.last_read_time_ms);
            assert_eq!(after.page_index, before.page_index);
            assert_eq!(after.page_count, before.page_count);
            assert_eq!(after.last_read_time_ms, read_at);
            assert_eq!(after.page_index, Some(2));
            assert!(hentai_core::get_reading_by_comic_id("unread")
                .await
                .unwrap()
                .is_none());
            assert_eq!(
                hentai_core::reader::session_path_and_type(active).unwrap(),
                reader_before
            );
            assert_eq!(
                hentai_core::find_comic_by_id("reading")
                    .await
                    .unwrap()
                    .unwrap()
                    .last_read_time_ms,
                Some(read_at)
            );
            assert!(hentai_core::find_comic_by_id("unread")
                .await
                .unwrap()
                .unwrap()
                .last_read_time_ms
                .is_none());
            // The original Reader handle remains usable after OCR's independent
            // page enumeration and byte access have finished.
            let session = hentai_core::ReaderSessionRead::capture(active).unwrap();
            let pages = hentai_core::load_page_list(&session).unwrap();
            assert_eq!(pages.page_count, 4);
            assert_eq!(
                std::fs::read(&pages.dir_page_paths[2]).unwrap(),
                std::fs::read(path.join("002.png")).unwrap()
            );
            hentai_core::reader::close_reader(active);
        });
    });
}

#[test]
fn complete_tail_then_review_distinct_dates_idempotently_and_reopen_report() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let mut config = fixture(&root, &["a", "b"], 12).await;
            config.trailing_pages = 2;
            start_recognition_task(config).await.unwrap();
            let mut engine = Engine::new("First published: 2024-02-29");
            engine
                .texts
                .insert("b".into(), "初版発行 2023年8月12日".into());
            let report = run_recognition_task("request", &engine, Arc::new(AtomicBool::new(false)))
                .await
                .unwrap();
            assert_eq!(
                *engine.seen.lock().unwrap(),
                vec![
                    ("b".into(), 11),
                    ("b".into(), 10),
                    ("a".into(), 11),
                    ("a".into(), 10)
                ]
            );
            assert_eq!(report.entries[0].outcome, RecognitionOutcome::ReviewNeeded);
            assert!(hentai_core::find_comic_by_id("a")
                .await
                .unwrap()
                .unwrap()
                .published_at
                .is_none());
            let command = accept(&report, "a", "accept-a");
            let receipt = review_recognition_entry(command.clone()).await.unwrap();
            assert_eq!(receipt.outcome, RecognitionOutcome::Applied);
            assert_eq!(
                review_recognition_entry(command.clone())
                    .await
                    .unwrap()
                    .outcome,
                RecognitionOutcome::Applied
            );
            let mut changed = command;
            changed.action = RecognitionReviewAction::Reject;
            assert!(review_recognition_entry(changed).await.is_err());
            let receipt = review_recognition_entry(accept(&report, "b", "accept-b"))
                .await
                .unwrap();
            assert_eq!(receipt.outcome, RecognitionOutcome::Applied);
            let a = hentai_core::find_comic_by_id("a").await.unwrap().unwrap();
            let b = hentai_core::find_comic_by_id("b").await.unwrap().unwrap();
            assert_eq!(a.published_at, Some(1_709_164_800_000));
            assert_eq!(b.published_at, Some(1_691_798_400_000));
            assert!(a.locks.published_at);
            hentai_core::db::shutdown_db_async().await;
            init_db_at_path(root.join("report.sqlite")).await.unwrap();
            let reopened = recognition_report("request").await.unwrap();
            assert_eq!(reopened.entries[0].outcome, RecognitionOutcome::Applied);
            assert_eq!(
                reopened.entries[0]
                    .result
                    .as_ref()
                    .unwrap()
                    .observations
                    .len(),
                2
            );
        });
    });
}

#[test]
fn skip_confirmation_protects_existing_and_locked_dates_and_preserves_embedding_intent() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let mut config = fixture(&root, &["empty", "locked", "existing", "same"], 1).await;
            config.require_confirmation = false;
            hentai_core::set_comic_meta_locks(
                "locked",
                hentai_core::SetComicMetaLocksDto {
                    published_at: Some(true),
                    ..Default::default()
                },
            )
            .await
            .unwrap();
            for (id, date) in [("existing", 1_577_836_800_000), ("same", 1_709_164_800_000)] {
                hentai_core::update_comic_user_meta(
                    id,
                    hentai_core::UpdateComicUserMetaDto {
                        published_at: Some(date),
                        ..Default::default()
                    },
                )
                .await
                .unwrap();
            }
            hentai_core::resource_metadata::set_enabled(&config.library_id, true)
                .await
                .unwrap();
            start_recognition_task(config).await.unwrap();
            let report = run_recognition_task(
                "request",
                &Engine::new("First published: 2024-02-29"),
                Arc::new(AtomicBool::new(false)),
            )
            .await
            .unwrap();
            let outcome = |id: &str| {
                report
                    .entries
                    .iter()
                    .find(|e| e.snapshot.comic_id == id)
                    .unwrap()
                    .outcome
                    .clone()
            };
            assert_eq!(outcome("empty"), RecognitionOutcome::Applied);
            assert_eq!(outcome("locked"), RecognitionOutcome::ReviewNeeded);
            assert_eq!(outcome("existing"), RecognitionOutcome::Conflict);
            assert_eq!(outcome("same"), RecognitionOutcome::Consistent);
            assert!(hentai_core::find_comic_by_id("locked")
                .await
                .unwrap()
                .unwrap()
                .published_at
                .is_none());
            assert!(
                review_recognition_entry(accept(&report, "existing", "no-overwrite"))
                    .await
                    .is_err()
            );
            let mut explicit = accept(&report, "existing", "explicit");
            explicit.allow_overwrite = true;
            assert_eq!(
                review_recognition_entry(explicit).await.unwrap().outcome,
                RecognitionOutcome::Applied
            );
            assert!(hentai_core::resource_metadata::status_for_comic("empty")
                .await
                .unwrap()
                .is_some());
        });
    });
}

#[test]
// Keep scan, review and embedding assertions in the same Resource lifecycle.
#[allow(clippy::too_many_lines)]
fn accepted_ocr_date_embeds_once_while_scan_and_rejection_preserve_resources() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            use hentai_core::resource_metadata::{process_next, set_enabled, status_for_comic};

            let config = fixture(&root, &["accepted", "rejected"], 1).await;
            set_enabled(&config.library_id, true).await.unwrap();
            // Opt-in itself schedules all Comics. Complete that work so the OCR
            // assertions cannot accidentally observe the initial embedding job.
            assert!(process_next().await.unwrap());
            assert!(process_next().await.unwrap());
            assert!(!process_next().await.unwrap());
            let accepted_before = status_for_comic("accepted").await.unwrap().unwrap();
            let rejected_before = status_for_comic("rejected").await.unwrap().unwrap();
            assert_eq!(accepted_before.state, "completed");
            assert_eq!(rejected_before.state, "completed");
            let accepted_dir = root.join("library/accepted");
            let rejected_dir = root.join("library/rejected");
            let image_before = std::fs::read(accepted_dir.join("000.png")).unwrap();
            let accepted_xml_before = std::fs::read(accepted_dir.join("ComicInfo.xml")).unwrap();
            let rejected_xml_before = std::fs::read(rejected_dir.join("ComicInfo.xml")).unwrap();

            start_recognition_task(config).await.unwrap();
            let report = run_recognition_task(
                "request",
                &Engine::new("First published: 2024-02-29"),
                Arc::new(AtomicBool::new(false)),
            )
            .await
            .unwrap();
            assert!(report
                .entries
                .iter()
                .all(|entry| entry.outcome == RecognitionOutcome::ReviewNeeded));
            assert_eq!(
                status_for_comic("accepted").await.unwrap().unwrap(),
                accepted_before
            );
            assert_eq!(
                status_for_comic("rejected").await.unwrap().unwrap(),
                rejected_before
            );
            assert!(!process_next().await.unwrap());
            assert_eq!(
                std::fs::read(accepted_dir.join("ComicInfo.xml")).unwrap(),
                accepted_xml_before
            );

            let mut reject = accept(&report, "rejected", "reject-date");
            reject.action = RecognitionReviewAction::Reject;
            review_recognition_entry(reject).await.unwrap();
            assert_eq!(
                status_for_comic("rejected").await.unwrap().unwrap(),
                rejected_before
            );
            assert!(!process_next().await.unwrap());
            assert_eq!(
                std::fs::read(rejected_dir.join("ComicInfo.xml")).unwrap(),
                rejected_xml_before
            );
            assert!(hentai_core::find_comic_by_id("rejected")
                .await
                .unwrap()
                .unwrap()
                .published_at
                .is_none());

            let command = accept(&report, "accepted", "accept-date");
            assert_eq!(
                review_recognition_entry(command.clone())
                    .await
                    .unwrap()
                    .outcome,
                RecognitionOutcome::Applied
            );
            let pending = status_for_comic("accepted").await.unwrap().unwrap();
            assert_eq!(pending.state, "pending");
            assert_eq!(pending.revision, accepted_before.revision + 1);
            assert!(process_next().await.unwrap());
            assert!(!process_next().await.unwrap());
            let completed = status_for_comic("accepted").await.unwrap().unwrap();
            assert_eq!(completed.state, "completed", "{:?}", completed.error);
            assert_eq!(completed.applied_revision, pending.revision);
            let parsed = hentai_core::resource::parse_directory(&accepted_dir)
                .unwrap()
                .unwrap();
            assert_eq!(
                hentai_core::resource::parsed_to_comic(&parsed).published_at,
                Some(1_709_164_800_000)
            );
            let comic = hentai_core::find_comic_by_id("accepted")
                .await
                .unwrap()
                .unwrap();
            assert_eq!(comic.published_at, Some(1_709_164_800_000));
            assert!(comic.locks.published_at);
            assert_eq!(
                std::fs::read(accepted_dir.join("000.png")).unwrap(),
                image_before
            );

            let embedded = std::fs::read(accepted_dir.join("ComicInfo.xml")).unwrap();
            assert_eq!(
                review_recognition_entry(command).await.unwrap().outcome,
                RecognitionOutcome::Applied
            );
            assert_eq!(
                status_for_comic("accepted").await.unwrap().unwrap(),
                completed
            );
            assert!(!process_next().await.unwrap());
            assert_eq!(
                std::fs::read(accepted_dir.join("ComicInfo.xml")).unwrap(),
                embedded
            );
        });
    });
}

#[test]
fn stale_source_and_metadata_edits_never_write_and_busy_batch_is_fail_fast() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let config = fixture(&root, &["source", "edited", "safe", "replacement"], 1).await;
            start_recognition_task(config).await.unwrap();
            let report = run_recognition_task(
                "request",
                &Engine::new("First published: 2024-02-29"),
                Arc::new(AtomicBool::new(false)),
            )
            .await
            .unwrap();
            assert_eq!(
                load_recognition_evidence("request", "source", 1, 0)
                    .await
                    .unwrap()
                    .page
                    .ordinal,
                0
            );
            image::RgbImage::from_pixel(8, 8, image::Rgb([255, 0, 0]))
                .save(root.join("library/source/000.png"))
                .unwrap();
            assert!(load_recognition_evidence("request", "source", 1, 0)
                .await
                .is_err());
            assert_eq!(
                review_recognition_entry(accept(&report, "source", "stale-source"))
                    .await
                    .unwrap()
                    .outcome,
                RecognitionOutcome::Stale
            );
            hentai_core::update_comic_user_meta(
                "edited",
                hentai_core::UpdateComicUserMetaDto {
                    published_at: Some(1_577_836_800_000),
                    ..Default::default()
                },
            )
            .await
            .unwrap();
            assert_eq!(
                review_recognition_entry(accept(&report, "edited", "stale-edit"))
                    .await
                    .unwrap()
                    .outcome,
                RecognitionOutcome::Stale
            );
            // Reimport at the same identity/path must not revive an old review snapshot.
            let db=connection().unwrap();let old=report.entries.iter().find(|e|e.snapshot.comic_id=="replacement").unwrap().snapshot.clone();
            db.execute_unprepared("DELETE FROM comic_meta WHERE comic_id='replacement'; DELETE FROM comics WHERE comic_id='replacement'").await.unwrap();
            db.execute(Statement::from_sql_and_values(DatabaseBackend::Sqlite,"INSERT INTO comics(comic_id,path,resource_type,resource_size,created_at,last_updated_at,library_id) VALUES('replacement',?,'dir',0,1,1,?)",[old.path.into(),old.library_id.into()])).await.unwrap();
            db.execute_unprepared("INSERT INTO comic_meta(comic_id,title,content_rating,page_count) VALUES('replacement','replacement','unknown',1)").await.unwrap();
            assert_eq!(review_recognition_entry(accept(&report,"replacement","stale-reimport")).await.unwrap().outcome,RecognitionOutcome::Stale);
            let guard = hentai_core::try_acquire_library_write_lock().unwrap();
            assert!(
                review_recognition_entries(vec![accept(&report, "safe", "busy")])
                    .await
                    .is_err()
            );
            drop(guard);
            let mut bad = accept(&report, "safe", "bad");
            bad.action = RecognitionReviewAction::Correct {
                date: "2024-02-30".into(),
            };
            let batch = review_recognition_entries(vec![bad, accept(&report, "safe", "safe")])
                .await
                .unwrap();
            assert_eq!(batch.failures.len(), 1);
            assert_eq!(batch.receipts[0].outcome, RecognitionOutcome::Applied);
        });
    });
}

#[test]
fn cancellation_keeps_unfinished_attempts_and_retry_preserves_old_evidence() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let config = fixture(&root, &["one"], 3).await;
            start_recognition_task(config).await.unwrap();
            let mut engine = Engine::new("First published: 2024-02-29");
            engine.cancel_after = 1;
            let report = run_recognition_task("request", &engine, Arc::new(AtomicBool::new(false)))
                .await
                .unwrap();
            assert_eq!(report.state, RecognitionTaskState::Cancelled);
            assert_eq!(report.entries[0].outcome, RecognitionOutcome::Unfinished);
            retry_recognition_entries("request", vec!["one".into()])
                .await
                .unwrap();
            let mut late = Engine::new("First published: 2024-02-29");
            late.late = true;
            let report = run_recognition_task("request", &late, Arc::new(AtomicBool::new(false)))
                .await
                .unwrap();
            assert_eq!(report.entries.len(), 2);
            assert_eq!(report.entries[1].outcome, RecognitionOutcome::Failed);
            retry_recognition_entries("request", vec!["one".into()])
                .await
                .unwrap();
            let report = run_recognition_task(
                "request",
                &Engine::new("First published: 2024-02-29"),
                Arc::new(AtomicBool::new(false)),
            )
            .await
            .unwrap();
            assert_eq!(report.entries.len(), 3);
            assert_eq!(report.entries[1].outcome, RecognitionOutcome::Failed);
            assert_eq!(report.entries[2].outcome, RecognitionOutcome::ReviewNeeded);
        });
    });
}

#[test]
fn receipt_failure_rolls_back_metadata_and_date_aba_is_stale() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let config=fixture(&root,&["atomic","aba"],1).await;start_recognition_task(config).await.unwrap();
            let report=run_recognition_task("request",&Engine::new("First published: 2024-02-29"),Arc::new(AtomicBool::new(false))).await.unwrap();
            let db=connection().unwrap();
            // Fault injection at the final durable receipt boundary simulates a failed commit.
            db.execute_unprepared("CREATE TRIGGER fail_receipt BEFORE INSERT ON publication_date_decisions BEGIN SELECT RAISE(ABORT,'simulated receipt failure'); END;").await.unwrap();
            let command=accept(&report,"atomic","atomic");assert!(review_recognition_entry(command.clone()).await.is_err());
            let untouched=hentai_core::find_comic_by_id("atomic").await.unwrap().unwrap();assert!(untouched.published_at.is_none());assert!(!untouched.locks.published_at);
            db.execute_unprepared("DROP TRIGGER fail_receipt").await.unwrap();
            assert_eq!(review_recognition_entry(command).await.unwrap().outcome,RecognitionOutcome::Applied);
            hentai_core::update_comic_user_meta("aba",hentai_core::UpdateComicUserMetaDto {published_at:Some(1_577_836_800_000),..Default::default()}).await.unwrap();
            hentai_core::update_comic_user_meta("aba",hentai_core::UpdateComicUserMetaDto {published_at:Some(-1),..Default::default()}).await.unwrap();
            hentai_core::set_comic_meta_locks("aba",hentai_core::SetComicMetaLocksDto {published_at:Some(false),..Default::default()}).await.unwrap();
            assert_eq!(review_recognition_entry(accept(&report,"aba","aba")).await.unwrap().outcome,RecognitionOutcome::Stale);
        });
    });
}

struct InterruptedEngine;
#[async_trait::async_trait]
impl OfflineOcr for InterruptedEngine {
    async fn availability(&self) -> OcrAvailability {
        OcrAvailability::Ready(provenance())
    }
    async fn recognize(
        &self,
        identity: OcrRequestIdentity,
        _: hentai_core::resource::ResourcePageImage,
        _: Arc<AtomicBool>,
    ) -> OcrPageResult {
        // Simulate process loss of the database during an outstanding OCR request.
        hentai_core::db::shutdown_db_async().await;
        OcrPageResult::Failed {
            identity,
            detail: "interrupted".into(),
        }
    }
}
#[test]
fn restart_marks_running_work_interrupted_without_automatic_resume() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let config = fixture(&root, &["one"], 1).await;
            start_recognition_task(config).await.unwrap();
            assert!(run_recognition_task(
                "request",
                &InterruptedEngine,
                Arc::new(AtomicBool::new(false))
            )
            .await
            .is_err());
            init_db_at_path(root.join("report.sqlite")).await.unwrap();
            let reopened = recognition_report("request").await.unwrap();
            assert_eq!(reopened.state, RecognitionTaskState::Interrupted);
            assert_eq!(reopened.entries[0].outcome, RecognitionOutcome::Unfinished);
            let engine = Engine::new("First published: 2024-02-29");
            run_recognition_task("request", &engine, Arc::new(AtomicBool::new(false)))
                .await
                .unwrap();
            assert!(engine.seen.lock().unwrap().is_empty());
            retry_recognition_entries("request", vec!["one".into()])
                .await
                .unwrap();
            let report = run_recognition_task("request", &engine, Arc::new(AtomicBool::new(false)))
                .await
                .unwrap();
            assert_eq!(report.entries[1].outcome, RecognitionOutcome::ReviewNeeded);
        });
    });
}

#[test]
fn damaged_tail_page_prevents_auto_apply_without_hiding_readable_evidence() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let mut config = fixture(&root, &["one"], 2).await;
            config.require_confirmation = false;
            std::fs::write(root.join("library/one/000.png"), b"damaged").unwrap();
            start_recognition_task(config).await.unwrap();
            let engine = Engine::new("First published: 2024-02-29");
            let report = run_recognition_task("request", &engine, Arc::new(AtomicBool::new(false)))
                .await
                .unwrap();
            assert_eq!(report.entries[0].outcome, RecognitionOutcome::ReviewNeeded);
            assert_eq!(
                report.entries[0].assessment.execution,
                RecognitionExecution::Partial
            );
            assert!(!report.entries[0].assessment.auto_apply_eligible);
            assert_eq!(
                report.entries[0]
                    .result
                    .as_ref()
                    .unwrap()
                    .observations
                    .len(),
                1
            );
            assert_ne!(
                report.entries[0].result.as_ref().unwrap().errors,
                Vec::<String>::new()
            );
            assert_eq!(*engine.seen.lock().unwrap(), vec![("one".into(), 1)]);
            assert!(hentai_core::find_comic_by_id("one")
                .await
                .unwrap()
                .unwrap()
                .published_at
                .is_none());
            let retried = retry_recognition_entries("request", vec!["one".into()])
                .await
                .unwrap();
            assert_eq!(retried.entries.len(), 2);
            assert_eq!(
                retried.entries[0].assessment.execution,
                RecognitionExecution::Partial
            );
            assert_eq!(retried.entries[1].attempt, 2);
            assert_eq!(retried.entries[1].outcome, RecognitionOutcome::Unfinished);
        });
    });
}

struct WaitingEngine {
    entered: tokio::sync::Notify,
    release: tokio::sync::Notify,
}
#[async_trait::async_trait]
impl OfflineOcr for WaitingEngine {
    async fn availability(&self) -> OcrAvailability {
        OcrAvailability::Ready(provenance())
    }
    async fn recognize(
        &self,
        identity: OcrRequestIdentity,
        image: hentai_core::resource::ResourcePageImage,
        cancel: Arc<AtomicBool>,
    ) -> OcrPageResult {
        self.entered.notify_one();
        self.release.notified().await;
        Engine::new("First published: 2024-02-29")
            .recognize(identity, image, cancel)
            .await
    }
}
#[test]
fn cancelled_late_callback_cannot_cancel_or_overwrite_a_new_attempt() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let config = fixture(&root, &["one"], 1).await;
            start_recognition_task(config).await.unwrap();
            let engine = Arc::new(WaitingEngine {
                entered: tokio::sync::Notify::new(),
                release: tokio::sync::Notify::new(),
            });
            let worker = engine.clone();
            let run = tokio::spawn(async move {
                run_recognition_task("request", worker.as_ref(), Arc::new(AtomicBool::new(false)))
                    .await
            });
            engine.entered.notified().await;
            cancel_recognition_task("request").await.unwrap();
            assert!(retry_recognition_entries("request", vec!["one".into()])
                .await
                .is_err());
            engine.release.notify_one();
            let cancelled = run.await.unwrap().unwrap();
            assert_eq!(cancelled.entries[0].outcome, RecognitionOutcome::Unfinished);
            retry_recognition_entries("request", vec!["one".into()])
                .await
                .unwrap();
            let report = run_recognition_task(
                "request",
                &Engine::new("First published: 2024-02-29"),
                Arc::new(AtomicBool::new(false)),
            )
            .await
            .unwrap();
            assert_eq!(report.entries[1].outcome, RecognitionOutcome::ReviewNeeded);
        });
    });
}

#[test]
fn explicit_retry_does_not_resume_unselected_unfinished_entries() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let config = fixture(&root, &["one", "two"], 1).await;
            start_recognition_task(config).await.unwrap();
            cancel_recognition_task("request").await.unwrap();
            assert!(retry_recognition_entries("request", vec![]).await.is_err());
            retry_recognition_entries("request", vec!["one".into()])
                .await
                .unwrap();
            let engine = Engine::new("First published: 2024-02-29");
            let report = run_recognition_task("request", &engine, Arc::new(AtomicBool::new(false)))
                .await
                .unwrap();
            assert_eq!(*engine.seen.lock().unwrap(), vec![("one".into(), 0)]);
            assert_eq!(
                report
                    .entries
                    .iter()
                    .find(|e| e.snapshot.comic_id == "two")
                    .unwrap()
                    .outcome,
                RecognitionOutcome::Unfinished
            );
        });
    });
}

#[test]
fn quality_warning_retains_readable_date_evidence_without_automatic_write() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let mut config = fixture(&root, &["one"], 1).await;
            config.require_confirmation = false;
            start_recognition_task(config).await.unwrap();
            let mut engine = Engine::new("First published: 2024-02-29");
            engine.warning = true;
            let report = run_recognition_task("request", &engine, Arc::new(AtomicBool::new(false)))
                .await
                .unwrap();
            let entry = &report.entries[0];
            assert_eq!(entry.outcome, RecognitionOutcome::ReviewNeeded);
            let result = entry.result.as_ref().unwrap();
            assert_eq!(result.observations.len(), 1);
            assert_eq!(result.extraction.automatic_date, Some(1_709_164_800_000));
            assert_eq!(result.errors, Vec::<String>::new());
            assert_eq!(entry.assessment.execution, RecognitionExecution::Complete);
            assert_eq!(
                entry.assessment.extraction,
                RecognitionExtraction::CandidatesFound
            );
            assert_eq!(entry.assessment.warnings[0].page.ordinal, 0);
            assert!(!entry.assessment.auto_apply_eligible);
            assert!(entry
                .assessment
                .auto_apply_blockers
                .contains(&AutoApplyBlocker::QualityWarnings));
            assert!(hentai_core::find_comic_by_id("one")
                .await
                .unwrap()
                .unwrap()
                .published_at
                .is_none());
            assert!(entry.decisions.is_empty());
            assert!(retry_recognition_entries("request", vec!["one".into()])
                .await
                .is_err());
            assert_eq!(
                recognition_report("request").await.unwrap().entries.len(),
                1
            );
        });
    });
}

#[test]
fn genuine_single_comic_task_review_preserves_single_write_busy_semantics() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let config = fixture(&root, &["one"], 1).await;
            start_recognition_task(config).await.unwrap();
            let report = run_recognition_task(
                "request",
                &Engine::new("First published: 2024-02-29"),
                Arc::new(AtomicBool::new(false)),
            )
            .await
            .unwrap();
            let guard = hentai_core::try_acquire_library_write_lock().unwrap();
            let batch = review_recognition_entries(vec![accept(&report, "one", "single")])
                .await
                .unwrap();
            assert!(batch.failures.is_empty());
            assert_eq!(batch.receipts[0].outcome, RecognitionOutcome::Applied);
            drop(guard);
        });
    });
}

#[test]
fn complete_manual_candidates_are_reviewable_and_legacy_evidence_is_immutable() {
    common::with_global_db(|| {
        let root = tempfile::tempdir().unwrap().keep();
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let mut config = fixture(&root, &["one", "two", "three"], 1).await;
            config.require_confirmation = false;
            start_recognition_task(config).await.unwrap();
            let mut engine = Engine::new("");
            engine.texts = HashMap::from([
                ("one".into(), "発行年月日 2025/06/01".into()),
                ("two".into(), "2022/8/14".into()),
                ("three".into(), "2024/12/29 コミックマーケット105発行".into()),
            ]);
            engine.warning = true;
            let report = run_recognition_task("request", &engine, Arc::new(AtomicBool::new(false))).await.unwrap();
            for entry in &report.entries {
                assert_eq!(entry.outcome, RecognitionOutcome::ReviewNeeded);
                assert_eq!(entry.assessment.extraction, RecognitionExtraction::CandidatesFound);
                assert!(!entry.assessment.auto_apply_eligible);
                assert!(entry.decisions.is_empty());
            }
            let mut legacy = serde_json::to_value(report.entries[0].result.as_ref().unwrap()).unwrap();
            legacy.as_object_mut().unwrap().remove("classification_version");
            legacy["outcome"] = serde_json::json!("Failed");
            legacy["errors"] = serde_json::json!(["Uncertain artwork region"]);
            let legacy_text = legacy.to_string();
            connection().unwrap().execute(Statement::from_sql_and_values(DatabaseBackend::Sqlite,
                "UPDATE publication_date_attempts SET result=? WHERE task_id='request' AND comic_id='one'", [legacy_text.clone().into()])).await.unwrap();
            let reopened = recognition_report("request").await.unwrap();
            let entry = &reopened.entries[0];
            assert_eq!(entry.outcome, RecognitionOutcome::ReviewNeeded);
            assert_eq!(entry.assessment.execution, RecognitionExecution::Complete);
            assert_eq!(entry.result.as_ref().unwrap().outcome, RecognitionOutcome::Failed);
            assert_eq!(entry.result.as_ref().unwrap().errors, vec!["Uncertain artwork region"]);
            assert!(!entry.assessment.auto_apply_eligible);
            assert_eq!(entry.assessment.errors, Vec::<String>::new());
            legacy = serde_json::to_value(report.entries.iter().find(|entry| entry.snapshot.comic_id == "two").unwrap().result.as_ref().unwrap()).unwrap();
            legacy.as_object_mut().unwrap().remove("classification_version");
            legacy["outcome"] = serde_json::json!("Failed");
            legacy["errors"] = serde_json::json!(["Uncertain artwork region", "Source validation failed"]);
            connection().unwrap().execute(Statement::from_sql_and_values(DatabaseBackend::Sqlite,
                "UPDATE publication_date_attempts SET result=? WHERE task_id='request' AND comic_id='two'", [legacy.to_string().into()])).await.unwrap();
            let mixed = recognition_report("request").await.unwrap();
            let mixed_entry = mixed.entries.iter().find(|entry| entry.snapshot.comic_id == "two").unwrap();
            assert_eq!(mixed_entry.assessment.execution, RecognitionExecution::Partial);
            assert_eq!(mixed_entry.assessment.errors, vec!["Source validation failed"]);
            assert!(!mixed_entry.assessment.auto_apply_eligible);
            // A manual explicit decision still works without rerunning OCR.
            let receipt = review_recognition_entry(accept(&reopened, "one", "manual-warning")).await.unwrap();
            assert_eq!(receipt.outcome, RecognitionOutcome::Applied);
        });
    });
}
