#![allow(clippy::unwrap_used, clippy::expect_used, clippy::panic)]
mod common;
use hentai_core::ChipMatch::{All, Any, Exclude, Unassigned};
use hentai_core::{chip_catalog::selection::*, chip_catalog::*, *};

#[test]
fn comics_query_catalogs_by_identity_and_page_each_membership() {
    common::with_local_library(
        "chip-browse.sqlite",
        &[("a.cbz", 1), ("b.cbz", 1), ("c.cbz", 1)],
        |library, rt| {
            rt.block_on(async {
                let query = |filters, group_catalog_id| {
                    fetch_comics_browse_page(
                        PageRequestDto {
                            page: 1,
                            page_size: 10,
                        },
                        ComicFilterDto {
                            library_id: Some(library.library_id.clone()),
                            chips: ChipBrowse {
                                filters,
                                group_catalog_id,
                            },
                            ..Default::default()
                        },
                        ComicGrouping::None,
                        ComicSortOptionDto::default(),
                    )
                };
                let ids: Vec<_> = query(vec![], None)
                    .await
                    .unwrap()
                    .items
                    .into_iter()
                    .map(|c| c.comic_id)
                    .collect();
                let style = create_chip_catalog("Style".into()).await.unwrap().id;
                let genre = create_chip_catalog("Genre".into()).await.unwrap().id;
                let chip = |catalog, name: &str| {
                    create_metadata_chip(catalog, name.to_owned(), String::new(), vec![])
                };
                let a = chip(style, "a").await.unwrap().id;
                let b = chip(style, "b").await.unwrap().id;
                let other = chip(genre, "a").await.unwrap().id;
                let baseline = read_comic_chip_selection(library.library_id.clone(), ids.clone())
                    .await
                    .unwrap();
                let draft = |n: usize, catalogs| ComicChipDraft {
                    comic_id: ids[n].clone(),
                    catalogs,
                    ..Default::default()
                };
                let set = |catalog_id, chip_ids| ComicCatalogDraft {
                    catalog_id,
                    chip_ids,
                };
                apply_comic_chip_drafts(
                    library.library_id.clone(),
                    baseline,
                    vec![
                        draft(0, vec![set(style, vec![a, b])]),
                        draft(1, vec![set(style, vec![b]), set(genre, vec![other])]),
                    ],
                    true,
                )
                .await
                .unwrap();
                let bucket = |catalog_id, mode, chip_ids| ChipFilter {
                    catalog_id,
                    mode,
                    chip_ids,
                };
                for (filters, expected) in [
                    (vec![bucket(style, Any, vec![a, b])], vec![0, 1]),
                    (vec![bucket(style, All, vec![a, b])], vec![0]),
                    (vec![bucket(style, Exclude, vec![a])], vec![1, 2]),
                    (vec![bucket(style, Unassigned, vec![])], vec![2]),
                    (
                        vec![bucket(style, Any, vec![b]), bucket(genre, Any, vec![other])],
                        vec![1],
                    ),
                ] {
                    let page = query(filters, None).await.unwrap();
                    assert_eq!(
                        page.items.iter().map(|c| &c.comic_id).collect::<Vec<_>>(),
                        expected
                            .into_iter()
                            .map(|i: usize| &ids[i])
                            .collect::<Vec<_>>()
                    );
                }
                let grouped = query(vec![], Some(style)).await.unwrap();
                assert_eq!(grouped.total_count, 4);
                assert_eq!(
                    grouped
                        .items
                        .iter()
                        .map(|c| c.group_chip_name.as_deref())
                        .collect::<Vec<_>>(),
                    vec![Some("a"), Some("b"), Some("b"), None]
                );
            });
        },
    );
}

#[test]
fn merge_redirects_follow_chains_then_disappear_on_deletion() {
    common::with_local_library("chip-redirects.sqlite", &[("a.cbz", 1)], |_, rt| {
        rt.block_on(async {
            let first = create_chip_catalog("A".into()).await.unwrap().id;
            let second = create_chip_catalog("B".into()).await.unwrap().id;
            let chip = |catalog, name: &str| {
                create_metadata_chip(catalog, name.to_owned(), String::new(), vec![])
            };
            let a = chip(first, "a").await.unwrap().id;
            let b = chip(first, "b").await.unwrap().id;
            let c = chip(second, "b").await.unwrap().id;
            apply_chip_operation(
                ChipOperation::Merge {
                    source_ids: vec![a],
                    target_id: b,
                },
                true,
                vec![],
                vec![],
            )
            .await
            .unwrap();
            apply_chip_operation(
                ChipOperation::MergeCatalog {
                    source_id: first,
                    target_id: second,
                },
                true,
                vec![],
                vec![],
            )
            .await
            .unwrap();
            let redirects = chip_browse_redirects().await.unwrap();
            assert_eq!(redirects.chips.get(&a), Some(&c));
            assert_eq!(redirects.chips.get(&b), Some(&c));
            assert_eq!(redirects.catalogs.get(&first), Some(&second));
            apply_chip_operation(
                ChipOperation::DeleteCatalog { catalog_id: second },
                true,
                vec![],
                vec![],
            )
            .await
            .unwrap();
            let redirects = chip_browse_redirects().await.unwrap();
            assert!(redirects.chips.is_empty());
            assert!(redirects.catalogs.is_empty());
        });
    });
}
