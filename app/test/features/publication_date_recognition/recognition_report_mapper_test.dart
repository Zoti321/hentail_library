import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/publication_date_recognition/infrastructure/recognition_frb_gateway.dart';

void main() {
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
