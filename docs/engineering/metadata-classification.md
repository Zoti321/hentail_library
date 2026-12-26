# Metadata classification

Use [ADR-0096](../adr/0096-stable-metadata-chip-catalogs.md) for identity and transaction boundaries. The public Core API lives in `chip_catalog`. The Flutter module `comic_metadata` owns dictionary management and selection. Browse consumers store IDs per Library.

## Editing and synchronization

Read an initial Comic selection before editing. Submit only changed catalogs. An empty selection clears a catalog. Preview destructive changes for each Comic and commit against the same baseline. If the baseline has changed, reload before retrying. Manual changes lock the affected classifications. Imported scan fields resolve Character, Parody and Tag by semantic key even after a display rename. Keep Series, Author and Language on their own contracts.

Edit Artwork associations on the Artwork. Rebuild the Image set union inside the same transaction, excluding trashed Artworks. A single-select catalog can yield multiple values in the union. Use the user's content visibility when calculating author statistics and opening related resources.

For source suggestions follow [ADR-0093](../adr/0093-explicit-network-metadata-scraping.md). Preview with the source, entry, field and completeness flag. Review removals separately. A missing mapping for a custom field grants no write permission. A partial result cannot withdraw prior support. Undo must check the committed version and current locks. Network adapters and batch scheduling belong to the scraping subsystem.

## Exchange and recovery

Dictionary JSON transfers definitions. Legacy arrays and objects containing a tags array default to Tag. Verify that importing twice leaves both the entry count and existing resource links unchanged. A schema 2 backup carries associations and catalog locks. Test restoration in a separate database with matching resources. Schema 1 uses the legacy named-field import path. Standard ComicInfo output only receives supported fields.

## Regression checks

From `core/` run `cargo test --test chip_catalog --test chip_browse --test metadata_backup_import --test metadata_backup_export --test image_set_artwork --test comic_meta_locks --test author_stable_identity --test named_facet --test named_facet_rename_merge --test content_path_migration`. From `app/` run `flutter test test/features/comic_metadata test/features/comic/presentation/views test/features/library_browse test/features/image_set_library`.

For a manual upgrade check, start with a legacy library containing unused labels and a locked Comic. Create a second catalog with the same label, attach both, then merge one label into another. Restart the application and verify saved filters. Group a multi-valued resource under each matching label and verify the unassigned group separately. Export a backup, change both the lock and the associations, restore, then compare with the pre-export state.
