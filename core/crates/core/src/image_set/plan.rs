use std::collections::{BTreeSet, HashMap, HashSet};

use crate::entity::{image_set_images, image_sets, unclassified_resources};
use crate::metadata_lock::merge_scanned_text;
use crate::util::natural_sort::compare_filename_natural;

use super::discovery::{LibraryObs, SetObs, UnclassifiedKind, UnclassifiedObs};
use super::dto::CarrierKind;
use super::fingerprint::{SetDigestObs, StoredSetFingerprint};
use super::ids::{image_set_id, image_set_image_id};
use crate::path_migration::ImageSetMigration;

/// Catalog rows of one Image set library as last committed.
#[derive(Default)]
pub(crate) struct PriorCatalog {
    pub sets: Vec<image_sets::Model>,
    pub images: Vec<image_set_images::Model>,
    pub unclassified: Vec<unclassified_resources::Model>,
}

/// Minimal diff against [`PriorCatalog`]; stable IDs keep unchanged rows untouched.
#[derive(Default)]
pub(crate) struct ImageSetPlan {
    pub sets_insert: Vec<image_sets::Model>,
    /// `(image_set_id, name)` for kept sets whose unlocked name follows a new scan basename.
    pub sets_update: Vec<(String, String)>,
    pub sets_delete: Vec<String>,
    pub images_insert: Vec<image_set_images::Model>,
    pub images_delete: Vec<String>,
    pub unclassified_insert: Vec<unclassified_resources::Model>,
    pub unclassified_delete: Vec<String>,
    pub migrations: Vec<ImageSetMigration>,
    pub migrated_count: usize,
    pub kept_count: usize,
    pub warnings: Vec<String>,
}

/// `now_ms` stamps catalog insertion time of newly inserted sets and Unclassified rows.
pub(crate) fn plan_image_set_sync(
    library_id: &str,
    obs: &LibraryObs,
    prior: &PriorCatalog,
    now_ms: i64,
    digest_by_rel: &HashMap<String, SetDigestObs>,
    stored: &HashMap<String, StoredSetFingerprint>,
) -> ImageSetPlan {
    let (images_by_set, prior_set_by_rel) = index_prior_catalog(prior);
    let obs_by_rel: HashMap<&str, &SetObs> = obs
        .sets
        .iter()
        .map(|set| (set.relative_path.as_str(), set))
        .collect();
    let rels: BTreeSet<&str> = prior_set_by_rel
        .keys()
        .chain(obs_by_rel.keys())
        .copied()
        .collect();
    let (desired_sets, desired_images) = build_desired_sets(
        library_id,
        now_ms,
        &rels,
        &images_by_set,
        &prior_set_by_rel,
        &obs_by_rel,
    );
    let desired_unclassified = build_desired_unclassified(library_id, now_ms, obs, prior);
    let migrations = detect_content_digest_migrations(prior, &desired_sets, digest_by_rel, stored);
    let migrated_from: HashSet<String> = migrations
        .iter()
        .map(|m| m.from_image_set_id.clone())
        .collect();
    let migrated_to: HashSet<String> = migrations
        .iter()
        .map(|m| m.to_set.image_set_id.clone())
        .collect();
    diff(
        obs,
        prior,
        &DesiredCatalog {
            sets: &desired_sets,
            images: &desired_images,
            unclassified: &desired_unclassified,
        },
        &migrated_from,
        &migrated_to,
        migrations,
    )
}

fn detect_content_digest_migrations(
    prior: &PriorCatalog,
    desired_sets: &[image_sets::Model],
    digest_by_rel: &HashMap<String, SetDigestObs>,
    stored: &HashMap<String, StoredSetFingerprint>,
) -> Vec<ImageSetMigration> {
    let prior_by_id: HashMap<&str, &image_sets::Model> = prior
        .sets
        .iter()
        .map(|s| (s.image_set_id.as_str(), s))
        .collect();
    let desired_by_id: HashMap<&str, &image_sets::Model> = desired_sets
        .iter()
        .map(|s| (s.image_set_id.as_str(), s))
        .collect();
    let prior_ids: HashSet<&str> = prior.sets.iter().map(|s| s.image_set_id.as_str()).collect();
    let desired_ids: HashSet<&str> = desired_sets
        .iter()
        .map(|s| s.image_set_id.as_str())
        .collect();
    let removed: Vec<&image_sets::Model> = prior
        .sets
        .iter()
        .filter(|s| !desired_ids.contains(s.image_set_id.as_str()))
        .collect();
    let added: Vec<&image_sets::Model> = desired_sets
        .iter()
        .filter(|s| !prior_ids.contains(s.image_set_id.as_str()))
        .collect();

    let mut removed_by_digest: HashMap<String, Vec<&image_sets::Model>> = HashMap::new();
    for set in removed {
        let Some(old) = stored.get(&set.image_set_id) else {
            continue;
        };
        removed_by_digest
            .entry(old.digest.clone())
            .or_default()
            .push(set);
    }
    let mut added_by_digest: HashMap<String, Vec<&image_sets::Model>> = HashMap::new();
    for set in added {
        let Some(observed) = digest_by_rel.get(&set.relative_path) else {
            continue;
        };
        let Some(digest) = &observed.digest else {
            continue;
        };
        added_by_digest.entry(digest.clone()).or_default().push(set);
    }

    let mut migrations = Vec::new();
    for (digest, from_sets) in removed_by_digest {
        let Some(to_sets) = added_by_digest.get(&digest) else {
            continue;
        };
        if from_sets.len() == 1 && to_sets.len() == 1 {
            let from = from_sets[0];
            let to = to_sets[0];
            migrations.push(ImageSetMigration {
                from_image_set_id: from.image_set_id.clone(),
                from_relative_path: from.relative_path.clone(),
                to_set: (*to).clone(),
            });
        }
    }
    migrations.retain(|migration| {
        prior_by_id.contains_key(migration.from_image_set_id.as_str())
            && desired_by_id.contains_key(migration.to_set.image_set_id.as_str())
    });
    migrations
}

type ImagesBySet<'a> = HashMap<&'a str, Vec<&'a image_set_images::Model>>;
type SetsByRel<'a> = HashMap<&'a str, &'a image_sets::Model>;

fn index_prior_catalog(prior: &PriorCatalog) -> (ImagesBySet<'_>, SetsByRel<'_>) {
    let mut images_by_set: HashMap<&str, Vec<&image_set_images::Model>> = HashMap::new();
    for image in &prior.images {
        images_by_set
            .entry(image.image_set_id.as_str())
            .or_default()
            .push(image);
    }
    let prior_set_by_rel: HashMap<&str, &image_sets::Model> = prior
        .sets
        .iter()
        .map(|set| (set.relative_path.as_str(), set))
        .collect();
    (images_by_set, prior_set_by_rel)
}

fn build_desired_sets(
    library_id: &str,
    now_ms: i64,
    rels: &BTreeSet<&str>,
    images_by_set: &HashMap<&str, Vec<&image_set_images::Model>>,
    prior_set_by_rel: &HashMap<&str, &image_sets::Model>,
    obs_by_rel: &HashMap<&str, &SetObs>,
) -> (Vec<image_sets::Model>, Vec<image_set_images::Model>) {
    let mut desired_sets = Vec::new();
    let mut desired_images = Vec::new();
    for rel in rels {
        let set_id = image_set_id(library_id, rel);
        let prior_images: &[&image_set_images::Model] = images_by_set
            .get(set_id.as_str())
            .map_or(&[], Vec::as_slice);
        let set_obs = obs_by_rel.get(rel).copied();
        let Some(set) = set_obs else {
            // Directory gone under a complete root listing → drop set.
            continue;
        };
        let images = collect_set_images(library_id, &set_id, set, prior_images);
        let mut seen = HashSet::new();
        let mut images: Vec<_> = images;
        images.retain(|image| seen.insert(image.image_set_image_id.clone()));
        let scanned = rel.rsplit('/').next().unwrap_or(rel);
        let (name, name_locked, created_at, deleted_at) = match prior_set_by_rel.get(rel) {
            Some(p) => (
                merge_scanned_text(p.name_locked, &p.name, scanned),
                p.name_locked,
                p.created_at,
                p.deleted_at,
            ),
            None => (scanned.to_string(), false, now_ms, None),
        };
        desired_sets.push(image_sets::Model {
            image_set_id: set_id,
            library_id: library_id.to_string(),
            relative_path: rel.to_string(),
            name,
            is_root: false,
            name_locked,
            created_at,
            deleted_at,
        });
        desired_images.extend(images);
    }
    (desired_sets, desired_images)
}

fn collect_set_images(
    library_id: &str,
    set_id: &str,
    set: &SetObs,
    prior_images: &[&image_set_images::Model],
) -> Vec<image_set_images::Model> {
    let mut images: Vec<image_set_images::Model> = set
        .loose
        .iter()
        .map(|path| image_row(library_id, set_id, path))
        .collect();
    if !set.complete {
        // Incomplete walk: keep prior conforming root-loose rows not already observed.
        let observed: HashSet<&str> = set.loose.iter().map(String::as_str).collect();
        images.extend(
            prior_images
                .iter()
                .filter(|image| is_conforming_root_loose(image, &set.relative_path))
                .filter(|image| !observed.contains(image.carrier_relative_path.as_str()))
                .map(|image| (*image).clone()),
        );
    }
    images
}

fn is_conforming_root_loose(image: &image_set_images::Model, set_rel: &str) -> bool {
    if image.carrier_kind != CarrierKind::Loose.as_str() || !image.member_path.is_empty() {
        return false;
    }
    let Some(rest) = image.carrier_relative_path.strip_prefix(set_rel) else {
        return false;
    };
    let rest = rest.strip_prefix('/').unwrap_or(rest);
    !rest.is_empty() && !rest.contains('/')
}

fn build_desired_unclassified(
    library_id: &str,
    now_ms: i64,
    obs: &LibraryObs,
    prior: &PriorCatalog,
) -> Vec<unclassified_resources::Model> {
    let incomplete_prefixes: HashSet<&str> = obs
        .sets
        .iter()
        .filter(|set| !set.complete)
        .map(|set| set.relative_path.as_str())
        .collect();

    let mut desired: HashMap<String, unclassified_resources::Model> = HashMap::new();
    for row in &obs.unclassified {
        let model = unclassified_row(library_id, now_ms, row, prior);
        desired.insert(model.relative_path.clone(), model);
    }

    // Incomplete sets: preserve prior Unclassified under that set prefix.
    for prior_row in &prior.unclassified {
        let under_incomplete = incomplete_prefixes.iter().any(|prefix| {
            prior_row.relative_path == *prefix
                || prior_row.relative_path.starts_with(&format!("{prefix}/"))
        });
        if under_incomplete {
            desired
                .entry(prior_row.relative_path.clone())
                .or_insert_with(|| prior_row.clone());
        }
    }

    let mut out: Vec<_> = desired.into_values().collect();
    out.sort_by(|a, b| a.relative_path.cmp(&b.relative_path));
    out
}

fn unclassified_row(
    library_id: &str,
    now_ms: i64,
    obs: &UnclassifiedObs,
    prior: &PriorCatalog,
) -> unclassified_resources::Model {
    let created_at = prior
        .unclassified
        .iter()
        .find(|row| row.relative_path == obs.relative_path)
        .map_or(now_ms, |row| row.created_at);
    let image_set_id = obs
        .set_relative_path
        .as_ref()
        .map(|set_rel| image_set_id(library_id, set_rel));
    unclassified_resources::Model {
        library_id: library_id.to_string(),
        relative_path: obs.relative_path.clone(),
        kind: obs.kind.as_str().to_string(),
        observed_size: obs.observed_size,
        observed_modified_ms: obs.observed_modified_ms,
        image_set_id,
        created_at,
    }
}

struct DesiredCatalog<'a> {
    sets: &'a [image_sets::Model],
    images: &'a [image_set_images::Model],
    unclassified: &'a [unclassified_resources::Model],
}

fn diff(
    obs: &LibraryObs,
    prior: &PriorCatalog,
    desired: &DesiredCatalog<'_>,
    migrated_from: &HashSet<String>,
    migrated_to: &HashSet<String>,
    migrations: Vec<ImageSetMigration>,
) -> ImageSetPlan {
    let prior_sets: HashMap<&str, &image_sets::Model> = prior
        .sets
        .iter()
        .map(|s| (s.image_set_id.as_str(), s))
        .collect();
    let desired_set_ids = index_desired_set_ids(desired.sets);
    let prior_images: HashMap<&str, &image_set_images::Model> = prior
        .images
        .iter()
        .map(|i| (i.image_set_image_id.as_str(), i))
        .collect();
    let desired_image_ids: HashSet<&str> = desired
        .images
        .iter()
        .map(|i| i.image_set_image_id.as_str())
        .collect();
    let (prior_unc, desired_unc) = index_unclassified(&prior.unclassified, desired.unclassified);

    ImageSetPlan {
        sets_insert: desired
            .sets
            .iter()
            .filter(|s| {
                !prior_sets.contains_key(s.image_set_id.as_str())
                    && !migrated_to.contains(&s.image_set_id)
            })
            .cloned()
            .collect(),
        sets_update: desired
            .sets
            .iter()
            .filter(|s| {
                prior_sets
                    .get(s.image_set_id.as_str())
                    .is_some_and(|p| p.name != s.name)
            })
            .map(|s| (s.image_set_id.clone(), s.name.clone()))
            .collect(),
        sets_delete: prior
            .sets
            .iter()
            .filter(|s| {
                !desired_set_ids.contains(s.image_set_id.as_str())
                    && !migrated_from.contains(&s.image_set_id)
            })
            .map(|s| s.image_set_id.clone())
            .collect(),
        images_insert: {
            let mut inserts: Vec<_> = desired
                .images
                .iter()
                .filter(|i| {
                    !prior_images.contains_key(i.image_set_image_id.as_str())
                        && !migrated_to.contains(&i.image_set_id)
                })
                .cloned()
                .collect();
            assign_append_sort_orders(&mut inserts, &prior.images);
            inserts
        },
        images_delete: prior
            .images
            .iter()
            .filter(|i| {
                !desired_image_ids.contains(i.image_set_image_id.as_str())
                    && !migrated_from.contains(&i.image_set_id)
            })
            .map(|i| i.image_set_image_id.clone())
            .collect(),
        unclassified_insert: desired
            .unclassified
            .iter()
            .filter(|u| {
                prior_unc
                    .get(u.relative_path.as_str())
                    .is_none_or(|p| *p != *u)
            })
            .cloned()
            .collect(),
        unclassified_delete: prior
            .unclassified
            .iter()
            .filter(|u| {
                desired_unc
                    .get(u.relative_path.as_str())
                    .is_none_or(|d| *d != *u)
            })
            .map(|u| u.relative_path.clone())
            .collect(),
        kept_count: desired
            .images
            .iter()
            .filter(|i| prior_images.contains_key(i.image_set_image_id.as_str()))
            .count(),
        migrated_count: migrations.len(),
        migrations,
        warnings: obs.warnings.clone(),
    }
}

fn index_desired_set_ids(sets: &[image_sets::Model]) -> HashSet<&str> {
    sets.iter().map(|set| set.image_set_id.as_str()).collect()
}

fn index_unclassified<'a>(
    prior: &'a [unclassified_resources::Model],
    desired: &'a [unclassified_resources::Model],
) -> (
    HashMap<&'a str, &'a unclassified_resources::Model>,
    HashMap<&'a str, &'a unclassified_resources::Model>,
) {
    let prior = prior
        .iter()
        .map(|row| (row.relative_path.as_str(), row))
        .collect();
    let desired = desired
        .iter()
        .map(|row| (row.relative_path.as_str(), row))
        .collect();
    (prior, desired)
}

fn assign_append_sort_orders(
    inserts: &mut [image_set_images::Model],
    prior: &[image_set_images::Model],
) {
    let mut max_by_set: HashMap<String, i64> = HashMap::new();
    for image in prior {
        let entry = max_by_set.entry(image.image_set_id.clone()).or_insert(-1);
        *entry = (*entry).max(image.sort_order);
    }
    let mut indexes_by_set: HashMap<String, Vec<usize>> = HashMap::new();
    for (index, image) in inserts.iter().enumerate() {
        indexes_by_set
            .entry(image.image_set_id.clone())
            .or_default()
            .push(index);
    }
    for (set_id, mut indexes) in indexes_by_set {
        indexes.sort_by(|&a, &b| {
            compare_filename_natural(
                &inserts[a].carrier_relative_path,
                &inserts[b].carrier_relative_path,
            )
            .then_with(|| {
                inserts[a]
                    .image_set_image_id
                    .cmp(&inserts[b].image_set_image_id)
            })
        });
        let mut next = max_by_set
            .get(&set_id)
            .copied()
            .unwrap_or(-1)
            .saturating_add(1);
        for index in indexes {
            inserts[index].sort_order = next;
            next = next.saturating_add(1);
        }
    }
}

fn image_row(library_id: &str, set_id: &str, carrier_path: &str) -> image_set_images::Model {
    let name = carrier_path.rsplit('/').next().unwrap_or(carrier_path);
    image_set_images::Model {
        image_set_image_id: image_set_image_id(library_id, carrier_path, ""),
        library_id: library_id.to_string(),
        image_set_id: set_id.to_string(),
        carrier_relative_path: carrier_path.to_string(),
        member_path: String::new(),
        carrier_kind: CarrierKind::Loose.as_str().to_string(),
        name: name.to_string(),
        sort_order: 0,
        width: None,
        height: None,
    }
}

#[allow(dead_code)] // used by tests / future list API
pub(crate) fn unclassified_kind_label(kind: UnclassifiedKind) -> &'static str {
    kind.as_str()
}
