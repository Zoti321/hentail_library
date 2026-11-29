#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

//! Image set content-verified Path migration (ADR-0074).

mod common;

use std::fs;
use std::path::Path;

use hentai_core::{
    add_image_set_submission_members, connection, create_image_set_local_library,
    create_image_set_submission, create_sync_handle, get_image_set_facets,
    image_set::ids::{image_set_id, image_set_image_id},
    init_db_at_path, is_image_set_trashed, list_artworks, list_image_set_submissions,
    list_image_set_workspace_images, list_image_sets, set_image_set_images_excluded,
    set_image_set_meta_locks, sync_library, trash_image_sets, update_artwork_facets,
    update_image_set_user_meta, SetImageSetMetaLocksDto, SyncScanMode, UpdateArtworkFacetsDto,
    UpdateImageSetUserMetaDto,
};
use sea_orm::{ConnectionTrait, Statement};
use tempfile::TempDir;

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
        write_image(&root.join("album/01.jpg"), b"a");
        write_image(&root.join("album/02.jpg"), b"b");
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

    fn sync(&self) {
        self.runtime
            .block_on(sync_library(
                create_sync_handle(),
                SyncScanMode::Full,
                false,
                Some(self.library_id.as_str()),
                vec![],
                |_| {},
            ))
            .expect("sync");
    }

    fn id_for_rel(&self, rel: &str) -> String {
        image_set_id(&self.library_id, rel)
    }
}

fn write_image(path: &Path, bytes: &[u8]) {
    fs::create_dir_all(path.parent().expect("parent")).expect("mkdir");
    fs::write(path, bytes).expect("write");
}

#[test]
fn rename_folder_preserves_workspace_metadata_and_submissions() {
    common::with_global_db(|| {
        let fx = Fixture::new("rename_preserve.sqlite");
        fx.sync();
        let old_rel = "album";
        let old_id = fx.id_for_rel(old_rel);
        fx.runtime.block_on(async {
            update_image_set_user_meta(
                &old_id,
                UpdateImageSetUserMetaDto {
                    name: Some("My album".into()),
                    ..Default::default()
                },
            )
            .await
            .expect("meta");
            set_image_set_meta_locks(
                &old_id,
                SetImageSetMetaLocksDto {
                    name: Some(true),
                    ..Default::default()
                },
            )
            .await
            .expect("lock");
            let artwork_id = list_artworks(&fx.library_id, &old_id)
                .await
                .expect("artworks")
                .into_iter()
                .next()
                .expect("artwork")
                .artwork_id;
            update_artwork_facets(
                &fx.library_id,
                &artwork_id,
                UpdateArtworkFacetsDto {
                    tags: Some(vec!["t1".into()]),
                    ..Default::default()
                },
            )
            .await
            .expect("facets");
            let images = list_image_set_workspace_images(&fx.library_id, &old_id)
                .await
                .expect("images");
            let first = images.first().expect("image");
            set_image_set_images_excluded(
                &fx.library_id,
                &old_id,
                &[first.image_set_image_id.clone()],
                true,
            )
            .await
            .expect("exclude");
            let submission = create_image_set_submission(&fx.library_id, &old_id, "Sub")
                .await
                .expect("submission");
            add_image_set_submission_members(
                &fx.library_id,
                &submission.submission_id,
                &[first.image_set_image_id.clone()],
            )
            .await
            .expect("member");
        });

        let renamed = fx.root.join("renamed");
        fs::rename(fx.root.join(old_rel), &renamed).expect("rename");
        fx.sync();

        let new_rel = "renamed";
        let new_id = fx.id_for_rel(new_rel);
        assert_ne!(old_id, new_id);
        fx.runtime.block_on(async {
            assert!(
                list_image_sets(&fx.library_id)
                    .await
                    .expect("sets")
                    .iter()
                    .all(|s| s.image_set_id != old_id)
            );
            let set = list_image_sets(&fx.library_id)
                .await
                .expect("sets")
                .into_iter()
                .find(|s| s.relative_path == new_rel)
                .expect("new set");
            assert_eq!(set.name, "My album");
            assert!(set.name_locked);
            let facets = get_image_set_facets(&new_id).await.expect("facets");
            assert_eq!(facets.tags, ["t1"]);
            let images = list_image_set_workspace_images(&fx.library_id, &new_id)
                .await
                .expect("images");
            let excluded: Vec<_> = images.iter().filter(|i| i.excluded).collect();
            assert_eq!(excluded.len(), 1);
            let submissions = list_image_set_submissions(&fx.library_id, &new_id)
                .await
                .expect("subs");
            assert_eq!(submissions.len(), 1);
            let new_first_id =
                image_set_image_id(&fx.library_id, &format!("{new_rel}/01.jpg"), "");
            assert!(submissions[0].member_image_ids.contains(&new_first_id));
        });
    });
}

#[test]
fn identical_copies_are_ambiguous_without_rekey() {
    common::with_global_db(|| {
        let fx = Fixture::new("ambiguous.sqlite");
        fx.sync();
        let old_id = fx.id_for_rel("album");
        fx.runtime.block_on(async {
            update_image_set_user_meta(
                &old_id,
                UpdateImageSetUserMetaDto {
                    name: Some("Secret".into()),
                    ..Default::default()
                },
            )
            .await
            .expect("meta");
        });
        let bytes_a = fs::read(fx.root.join("album/01.jpg")).unwrap();
        let bytes_b = fs::read(fx.root.join("album/02.jpg")).unwrap();
        fs::rename(fx.root.join("album"), fx.root.join("outside")).unwrap();
        write_image(&fx.root.join("copy_a/01.jpg"), &bytes_a);
        write_image(&fx.root.join("copy_a/02.jpg"), &bytes_b);
        write_image(&fx.root.join("copy_b/01.jpg"), &bytes_a);
        write_image(&fx.root.join("copy_b/02.jpg"), &bytes_b);
        fx.sync();
        fx.runtime.block_on(async {
            for rel in ["copy_a", "copy_b"] {
                let id = fx.id_for_rel(rel);
                let set = list_image_sets(&fx.library_id)
                    .await
                    .expect("sets")
                    .into_iter()
                    .find(|s| s.image_set_id == id)
                    .expect("set");
                assert_ne!(set.name, "Secret");
            }
        });
    });
}

#[test]
fn no_prior_fingerprint_skips_retroactive_rekey() {
    common::with_global_db(|| {
        let fx = Fixture::new("no_retro.sqlite");
        let old_id = fx.id_for_rel("album");
        fx.sync();
        fx.runtime.block_on(async {
            update_image_set_user_meta(
                &old_id,
                UpdateImageSetUserMetaDto {
                    name: Some("Secret".into()),
                    ..Default::default()
                },
            )
            .await
            .expect("meta");
            connection()
                .expect("db")
                .execute(Statement::from_sql_and_values(
                    sea_orm::DatabaseBackend::Sqlite,
                    "DELETE FROM image_set_content_fingerprints WHERE image_set_id = ?",
                    [old_id.clone().into()],
                ))
                .await
                .expect("drop fp");
        });
        fs::rename(fx.root.join("album"), fx.root.join("renamed")).expect("rename");
        fx.sync();
        fx.runtime.block_on(async {
            let set = list_image_sets(&fx.library_id)
                .await
                .expect("sets")
                .into_iter()
                .find(|s| s.relative_path == "renamed")
                .expect("renamed");
            assert_ne!(set.name, "Secret");
        });
    });
}

#[test]
fn path_migration_preserves_trash_on_disk() {
    common::with_global_db(|| {
        let fx = Fixture::new("trash_migrate.sqlite");
        fx.sync();
        let old_id = fx.id_for_rel("album");
        fx.runtime
            .block_on(trash_image_sets(vec![old_id.clone()]))
            .expect("trash");
        fs::rename(fx.root.join("album"), fx.root.join("renamed")).expect("rename");
        fx.sync();
        let new_id = fx.id_for_rel("renamed");
        fx.runtime.block_on(async {
            assert!(is_image_set_trashed(&new_id).await.expect("trash"));
        });
    });
}