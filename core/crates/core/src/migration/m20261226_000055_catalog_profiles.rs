use sea_orm_migration::prelude::*;
#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let db = manager.get_connection();
        db.execute_unprepared("ALTER TABLE comic_authors ADD COLUMN role TEXT NOT NULL DEFAULT '';
 ALTER TABLE comic_tags ADD COLUMN association TEXT;
 UPDATE comic_tags SET association=hex(randomblob(16));
 CREATE TABLE series_tags(series_id TEXT NOT NULL REFERENCES series(series_id) ON DELETE CASCADE ON UPDATE CASCADE,tag_name TEXT NOT NULL REFERENCES tags(name) ON DELETE CASCADE,association TEXT,PRIMARY KEY(series_id,tag_name));
 CREATE TABLE series_authors(series_id TEXT NOT NULL REFERENCES series(series_id) ON DELETE CASCADE ON UPDATE CASCADE,author_id INTEGER NOT NULL REFERENCES authors(id) ON DELETE CASCADE,role TEXT NOT NULL DEFAULT '',PRIMARY KEY(series_id,author_id));").await?;
        for (kind,parent,columns) in [("comic","comics","path,library_id,deleted_at,resource_type"),("series","series","folder_path,library_id,name,name_locked,serialization_status,serialization_status_locked,total_count,total_count_locked")] {
 let id=format!("{kind}_id");
 let extra=if kind=="series" {"description TEXT, published_at INTEGER,"} else {"volume TEXT,"};
 db.execute_unprepared(&format!("CREATE TABLE {kind}_profile({id} TEXT PRIMARY KEY NOT NULL REFERENCES {parent}({id}) ON DELETE CASCADE ON UPDATE CASCADE,
 {extra} original TEXT,chinese TEXT,aliases TEXT NOT NULL DEFAULT '[]', preference TEXT NOT NULL DEFAULT 'chinese', locks TEXT NOT NULL DEFAULT '[]',cover BLOB, version TEXT NOT NULL DEFAULT (hex(randomblob(16))));
 INSERT INTO {kind}_profile({id}) SELECT {id} FROM {parent};
 CREATE TRIGGER profile_{kind}_init AFTER INSERT ON {parent} BEGIN INSERT INTO {kind}_profile({id}) VALUES(NEW.{id}); END;
 CREATE TRIGGER profile_{kind}_tag_id AFTER INSERT ON {kind}_tags WHEN NEW.association IS NULL BEGIN UPDATE {kind}_tags SET association=hex(randomblob(16)) WHERE {id}=NEW.{id} AND tag_name=NEW.tag_name; END;
 CREATE TRIGGER profile_{kind}_author_name AFTER UPDATE OF name ON authors WHEN NEW.name IS NOT OLD.name BEGIN UPDATE {kind}_profile SET version=hex(randomblob(16)) WHERE {id} IN (SELECT {id} FROM {kind}_authors WHERE author_id=NEW.id); END;")).await?;
 let changed=columns.split(',').map(|column|format!("NEW.{column} IS NOT OLD.{column}")).collect::<Vec<_>>().join(" OR ");
 db.execute_unprepared(&format!("CREATE TRIGGER profile_{kind}_parent AFTER UPDATE ON {parent} WHEN {changed} BEGIN UPDATE {kind}_profile SET version=hex(randomblob(16)) WHERE {id}=NEW.{id}; END;
 CREATE TRIGGER profile_{kind}_move AFTER UPDATE OF {id} ON {kind}_profile BEGIN UPDATE {kind}_profile SET version=hex(randomblob(16)) WHERE {id}=NEW.{id}; END;")).await?;
 let mut tables=vec![format!("{kind}_tags"),format!("{kind}_authors")];
 if kind=="comic" {tables.extend(["comic_meta","comic_parodies","comic_characters"].map(String::from));}
 for table in tables {for (event,row) in [("INSERT","NEW"),("DELETE","OLD"),("UPDATE","NEW")] {
 db.execute_unprepared(&format!("CREATE TRIGGER profile_{table}_{event} AFTER {event} ON {table} BEGIN UPDATE {kind}_profile SET version=hex(randomblob(16)) WHERE {id}={row}.{id}; END;")).await?;
 }}
 }
        Ok(())
    }
    async fn down(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let db = manager.get_connection();
        for table in [
            "comic_meta",
            "comic_parodies",
            "comic_characters",
            "comic_tags",
            "comic_authors",
        ] {
            for event in ["INSERT", "DELETE", "UPDATE"] {
                db.execute_unprepared(&format!("DROP TRIGGER profile_{table}_{event}"))
                    .await?;
            }
        }
        for kind in ["comic", "series"] {
            db.execute_unprepared(&format!("DROP TRIGGER profile_{kind}_init; DROP TRIGGER profile_{kind}_parent; DROP TRIGGER profile_{kind}_author_name; DROP TABLE {kind}_profile;")).await?;
        }
        db.execute_unprepared("DROP TABLE series_tags; DROP TABLE series_authors; DROP TRIGGER profile_comic_tag_id; ALTER TABLE comic_tags DROP COLUMN association; ALTER TABLE comic_authors DROP COLUMN role;").await?;
        Ok(())
    }
}
