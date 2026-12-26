use sea_orm::TransactionTrait;
use sea_orm_migration::prelude::*;

#[derive(DeriveMigrationName)]
pub struct Migration;

#[async_trait::async_trait]
impl MigrationTrait for Migration {
    async fn up(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        let txn = manager.get_connection().begin().await?;
        txn.execute_unprepared("CREATE TABLE chip_source_rules(
            source TEXT NOT NULL, field TEXT NOT NULL, target TEXT NOT NULL,
            catalog_id INTEGER REFERENCES chip_catalogs(id) ON DELETE CASCADE,
            policy TEXT NOT NULL, allow_create INTEGER NOT NULL, PRIMARY KEY(source,field));
            CREATE TABLE chip_source_history(
            operation TEXT PRIMARY KEY, comic_id TEXT NOT NULL REFERENCES comics(comic_id) ON DELETE CASCADE ON UPDATE CASCADE,
            plan TEXT NOT NULL, after_version TEXT NOT NULL, undone INTEGER NOT NULL DEFAULT 0);").await?;
        for (kind, id) in [("chip", "chip_id"), ("author", "author_id")] {
            txn.execute_unprepared(&format!("CREATE TABLE {kind}_source_support(
              comic_id TEXT NOT NULL,{id} INTEGER NOT NULL,source TEXT NOT NULL,entry TEXT NOT NULL,field TEXT NOT NULL,
              manual INTEGER NOT NULL,PRIMARY KEY(comic_id,{id},source,entry,field),
              FOREIGN KEY(comic_id,{id}) REFERENCES comic_{kind}s(comic_id,{id}) ON DELETE CASCADE ON UPDATE CASCADE);")).await?;
            for (op, row) in [("INSERT", "NEW"), ("UPDATE", "NEW"), ("DELETE", "OLD")] {
                txn.execute_unprepared(&format!("CREATE TRIGGER {kind}_source_{op} AFTER {op} ON {kind}_source_support
                  BEGIN UPDATE comic_profile SET version=hex(randomblob(16)) WHERE comic_id={row}.comic_id; END;")).await?;
            }
        }
        txn.commit().await
    }

    async fn down(&self, manager: &SchemaManager) -> Result<(), DbErr> {
        manager.get_connection().execute_unprepared("DROP TABLE author_source_support; DROP TABLE chip_source_support; DROP TABLE chip_source_history; DROP TABLE chip_source_rules;").await?;
        Ok(())
    }
}
