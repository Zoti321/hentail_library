//! Image set trash visibility predicate (ADR-0072).
//!
//! Browse-facing Image set queries must filter through these helpers so a
//! trashed set never resurfaces on catalog, search, covers, or analysis surfaces.

/// `{alias}.deleted_at IS NULL` for queries that select from `image_sets {alias}`.
pub fn visible_image_set_sql(alias: &str) -> String {
    format!("{alias}.deleted_at IS NULL")
}

/// Correlated `EXISTS` for tables keyed by `image_set_id` without joining `image_sets`.
#[allow(dead_code)]
pub fn visible_image_set_id_sql(image_set_id_expr: &str) -> String {
    format!(
        "EXISTS (SELECT 1 FROM image_sets vis_s \
         WHERE vis_s.image_set_id = {image_set_id_expr} AND vis_s.deleted_at IS NULL)"
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn visible_alias_is_null_check() {
        assert_eq!(visible_image_set_sql("s"), "s.deleted_at IS NULL");
    }
}