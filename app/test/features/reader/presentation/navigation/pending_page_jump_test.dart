import 'package:hentai_library/features/reader/presentation/navigation/pending_page_jump.dart';
import 'package:test/test.dart';

void main() {
  group('takePendingPageJump', () {
    test('returns token once then null after consume flag', () {
      expect(
        takePendingPageJump(
          pendingJumpPageOneBased: 7,
          alreadyConsumed: false,
        ),
        7,
      );
      expect(
        takePendingPageJump(
          pendingJumpPageOneBased: 7,
          alreadyConsumed: true,
        ),
        isNull,
      );
    });

    test('null token never yields a jump', () {
      expect(
        takePendingPageJump(
          pendingJumpPageOneBased: null,
          alreadyConsumed: false,
        ),
        isNull,
      );
    });
  });
}
