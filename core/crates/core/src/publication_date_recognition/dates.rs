//! Conservative first-publication rules. All timestamps represent midnight UTC.
use chrono::{DateTime, NaiveDate};
use regex::Regex;
use serde::{Deserialize, Serialize};
use std::sync::LazyLock;

use super::OcrObservation;
use crate::HentaiError;

pub const RULE_VERSION: &str = "first-publication-v3";

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum DatePrecision {
    Year,
    Month,
    Day,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum CandidateStatus {
    FirstPublication,
    Excluded,
    Ambiguous,
    Invalid,
    Unsupported,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PublicationDateCandidate {
    pub observation_index: usize,
    /// Original supporting OCR line, before normalization.
    pub raw_text: String,
    pub normalized_date: Option<String>,
    pub precision: DatePrecision,
    pub timestamp_ms: Option<i64>,
    pub status: CandidateStatus,
    pub rule_version: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DateExtraction {
    pub candidates: Vec<PublicationDateCandidate>,
    pub automatic_date: Option<i64>,
    pub unresolved_reason: Option<String>,
}

// Deliberately capture malformed components too: dropping a malformed competing
// date could otherwise turn the remaining evidence into an automatic choice.
static DATE: LazyLock<Regex> = LazyLock::new(date_expression);

#[expect(
    clippy::expect_used,
    reason = "This constant regular expression is checked by the public date-rule tests"
)]
fn date_expression() -> Regex {
    Regex::new(r"(?P<year>[0-9]{4}|[〇零一二三四五六七八九]{4})(?:\s*(?P<first>年|[-./]|[ \t]+)\s*(?P<month>[0-9]{1,3}|[〇零一二三四五六七八九十]{1,3})(?:\s*(?P<second>月|[-./]|[ \t]+)\s*(?P<day>[0-9]{1,3}|[〇零一二三四五六七八九十]{1,3})\s*(?P<end>日)?)?月?)?").expect("fixed date expression")
}

fn normalize_line(text: &str) -> String {
    text.chars()
        .map(|ch| match ch {
            '\u{ff01}'..='\u{ff5e}' => char::from_u32(u32::from(ch) - 0xfee0).unwrap_or(ch),
            '\u{3000}' => ' ',
            '−' | '–' | '—' => '-',
            _ => ch,
        })
        .collect::<String>()
        .to_lowercase()
}

fn identifier_at(line: &str, start: usize, end: usize) -> bool {
    let left = line[..start]
        .rfind(|ch: char| ch.is_whitespace() || "()[]{}<>「」【】".contains(ch))
        .map_or(0, |index| {
            index + line[index..].chars().next().map_or(0, char::len_utf8)
        });
    let right = line[end..]
        .find(|ch: char| ch.is_whitespace() || "()[]{}<>「」【】".contains(ch))
        .map_or(line.len(), |index| end + index);
    let token = &line[left..right];
    token.contains('@')
        || token.contains("://")
        || token.starts_with("www.")
        || token.contains('?')
        || token.contains('=')
        || token.contains('_')
}

fn japanese_digit(ch: char) -> Option<u32> {
    "〇一二三四五六七八九"
        .chars()
        .position(|digit| digit == ch)
        .and_then(|digit| u32::try_from(digit).ok())
        .or_else(|| (ch == '零').then_some(0))
}

fn calendar_number(text: &str) -> Option<u32> {
    if text.is_ascii() {
        return text.parse().ok();
    }
    if let Some((tens, units)) = text.split_once('十') {
        let tens = if tens.is_empty() {
            1
        } else if tens.chars().count() == 1 {
            japanese_digit(tens.chars().next()?)?
        } else {
            return None;
        };
        let units = if units.is_empty() {
            0
        } else if units.chars().count() == 1 {
            japanese_digit(units.chars().next()?)?
        } else {
            return None;
        };
        return (tens > 0).then_some(tens * 10 + units);
    }
    text.chars()
        .try_fold(0, |value, ch| Some(value * 10 + japanese_digit(ch)?))
}

fn english_label(line: &str, label: &str) -> bool {
    line.match_indices(label).any(|(offset, _)| {
        !line[..offset]
            .chars()
            .next_back()
            .is_some_and(|ch| ch.is_ascii_alphabetic())
            && !line[offset + label.len()..]
                .chars()
                .next()
                .is_some_and(|ch| ch.is_ascii_alphabetic())
    })
}

fn context(line: &str) -> (bool, bool, bool) {
    let first = ["初版", "初回発行", "首次发行", "首次出版", "首版"]
        .iter()
        .any(|word| line.contains(word))
        || ["first published", "first edition", "first publication"]
            .iter()
            .any(|word| english_label(line, word));
    let excluded = [
        "再版",
        "重版",
        "再刷",
        "印刷",
        "刷発行",
        "翻译",
        "翻譯",
        "汉化",
        "漢化",
        "扫描",
        "掃描",
        "reprint",
        "printing",
        "printed",
        "reissued",
        "translated",
        "translation",
        "scan date",
    ]
    .iter()
    .any(|word| line.contains(word));
    let uncertain = [
        "予定",
        "预计",
        "預計",
        "非初版",
        "未确认",
        "未確認",
        "not first",
        "not the first",
        "not a first",
        "unconfirmed",
        "planned",
        "expected",
        "revised",
        "circa",
        "approximate",
        "estimated",
        "推定",
        "不明",
        "頃",
        "?",
        "？",
    ]
    .iter()
    .any(|word| line.contains(word))
        || line.split('第').skip(1).any(|part| {
            part.chars()
                .take_while(|ch| ch.is_ascii_digit() || "〇零一二三四五六七八九十百".contains(*ch))
                .last()
                .is_some()
                && part.contains(['版', '刷'])
        });
    (first, excluded, uncertain)
}

/// Extract from immutable observations; missing page text is never fabricated.
#[must_use]
pub fn extract_publication_dates(observations: &[OcrObservation]) -> DateExtraction {
    let text: Vec<(usize, &str)> = observations
        .iter()
        .enumerate()
        .flat_map(
            |(index, observation)| match observation.raw_text.as_deref() {
                Some(text) => vec![(index, text)],
                None => observation
                    .blocks
                    .iter()
                    .map(|block| (index, block.raw_text.as_str()))
                    .collect(),
            },
        )
        .collect();
    extract_date_text(&text)
}

/// Same rules for benchmark exports and deterministic adapters.
#[must_use]
pub fn extract_date_text(text: &[(usize, &str)]) -> DateExtraction {
    let mut candidates = Vec::new();
    for &(observation_index, text) in text {
        for raw_line in text.lines() {
            let line = normalize_line(raw_line);
            let (first, excluded, uncertain) = context(&line);
            for capture in DATE.captures_iter(&line) {
                let Some(matched) = capture.get(0) else {
                    continue;
                };
                if identifier_at(&line, matched.start(), matched.end()) {
                    continue;
                }
                let component = |name| capture.name(name).map(|part| part.as_str());
                let year =
                    calendar_number(&capture["year"]).and_then(|year| i32::try_from(year).ok());
                let month = component("month").and_then(calendar_number);
                let day = component("day").and_then(calendar_number);
                let precision = if component("day").is_some() {
                    DatePrecision::Day
                } else if component("month").is_some() {
                    DatePrecision::Month
                } else {
                    DatePrecision::Year
                };
                let prefix = line[..matched.start()].chars().next_back();
                let token_end = matched.start() + matched.as_str().trim_end().len();
                let suffix = line[token_end..].chars().next();
                let boundary = !prefix.is_some_and(|ch| ch.is_ascii_alphanumeric())
                    && !suffix.is_some_and(|ch| {
                        ch.is_ascii_alphanumeric()
                            || matches!(ch, '-' | '/' | '.' | '年' | '月' | '日')
                    });
                // Colophons sometimes separate Y/M/D with whitespace only. Keep
                // complete calendar evidence for review, but do not automatically
                // promote unlabeled numbers to a first-publication date.
                let spaced = component("first").is_some_and(|value| value.trim().is_empty())
                    && component("second").is_some_and(|value| value.trim().is_empty());
                let format = match (component("first"), component("second"), component("end")) {
                    (Some("年"), Some("月"), Some("日")) => {
                        !matched.as_str().ends_with('月')
                            && component("month").is_some_and(|m| !m.is_ascii() || m.len() <= 2)
                            && component("day").is_some_and(|d| !d.is_ascii() || d.len() <= 2)
                    }
                    (Some(a), Some(b), None) if a == b && ["-", "/", "."].contains(&a) => {
                        !matched.as_str().ends_with('月')
                            && component("month").is_some_and(|m| m.is_ascii() && m.len() <= 2)
                            && component("day").is_some_and(|d| d.is_ascii() && d.len() <= 2)
                    }
                    (Some(_), Some(_), None) if spaced => {
                        component("month").is_some_and(|m| m.is_ascii() && m.len() <= 2)
                            && component("day").is_some_and(|d| d.is_ascii() && d.len() <= 2)
                    }
                    _ => false,
                };
                let valid = match (year, month, day) {
                    (Some(year), Some(month), Some(day)) if boundary && format => {
                        NaiveDate::from_ymd_opt(year, month, day)
                    }
                    _ => None,
                };
                let normalized_date = valid.map(|date| date.format("%Y-%m-%d").to_string());
                let timestamp = valid
                    .and_then(|date| date.and_hms_opt(0, 0, 0))
                    .map(|date| date.and_utc().timestamp_millis());
                let status = if excluded && !first {
                    CandidateStatus::Excluded
                } else if excluded || uncertain || !first || spaced {
                    CandidateStatus::Ambiguous
                } else if matches!(precision, DatePrecision::Day) && valid.is_none() {
                    CandidateStatus::Invalid
                } else if timestamp.is_some_and(|ms| ms < 0) {
                    CandidateStatus::Unsupported
                } else {
                    CandidateStatus::FirstPublication
                };
                candidates.push(PublicationDateCandidate {
                    observation_index,
                    raw_text: raw_line.to_owned(),
                    normalized_date,
                    precision,
                    timestamp_ms: timestamp.filter(|ms| *ms >= 0),
                    status,
                    rule_version: RULE_VERSION.to_owned(),
                });
            }
        }
    }
    classify_candidates(candidates)
}

fn classify_candidates(candidates: Vec<PublicationDateCandidate>) -> DateExtraction {
    let mut dates = std::collections::BTreeSet::new();
    let mut unsafe_evidence = false;
    for candidate in &candidates {
        if candidate.status == CandidateStatus::Excluded {
            continue;
        }
        if candidate.status == CandidateStatus::FirstPublication {
            if let Some(date) = candidate.timestamp_ms {
                dates.insert(date);
            } else {
                unsafe_evidence = true;
            }
        } else {
            unsafe_evidence = true;
        }
    }
    let automatic_date = if !unsafe_evidence && dates.len() == 1 {
        dates.first().copied()
    } else {
        None
    };
    let unresolved_reason = automatic_date.is_none().then(|| {
        if candidates.is_empty() {
            "No supported date evidence"
        } else if dates.len() > 1 {
            "Conflicting first-publication dates"
        } else {
            "Incomplete, ambiguous, invalid or unsupported date evidence"
        }
        .to_owned()
    });
    DateExtraction {
        candidates,
        automatic_date,
        unresolved_reason,
    }
}

/// Validate an explicit complete ISO calendar date without the negative clear sentinel.
/// # Errors
/// Rejects invalid, partial, noncanonical and pre-epoch dates.
pub fn validate_date(text: &str) -> Result<i64, HentaiError> {
    if text.len() != 10 || !text.is_ascii() {
        return Err(HentaiError::validation("A complete ISO date is required"));
    }
    let date = NaiveDate::parse_from_str(text, "%Y-%m-%d")
        .map_err(|error| HentaiError::validation(error.to_string()))?;
    if date.format("%Y-%m-%d").to_string() != text {
        return Err(HentaiError::validation("A complete ISO date is required"));
    }
    let ms = date
        .and_hms_opt(0, 0, 0)
        .ok_or_else(|| HentaiError::validation("Invalid date"))?
        .and_utc()
        .timestamp_millis();
    if ms < 0 {
        return Err(HentaiError::validation(
            "Date cannot be represented by user metadata",
        ));
    }
    Ok(ms)
}

#[must_use]
pub fn timestamp_date(ms: i64) -> Option<String> {
    DateTime::from_timestamp_millis(ms).map(|date| date.format("%Y-%m-%d").to_string())
}
