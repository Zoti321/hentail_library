import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/recognition_frb_gateway.dart';

void main() {
  test('legacy failed evidence uses Rust assessment without granting automatic acceptance', () {
    final entry = decodeRecognitionReport(
      jsonEncode({
        'task_id': 'report',
        'config': {'library_id': 'library'},
        'state': 'Complete',
        'entries': [
          {
            'snapshot': {
              'comic_id': 'comic',
              'path': 'comic.cbz',
              'published_at': null,
              'date_locked': false,
            },
            'attempt': 1,
            'outcome': 'ReviewNeeded',
            'assessment': {
              'version': 2,
              'execution': 'Partial',
              'extraction': 'CandidatesFound',
              'outcome': 'ReviewNeeded',
              'warnings': [
                {
                  'page': {'ordinal': 2, 'location': '003.png'},
                  'detail': 'Uncertain unrelated text',
                },
              ],
              'errors': ['Unreadable page'],
              'auto_apply_eligible': false,
              'auto_apply_blockers': ['QualityWarnings', 'ExecutionErrors'],
            },
            'result': {
              'outcome': 'Failed',
              'extraction': {
                'automatic_date': 1748736000000,
                'candidates': [
                  {
                    'normalized_date': '2025-06-01',
                    'raw_text': 'First publication 2025/06/01',
                    'status': 'FirstPublication',
                    'timestamp_ms': 1748736000000,
                  },
                ],
              },
              'observations': <Object?>[],
              'errors': ['Uncertain unrelated text', 'Unreadable page'],
            },
            'decisions': <Object?>[],
          },
        ],
      }),
    ).entries.single;
    expect(entry.execution, 'Partial');
    expect(entry.warnings.single.page, 2);
    expect(entry.errors, ['Unreadable page']);
    expect(entry.safeToAccept, isFalse);
    expect(entry.outcome, 'ReviewNeeded');
    expect(entry.needsRetry, isTrue);
    expect(entry.autoApplyBlockers, ['QualityWarnings', 'ExecutionErrors']);
  });
  test(
    'human correction remains separate from machine evidence and old date',
    () {
      final report = decodeRecognitionReport(
        jsonEncode({
          'task_id': 'report',
          'config': {'library_id': 'library'},
          'state': 'Complete',
          'entries': [
            {
              'snapshot': {
                'comic_id': 'comic',
                'path': 'comic.cbz',
                'published_at': 1577836800000,
                'date_locked': true,
              },
              'attempt': 1,
              'outcome': 'Applied',
              'result': {
                'extraction': {
                  'automatic_date': 1709164800000,
                  'candidates': [
                    {
                      'normalized_date': '2024-02-29',
                      'raw_text': 'First edition 2024-02-29',
                      'status': 'FirstPublication',
                      'timestamp_ms': 1709164800000,
                    },
                  ],
                },
                'observations': <Object?>[],
                'errors': <String>[],
              },
              'decisions': [
                {
                  'decision': {
                    'action': {
                      'Correct': {'date': '2023-06-17'},
                    },
                  },
                  'outcome': 'Applied',
                  'error': null,
                },
              ],
            },
          ],
        }),
      );
      final entry = report.entries.single;
      expect(entry.reviewedDate, '2023-06-17');
      expect(entry.candidates.single.date, '2024-02-29');
      expect(entry.oldDate, '2020-01-01');
      expect(entry.outcome, 'Applied');
    },
  );
}
