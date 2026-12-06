use std::collections::{BTreeMap, BTreeSet};
use std::io::Cursor;

use crate::error::HentaiError;

use super::{
    system_time_to_ms, ResourceAccess, ResourceEntry, ResourceKind, ResourceStat, ResourceStream,
};
use std::time::SystemTime;

#[derive(Debug, Clone)]
enum FakeNode {
    Dir,
    File { bytes: Vec<u8>, modified_ms: i64 },
}

/// In-memory [`ResourceAccess`] for sync / open-stream tests without a real FS or `WebDAV`.
#[derive(Debug, Default, Clone)]
pub struct FakeResourceAccess {
    nodes: BTreeMap<String, FakeNode>,
    unreachable_message: Option<String>,
    denied_locations: BTreeSet<String>,
}

impl FakeResourceAccess {
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Mark all I/O as failing with a remote-access style error (auth / network).
    pub fn set_unreachable(&mut self, message: impl Into<String>) {
        self.unreachable_message = Some(message.into());
    }

    pub fn clear_unreachable(&mut self) {
        self.unreachable_message = None;
    }

    /// Mark [location] as permission-denied for stat/list/open.
    pub fn deny_location(&mut self, location: impl Into<String>) {
        let location = normalize_fake_location(&location.into());
        self.denied_locations.insert(location);
    }

    fn ensure_reachable(&self) -> Result<(), HentaiError> {
        if let Some(message) = &self.unreachable_message {
            let lower = message.to_ascii_lowercase();
            if lower.contains("401")
                || lower.contains("403")
                || lower.contains("auth")
                || message.contains("认证")
            {
                return Err(HentaiError::remote_auth_failed(message.clone()));
            }
            if lower.contains("tls") || lower.contains("certificate") || message.contains("证书")
            {
                return Err(HentaiError::remote_tls_failed(message.clone()));
            }
            return Err(HentaiError::remote_unreachable(message.clone()));
        }
        Ok(())
    }

    fn ensure_allowed(&self, location: &str) -> Result<(), HentaiError> {
        let location = normalize_fake_location(location);
        if self.denied_locations.contains(&location) {
            return Err(HentaiError::permission_denied(format!(
                "permission denied: {location}"
            )));
        }
        Ok(())
    }

    pub fn insert_dir(&mut self, location: impl Into<String>) {
        let raw = location.into();
        let location = normalize_fake_location(&raw);
        self.ensure_ancestors(&location);
        self.nodes.insert(location, FakeNode::Dir);
    }

    pub fn insert_file(&mut self, location: impl Into<String>, bytes: impl Into<Vec<u8>>) {
        let raw = location.into();
        let location = normalize_fake_location(&raw);
        self.ensure_ancestors(&location);
        self.nodes.insert(
            location,
            FakeNode::File {
                bytes: bytes.into(),
                modified_ms: system_time_to_ms(SystemTime::now()),
            },
        );
    }

    pub fn set_modified_ms(&mut self, location: &str, modified_ms: i64) {
        let location = normalize_fake_location(location);
        if let Some(FakeNode::File {
            modified_ms: slot, ..
        }) = self.nodes.get_mut(&location)
        {
            *slot = modified_ms;
        }
    }

    fn ensure_ancestors(&mut self, location: &str) {
        if let Some((scheme, rest)) = location.split_once("://") {
            let mut acc = format!("{scheme}://");
            let parts: Vec<&str> = rest.split('/').collect();
            for (index, part) in parts[..parts.len().saturating_sub(1)].iter().enumerate() {
                if index > 0 {
                    acc.push('/');
                }
                acc.push_str(part);
                self.nodes.entry(acc.clone()).or_insert(FakeNode::Dir);
            }
            return;
        }
        let parts: Vec<&str> = location.split('/').filter(|p| !p.is_empty()).collect();
        if parts.len() <= 1 {
            return;
        }
        let mut acc = String::new();
        for part in &parts[..parts.len() - 1] {
            if acc.is_empty() {
                if location.starts_with('/') {
                    acc.push('/');
                }
                acc.push_str(part);
            } else {
                acc.push('/');
                acc.push_str(part);
            }
            self.nodes.entry(acc.clone()).or_insert(FakeNode::Dir);
        }
    }
}

impl ResourceAccess for FakeResourceAccess {
    fn list(&self, location: &str) -> Result<Vec<ResourceEntry>, HentaiError> {
        self.ensure_reachable()?;
        self.ensure_allowed(location)?;
        let location = normalize_fake_location(location);
        match self.nodes.get(&location) {
            Some(FakeNode::Dir) => {}
            Some(FakeNode::File { .. }) => {
                return Err(HentaiError::validation(format!(
                    "目录扫描失败: {location} (not a directory)"
                )));
            }
            None => {
                return Err(HentaiError::validation(format!(
                    "目录扫描失败: {location} (missing)"
                )));
            }
        }
        let prefix = if location.ends_with('/') {
            location
        } else {
            format!("{location}/")
        };
        let mut out = Vec::new();
        for (child_loc, node) in &self.nodes {
            if !child_loc.starts_with(&prefix) {
                continue;
            }
            let rest = &child_loc[prefix.len()..];
            if rest.is_empty() || rest.contains('/') {
                continue;
            }
            let kind = match node {
                FakeNode::Dir => ResourceKind::Dir,
                FakeNode::File { .. } => ResourceKind::File,
            };
            out.push(ResourceEntry {
                name: rest.to_string(),
                location: child_loc.clone(),
                kind,
            });
        }
        out.sort_by(|a, b| a.name.cmp(&b.name));
        Ok(out)
    }

    fn stat(&self, location: &str) -> Result<Option<ResourceStat>, HentaiError> {
        self.ensure_reachable()?;
        self.ensure_allowed(location)?;
        let location = normalize_fake_location(location);
        Ok(match self.nodes.get(&location) {
            Some(FakeNode::Dir) => Some(ResourceStat {
                kind: ResourceKind::Dir,
                size: 0,
                modified_ms: 0,
            }),
            Some(FakeNode::File { bytes, modified_ms }) => Some(ResourceStat {
                kind: ResourceKind::File,
                size: crate::util::usize_to_u64(bytes.len()),
                modified_ms: *modified_ms,
            }),
            None => None,
        })
    }

    fn open_stream(&self, location: &str) -> Result<ResourceStream, HentaiError> {
        self.ensure_reachable()?;
        self.ensure_allowed(location)?;
        let location = normalize_fake_location(location);
        match self.nodes.get(&location) {
            Some(FakeNode::File { bytes, .. }) => Ok(Box::new(Cursor::new(bytes.clone()))),
            Some(FakeNode::Dir) => Err(HentaiError::validation(format!(
                "打开失败: {location} (is a directory)"
            ))),
            None => Err(HentaiError::validation(format!(
                "打开失败: {location} (missing)"
            ))),
        }
    }
}

fn normalize_fake_location(raw: &str) -> String {
    let mut s = raw.replace('\\', "/");
    while s.ends_with('/') && s.len() > 1 {
        s.pop();
    }
    s
}
