#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

//! Unclassified archive ingest into Image set roots (ADR-0079 / #682).

mod common;

use std::fs::{self, File};
use std::io::Write;
use std::path::Path;

use hentai_core::{
    cancel_image_set_ingest, complete_image_set_ingest, create_image_set_local_library,
    create_sync_handle, init_db_at_path, list_artworks, list_image_set_images,
    list_image_set_ingest_sessions, list_image_sets, purge_artwork_pages, reopen_image_set_ingest,
    retire_image_set_ingest_source, run_image_set_ingest, set_image_set_resource_mutation,
    start_image_set_ingest, sync_library, trash_artwork_pages, trash_image_sets, HentaiErrorCode,
    ImageSetIngestReportDto, SyncScanMode,
};
use tempfile::TempDir;
use zip::write::SimpleFileOptions;
use zip::CompressionMethod;

struct Fixture {
    _temp: TempDir,
    runtime: tokio::runtime::Runtime,
    root: std::path::PathBuf,
    library_id: String,
}

impl Fixture {
    fn new(db_name: &str) -> Self {
        let temp = TempDir::new().expect("tempdir");
        let root = temp.path().join("pics");
        fs::create_dir_all(&root).expect("mkdir");
        let runtime = tokio::runtime::Runtime::new().expect("runtime");
        let library_id = runtime.block_on(async {
            init_db_at_path(&temp.path().join(db_name))
                .await
                .expect("init");
            create_image_set_local_library(&root.to_string_lossy(), Some("Pics"))
                .await
                .expect("create")
                .library_id
        });
        Self {
            _temp: temp,
            runtime,
            root,
            library_id,
        }
    }

    fn block<T>(&self, fut: impl std::future::Future<Output = T>) -> T {
        self.runtime.block_on(fut)
    }

    fn sync(&self) {
        self.block(sync_library(
            create_sync_handle(),
            SyncScanMode::Full,
            false,
            Some(self.library_id.as_str()),
            vec![],
            |_| {},
        ))
        .expect("sync");
    }

    fn set_id(&self, relative_path: &str) -> String {
        self.block(list_image_sets(&self.library_id))
            .expect("sets")
            .into_iter()
            .find(|s| s.relative_path == relative_path)
            .unwrap_or_else(|| panic!("set {relative_path}"))
            .image_set_id
    }

    fn enable_mutation(&self) {
        self.block(set_image_set_resource_mutation(&self.library_id, true))
            .expect("mutation on");
    }
}

fn write_zip(path: &Path, entries: &[(&str, &[u8])]) {
    let file = File::create(path).expect("create zip");
    let mut zip = zip::ZipWriter::new(file);
    let opts = SimpleFileOptions::default().compression_method(CompressionMethod::Stored);
    for (name, bytes) in entries {
        zip.start_file(*name, opts).expect("start");
        zip.write_all(bytes).expect("write");
    }
    zip.finish().expect("finish");
}

fn outcomes(report: &ImageSetIngestReportDto) -> Vec<(String, String)> {
    report
        .lines
        .iter()
        .map(|l| (l.name.clone(), l.outcome.clone()))
        .collect()
}

fn pair(name: &str, outcome: &str) -> (String, String) {
    (name.to_string(), outcome.to_string())
}

#[test]
fn explicit_zip_ingest_extracts_images_to_target_set_root_and_reports_skips() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_basic.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        write_zip(
            &fx.root.join("pack.zip"),
            &[
                ("nested/a.jpg", b"AAA"),
                ("b.png", b"BBB"),
                ("notes.txt", b"x"),
            ],
        );
        fx.sync();
        let set = fx.set_id("Target");
        fx.enable_mutation();

        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&set),
            ))
            .expect("start");
        assert_eq!(session.state, "in_progress");
        assert!(!session.source_retired);

        let report = fx
            .block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .expect("run");
        assert_eq!(
            outcomes(&report),
            vec![
                pair("a.jpg", "extracted"),
                pair("b.png", "extracted"),
                pair("notes.txt", "skipped_non_image"),
            ]
        );
        assert_eq!(fs::read(fx.root.join("Target/a.jpg")).expect("a"), b"AAA");
        assert_eq!(fs::read(fx.root.join("Target/b.png")).expect("b"), b"BBB");
        assert!(!fx.root.join("Target/notes.txt").exists());

        let names: Vec<String> = fx
            .block(list_image_set_images(&fx.library_id, &set))
            .expect("images")
            .into_iter()
            .map(|i| i.name)
            .collect();
        assert_eq!(names, vec!["a.jpg".to_string(), "b.png".to_string()]);
    });
}

#[test]
fn rerun_is_idempotent_and_collisions_are_skipped_without_overwrite() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_idempotent.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        write_zip(
            &fx.root.join("pack.zip"),
            &[("a.jpg", b"AAA"), ("c.png", b"CCC")],
        );
        fs::write(fx.root.join("Target/c.png"), b"ZZZ").expect("preexisting different content");
        fx.sync();
        let set = fx.set_id("Target");
        fx.enable_mutation();

        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&set),
            ))
            .expect("start");
        let resumed = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&set),
            ))
            .expect("resume");
        assert_eq!(resumed.session_id, session.session_id);

        let first = fx
            .block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .expect("first run");
        assert_eq!(
            outcomes(&first),
            vec![
                pair("a.jpg", "extracted"),
                pair("c.png", "skipped_collision")
            ]
        );
        assert_eq!(fs::read(fx.root.join("Target/c.png")).expect("c"), b"ZZZ");

        let second = fx
            .block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .expect("second run");
        assert_eq!(
            outcomes(&second),
            vec![
                pair("a.jpg", "already_present"),
                pair("c.png", "skipped_collision")
            ]
        );
    });
}

#[test]
fn archive_member_owned_by_trashed_page_is_blocked_without_restore() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_trash.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        write_zip(&fx.root.join("first.zip"), &[("a.jpg", b"AAA")]);
        fx.sync();
        fx.enable_mutation();
        let set = fx.set_id("Target");
        let s1 = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "first.zip",
                Some(&set),
            ))
            .expect("start");
        fx.block(run_image_set_ingest(&fx.library_id, &s1.session_id))
            .expect("run");
        fx.sync();

        let page = fx
            .block(list_image_set_images(&fx.library_id, &set))
            .expect("images")
            .into_iter()
            .find(|i| i.name == "a.jpg")
            .expect("a.jpg");
        let artwork_id = fx
            .block(list_artworks(&fx.library_id, &set))
            .expect("artworks")
            .into_iter()
            .find(|a| a.page_image_ids.contains(&page.image_set_image_id))
            .expect("owning artwork")
            .artwork_id;
        fx.block(trash_artwork_pages(
            &fx.library_id,
            &artwork_id,
            std::slice::from_ref(&page.image_set_image_id),
        ))
        .expect("trash page");

        write_zip(&fx.root.join("second.zip"), &[("a.jpg", b"AAA")]);
        fx.sync();
        let s2 = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "second.zip",
                Some(&set),
            ))
            .expect("start second");
        let report = fx
            .block(run_image_set_ingest(&fx.library_id, &s2.session_id))
            .expect("run second");
        assert_eq!(outcomes(&report), vec![pair("a.jpg", "blocked_by_trash")]);
        let visible = fx
            .block(list_image_set_images(&fx.library_id, &set))
            .expect("images");
        assert_eq!(visible.len(), 1);
    });
}

#[test]
fn ingest_runs_auto_catalog_and_sync_never_expands_archives() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_catalog.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        write_zip(
            &fx.root.join("pack.zip"),
            &[
                ("131992113_p0-Title.jpg", b"P0"),
                ("131992113_p1-Title.jpg", b"P1"),
            ],
        );
        fx.sync();
        assert_eq!(
            fx.block(list_image_set_images(&fx.library_id, &fx.set_id("Target")))
                .expect("images"),
            [] as [hentai_core::ImageSetImageDto; 0]
        );
        fx.enable_mutation();
        let set = fx.set_id("Target");
        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&set),
            ))
            .expect("start");
        fx.block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .expect("run");

        let artworks = fx
            .block(list_artworks(&fx.library_id, &set))
            .expect("artworks");
        assert_eq!(artworks.len(), 1);
        assert_eq!(artworks[0].title, "Title");
        assert_eq!(artworks[0].page_image_ids.len(), 2);
    });
}

#[test]
fn run_requires_resource_mutation_gate() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_gate.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        write_zip(&fx.root.join("pack.zip"), &[("a.jpg", b"AAA")]);
        fx.sync();
        let set = fx.set_id("Target");
        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&set),
            ))
            .expect("start");
        assert!(fx
            .block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .is_err());
        assert!(!fx.root.join("Target/a.jpg").exists());
    });
}

#[test]
fn complete_reopen_and_retire_source_follow_session_lifecycle() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_lifecycle.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        write_zip(
            &fx.root.join("pack.zip"),
            &[("a.jpg", b"AAA"), ("notes.txt", b"x")],
        );
        fx.sync();
        fx.enable_mutation();
        let set = fx.set_id("Target");
        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&set),
            ))
            .expect("start");
        fx.block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .expect("run");

        assert!(
            fx.block(retire_image_set_ingest_source(
                &fx.library_id,
                &session.session_id,
                true
            ))
            .is_err(),
            "retire before complete is forbidden"
        );

        let done = fx
            .block(complete_image_set_ingest(
                &fx.library_id,
                &session.session_id,
            ))
            .expect("complete");
        assert_eq!(done.state, "completed");

        assert!(
            fx.block(retire_image_set_ingest_source(
                &fx.library_id,
                &session.session_id,
                false
            ))
            .is_err(),
            "retire requires explicit confirm"
        );
        assert!(fx.root.join("pack.zip").is_file());

        let reopened = fx
            .block(reopen_image_set_ingest(&fx.library_id, &session.session_id))
            .expect("reopen while archive exists");
        assert_eq!(reopened.state, "in_progress");
        fx.block(complete_image_set_ingest(
            &fx.library_id,
            &session.session_id,
        ))
        .expect("complete again");

        let retired = fx
            .block(retire_image_set_ingest_source(
                &fx.library_id,
                &session.session_id,
                true,
            ))
            .expect("retire");
        assert!(retired.source_retired);
        assert!(!fx.root.join("pack.zip").exists());
        assert!(
            fx.block(reopen_image_set_ingest(&fx.library_id, &session.session_id))
                .is_err(),
            "reopen after retire is forbidden"
        );
    });
}

#[test]
fn page_trash_and_purge_do_not_block_or_reopen_session_while_set_trash_pauses_run() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_orthogonal.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        write_zip(&fx.root.join("pack.zip"), &[("a.jpg", b"AAA")]);
        fx.sync();
        fx.enable_mutation();
        let set = fx.set_id("Target");
        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&set),
            ))
            .expect("start");
        fx.block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .expect("run");
        fx.sync();

        let page = fx
            .block(list_image_set_images(&fx.library_id, &set))
            .expect("images")
            .remove(0);
        let artwork_id = fx
            .block(list_artworks(&fx.library_id, &set))
            .expect("artworks")
            .remove(0)
            .artwork_id;
        fx.block(trash_artwork_pages(
            &fx.library_id,
            &artwork_id,
            std::slice::from_ref(&page.image_set_image_id),
        ))
        .expect("trash page");

        fx.block(complete_image_set_ingest(
            &fx.library_id,
            &session.session_id,
        ))
        .expect("complete despite trashed page");
        fx.block(purge_artwork_pages(
            &fx.library_id,
            &artwork_id,
            std::slice::from_ref(&page.image_set_image_id),
        ))
        .expect("purge page");
        let after_purge = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&set),
            ))
            .expect("resolve session");
        assert_eq!(
            after_purge.state, "completed",
            "purge must not reopen the session"
        );

        let retired = fx
            .block(retire_image_set_ingest_source(
                &fx.library_id,
                &session.session_id,
                true,
            ))
            .expect("retire despite purged page");
        assert!(retired.source_retired);
    });
}

#[test]
fn trashed_target_set_pauses_archive_run() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_set_trash.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        write_zip(&fx.root.join("pack.zip"), &[("a.jpg", b"AAA")]);
        fx.sync();
        fx.enable_mutation();
        let set = fx.set_id("Target");
        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&set),
            ))
            .expect("start");
        fx.block(trash_image_sets(vec![set])).expect("trash set");
        assert!(fx
            .block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .is_err());
        assert!(!fx.root.join("Target/a.jpg").exists());
    });
}

fn fixture_archive(name: &str) -> std::path::PathBuf {
    std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/fixtures/comics")
        .join(name)
}

#[test]
fn rar_archive_members_are_extracted_by_basename() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_rar.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        fs::copy(fixture_archive("sample-rar4.rar"), fx.root.join("pack.cbr")).expect("copy rar");
        fx.sync();
        fx.enable_mutation();
        let set = fx.set_id("Target");
        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.cbr",
                Some(&set),
            ))
            .expect("start");
        let report = fx
            .block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .expect("run");
        let extracted: Vec<&String> = report
            .lines
            .iter()
            .filter(|l| l.outcome == "extracted")
            .map(|l| &l.name)
            .collect();
        assert_eq!(extracted.len(), 2);
        let mut bodies: Vec<Vec<u8>> = extracted
            .iter()
            .map(|n| fs::read(fx.root.join("Target").join(n.as_str())).expect("read"))
            .collect();
        bodies.sort();
        assert_eq!(bodies, vec![b"page-one".to_vec(), b"page-two".to_vec()]);
    });
}

#[test]
fn sevenz_archive_members_are_extracted_matching_reader_pages() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_7z.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        fs::copy(
            std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR"))
                .join("tests/fixtures/snapshot_page.cb7"),
            fx.root.join("pack.cb7"),
        )
        .expect("copy 7z");
        fx.sync();
        fx.enable_mutation();
        let set = fx.set_id("Target");
        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.cb7",
                Some(&set),
            ))
            .expect("start");
        let report = fx
            .block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .expect("run");
        let extracted: Vec<&String> = report
            .lines
            .iter()
            .filter(|l| l.outcome == "extracted")
            .map(|l| &l.name)
            .collect();
        assert_ne!(extracted, [] as [&std::string::String; 0]);
        for name in extracted {
            let body = fs::read(fx.root.join("Target").join(name.as_str())).expect("read");
            assert_ne!(body, [] as [u8; 0]);
        }
    });
}

#[test]
fn rerun_recovers_missing_catalog_row_when_extracted_file_already_matches() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_recover_row.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        write_zip(&fx.root.join("pack.zip"), &[("a.jpg", b"AAA")]);
        fx.sync();
        let set = fx.set_id("Target");
        fx.enable_mutation();
        // Simulate a crash after the file was written but before the catalog commit.
        fs::write(fx.root.join("Target/a.jpg"), b"AAA").expect("pre-written file");

        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&set),
            ))
            .expect("start");
        let report = fx
            .block(run_image_set_ingest(&fx.library_id, &session.session_id))
            .expect("run");
        assert_eq!(outcomes(&report), vec![pair("a.jpg", "already_present")]);

        let names: Vec<String> = fx
            .block(list_image_set_images(&fx.library_id, &set))
            .expect("images")
            .into_iter()
            .map(|i| i.name)
            .collect();
        assert_eq!(
            names,
            vec!["a.jpg".to_string()],
            "row recovered without duplicate"
        );
    });
}

#[test]
fn start_rejects_a_different_target_for_an_existing_session() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_target_mismatch.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        fs::create_dir_all(fx.root.join("Other")).expect("other dir");
        write_zip(&fx.root.join("pack.zip"), &[("a.jpg", b"AAA")]);
        fx.sync();
        let target = fx.set_id("Target");
        let other = fx.set_id("Other");

        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&target),
            ))
            .expect("start");
        let err = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&other),
            ))
            .expect_err("different target");
        assert_eq!(err.code, HentaiErrorCode::Validation);

        let resumed = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "pack.zip",
                Some(&target),
            ))
            .expect("same target resumes");
        assert_eq!(resumed.session_id, session.session_id);
        assert_eq!(resumed.target_image_set_id, target);
    });
}

#[test]
fn list_sessions_filters_by_state_and_is_empty_without_sessions() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_list.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        write_zip(&fx.root.join("a.zip"), &[("a.jpg", b"AAA")]);
        write_zip(&fx.root.join("b.zip"), &[("b.jpg", b"BBB")]);
        fx.sync();
        fx.enable_mutation();
        let set = fx.set_id("Target");

        let empty = fx
            .block(list_image_set_ingest_sessions(
                &fx.library_id,
                "in_progress",
            ))
            .expect("list empty");
        assert_eq!(empty, [] as [hentai_core::ImageSetIngestSessionDto; 0]);

        let a = fx
            .block(start_image_set_ingest(&fx.library_id, "a.zip", Some(&set)))
            .expect("start a");
        let b = fx
            .block(start_image_set_ingest(&fx.library_id, "b.zip", Some(&set)))
            .expect("start b");
        fx.block(complete_image_set_ingest(&fx.library_id, &a.session_id))
            .expect("complete a");

        let open = fx
            .block(list_image_set_ingest_sessions(
                &fx.library_id,
                "in_progress",
            ))
            .expect("list open");
        assert_eq!(open.len(), 1);
        assert_eq!(open[0].session_id, b.session_id);

        let done = fx
            .block(list_image_set_ingest_sessions(&fx.library_id, "completed"))
            .expect("list completed");
        assert_eq!(done.len(), 1);
        assert_eq!(done[0].session_id, a.session_id);
    });
}

#[test]
fn cancel_stops_at_member_boundary_and_rerun_reports_already_present() {
    common::with_global_db(|| {
        let fx = Fixture::new("ingest_cancel.db");
        fs::create_dir_all(fx.root.join("Target")).expect("set dir");
        let names: Vec<String> = (0..400).map(|i| format!("p{i:03}.jpg")).collect();
        let entries: Vec<(&str, &[u8])> = names
            .iter()
            .map(|n| (n.as_str(), b"IMG".as_slice()))
            .collect();
        write_zip(&fx.root.join("big.zip"), &entries);
        fx.sync();
        fx.enable_mutation();
        let set = fx.set_id("Target");
        let session = fx
            .block(start_image_set_ingest(
                &fx.library_id,
                "big.zip",
                Some(&set),
            ))
            .expect("start");
        let sid = session.session_id;

        assert!(
            fx.block(cancel_image_set_ingest(&fx.library_id, &sid))
                .is_err(),
            "cancel before run is rejected"
        );

        let report = std::thread::scope(|scope| {
            let run = scope.spawn(|| fx.block(run_image_set_ingest(&fx.library_id, &sid)));
            while !run.is_finished() {
                if fx
                    .block(cancel_image_set_ingest(&fx.library_id, &sid))
                    .is_ok()
                {
                    break;
                }
                std::thread::yield_now();
            }
            run.join().expect("join").expect("run")
        });

        let extracted: Vec<String> = report
            .lines
            .iter()
            .filter(|l| l.outcome == "extracted")
            .map(|l| l.name.clone())
            .collect();
        let cancelled = report
            .lines
            .iter()
            .filter(|l| l.outcome == "cancelled")
            .count();
        assert!(cancelled > 0, "cancel must stop before the last member");
        assert_eq!(extracted.len() + cancelled, names.len());
        for line in report.lines.iter().filter(|l| l.outcome == "cancelled") {
            assert!(line.image_set_image_id.is_none());
        }

        let open = fx
            .block(list_image_set_ingest_sessions(
                &fx.library_id,
                "in_progress",
            ))
            .expect("list");
        assert_eq!(open.len(), 1, "cancel keeps the session in_progress");

        let catalogued = fx
            .block(list_image_set_images(&fx.library_id, &set))
            .expect("images");
        assert_eq!(
            catalogued.len(),
            extracted.len(),
            "extracted files are kept"
        );
        for name in &extracted {
            assert!(fx.root.join("Target").join(name).is_file());
        }

        assert!(
            fx.block(cancel_image_set_ingest(&fx.library_id, &sid))
                .is_err(),
            "cancel after run finished is rejected"
        );

        let rerun = fx
            .block(run_image_set_ingest(&fx.library_id, &sid))
            .expect("rerun");
        for line in &rerun.lines {
            let expected = if extracted.contains(&line.name) {
                "already_present"
            } else {
                "extracted"
            };
            assert_eq!(line.outcome, expected, "{}", line.name);
        }
    });
}
