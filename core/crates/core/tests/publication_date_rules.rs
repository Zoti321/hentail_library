use hentai_core::publication_date_recognition::dates::{
    extract_date_text, timestamp_date, validate_date, CandidateStatus, DatePrecision,
};

#[test]
fn contact_identifiers_do_not_become_date_candidates_or_block_valid_publication() {
    for identifier in [
        "@oku_1225",
        "okusanta1225@gmail.com",
        "@artist_2025_06_01",
        "https://example.com/archive/2025/06/01",
        "member.php?id=191346",
    ] {
        let text = format!("First published: 2024-02-29\n{identifier}");
        let result = extract_date_text(&[(0, &text)]);
        assert_eq!(result.candidates.len(), 1, "{identifier}");
        assert_eq!(
            result.automatic_date,
            Some(1_709_164_800_000),
            "{identifier}"
        );
    }
    let incomplete = extract_date_text(&[(0, "初版発行 2024年\n連絡先 @artist_1225")]);
    assert_eq!(incomplete.candidates.len(), 1);
    assert_eq!(incomplete.candidates[0].precision, DatePrecision::Year);
    assert_eq!(incomplete.automatic_date, None);
}

#[test]
fn first_edition_is_distinct_from_reprint() {
    let result = extract_date_text(&[(0, "初版発行 ２０２４年２月２９日\n再版発行 2025年3月1日")]);
    assert_eq!(result.automatic_date, Some(1_709_164_800_000));
    assert_eq!(result.candidates.len(), 2);
}

#[test]
fn complete_first_publication_requires_unambiguous_calendar_evidence() {
    for text in [
        "First published: 2024-02/29",
        "First published: 2024-02-029",
        "初版発行 2024年2月29",
        "First published: 2024-02-29-03",
        "First published: id2024-02-29",
        "First published: 2024-02-29x",
        "First published: 02/03/2024",
        "First published: 24/02/29",
        "First published: 2023-02-29",
        "First published: 2024-13-01",
    ] {
        assert_eq!(
            extract_date_text(&[(0, text)]).automatic_date,
            None,
            "{text}"
        );
    }
}

#[test]
fn ambiguous_or_malformed_second_date_blocks_an_otherwise_valid_first_date() {
    for other in [
        "2024-02/29",
        "2024-02-029",
        "2024-02-29-03",
        "2024年2月",
        "2025-01-01",
    ] {
        let text = format!("First published: 2024-02-29\nFirst published: {other}");
        assert_eq!(
            extract_date_text(&[(0, &text)]).automatic_date,
            None,
            "{other}"
        );
    }
}

#[test]
fn nonfirst_and_unconfirmed_context_never_authorizes_a_date() {
    for label in [
        "Publication date",
        "Second edition",
        "Revised first edition",
        "Not first published",
        "First published (unconfirmed)",
        "First edition printed",
        "First edition reissued",
        "Not a first edition",
        "First published approximately",
        "初版発行 推定",
        "初版発行予定",
        "非初版発行",
        "初版翻譯",
        "First published translation",
        "初版第2刷発行",
        "再版",
        "印刷",
        "汉化",
        "扫描",
    ] {
        let text = format!("{label}: 2024-02-29");
        assert_eq!(
            extract_date_text(&[(0, &text)]).automatic_date,
            None,
            "{label}"
        );
    }
}

#[test]
fn missing_components_and_pre_epoch_candidates_preserve_evidence_without_invention() {
    let result = extract_date_text(&[(7, "初版発行 2024年2月\n初版発行 1969年12月31日")]);
    assert_eq!(result.automatic_date, None);
    assert_eq!(result.candidates[0].precision, DatePrecision::Month);
    assert_eq!(result.candidates[0].normalized_date, None);
    assert_eq!(result.candidates[0].observation_index, 7);
    assert_eq!(result.candidates[0].raw_text, "初版発行 2024年2月");
    assert_eq!(result.candidates[1].status, CandidateStatus::Unsupported);
    assert_eq!(
        result.candidates[1].normalized_date.as_deref(),
        Some("1969-12-31")
    );
    assert_eq!(result.candidates[1].timestamp_ms, None);
}

#[test]
fn duplicate_support_and_japanese_calendar_numbers_are_unambiguous() {
    let result = extract_date_text(&[
        (0, "初版発行 二〇二四年二月二十九日"),
        (1, "First edition: 2024/2/29"),
    ]);
    assert_eq!(result.automatic_date, Some(1_709_164_800_000));
    assert_eq!(result.candidates.len(), 2);
}

#[test]
fn explicit_dates_have_canonical_utc_calendar_round_trips() {
    assert_eq!(validate_date("2024-02-29").ok(), Some(1_709_164_800_000));
    assert_eq!(
        timestamp_date(1_709_164_800_000).as_deref(),
        Some("2024-02-29")
    );
    assert_eq!(validate_date("1970-01-01").ok(), Some(0));
    for text in [
        "1969-12-31",
        "2024-2-29",
        "2024-02",
        "2023-02-29",
        "+10000-01-01",
        "2024-02-29T00:00:00Z",
    ] {
        assert!(validate_date(text).is_err(), "{text}");
    }
}

#[test]
fn whitespace_calendar_date_is_retained_only_for_explicit_review() {
    let result = extract_date_text(&[(4, "2017  12  31")]);
    assert_eq!(result.automatic_date, None);
    assert_eq!(result.candidates.len(), 1);
    let candidate = &result.candidates[0];
    assert_eq!(candidate.normalized_date.as_deref(), Some("2017-12-31"));
    assert_eq!(candidate.precision, DatePrecision::Day);
    assert_eq!(candidate.status, CandidateStatus::Ambiguous);
    assert_eq!(candidate.raw_text, "2017  12  31");
    assert_eq!(candidate.observation_index, 4);
}

#[test]
fn spacing_never_authorizes_or_invents_a_complete_publication_date() {
    for text in [
        "初版発行 2017 12 31",
        "First published: 2017\t12\t31",
        "２０１７　１２　３１",
    ] {
        let result = extract_date_text(&[(0, text)]);
        assert_eq!(result.automatic_date, None, "{text}");
        assert_eq!(
            result.candidates[0].normalized_date.as_deref(),
            Some("2017-12-31"),
            "{text}"
        );
        assert_eq!(
            result.candidates[0].status,
            CandidateStatus::Ambiguous,
            "{text}"
        );
    }
    for text in [
        "2017 12",
        "2017\n12\n31",
        "2017 2 29",
        "2017 12/31",
        "2017 12 031",
        "2017 13 01",
    ] {
        let result = extract_date_text(&[(0, text)]);
        assert_eq!(result.automatic_date, None, "{text}");
        assert!(
            result
                .candidates
                .iter()
                .all(|candidate| candidate.normalized_date.is_none()),
            "{text}"
        );
    }
}
