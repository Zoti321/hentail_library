use serde::{Deserialize, Serialize};

use crate::metadata_lock::normalize_match_tokens;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ComicFilterDto {
    #[serde(default)]
    pub chips: crate::ChipBrowse,
    pub show_r18: bool,
    pub query: Option<String>,
    pub resource_types: Vec<String>,
    pub content_ratings: Vec<String>,
    pub tags_all: Vec<String>,
    pub tags_any: Vec<String>,
    pub tags_exclude: Vec<String>,
    pub authors_all: Vec<String>,
    pub authors_any: Vec<String>,
    pub authors_exclude: Vec<String>,
    /// Language names to include (OR semantics); empty = no filter.
    pub languages: Vec<String>,
    /// Parody names that must all match (AND); empty = no filter.
    #[serde(default)]
    pub parodies_all: Vec<String>,
    /// Parody names that match any (OR); empty = no filter.
    #[serde(default)]
    pub parodies_any: Vec<String>,
    /// Parody names to exclude; empty = no filter.
    #[serde(default)]
    pub parodies_exclude: Vec<String>,
    /// Character names that must all match (AND); empty = no filter.
    #[serde(default)]
    pub characters_all: Vec<String>,
    /// Character names that match any (OR); empty = no filter.
    #[serde(default)]
    pub characters_any: Vec<String>,
    /// Character names to exclude; empty = no filter.
    #[serde(default)]
    pub characters_exclude: Vec<String>,
    /// Keep only Comics in **Needs metadata** state (see `GLOSSARY.md`).
    #[serde(default)]
    pub needs_metadata_only: bool,
    /// Explicit personal reading intent; None means no status filter.
    #[serde(default)]
    pub reading_status: Option<crate::ComicReadingStatus>,
    /// When `None`, browse APIs resolve to Current library.
    pub library_id: Option<String>,
}

impl Default for ComicFilterDto {
    fn default() -> Self {
        Self {
            chips: crate::ChipBrowse::default(),
            show_r18: true,
            query: None,
            resource_types: vec![],
            content_ratings: vec![],
            tags_all: vec![],
            tags_any: vec![],
            tags_exclude: vec![],
            authors_all: vec![],
            authors_any: vec![],
            authors_exclude: vec![],
            languages: vec![],
            parodies_all: vec![],
            parodies_any: vec![],
            parodies_exclude: vec![],
            characters_all: vec![],
            characters_any: vec![],
            characters_exclude: vec![],
            needs_metadata_only: false,
            reading_status: None,
            library_id: None,
        }
    }
}

impl ComicFilterDto {
    #[must_use]
    pub fn normalized(self) -> Self {
        Self {
            chips: self.chips,
            show_r18: self.show_r18,
            query: normalize_query(self.query),
            resource_types: self.resource_types,
            content_ratings: self.content_ratings,
            tags_all: normalize_match_tokens(&self.tags_all),
            tags_any: normalize_match_tokens(&self.tags_any),
            tags_exclude: normalize_match_tokens(&self.tags_exclude),
            authors_all: normalize_match_tokens(&self.authors_all),
            authors_any: normalize_match_tokens(&self.authors_any),
            authors_exclude: normalize_match_tokens(&self.authors_exclude),
            languages: normalize_match_tokens(&self.languages),
            parodies_all: normalize_match_tokens(&self.parodies_all),
            parodies_any: normalize_match_tokens(&self.parodies_any),
            parodies_exclude: normalize_match_tokens(&self.parodies_exclude),
            characters_all: normalize_match_tokens(&self.characters_all),
            characters_any: normalize_match_tokens(&self.characters_any),
            characters_exclude: normalize_match_tokens(&self.characters_exclude),
            needs_metadata_only: self.needs_metadata_only,
            reading_status: self.reading_status,
            library_id: self
                .library_id
                .map(|s| s.trim().to_string())
                .filter(|s| !s.is_empty()),
        }
    }
}

fn normalize_query(raw: Option<String>) -> Option<String> {
    raw.map(|s| s.trim().to_lowercase())
        .filter(|s| !s.is_empty())
}

/// Per-field locks for Comic metadata (Komga-style). Default: all unlocked.
///
/// FRB / JSON wire shape requires one bool per field name; a bitset would need custom serde.
#[expect(clippy::struct_excessive_bools)]
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ComicMetaLocks {
    pub title: bool,
    pub description: bool,
    pub published_at: bool,
    pub content_rating: bool,
    pub authors: bool,
    pub tags: bool,
    pub languages: bool,
    pub parodies: bool,
    pub characters: bool,
}

/// Comic 附着的 Author **引用投影**：`id` 是稳定身份（ADR-0024），
/// `name` 仅为当前显示名的只读投影，不是关联对象。
///
/// `id == None` 只出现在"仅有名字"的中间态（扫描结果 / 用户新输入的作者名），
/// 该状态不可作为跨模块引用使用。
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ComicAuthorDto {
    pub id: Option<i64>,
    pub name: String,
}

impl ComicAuthorDto {
    /// 由名字构造无 id 的中间态（仅写路径 / 扫描使用）。
    pub fn from_name(name: impl Into<String>) -> Self {
        Self {
            id: None,
            name: name.into(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ComicDto {
    #[serde(default)]
    pub resource_fingerprint: Option<crate::resource_verification::ResourceFingerprint>,
    pub comic_id: String,
    pub path: String,
    pub resource_type: String,
    pub resource_size: i64,
    pub created_at: i64,
    pub last_updated_at: i64,
    pub title: String,
    pub content_rating: String,
    pub page_count: i32,
    pub description: Option<String>,
    pub published_at: Option<i64>,
    pub last_read_time_ms: Option<i64>,
    pub authors: Vec<ComicAuthorDto>,
    pub tags: Vec<String>,
    /// Optional Language represented as a zero-or-one list for wire compatibility.
    #[serde(default)]
    pub languages: Vec<String>,
    /// Parody (IP / franchise) names attached to this Comic; empty = none.
    #[serde(default)]
    pub parodies: Vec<String>,
    /// Character names attached to this Comic; empty = none.
    #[serde(default)]
    pub characters: Vec<String>,
    #[serde(default)]
    pub locks: ComicMetaLocks,
    #[serde(default)]
    pub library_id: String,
}

impl ComicDto {
    /// Author 显示名列表：写路径（`replace_comic_authors`）与变更比对用；id 不参与。
    #[must_use]
    pub fn author_names(&self) -> Vec<String> {
        self.authors.iter().map(|a| a.name.clone()).collect()
    }
}

/// 由名字列表构造无 id 的引用投影（扫描 / 用户新输入）。
#[must_use]
pub fn author_refs_from_names(names: &[String]) -> Vec<ComicAuthorDto> {
    names
        .iter()
        .map(|n| ComicAuthorDto::from_name(n.clone()))
        .collect()
}

/// Keep the first stored Language; the list shape preserves backup/wire compatibility.
pub fn single_language(languages: &[String]) -> Vec<String> {
    languages
        .first()
        .map(|value| value.trim())
        .filter(|value| !value.is_empty())
        .map(str::to_owned)
        .into_iter()
        .collect()
}

/// Serialize the optional Language for the legacy JSON-list column.
#[must_use]
pub fn serialize_languages(languages: &[String]) -> String {
    serde_json::to_string(&single_language(languages)).unwrap_or_else(|_| "[]".to_string())
}

/// Parse Language list; invalid JSON → empty (unset).
#[must_use]
pub fn parse_languages_json(raw: &str) -> Vec<String> {
    let Ok(values) = serde_json::from_str::<Vec<String>>(raw) else {
        return Vec::new();
    };
    single_language(&values)
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PageRequestDto {
    pub page: i32,
    pub page_size: i32,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ComicSortFieldDto {
    #[default]
    Title,
    CreatedAt,
    LastUpdatedAt,
    PublishedAt,
    ReadAt,
    FileSize,
    PageCount,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct ComicSortOptionDto {
    #[serde(default)]
    pub field: ComicSortFieldDto,
    pub descending: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PagedComicResultDto {
    pub items: Vec<ComicDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
}

/// 库浏览列表瘦投影：卡面字段 + 自然序 Tag 名最多 3 个（不含 authors 等其它关系）。
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ComicBrowseItemDto {
    pub group_chip_name: Option<String>,
    pub comic_id: String,
    pub path: String,
    pub title: String,
    pub page_count: i32,
    /// Natural-sorted Tag names, capped at 3 for list-card chips.
    pub tag_names: Vec<String>,
    /// FTS hit snippet with `<<` / `>>` markers; `None` when no keyword query.
    #[serde(default)]
    pub search_snippet: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PagedComicBrowseResultDto {
    pub items: Vec<ComicBrowseItemDto>,
    pub total_count: i64,
    pub page: i32,
    pub page_size: i32,
    /// Populated when `total_count == 0` and a keyword was provided.
    #[serde(default)]
    pub suggestions: Vec<crate::search::SearchRelaxSuggestionDto>,
}

#[must_use]
pub fn now_ms() -> i64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| crate::util::milliseconds_to_i64(d.as_millis()))
}
