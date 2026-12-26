#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]

//! Artwork auto-catalog after Image set sync (ADR-0079 / #681).

mod common;

use std::fs;
use std::path::Path;

use hentai_core::{
    build_artwork_read_pages, build_image_set_read_pages, count_trashed_artworks, create_artwork,
    create_image_set_local_library, create_sync_handle, delete_image_set_images_on_disk,
    get_artwork_facets, get_image_set_facet_cache, init_db_at_path, list_artworks,
    list_image_set_images, list_image_sets, list_trashed_artwork_entries, merge_artworks,
    move_artwork_pages, open_artwork_reader, open_image_set_reader, purge_artwork_pages,
    purge_artworks, reorder_artwork_pages, reorder_artworks, restore_artwork_pages,
    restore_artworks, set_image_set_resource_mutation, split_artwork, sync_library,
    trash_artwork_pages, trash_artworks, update_artwork_facets, update_artwork_links,
    update_artwork_title, HentaiErrorCode, SyncScanMode, UpdateArtworkFacetsDto,
};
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

    fn set_id(&self, relative_path: &str) -> String {
        self.runtime
            .block_on(list_image_sets(&self.library_id))
            .expect("sets")
            .into_iter()
            .find(|s| s.relative_path == relative_path)
            .expect("set")
            .image_set_id
    }
}

fn write_jpg(path: &Path, tag: &[u8]) {
    fs::create_dir_all(path.parent().expect("parent")).expect("mkdir");
    fs::write(path, tag).expect("write");
}

async fn verify_artwork_selection(
    library: &str,
    set_id: &str,
    artwork_id: &str,
    catalog_id: i64,
    chip: i64,
) {
    use hentai_core::chip_catalog::*;
    update_artwork_chips(
        library,
        artwork_id,
        vec![selection::ComicCatalogDraft {
            catalog_id,
            chip_ids: vec![chip],
        }],
    )
    .await
    .unwrap();
    assert_eq!(
        owner_chips("ImageSet", set_id, false).await.unwrap()[0].chip_id,
        chip
    );
    assert_eq!(
        owner_chips("Artwork", artwork_id, false).await.unwrap()[0].chip_id,
        chip
    );
    update_artwork_chips(
        library,
        artwork_id,
        vec![selection::ComicCatalogDraft {
            catalog_id,
            chip_ids: vec![],
        }],
    )
    .await
    .unwrap();
}

#[test]
fn stable_chips_survive_artwork_regrouping() {
    use hentai_core::chip_catalog::*;
    common::with_global_db(|| {
        let fixture = Fixture::new("stable_artwork_chips.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        fixture.sync();
        let set_id = fixture.set_id("album");
        fixture.runtime.block_on(async {
            let library = &fixture.library_id;
            let artworks = list_artworks(library, &set_id).await.unwrap();
            let target = &artworks[0];
            let source = &artworks[1];
            update_artwork_facets(
                library,
                &source.artwork_id,
                UpdateArtworkFacetsDto {
                    tags: Some(vec!["Watercolor".into()]),
                    ..Default::default()
                },
            )
            .await
            .unwrap();
            let chip = resolve_legacy_chip("Tag".into(), "Watercolor".into())
                .await
                .unwrap()
                .unwrap();
            let catalog = create_chip_catalog("Style".into()).await.unwrap();
            apply_chip_operation(
                ChipOperation::Move {
                    chip_ids: vec![chip],
                    target_catalog_id: catalog.id,
                },
                true,
                vec![],
                vec![],
            )
            .await
            .unwrap();
            verify_artwork_selection(library, &set_id, &target.artwork_id, catalog.id, chip).await;
            let merged = merge_artworks(
                library,
                &target.artwork_id,
                std::slice::from_ref(&source.artwork_id),
            )
            .await
            .unwrap();
            assert_eq!(
                list_metadata_chips(Some(catalog.id)).await.unwrap()[0].artwork_ids,
                vec![merged.artwork_id.clone()]
            );
            let split = split_artwork(
                library,
                &merged.artwork_id,
                &[merged.page_image_ids[0].clone()],
                None,
            )
            .await
            .unwrap();
            let mut expected = vec![merged.artwork_id.clone(), split.artwork_id.clone()];
            expected.sort();
            assert_eq!(
                list_metadata_chips(Some(catalog.id)).await.unwrap()[0].artwork_ids,
                expected
            );
            let regrouped =
                create_artwork(library, &set_id, &split.page_image_ids, Some("Regrouped"))
                    .await
                    .unwrap();
            let mut expected = vec![merged.artwork_id.clone(), regrouped.artwork_id.clone()];
            expected.sort();
            assert_eq!(
                list_metadata_chips(Some(catalog.id)).await.unwrap()[0].artwork_ids,
                expected
            );
            move_artwork_pages(
                library,
                &regrouped.artwork_id,
                &merged.artwork_id,
                &regrouped.page_image_ids,
            )
            .await
            .unwrap();
            assert_eq!(
                list_metadata_chips(Some(catalog.id)).await.unwrap()[0].artwork_ids,
                vec![merged.artwork_id.clone()]
            );
            assert_eq!(list_artworks(library, &set_id).await.unwrap().len(), 1);
        });
    });
}

#[test]
fn single_select_rejects_artwork_regrouping_atomically() {
    use hentai_core::chip_catalog::*;
    common::with_global_db(|| {
        let fixture = Fixture::new("single_artwork_chips.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        fixture.sync();
        let set_id = fixture.set_id("album");
        fixture.runtime.block_on(async {
            let library = &fixture.library_id;
            let artworks = list_artworks(library, &set_id).await.unwrap();
            for (artwork, tag) in artworks.iter().zip(["First", "Second"]) {
                update_artwork_facets(
                    library,
                    &artwork.artwork_id,
                    UpdateArtworkFacetsDto {
                        tags: Some(vec![tag.into()]),
                        ..Default::default()
                    },
                )
                .await
                .unwrap();
            }
            let mut catalog = list_chip_catalogs()
                .await
                .unwrap()
                .into_iter()
                .find(|c| c.semantic.as_deref() == Some("Tag"))
                .unwrap();
            catalog.single_select = true;
            update_chip_catalog(catalog).await.unwrap();
            let target = &artworks[0];
            let source = &artworks[1];
            assert!(merge_artworks(
                library,
                &target.artwork_id,
                std::slice::from_ref(&source.artwork_id)
            )
            .await
            .is_err());
            assert!(move_artwork_pages(
                library,
                &source.artwork_id,
                &target.artwork_id,
                &source.page_image_ids
            )
            .await
            .is_err());
            let pages = artworks
                .iter()
                .flat_map(|a| a.page_image_ids.clone())
                .collect::<Vec<_>>();
            assert!(create_artwork(library, &set_id, &pages, Some("Conflict"))
                .await
                .is_err());
            let after = list_artworks(library, &set_id).await.unwrap();
            assert_eq!(after.len(), artworks.len());
            for before in &artworks {
                assert_eq!(
                    after
                        .iter()
                        .find(|a| a.artwork_id == before.artwork_id)
                        .unwrap()
                        .page_image_ids,
                    before.page_image_ids
                );
            }
            assert_eq!(
                get_artwork_facets(library, &target.artwork_id)
                    .await
                    .unwrap()
                    .tags,
                vec!["First"]
            );
            assert_eq!(
                get_artwork_facets(library, &source.artwork_id)
                    .await
                    .unwrap()
                    .tags,
                vec!["Second"]
            );
            assert_eq!(
                get_image_set_facet_cache(&set_id).await.unwrap().tags,
                vec!["First", "Second"]
            );
        });
    });
}

#[test]
fn sync_auto_catalogs_pn_group_and_one_to_one() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_auto_catalog.sqlite");
        write_jpg(&fixture.root.join("album/131992113_p0-櫻木真乃.png"), b"p0");
        write_jpg(&fixture.root.join("album/131992113_p1-櫻木真乃.png"), b"p1");
        write_jpg(
            &fixture
                .root
                .join("album/119301095_p3-94. 孕ませ奴隷セレナ.png"),
            b"p3",
        );
        write_jpg(&fixture.root.join("album/loose.jpg"), b"loose");
        fixture.sync();

        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        assert_eq!(images.len(), 4);

        let by_name: std::collections::HashMap<&str, &str> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.as_str()))
            .collect();
        let p0 = by_name["131992113_p0-櫻木真乃.png"].to_string();
        let p1 = by_name["131992113_p1-櫻木真乃.png"].to_string();
        let p3 = by_name["119301095_p3-94. 孕ませ奴隷セレナ.png"].to_string();
        let loose = by_name["loose.jpg"].to_string();

        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("artworks");
        assert_eq!(artworks.len(), 3);

        let grouped = artworks
            .iter()
            .find(|a| a.title == "櫻木真乃")
            .expect("pn group");
        assert_eq!(grouped.page_image_ids, vec![p0.clone(), p1.clone()]);

        let single_pn = artworks
            .iter()
            .find(|a| a.title == "94. 孕ませ奴隷セレナ")
            .expect("pn single");
        assert_eq!(single_pn.page_image_ids, vec![p3]);

        let one_to_one = artworks.iter().find(|a| a.title == "loose").expect("1:1");
        assert_eq!(one_to_one.page_image_ids, vec![loose]);

        // Strategy A: already-owned images are not regrouped on later sync.
        write_jpg(&fixture.root.join("album/131992113_p2-櫻木真乃.png"), b"p2");
        fixture.sync();
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images2");
        let p2 = images
            .iter()
            .find(|i| i.name == "131992113_p2-櫻木真乃.png")
            .expect("p2")
            .image_set_image_id
            .clone();
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("artworks2");
        let still_grouped = artworks
            .iter()
            .find(|a| a.artwork_id == grouped.artwork_id)
            .expect("kept group");
        assert_eq!(
            still_grouped.page_image_ids,
            vec![p0, p1],
            "strategy A: owned pages stay put"
        );
        let new_page = artworks
            .iter()
            .find(|a| a.page_image_ids == vec![p2.clone()])
            .expect("new unowned p2 as own Artwork");
        assert_eq!(new_page.title, "櫻木真乃");
        assert_ne!(new_page.artwork_id, grouped.artwork_id);
        assert_eq!(artworks.len(), 4);
    });
}

#[test]
// Keep the complete curation lifecycle in one shared database fixture.
#[allow(clippy::too_many_lines)]
fn forbid_empty_create_and_curate_title_links_reorder_merge_split_move() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_curate.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        write_jpg(&fixture.root.join("album/c.jpg"), b"c");
        write_jpg(&fixture.root.join("album/d.jpg"), b"d");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let by_name: std::collections::HashMap<&str, String> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.clone()))
            .collect();
        let a = by_name["a.jpg"].clone();
        let b = by_name["b.jpg"].clone();
        let c = by_name["c.jpg"].clone();
        let d = by_name["d.jpg"].clone();

        let err = fixture
            .runtime
            .block_on(create_artwork(
                &fixture.library_id,
                &set_id,
                &[],
                Some("Nope"),
            ))
            .expect_err("empty");
        assert_eq!(err.code, HentaiErrorCode::Validation);

        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list");
        assert_eq!(artworks.len(), 4);
        let a_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![a.clone()])
            .expect("a")
            .artwork_id
            .clone();
        let b_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![b.clone()])
            .expect("b")
            .artwork_id
            .clone();
        let c_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![c.clone()])
            .expect("c")
            .artwork_id
            .clone();
        let d_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![d.clone()])
            .expect("d")
            .artwork_id
            .clone();

        fixture
            .runtime
            .block_on(update_artwork_title(&fixture.library_id, &a_art, "Alpha"))
            .expect("title");
        fixture
            .runtime
            .block_on(update_artwork_links(
                &fixture.library_id,
                &a_art,
                &["https://example.com/a".into()],
            ))
            .expect("links");
        let err = fixture
            .runtime
            .block_on(update_artwork_links(
                &fixture.library_id,
                &a_art,
                &["not-a-url".into()],
            ))
            .expect_err("bad url");
        assert_eq!(err.code, HentaiErrorCode::Validation);

        fixture
            .runtime
            .block_on(reorder_artworks(
                &fixture.library_id,
                &set_id,
                &[d_art.clone(), c_art.clone(), b_art.clone(), a_art.clone()],
            ))
            .expect("reorder artworks");
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list2");
        assert_eq!(
            listed
                .iter()
                .map(|x| x.artwork_id.as_str())
                .collect::<Vec<_>>(),
            vec![
                d_art.as_str(),
                c_art.as_str(),
                b_art.as_str(),
                a_art.as_str()
            ]
        );
        assert_eq!(listed[3].title, "Alpha");
        assert_eq!(listed[3].links, vec!["https://example.com/a".to_string()]);

        let merged = fixture
            .runtime
            .block_on(merge_artworks(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&b_art),
            ))
            .expect("merge");
        assert_eq!(merged.page_image_ids, vec![a.clone(), b.clone()]);
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list3");
        assert_eq!(listed.len(), 3);
        assert!(!listed.iter().any(|x| x.artwork_id == b_art));

        fixture
            .runtime
            .block_on(reorder_artwork_pages(
                &fixture.library_id,
                &a_art,
                &[b.clone(), a.clone()],
            ))
            .expect("reorder pages");
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list4");
        let a_row = listed.iter().find(|x| x.artwork_id == a_art).expect("a");
        assert_eq!(a_row.page_image_ids, vec![b.clone(), a.clone()]);

        let split = fixture
            .runtime
            .block_on(split_artwork(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&a),
                Some("SplitA"),
            ))
            .expect("split");
        assert_eq!(split.title, "SplitA");
        assert_eq!(split.page_image_ids, vec![a]);
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list5");
        let a_row = listed.iter().find(|x| x.artwork_id == a_art).expect("a");
        assert_eq!(a_row.page_image_ids, vec![b]);

        fixture
            .runtime
            .block_on(move_artwork_pages(
                &fixture.library_id,
                &c_art,
                &d_art,
                std::slice::from_ref(&c),
            ))
            .expect("move");
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list6");
        assert!(!listed.iter().any(|x| x.artwork_id == c_art));
        let d_row = listed.iter().find(|x| x.artwork_id == d_art).expect("d");
        assert_eq!(d_row.page_image_ids, vec![d, c]);
    });
}

#[test]
// Keep the complete curation lifecycle in one shared database fixture.
#[allow(clippy::too_many_lines)]
fn artwork_and_page_trash_restore_purge_respect_mutation_gate() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_trash.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        write_jpg(&fixture.root.join("album/c.jpg"), b"c");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let by_name: std::collections::HashMap<&str, String> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.clone()))
            .collect();
        let a = by_name["a.jpg"].clone();
        let b = by_name["b.jpg"].clone();
        let c = by_name["c.jpg"].clone();
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list");
        let a_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![a.clone()])
            .expect("a")
            .artwork_id
            .clone();
        let b_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![b.clone()])
            .expect("b")
            .artwork_id
            .clone();
        let c_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![c.clone()])
            .expect("c")
            .artwork_id
            .clone();

        // Merge a+b so we can page-trash both without deleting Artwork row.
        let multi = fixture
            .runtime
            .block_on(merge_artworks(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&b_art),
            ))
            .expect("merge");
        assert_eq!(multi.page_image_ids.len(), 2);

        fixture
            .runtime
            .block_on(trash_artwork_pages(
                &fixture.library_id,
                &a_art,
                &[a.clone(), b.clone()],
            ))
            .expect("page trash");
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list hidden");
        assert!(
            !listed.iter().any(|x| x.artwork_id == a_art),
            "all pages trashed hides Artwork without Artwork-trash"
        );
        assert!(listed.iter().any(|x| x.artwork_id == c_art));

        fixture
            .runtime
            .block_on(restore_artwork_pages(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&a),
            ))
            .expect("restore one page");
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list after restore page");
        let a_row = listed
            .iter()
            .find(|x| x.artwork_id == a_art)
            .expect("a back");
        assert_eq!(a_row.page_image_ids, vec![a.clone()]);

        fixture
            .runtime
            .block_on(trash_artworks(
                &fixture.library_id,
                std::slice::from_ref(&c_art),
            ))
            .expect("trash artwork");
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list after artwork trash");
        assert!(!listed.iter().any(|x| x.artwork_id == c_art));

        fixture
            .runtime
            .block_on(restore_artworks(
                &fixture.library_id,
                std::slice::from_ref(&c_art),
            ))
            .expect("restore artwork");
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list after restore artwork");
        assert!(listed.iter().any(|x| x.artwork_id == c_art));

        // Purge without mutation fails and leaves disk file.
        fixture
            .runtime
            .block_on(trash_artworks(
                &fixture.library_id,
                std::slice::from_ref(&c_art),
            ))
            .expect("trash for purge");
        let err = fixture
            .runtime
            .block_on(purge_artworks(
                &fixture.library_id,
                std::slice::from_ref(&c_art),
            ))
            .expect_err("mutation off");
        assert_eq!(err.code, HentaiErrorCode::Validation);
        assert!(fixture.root.join("album/c.jpg").exists());

        fixture
            .runtime
            .block_on(set_image_set_resource_mutation(&fixture.library_id, true))
            .expect("mutation on");
        fixture
            .runtime
            .block_on(purge_artworks(
                &fixture.library_id,
                std::slice::from_ref(&c_art),
            ))
            .expect("purge artwork");
        assert!(!fixture.root.join("album/c.jpg").exists());
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list after purge");
        assert!(!listed.iter().any(|x| x.artwork_id == c_art));

        fixture
            .runtime
            .block_on(trash_artwork_pages(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&a),
            ))
            .expect("trash last visible page");
        // b still page-trashed from earlier; a now trashed → empty visible; purge a removes last page → Artwork gone.
        // Restore b first so Artwork still has a page-trashed page to purge, then trash a again...
        // Actually a was the only visible page; after trash_artwork_pages(a), both a and b are page-trashed.
        // Purge a (last? no both exist). Purge both pages.
        fixture
            .runtime
            .block_on(purge_artwork_pages(&fixture.library_id, &a_art, &[a, b]))
            .expect("purge pages");
        assert!(!fixture.root.join("album/a.jpg").exists());
        assert!(!fixture.root.join("album/b.jpg").exists());
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("empty set artworks");
        assert_eq!(listed, Vec::<hentai_core::ArtworkDto>::new());
    });
}

#[test]
fn read_construction_single_artwork_and_whole_set_flatten() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_read.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        write_jpg(&fixture.root.join("album/c.jpg"), b"c");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let by_name: std::collections::HashMap<&str, String> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.clone()))
            .collect();
        let a = by_name["a.jpg"].clone();
        let b = by_name["b.jpg"].clone();
        let c = by_name["c.jpg"].clone();
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list");
        let a_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![a.clone()])
            .expect("a")
            .artwork_id
            .clone();
        let b_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![b.clone()])
            .expect("b")
            .artwork_id
            .clone();
        let c_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![c.clone()])
            .expect("c")
            .artwork_id
            .clone();

        fixture
            .runtime
            .block_on(merge_artworks(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&b_art),
            ))
            .expect("merge");
        fixture
            .runtime
            .block_on(reorder_artworks(
                &fixture.library_id,
                &set_id,
                &[c_art, a_art.clone()],
            ))
            .expect("reorder");
        fixture
            .runtime
            .block_on(trash_artwork_pages(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&b),
            ))
            .expect("hide b");

        let single = fixture
            .runtime
            .block_on(build_artwork_read_pages(&fixture.library_id, &a_art))
            .expect("single");
        assert_eq!(
            single
                .iter()
                .map(|p| p.image_set_image_id.as_str())
                .collect::<Vec<_>>(),
            vec![a.as_str()]
        );

        let flatten = fixture
            .runtime
            .block_on(build_image_set_read_pages(&fixture.library_id, &set_id))
            .expect("flatten");
        assert_eq!(
            flatten
                .iter()
                .map(|p| p.image_set_image_id.as_str())
                .collect::<Vec<_>>(),
            vec![c.as_str(), a.as_str()]
        );

        let session = fixture
            .runtime
            .block_on(open_image_set_reader(&fixture.library_id, &set_id, 1))
            .expect("set reader");
        assert_eq!(session.pages.len(), 2);
        assert_eq!(session.start_index, 1);
        assert_eq!(session.pages[1].image_set_image_id, a);

        let artwork_session = fixture
            .runtime
            .block_on(open_artwork_reader(&fixture.library_id, &a_art, 0))
            .expect("artwork reader");
        assert_eq!(artwork_session.pages.len(), 1);
        assert_eq!(artwork_session.pages[0].image_set_image_id, a);
    });
}

fn set_artwork_tags(fixture: &Fixture, artwork_id: &str, tags: &[&str]) {
    fixture
        .runtime
        .block_on(update_artwork_facets(
            &fixture.library_id,
            artwork_id,
            UpdateArtworkFacetsDto {
                tags: Some(tags.iter().map(std::string::ToString::to_string).collect()),
                ..Default::default()
            },
        ))
        .expect("artwork tags");
}

fn set_cache_tags(fixture: &Fixture, set_id: &str) -> Vec<String> {
    let mut tags = fixture
        .runtime
        .block_on(get_image_set_facet_cache(set_id))
        .expect("cache")
        .tags;
    tags.sort();
    tags
}

#[test]
fn facet_cache_follows_page_moves_creates_and_purges() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_facet_cache.sqlite");
        for n in ["a", "b", "c", "d"] {
            write_jpg(&fixture.root.join(format!("album/{n}.jpg")), n.as_bytes());
        }
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let by_name: std::collections::HashMap<&str, String> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.clone()))
            .collect();
        let (a, b, c, d) = (
            by_name["a.jpg"].clone(),
            by_name["b.jpg"].clone(),
            by_name["c.jpg"].clone(),
            by_name["d.jpg"].clone(),
        );
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list");
        let art_of = |page: &str| {
            artworks
                .iter()
                .find(|x| x.page_image_ids == vec![page.to_string()])
                .expect("artwork of page")
                .artwork_id
                .clone()
        };
        let (a_art, b_art, c_art, d_art) = (art_of(&a), art_of(&b), art_of(&c), art_of(&d));
        set_artwork_tags(&fixture, &a_art, &["alpha"]);
        set_artwork_tags(&fixture, &b_art, &["beta"]);
        set_artwork_tags(&fixture, &c_art, &["gamma"]);
        set_artwork_tags(&fixture, &d_art, &["delta"]);
        assert_eq!(
            set_cache_tags(&fixture, &set_id),
            vec!["alpha", "beta", "delta", "gamma"]
        );

        // move_artwork_pages empties and deletes b_art; its bindings move to a_art.
        fixture
            .runtime
            .block_on(move_artwork_pages(
                &fixture.library_id,
                &b_art,
                &a_art,
                std::slice::from_ref(&b),
            ))
            .expect("move");
        assert_eq!(
            set_cache_tags(&fixture, &set_id),
            vec!["alpha", "beta", "delta", "gamma"],
            "move that empties source keeps its bindings on target"
        );

        // create_artwork detaches c from c_art (emptied); the new Artwork copies c_art's bindings.
        fixture
            .runtime
            .block_on(create_artwork(
                &fixture.library_id,
                &set_id,
                std::slice::from_ref(&c),
                Some("C"),
            ))
            .expect("create");
        assert_eq!(
            set_cache_tags(&fixture, &set_id),
            vec!["alpha", "beta", "delta", "gamma"],
            "create from owned pages copies owner bindings"
        );

        // purge_artwork_pages removes the last page of d_art.
        fixture
            .runtime
            .block_on(set_image_set_resource_mutation(&fixture.library_id, true))
            .expect("mutation on");
        fixture
            .runtime
            .block_on(trash_artwork_pages(
                &fixture.library_id,
                &d_art,
                std::slice::from_ref(&d),
            ))
            .expect("trash page");
        fixture
            .runtime
            .block_on(purge_artwork_pages(
                &fixture.library_id,
                &d_art,
                std::slice::from_ref(&d),
            ))
            .expect("purge page");
        assert_eq!(
            set_cache_tags(&fixture, &set_id),
            vec!["alpha", "beta", "gamma"],
            "purge that removes last page drops its bindings from cache"
        );
    });
}

#[test]
fn create_and_split_reject_trashed_pages_without_reviving_them() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_trashed_revive.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let by_name: std::collections::HashMap<&str, String> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.clone()))
            .collect();
        let (a, b) = (by_name["a.jpg"].clone(), by_name["b.jpg"].clone());
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list");
        let a_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![a.clone()])
            .expect("a")
            .artwork_id
            .clone();
        let b_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![b.clone()])
            .expect("b")
            .artwork_id
            .clone();
        fixture
            .runtime
            .block_on(move_artwork_pages(
                &fixture.library_id,
                &b_art,
                &a_art,
                std::slice::from_ref(&b),
            ))
            .expect("merge pages");
        fixture
            .runtime
            .block_on(trash_artwork_pages(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&b),
            ))
            .expect("trash b");

        let err = fixture
            .runtime
            .block_on(create_artwork(
                &fixture.library_id,
                &set_id,
                std::slice::from_ref(&b),
                Some("X"),
            ))
            .expect_err("create with trashed page");
        assert_eq!(err.code, HentaiErrorCode::Validation);

        let err = fixture
            .runtime
            .block_on(split_artwork(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&b),
                Some("Y"),
            ))
            .expect_err("split trashed page");
        assert_eq!(err.code, HentaiErrorCode::Validation);

        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list after rejects");
        let a_row = listed.iter().find(|x| x.artwork_id == a_art).expect("a");
        assert_eq!(a_row.page_image_ids, vec![a], "trashed page stays hidden");
        assert_eq!(listed.len(), 1);
    });
}

#[test]
fn purge_commits_catalog_before_unlinking_disk_files() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_purge_order.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let a = images[0].image_set_image_id.clone();
        let art = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list")[0]
            .artwork_id
            .clone();
        fixture
            .runtime
            .block_on(trash_artwork_pages(
                &fixture.library_id,
                &art,
                std::slice::from_ref(&a),
            ))
            .expect("trash page");
        fixture
            .runtime
            .block_on(set_image_set_resource_mutation(&fixture.library_id, true))
            .expect("mutation on");

        // Make the file unremovable: a directory at the page path fails remove_file.
        let file = fixture.root.join("album/a.jpg");
        fs::remove_file(&file).expect("rm file");
        fs::create_dir_all(&file).expect("dir in place of file");
        fs::write(file.join("keep"), b"k").expect("child");

        fixture
            .runtime
            .block_on(purge_artwork_pages(
                &fixture.library_id,
                &art,
                std::slice::from_ref(&a),
            ))
            .expect_err("unlink of directory fails after commit");

        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images after");
        assert!(
            !images.iter().any(|i| i.image_set_image_id == a),
            "catalog row committed before unlink"
        );
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list after");
        assert_eq!(listed, [] as [hentai_core::ArtworkDto; 0]);
    });
}

#[test]
fn deleting_or_removing_images_prunes_emptied_artworks_and_facet_cache() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_prune.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        write_jpg(&fixture.root.join("album/c.jpg"), b"c");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let by_name: std::collections::HashMap<&str, String> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.clone()))
            .collect();
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list");
        let art_of = |page: &str| {
            artworks
                .iter()
                .find(|x| x.page_image_ids == vec![by_name[page].clone()])
                .expect("artwork of page")
                .artwork_id
                .clone()
        };
        let (a_art, b_art) = (art_of("a.jpg"), art_of("b.jpg"));
        set_artwork_tags(&fixture, &a_art, &["alpha"]);
        set_artwork_tags(&fixture, &b_art, &["beta"]);

        // Set-level disk delete removes image rows; their Artwork must go too.
        fixture
            .runtime
            .block_on(set_image_set_resource_mutation(&fixture.library_id, true))
            .expect("mutation on");
        fixture
            .runtime
            .block_on(delete_image_set_images_on_disk(
                &fixture.library_id,
                &set_id,
                &[by_name["a.jpg"].clone()],
            ))
            .expect("delete a");
        assert!(
            fixture
                .runtime
                .block_on(get_artwork_facets(&fixture.library_id, &a_art))
                .is_err(),
            "emptied Artwork pruned after image delete"
        );
        assert_eq!(set_cache_tags(&fixture, &set_id), vec!["beta"]);

        // Removing a file outside the app and re-syncing prunes the same way.
        fs::remove_file(fixture.root.join("album/b.jpg")).expect("rm b");
        fixture.sync();
        assert!(
            fixture
                .runtime
                .block_on(get_artwork_facets(&fixture.library_id, &b_art))
                .is_err(),
            "emptied Artwork pruned after sync removal"
        );
        assert_eq!(
            set_cache_tags(&fixture, &set_id),
            [] as [std::string::String; 0]
        );
    });
}

#[test]
fn move_and_split_reject_duplicate_page_ids() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_dup_pages.sqlite");
        for n in ["a", "b", "c", "d"] {
            write_jpg(&fixture.root.join(format!("album/{n}.jpg")), n.as_bytes());
        }
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let by_name: std::collections::HashMap<&str, String> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.clone()))
            .collect();
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list");
        let art_of = |page: &str| {
            artworks
                .iter()
                .find(|x| x.page_image_ids == vec![by_name[page].clone()])
                .expect("artwork of page")
                .artwork_id
                .clone()
        };
        let (a_art, b_art, c_art, d_art) = (
            art_of("a.jpg"),
            art_of("b.jpg"),
            art_of("c.jpg"),
            art_of("d.jpg"),
        );
        fixture
            .runtime
            .block_on(merge_artworks(&fixture.library_id, &a_art, &[b_art, c_art]))
            .expect("merge abc");
        let (a, b) = (by_name["a.jpg"].clone(), by_name["b.jpg"].clone());

        let err = fixture
            .runtime
            .block_on(split_artwork(
                &fixture.library_id,
                &a_art,
                &[a.clone(), a],
                None,
            ))
            .expect_err("split duplicate");
        assert_eq!(err.code, HentaiErrorCode::Validation);

        let err = fixture
            .runtime
            .block_on(move_artwork_pages(
                &fixture.library_id,
                &a_art,
                &d_art,
                &[b.clone(), b],
            ))
            .expect_err("move duplicate");
        assert_eq!(err.code, HentaiErrorCode::Validation);

        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list after rejects");
        assert_eq!(listed.len(), 2);
        let a_row = listed.iter().find(|x| x.artwork_id == a_art).expect("a");
        assert_eq!(a_row.page_image_ids.len(), 3);
    });
}

#[test]
fn renaming_image_set_directory_keeps_artwork_membership() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_rename_set.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let before = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("before");
        assert_eq!(before.len(), 2);
        let kept = before[0].artwork_id.clone();
        fixture
            .runtime
            .block_on(update_artwork_title(&fixture.library_id, &kept, "Kept"))
            .expect("title");

        fs::rename(fixture.root.join("album"), fixture.root.join("album2")).expect("rename");
        fixture.sync();
        let new_set_id = fixture.set_id("album2");
        let after = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &new_set_id))
            .expect("after");
        assert_eq!(after.len(), 2, "artworks follow the renamed set");
        assert!(
            after
                .iter()
                .any(|x| x.title == "Kept" && x.page_image_ids.len() == 1),
            "Artwork membership and title survive the set path migration"
        );
        assert!(after.iter().all(|x| x.image_set_id == new_set_id));
    });
}

#[test]
fn merge_carries_source_facet_bindings_onto_target() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_merge_facets.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list");
        let target = artworks[0].artwork_id.clone();
        let source = artworks[1].artwork_id.clone();
        set_artwork_tags(&fixture, &target, &["alpha"]);
        set_artwork_tags(&fixture, &source, &["beta"]);

        fixture
            .runtime
            .block_on(merge_artworks(&fixture.library_id, &target, &[source]))
            .expect("merge");

        let facets = fixture
            .runtime
            .block_on(get_artwork_facets(&fixture.library_id, &target))
            .expect("target facets");
        assert_eq!(facets.tags, vec!["alpha".to_string(), "beta".to_string()]);
        assert_eq!(set_cache_tags(&fixture, &set_id), vec!["alpha", "beta"]);
    });
}

#[test]
fn cover_is_first_non_trashed_page_and_chip_needs_multiple_pages() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_cover_rule.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let by_name: std::collections::HashMap<&str, String> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.clone()))
            .collect();
        let a = by_name["a.jpg"].clone();
        let b = by_name["b.jpg"].clone();
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list");
        let a_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![a.clone()])
            .expect("a")
            .artwork_id
            .clone();
        let b_art = artworks
            .iter()
            .find(|x| x.page_image_ids == vec![b.clone()])
            .expect("b")
            .artwork_id
            .clone();
        let multi = fixture
            .runtime
            .block_on(merge_artworks(&fixture.library_id, &a_art, &[b_art]))
            .expect("merge");
        assert_eq!(multi.page_image_ids, vec![a.clone(), b.clone()]);

        fixture
            .runtime
            .block_on(trash_artwork_pages(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&a),
            ))
            .expect("trash first page");
        let listed = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list after trash");
        let row = listed
            .iter()
            .find(|x| x.artwork_id == a_art)
            .expect("artwork still visible");
        assert_eq!(
            row.page_image_ids,
            vec![b.clone()],
            "cover moves to next non-trashed page"
        );
        assert_eq!(
            row.page_image_ids.len(),
            1,
            "single non-trashed page: no chip"
        );

        fixture
            .runtime
            .block_on(restore_artwork_pages(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&a),
            ))
            .expect("restore first page");
        let restored = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list after restore");
        let row = restored
            .iter()
            .find(|x| x.artwork_id == a_art)
            .expect("restored artwork");
        assert_eq!(
            row.page_image_ids,
            vec![a, b],
            "cover returns to first page in page order"
        );
        assert!(row.page_image_ids.len() > 1, "multi-page: chip eligible");
    });
}

#[test]
fn split_copies_source_facets_and_emptied_move_keeps_them_on_target() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_facet_copy.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        write_jpg(&fixture.root.join("album/c.jpg"), b"c");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let images = fixture
            .runtime
            .block_on(list_image_set_images(&fixture.library_id, &set_id))
            .expect("images");
        let by_name: std::collections::HashMap<&str, String> = images
            .iter()
            .map(|i| (i.name.as_str(), i.image_set_image_id.clone()))
            .collect();
        let a = by_name["a.jpg"].clone();
        let b = by_name["b.jpg"].clone();
        let c = by_name["c.jpg"].clone();
        let artworks = fixture
            .runtime
            .block_on(list_artworks(&fixture.library_id, &set_id))
            .expect("list");
        let find = |page: &str| {
            artworks
                .iter()
                .find(|x| x.page_image_ids == vec![page.to_string()])
                .expect("artwork")
                .artwork_id
                .clone()
        };
        let a_art = find(&a);
        let b_art = find(&b);
        let c_art = find(&c);
        set_artwork_tags(&fixture, &a_art, &["alpha"]);
        set_artwork_tags(&fixture, &c_art, &["gamma"]);

        // Merge a+b, then split b out: the new Artwork copies the source's bindings.
        fixture
            .runtime
            .block_on(merge_artworks(&fixture.library_id, &a_art, &[b_art]))
            .expect("merge");
        let split = fixture
            .runtime
            .block_on(split_artwork(
                &fixture.library_id,
                &a_art,
                std::slice::from_ref(&b),
                None,
            ))
            .expect("split");
        let split_facets = fixture
            .runtime
            .block_on(get_artwork_facets(&fixture.library_id, &split.artwork_id))
            .expect("split facets");
        assert_eq!(
            split_facets.tags,
            vec!["alpha".to_string()],
            "new Artwork copies source T/P/C"
        );
        let source_facets = fixture
            .runtime
            .block_on(get_artwork_facets(&fixture.library_id, &a_art))
            .expect("source facets");
        assert_eq!(
            source_facets.tags,
            vec!["alpha".to_string()],
            "source keeps its own bindings"
        );

        // Moving c (its only page) empties c; its bindings survive on the target.
        fixture
            .runtime
            .block_on(move_artwork_pages(
                &fixture.library_id,
                &c_art,
                &a_art,
                std::slice::from_ref(&c),
            ))
            .expect("move");
        let target_facets = fixture
            .runtime
            .block_on(get_artwork_facets(&fixture.library_id, &a_art))
            .expect("target facets");
        assert_eq!(
            target_facets.tags,
            vec!["alpha".to_string(), "gamma".to_string()],
            "emptied source bindings move to target"
        );
    });
}

#[test]
fn count_trashed_artworks_matches_hidden_artworks_in_default_listing() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_trashed_count.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let lib = fixture.library_id.clone();
        let count = |fx: &Fixture| {
            fx.runtime
                .block_on(count_trashed_artworks(&lib, &set_id))
                .expect("count")
        };
        assert_eq!(count(&fixture), 0);

        let artworks = fixture
            .runtime
            .block_on(list_artworks(&lib, &set_id))
            .expect("list");
        assert_eq!(artworks.len(), 2);
        fixture
            .runtime
            .block_on(trash_artworks(&lib, &[artworks[0].artwork_id.clone()]))
            .expect("trash artwork");
        assert_eq!(count(&fixture), 1);
        assert_eq!(
            fixture
                .runtime
                .block_on(list_artworks(&lib, &set_id))
                .expect("list")
                .len(),
            1
        );

        let page = artworks[1].page_image_ids[0].clone();
        fixture
            .runtime
            .block_on(trash_artwork_pages(&lib, &artworks[1].artwork_id, &[page]))
            .expect("trash last page");
        assert_eq!(
            count(&fixture),
            2,
            "all pages trashed hides the Artwork too"
        );
    });
}

#[test]
fn list_trashed_artwork_entries_lists_trashed_artworks_and_pages() {
    common::with_global_db(|| {
        let fixture = Fixture::new("artwork_trashed_entries.sqlite");
        write_jpg(&fixture.root.join("album/a.jpg"), b"a");
        write_jpg(&fixture.root.join("album/b.jpg"), b"b");
        fixture.sync();
        let set_id = fixture.set_id("album");
        let lib = fixture.library_id.clone();
        let entries = |fx: &Fixture| {
            fx.runtime
                .block_on(list_trashed_artwork_entries(&lib, &set_id))
                .expect("entries")
        };
        assert_eq!(
            entries(&fixture),
            [] as [hentai_core::TrashedArtworkEntry; 0]
        );

        let artworks = fixture
            .runtime
            .block_on(list_artworks(&lib, &set_id))
            .expect("list");
        assert_eq!(artworks.len(), 2);
        fixture
            .runtime
            .block_on(trash_artworks(&lib, &[artworks[0].artwork_id.clone()]))
            .expect("trash artwork");
        let page = artworks[1].page_image_ids[0].clone();
        fixture
            .runtime
            .block_on(trash_artwork_pages(
                &lib,
                &artworks[1].artwork_id,
                std::slice::from_ref(&page),
            ))
            .expect("trash page");

        let got = entries(&fixture);
        assert_eq!(got.len(), 2);
        assert!(got[0].artwork_trashed);
        assert_eq!(got[0].trashed_page_image_ids, artworks[0].page_image_ids);
        assert!(!got[1].artwork_trashed);
        assert_eq!(got[1].trashed_page_image_ids, vec![page]);
    });
}
