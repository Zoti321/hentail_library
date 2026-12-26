use sea_orm::{ConnectionTrait, Statement, TransactionTrait};
use sea_orm_migration::prelude::*;

#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        // SQLite migrations are not automatically transactional in SeaORM. Include
        // all copies, compatibility views and derived projections in one write set.
        let txn = manager.get_connection().begin().await?;
        create_tables(&txn).await?;
        migrate_builtin_catalogs(&txn).await?;
        install_projection_triggers(&txn).await?;
        revision_triggers(&txn).await?;
        txn.execute_unprepared(
            "DELETE FROM image_set_chips;
            INSERT OR IGNORE INTO image_set_chips SELECT a.image_set_id,j.chip_id
            FROM artwork_chips j JOIN artworks a ON a.artwork_id=j.artwork_id WHERE a.trashed=0;",
        )
        .await?;
        crate::search::reindex_all_search_docs(&txn)
            .await
            .map_err(|e| DbErr::Migration(e.to_string()))?;
        txn.commit().await?;
        Ok(())
    }

    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Err(DbErr::Migration(
            "restore the pre-upgrade snapshot to roll back stable chip identities".into(),
        ))
    }
}

async fn stage_legacy_names(
    txn: &sea_orm::DatabaseTransaction,
    dictionary: &str,
) -> Result<(), DbErr> {
    txn.execute_unprepared(
        "CREATE TEMP TABLE chip_legacy_names (legacy_name TEXT PRIMARY KEY, name TEXT NOT NULL);",
    )
    .await?;
    let names = txn
        .query_all(Statement::from_string(
            sea_orm::DatabaseBackend::Sqlite,
            format!("SELECT name FROM {dictionary}"),
        ))
        .await?;
    for row in names {
        let legacy_name: String = row.try_get("", "name")?;
        // SQLite trim() handles only ASCII spaces; match the public API's Rust trim().
        let name = legacy_name.trim();
        if name.is_empty() {
            return Err(DbErr::Migration(format!(
                "{dictionary} contains an empty name after trimming"
            )));
        }
        txn.execute(Statement::from_sql_and_values(
            sea_orm::DatabaseBackend::Sqlite,
            "INSERT INTO chip_legacy_names(legacy_name,name) VALUES (?,?)",
            [legacy_name.as_str().into(), name.into()],
        ))
        .await?;
    }
    Ok(())
}

async fn create_tables(txn: &sea_orm::DatabaseTransaction) -> Result<(), DbErr> {
    txn.execute_unprepared(
            "CREATE TABLE chip_catalogs (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                semantic TEXT UNIQUE CHECK(semantic IN ('Character','Parody','Tag')),
                name TEXT NOT NULL CHECK(length(trim(name))>0),
                icon TEXT NOT NULL DEFAULT '', color TEXT NOT NULL DEFAULT '',
                sort_order INTEGER NOT NULL DEFAULT 0,
                visible INTEGER NOT NULL DEFAULT 1 CHECK(visible IN (0,1)),
                single_select INTEGER NOT NULL DEFAULT 0 CHECK(single_select IN (0,1))
            );
            INSERT INTO chip_catalogs(semantic,name,sort_order) VALUES
                ('Character','人物',0),('Parody','作品',1),('Tag','标签',2);
            CREATE TRIGGER protect_chip_catalog_delete BEFORE DELETE ON chip_catalogs
                WHEN OLD.semantic IS NOT NULL BEGIN SELECT RAISE(ABORT,'built-in catalog'); END;
            CREATE TRIGGER protect_chip_catalog_semantic BEFORE UPDATE OF semantic ON chip_catalogs
                WHEN NEW.semantic IS NOT OLD.semantic BEGIN SELECT RAISE(ABORT,'immutable semantic'); END;
            CREATE TABLE metadata_chips (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                catalog_id INTEGER NOT NULL REFERENCES chip_catalogs(id) ON DELETE CASCADE,
                name TEXT NOT NULL CHECK(length(trim(name))>0 AND name=trim(name)),
                description TEXT NOT NULL DEFAULT '', UNIQUE(catalog_id,name)
            );
            CREATE TABLE chip_redirects (
                old_id INTEGER PRIMARY KEY, target_id INTEGER NOT NULL REFERENCES metadata_chips(id) ON DELETE CASCADE
            );
            CREATE TABLE chip_catalog_redirects (
                old_id INTEGER PRIMARY KEY, target_id INTEGER NOT NULL REFERENCES chip_catalogs(id) ON DELETE CASCADE
            );
            CREATE TABLE chip_aliases (
                chip_id INTEGER NOT NULL REFERENCES metadata_chips(id) ON DELETE CASCADE,
                name TEXT NOT NULL CHECK(length(trim(name))>0 AND name=trim(name)),
                PRIMARY KEY(chip_id,name)
            );
            CREATE TABLE comic_chips (
                comic_id TEXT NOT NULL REFERENCES comics(comic_id) ON DELETE CASCADE ON UPDATE CASCADE,
                chip_id INTEGER NOT NULL REFERENCES metadata_chips(id) ON DELETE CASCADE,
                association TEXT NOT NULL DEFAULT (hex(randomblob(16))), PRIMARY KEY(comic_id,chip_id)
            );
            CREATE TABLE artwork_chips (
                artwork_id TEXT NOT NULL REFERENCES artworks(artwork_id) ON DELETE CASCADE ON UPDATE CASCADE,
                chip_id INTEGER NOT NULL REFERENCES metadata_chips(id) ON DELETE CASCADE,
                PRIMARY KEY(artwork_id,chip_id)
            );
            CREATE TABLE image_set_chips (
                image_set_id TEXT NOT NULL REFERENCES image_sets(image_set_id) ON DELETE CASCADE ON UPDATE CASCADE,
                chip_id INTEGER NOT NULL REFERENCES metadata_chips(id) ON DELETE CASCADE,
                PRIMARY KEY(image_set_id,chip_id)
            );
            CREATE TABLE comic_chip_locks (
                comic_id TEXT NOT NULL REFERENCES comics(comic_id) ON DELETE CASCADE ON UPDATE CASCADE,
                catalog_id INTEGER NOT NULL REFERENCES chip_catalogs(id) ON DELETE CASCADE,
                PRIMARY KEY(comic_id,catalog_id)
            );",
        ).await?;
    Ok(())
}

async fn revision_triggers(txn: &sea_orm::DatabaseTransaction) -> Result<(), DbErr> {
    for (op, row) in [("INSERT", "NEW"), ("DELETE", "OLD"), ("UPDATE", "NEW")] {
        txn.execute_unprepared(&format!(
            "CREATE TRIGGER revision_comic_chips_{op} AFTER {op} ON comic_chips BEGIN
                 UPDATE library_catalog_revisions SET revision=revision+1 WHERE library_id=
                 (SELECT library_id FROM comics WHERE comic_id={row}.comic_id); END;"
        ))
        .await?;
    }
    txn.execute_unprepared("CREATE TRIGGER revision_chip_update AFTER UPDATE ON metadata_chips BEGIN
        UPDATE library_catalog_revisions SET revision=revision+1 WHERE library_id IN
        (SELECT c.library_id FROM comics c JOIN comic_chips j ON j.comic_id=c.comic_id WHERE j.chip_id=NEW.id); END;").await?;
    Ok(())
}

async fn install_projection_triggers(txn: &sea_orm::DatabaseTransaction) -> Result<(), DbErr> {
    // Built-in lock columns remain the compatibility write surface; triggers
    // keep their ID-keyed projection in the same transaction in both directions.
    for (op, row, value) in [("INSERT", "NEW", 1), ("DELETE", "OLD", 0)] {
        txn.execute_unprepared(&format!(
                "CREATE TRIGGER chip_locks_{op} AFTER {op} ON comic_chip_locks BEGIN
                 UPDATE comic_meta SET
                 characters_locked=CASE WHEN {row}.catalog_id=(SELECT id FROM chip_catalogs WHERE semantic='Character') THEN {value} ELSE characters_locked END,
                 parodies_locked=CASE WHEN {row}.catalog_id=(SELECT id FROM chip_catalogs WHERE semantic='Parody') THEN {value} ELSE parodies_locked END,
                 tags_locked=CASE WHEN {row}.catalog_id=(SELECT id FROM chip_catalogs WHERE semantic='Tag') THEN {value} ELSE tags_locked END
                 WHERE comic_id={row}.comic_id; END;"
            )).await?;
    }
    for kind in ["series", "comic"] {
        for (op, row) in [("INSERT", "NEW"), ("UPDATE", "NEW"), ("DELETE", "OLD")] {
            txn.execute_unprepared(&format!("CREATE TRIGGER profile_{kind}_chips_{op} AFTER {op} ON {kind}_chips BEGIN
                   UPDATE {kind}_profile SET version=hex(randomblob(16)) WHERE {kind}_id={row}.{kind}_id; END;")).await?;
        }
        txn.execute_unprepared(&format!("CREATE TRIGGER profile_{kind}_chip_changed AFTER UPDATE OF name,catalog_id ON metadata_chips BEGIN
                 UPDATE {kind}_profile SET version=hex(randomblob(16)) WHERE {kind}_id IN (SELECT {kind}_id FROM {kind}_chips WHERE chip_id=NEW.id); END;")).await?;
    }
    Ok(())
}

async fn migrate_builtin_catalogs(txn: &sea_orm::DatabaseTransaction) -> Result<(), DbErr> {
    for (semantic, dictionary, column, lock) in [
        (
            "Character",
            "characters",
            "character_name",
            "characters_locked",
        ),
        ("Parody", "parodies", "parody_name", "parodies_locked"),
        ("Tag", "tags", "tag_name", "tags_locked"),
    ] {
        stage_legacy_names(txn, dictionary).await?;
        txn.execute_unprepared(&format!(
            "INSERT INTO metadata_chips(catalog_id,name)
                 SELECT c.id,d.name FROM chip_legacy_names d,chip_catalogs c
                 WHERE c.semantic='{semantic}' GROUP BY d.name;
                 INSERT INTO comic_chip_locks SELECT comic_id,c.id FROM comic_meta,chip_catalogs c
                 WHERE {lock}<>0 AND c.semantic='{semantic}';"
        ))
        .await?;
        if semantic == "Tag" {
            txn.execute_unprepared("CREATE TABLE series_chips(
                  series_id TEXT NOT NULL REFERENCES series(series_id) ON DELETE CASCADE ON UPDATE CASCADE,
                  chip_id INTEGER NOT NULL REFERENCES metadata_chips(id) ON DELETE CASCADE,
                  association TEXT NOT NULL DEFAULT (hex(randomblob(16))), PRIMARY KEY(series_id,chip_id));").await?;
        }
        for (prefix, owner) in [
            ("series", "series_id"),
            ("comic", "comic_id"),
            ("artwork", "artwork_id"),
            ("image_set", "image_set_id"),
        ] {
            if prefix == "series" && semantic != "Tag" {
                continue;
            }
            let profile = semantic == "Tag" && matches!(prefix, "comic" | "series");
            let association = if profile { ",association" } else { "" };
            let token = if profile {
                ",coalesce(j.association,hex(randomblob(16)))"
            } else {
                ""
            };
            let legacy = format!("{prefix}_{dictionary}");
            txn.execute_unprepared(&format!(
                    "INSERT OR IGNORE INTO {prefix}_chips({owner},chip_id{association})
                     SELECT j.{owner},m.id{token} FROM {legacy} j
                     JOIN chip_legacy_names d ON d.legacy_name=j.{column}
                     JOIN metadata_chips m ON m.name=d.name
                     JOIN chip_catalogs c ON c.id=m.catalog_id AND c.semantic='{semantic}';
                     DROP TABLE {legacy};
                     CREATE VIEW {legacy} AS SELECT j.{owner},m.name AS {column}{association}
                     FROM {prefix}_chips j JOIN metadata_chips m ON m.id=j.chip_id
                     JOIN chip_catalogs c ON c.id=m.catalog_id WHERE c.semantic='{semantic}';
                     CREATE TRIGGER {legacy}_insert INSTEAD OF INSERT ON {legacy} BEGIN
                     INSERT OR IGNORE INTO {prefix}_chips({owner},chip_id)
                     SELECT NEW.{owner},m.id FROM metadata_chips m JOIN chip_catalogs c ON c.id=m.catalog_id
                     WHERE c.semantic='{semantic}' AND m.name=trim(NEW.{column}); END;
                     CREATE TRIGGER {legacy}_delete INSTEAD OF DELETE ON {legacy} BEGIN
                     DELETE FROM {prefix}_chips WHERE {owner}=OLD.{owner} AND chip_id IN
                     (SELECT m.id FROM metadata_chips m JOIN chip_catalogs c ON c.id=m.catalog_id
                     WHERE c.semantic='{semantic}' AND m.name=OLD.{column}); END;
                     CREATE TRIGGER {legacy}_update INSTEAD OF UPDATE ON {legacy} BEGIN
                     DELETE FROM {prefix}_chips WHERE {owner}=OLD.{owner} AND chip_id IN
                     (SELECT m.id FROM metadata_chips m JOIN chip_catalogs c ON c.id=m.catalog_id
                     WHERE c.semantic='{semantic}' AND m.name=OLD.{column});
                     INSERT OR IGNORE INTO {prefix}_chips({owner},chip_id)
                     SELECT NEW.{owner},m.id FROM metadata_chips m JOIN chip_catalogs c ON c.id=m.catalog_id
                     WHERE c.semantic='{semantic}' AND m.name=trim(NEW.{column}); END;"
                )).await?;
        }
        txn.execute_unprepared(&format!(
                "DROP TABLE {dictionary};
                 CREATE VIEW {dictionary} AS SELECT m.name FROM metadata_chips m
                 JOIN chip_catalogs c ON c.id=m.catalog_id WHERE c.semantic='{semantic}';
                 CREATE TRIGGER {dictionary}_insert INSTEAD OF INSERT ON {dictionary} BEGIN
                 INSERT OR IGNORE INTO metadata_chips(catalog_id,name)
                 SELECT id,trim(NEW.name) FROM chip_catalogs WHERE semantic='{semantic}'; END;
                 CREATE TRIGGER {dictionary}_delete INSTEAD OF DELETE ON {dictionary} BEGIN
                 DELETE FROM metadata_chips WHERE name=OLD.name AND catalog_id=
                 (SELECT id FROM chip_catalogs WHERE semantic='{semantic}'); END;
                 CREATE TRIGGER {dictionary}_update INSTEAD OF UPDATE ON {dictionary} BEGIN
                 UPDATE metadata_chips SET name=trim(NEW.name) WHERE name=OLD.name AND catalog_id=
                 (SELECT id FROM chip_catalogs WHERE semantic='{semantic}'); END;
                 CREATE TRIGGER chip_lock_{dictionary}_insert AFTER INSERT ON comic_meta BEGIN
                 INSERT OR IGNORE INTO comic_chip_locks SELECT NEW.comic_id,id FROM chip_catalogs
                 WHERE semantic='{semantic}' AND NEW.{lock}<>0 AND NOT EXISTS (SELECT 1 FROM comic_chip_locks l WHERE l.comic_id=NEW.comic_id AND l.catalog_id=chip_catalogs.id); END;
                 CREATE TRIGGER chip_lock_{dictionary}_update AFTER UPDATE OF {lock} ON comic_meta BEGIN
                 DELETE FROM comic_chip_locks WHERE comic_id=NEW.comic_id AND catalog_id=
                 (SELECT id FROM chip_catalogs WHERE semantic='{semantic}') AND NEW.{lock}=0;
                 INSERT OR IGNORE INTO comic_chip_locks SELECT NEW.comic_id,id FROM chip_catalogs
                 WHERE semantic='{semantic}' AND NEW.{lock}<>0 AND NOT EXISTS (SELECT 1 FROM comic_chip_locks l WHERE l.comic_id=NEW.comic_id AND l.catalog_id=chip_catalogs.id); END;
                 DROP TABLE chip_legacy_names;"
            )).await?;
    }
    Ok(())
}
