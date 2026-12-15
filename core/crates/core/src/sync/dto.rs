#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SyncLibraryPhaseDto {
    ClearingLibrary,
    Scanning,
    WritingDb,
    GeneratingThumbnails,
    Done,
    Failed,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum SyncScanMode {
    #[default]
    Incremental,
    Full,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SyncLibraryRouteDto {
    NoRootsNoop,
    NoRootsCleared,
    WithRoots,
}

#[derive(Debug, Clone, Default)]
pub struct LibrarySyncCountsDto {
    pub dir: i32,
    pub zip: i32,
    pub cbz: i32,
    pub epub: i32,
    pub cbr: i32,
    pub rar: i32,
    pub cb7: i32,
    pub sevenz: i32,
    pub pdf: i32,
}

#[derive(Debug, Clone)]
pub struct SyncLibraryProgressDto {
    /// The Library currently being reconciled in this Library sync run.
    ///
    /// This is populated for in-flight per-Library events. The whole-run Done
    /// event clears it so presentation consumers can return to idle cleanly.
    pub current_library_id: Option<String>,
    /// Library ids still waiting in the current all-Libraries run scope.
    ///
    /// The value is only sent when the active target changes. Flutter keeps
    /// the last value between progress events so file-level progress does not
    /// repeatedly serialize the complete run scope.
    pub queued_library_ids: Option<Vec<String>>,
    pub phase: SyncLibraryPhaseDto,
    pub route: SyncLibraryRouteDto,
    pub current_path: Option<String>,
    pub accepted_total: i32,
    pub counts: LibrarySyncCountsDto,
    pub removed_count: Option<i32>,
    pub added_count: Option<i32>,
    pub kept_count: Option<i32>,
    pub migrated_count: Option<i32>,
    pub thumbnail_total: Option<i32>,
    pub thumbnail_done: Option<i32>,
    pub thumbnail_failed_count: Option<i32>,
    pub error_message: Option<String>,
}

impl LibrarySyncCountsDto {
    pub fn bump(&mut self, resource_type: &str) {
        match resource_type {
            "dir" => self.dir += 1,
            "zip" => self.zip += 1,
            "cbz" => self.cbz += 1,
            "epub" => self.epub += 1,
            "cbr" => self.cbr += 1,
            "rar" => self.rar += 1,
            "cb7" => self.cb7 += 1,
            "sevenz" => self.sevenz += 1,
            "pdf" => self.pdf += 1,
            _ => {}
        }
    }
}
