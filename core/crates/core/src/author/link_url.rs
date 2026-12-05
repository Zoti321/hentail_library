//! Pure Author link URL validation (no network). Mirrors Dart `parseAuthorLinkUrl`.

use url::Url;

use super::AuthorLinkPlatform;
use crate::error::HentaiError;

const PATREON_RESERVED: &[&str] = &[
    "posts",
    "post",
    "c",
    "user",
    "join",
    "login",
    "signup",
    "home",
    "explore",
    "search",
    "settings",
    "api",
    "about",
    "careers",
    "policy",
    "legal",
    "support",
    "help",
    "create",
    "stream",
    "downloads",
    "gift",
    "checkout",
    "billing",
    "membership",
];

/// Absolute http(s)+host; Creative hosts must match a profile URL shape.
/// # Errors
///
/// Returns an error if the URL is invalid for the selected platform.
pub fn validate_author_link_url(url: &str) -> Result<String, HentaiError> {
    let trimmed = url.trim().to_string();
    if trimmed.is_empty() {
        return Err(HentaiError::validation("链接不能为空"));
    }
    let lower = trimmed.to_ascii_lowercase();
    if !(lower.starts_with("http://") || lower.starts_with("https://")) {
        return Err(HentaiError::validation(
            "链接必须以 http:// 或 https:// 开头",
        ));
    }
    // Reject hostless forms Dart also rejects; WHATWG may otherwise "repair"
    // `https:///path` into a host named `path`.
    if !has_explicit_http_host(&trimmed) {
        return Err(HentaiError::validation("链接主机无效"));
    }
    let Ok(parsed) = Url::parse(&trimmed) else {
        return Err(HentaiError::validation("链接主机无效"));
    };
    let host = parsed.host_str().unwrap_or("").to_ascii_lowercase();
    if host.is_empty() {
        return Err(HentaiError::validation("链接主机无效"));
    }
    let platform = detect_author_link_platform(&parsed, &host);
    if platform.is_creative() && !matches_creative_profile_shape(platform, &parsed, &host) {
        return Err(HentaiError::validation("创作平台链接须为资料页地址"));
    }
    Ok(trimmed)
}

fn has_explicit_http_host(raw: &str) -> bool {
    let lower = raw.to_ascii_lowercase();
    let Some(rest) = lower
        .strip_prefix("https://")
        .or_else(|| lower.strip_prefix("http://"))
    else {
        return false;
    };
    let authority = rest.split('/').next().unwrap_or("");
    let hostport = authority.rsplit('@').next().unwrap_or("");
    let host = hostport.rsplit_once(':').map_or(hostport, |(h, _)| h);
    !host.is_empty()
}

fn detect_author_link_platform(uri: &Url, host: &str) -> AuthorLinkPlatform {
    if domain_matches(host, "fanbox.cc") {
        return AuthorLinkPlatform::Fanbox;
    }
    if domain_matches(host, "pixiv.net") {
        let path = uri.path().to_ascii_lowercase();
        return if path.starts_with("/fanbox") {
            AuthorLinkPlatform::Fanbox
        } else {
            AuthorLinkPlatform::Pixiv
        };
    }
    if domain_matches(host, "x.com") || domain_matches(host, "twitter.com") {
        return AuthorLinkPlatform::X;
    }
    if domain_matches(host, "patreon.com") {
        return AuthorLinkPlatform::Patreon;
    }
    if domain_matches(host, "discord.gg")
        || domain_matches(host, "discord.com")
        || domain_matches(host, "discordapp.com")
    {
        return AuthorLinkPlatform::Discord;
    }
    AuthorLinkPlatform::Other
}

fn domain_matches(host: &str, domain: &str) -> bool {
    host == domain || host.ends_with(&format!(".{domain}"))
}

fn path_segments(uri: &Url) -> Vec<&str> {
    uri.path_segments()
        .map_or_default(|segments| segments.filter(|part| !part.is_empty()).collect())
}

fn digits_only(value: &str) -> bool {
    !value.is_empty() && value.chars().all(|c| c.is_ascii_digit())
}

fn valid_x_handle(value: &str) -> bool {
    let len = value.len();
    (1..=15).contains(&len) && value.chars().all(|c| c.is_ascii_alphanumeric() || c == '_')
}

fn patreon_creator_path(uri: &Url, segments: &[&str]) -> bool {
    match segments {
        ["c", _] => true,
        ["user"] => uri.query_pairs().any(|(k, v)| k == "u" && !v.is_empty()),
        [vanity] => !PATREON_RESERVED.contains(vanity),
        _ => false,
    }
}

fn discord_profile_shape(uri: &Url, host: &str) -> bool {
    if !(domain_matches(host, "discord.gg")
        || domain_matches(host, "discord.com")
        || domain_matches(host, "discordapp.com"))
    {
        return false;
    }
    let segments = path_segments(uri);
    match segments.as_slice() {
        [_] => host == "discord.gg" || host.ends_with(".discord.gg"),
        ["invite", _] => true,
        ["users", id] => digits_only(id),
        _ => false,
    }
}

fn matches_creative_profile_shape(platform: AuthorLinkPlatform, uri: &Url, host: &str) -> bool {
    let segments = path_segments(uri);
    match platform {
        AuthorLinkPlatform::Pixiv => {
            domain_matches(host, "pixiv.net")
                && matches!(segments.as_slice(), ["users", id, ..] if digits_only(id))
        }
        AuthorLinkPlatform::X => {
            (domain_matches(host, "x.com") || domain_matches(host, "twitter.com"))
                && matches!(segments.as_slice(), [handle] if valid_x_handle(handle))
        }
        AuthorLinkPlatform::Patreon => {
            domain_matches(host, "patreon.com") && patreon_creator_path(uri, &segments)
        }
        AuthorLinkPlatform::Fanbox => {
            (host.ends_with(".fanbox.cc") && host != "www.fanbox.cc")
                || (domain_matches(host, "pixiv.net")
                    && matches!(segments.as_slice(), ["fanbox", "creator", _, ..]))
        }
        AuthorLinkPlatform::Discord => discord_profile_shape(uri, host),
        AuthorLinkPlatform::Other => true,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accepts_absolute_http_other_host_urls() {
        assert!(validate_author_link_url("https://example.com/artist").is_ok());
        assert!(validate_author_link_url("  http://blog.example.org/x  ").is_ok());
    }

    #[test]
    fn rejects_empty_non_http_and_hostless() {
        assert!(validate_author_link_url("").is_err());
        assert!(validate_author_link_url("   ").is_err());
        assert!(validate_author_link_url("ftp://example.com/a").is_err());
        assert!(validate_author_link_url("not a url").is_err());
        assert!(validate_author_link_url("https:///path").is_err());
    }

    #[test]
    fn accepts_creative_profiles_and_rejects_non_profiles() {
        assert!(validate_author_link_url("https://www.pixiv.net/users/42").is_ok());
        assert!(validate_author_link_url("https://www.pixiv.net/artworks/42").is_err());
        assert!(validate_author_link_url("https://x.com/handle").is_ok());
        assert!(validate_author_link_url("https://x.com/handle/status/42").is_err());
        assert!(validate_author_link_url("https://www.patreon.com/c/creator").is_ok());
        assert!(validate_author_link_url("https://www.patreon.com/posts/42").is_err());
        assert!(validate_author_link_url("https://maker.fanbox.cc/").is_ok());
        assert!(validate_author_link_url("https://www.fanbox.cc/").is_err());
        assert!(validate_author_link_url("https://discord.gg/example").is_ok());
        assert!(validate_author_link_url("https://discord.com/channels/1/2").is_err());
    }
}
