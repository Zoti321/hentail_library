use sea_orm_migration::prelude::*;
#[derive(DeriveMigrationName)]
pub struct Migration;
#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        manager.get_connection().execute_unprepared("CREATE TABLE publication_date_tasks (task_id TEXT PRIMARY KEY NOT NULL,config TEXT NOT NULL,state TEXT NOT NULL,cancelled INTEGER NOT NULL DEFAULT 0);
            CREATE TABLE publication_date_attempts (task_id TEXT NOT NULL,comic_id TEXT NOT NULL,attempt INTEGER NOT NULL,snapshot TEXT NOT NULL,result TEXT,queued INTEGER NOT NULL DEFAULT 1,PRIMARY KEY(task_id,comic_id,attempt));
            CREATE TABLE publication_date_decisions (decision_id TEXT PRIMARY KEY NOT NULL,task_id TEXT NOT NULL,comic_id TEXT NOT NULL,attempt INTEGER NOT NULL,decision TEXT NOT NULL,outcome TEXT NOT NULL,error TEXT);
            CREATE INDEX publication_date_decisions_entry ON publication_date_decisions(task_id,comic_id,attempt);
            CREATE TABLE publication_date_versions (comic_id TEXT PRIMARY KEY NOT NULL,version INTEGER NOT NULL DEFAULT 0);
            INSERT INTO publication_date_versions SELECT comic_id,0 FROM comics;
            CREATE TRIGGER publication_date_version_insert AFTER INSERT ON comics BEGIN INSERT INTO publication_date_versions VALUES(NEW.comic_id,0) ON CONFLICT(comic_id) DO UPDATE SET version=version+1; END;
            CREATE TRIGGER publication_date_version_delete AFTER DELETE ON comics BEGIN UPDATE publication_date_versions SET version=version+1 WHERE comic_id=OLD.comic_id; END;
            CREATE TRIGGER publication_date_version_meta AFTER UPDATE OF published_at,published_at_locked ON comic_meta WHEN NEW.published_at IS NOT OLD.published_at OR NEW.published_at_locked <> OLD.published_at_locked BEGIN UPDATE publication_date_versions SET version=version+1 WHERE comic_id=NEW.comic_id; END;
            CREATE TRIGGER publication_date_version_identity AFTER UPDATE OF path,library_id,resource_type,deleted_at ON comics WHEN NEW.path<>OLD.path OR NEW.library_id<>OLD.library_id OR NEW.resource_type<>OLD.resource_type OR NEW.deleted_at IS NOT OLD.deleted_at BEGIN UPDATE publication_date_versions SET version=version+1 WHERE comic_id=NEW.comic_id; END;").await?;
        Ok(())
    }
    async fn down(&self, _manager: &SchemaManager) -> Result<(), DbErr> {
        Ok(())
    }
}
