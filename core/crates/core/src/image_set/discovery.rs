use std::path::Path;

use crate::error::HentaiError;
use crate::resource::{
    extension_lower, is_comic_image_extension, local_access, ResourceAccess, ResourceEntry,
    ResourceKind,
};
use crate::sync::SyncHandle;
use crate::util::u64_to_i64;

use super::dto::CarrierKind;

/// Kind string persisted on `unclassified_resources.kind`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum UnclassifiedKind {
    LooseImage,
    Zip,
    Rar,
    SevenZ,
}

impl UnclassifiedKind {
    pub(crate) fn as_str(self) -> &'static str {
        match self {
            Self::LooseImage => "loose_image",
            Self::Zip => "zip",
            Self::Rar => "rar",
            Self::SevenZ => "sevenz",
        }
    }

    fn from_archive(kind: CarrierKind) -> Option<Self> {
        match kind {
            CarrierKind::Loose => None,
            CarrierKind::Zip => Some(Self::Zip),
            CarrierKind::Rar => Some(Self::Rar),
            CarrierKind::SevenZ => Some(Self::SevenZ),
        }
    }
}

/// One first-level directory Image set. `complete` is false when any directory under the set
/// failed to list.
pub(crate) struct SetObs {
    pub relative_path: String,
    pub complete: bool,
    /// Loose images directly under the set root (`Set/name.ext` only).
    pub loose: Vec<String>,
}

impl SetObs {
    fn new(relative_path: &str) -> Self {
        Self {
            relative_path: relative_path.to_string(),
            complete: true,
            loose: Vec::new(),
        }
    }
}

pub(crate) struct UnclassifiedObs {
    pub relative_path: String,
    pub kind: UnclassifiedKind,
    pub observed_size: i64,
    pub observed_modified_ms: i64,
    /// First-level set directory name when the path lies under an Image set.
    pub set_relative_path: Option<String>,
}

pub(crate) struct LibraryObs {
    pub sets: Vec<SetObs>,
    pub unclassified: Vec<UnclassifiedObs>,
    pub warnings: Vec<String>,
}

struct WalkSetOutput<'a> {
    set: &'a mut SetObs,
    unclassified: &'a mut Vec<UnclassifiedObs>,
    warnings: &'a mut Vec<String>,
}

/// `None` when the sync was cancelled mid-walk; the caller must not write.
pub(crate) fn observe_library(
    root: &str,
    handle: &SyncHandle,
) -> Result<Option<LibraryObs>, HentaiError> {
    let entries = local_access().list(root)?;
    let mut obs = LibraryObs {
        sets: Vec::new(),
        unclassified: Vec::new(),
        warnings: Vec::new(),
    };
    for entry in &entries {
        if handle.is_cancelled() {
            return Ok(None);
        }
        match entry.kind {
            ResourceKind::Dir => {
                let mut set = SetObs::new(&entry.name);
                let mut output = WalkSetOutput {
                    set: &mut set,
                    unclassified: &mut obs.unclassified,
                    warnings: &mut obs.warnings,
                };
                walk_set(
                    &entry.location,
                    &entry.name,
                    &entry.name,
                    true,
                    &mut output,
                    handle,
                );
                obs.sets.push(set);
            }
            ResourceKind::File => {
                if let Some(row) =
                    classify_unclassified(entry, &entry.name, None, &mut obs.warnings)
                {
                    obs.unclassified.push(row);
                }
            }
        }
    }
    Ok((!handle.is_cancelled()).then_some(obs))
}

fn walk_set(
    location: &str,
    set_relative_path: &str,
    relative_path: &str,
    at_set_root: bool,
    output: &mut WalkSetOutput<'_>,
    handle: &SyncHandle,
) {
    let entries = match local_access().list(location) {
        Ok(entries) => entries,
        Err(err) => {
            output.set.complete = false;
            output.warnings.push(format!(
                "图集目录无法完整枚举，保留已有记录: {relative_path}: {}",
                err.message
            ));
            return;
        }
    };
    for entry in &entries {
        if handle.is_cancelled() {
            return;
        }
        let child = format!("{relative_path}/{}", entry.name);
        match entry.kind {
            ResourceKind::Dir => walk_set(
                &entry.location,
                set_relative_path,
                &child,
                false,
                output,
                handle,
            ),
            ResourceKind::File if at_set_root => {
                let path = Path::new(&entry.location);
                if is_comic_image_extension(&extension_lower(path)) {
                    output.set.loose.push(child);
                } else if let Some(row) = classify_unclassified(
                    entry,
                    &child,
                    Some(set_relative_path.to_string()),
                    &mut *output.warnings,
                ) {
                    output.unclassified.push(row);
                }
            }
            ResourceKind::File => {
                if let Some(row) = classify_unclassified(
                    entry,
                    &child,
                    Some(set_relative_path.to_string()),
                    &mut *output.warnings,
                ) {
                    output.unclassified.push(row);
                }
            }
        }
    }
}

fn classify_unclassified(
    entry: &ResourceEntry,
    relative_path: &str,
    set_relative_path: Option<String>,
    warnings: &mut Vec<String>,
) -> Option<UnclassifiedObs> {
    let path = Path::new(&entry.location);
    let kind = if is_comic_image_extension(&extension_lower(path)) {
        UnclassifiedKind::LooseImage
    } else {
        let archive = CarrierKind::archive_for_path(path)?;
        UnclassifiedKind::from_archive(archive)?
    };
    let (observed_size, observed_modified_ms) = match file_stat(&entry.location) {
        Ok(stat) => stat,
        Err(err) => {
            warnings.push(format!(
                "未分类资源无法读取属性，已跳过: {relative_path}: {}",
                err.message
            ));
            return None;
        }
    };
    Some(UnclassifiedObs {
        relative_path: relative_path.to_string(),
        kind,
        observed_size,
        observed_modified_ms,
        set_relative_path,
    })
}

fn file_stat(location: &str) -> Result<(i64, i64), HentaiError> {
    let stat = local_access()
        .stat(location)?
        .filter(|stat| stat.kind == ResourceKind::File)
        .ok_or_else(|| HentaiError::validation("文件不存在或不是文件"))?;
    Ok((u64_to_i64(stat.size), stat.modified_ms))
}
