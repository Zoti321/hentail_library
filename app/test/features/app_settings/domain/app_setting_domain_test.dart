import 'package:test/test.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting.dart';

void main() {
  test('withNormalizedReaderPreferences clamps reader interval', () {
    final AppSetting raw = AppSetting(readerAutoPlayIntervalSeconds: 999);
    final AppSetting normalized = raw.withNormalizedReaderPreferences();
    expect(normalized.readerAutoPlayIntervalSeconds, 60);
  });

  test('shouldPromptForUpdate respects autoUpdate and dismissed version', () {
    final AppSetting settings = AppSetting(
      autoUpdate: true,
      dismissedUpdateVersion: '1.0.0',
    );
    expect(settings.shouldPromptForUpdate('1.0.0'), isFalse);
    expect(settings.shouldPromptForUpdate('1.0.1'), isTrue);
    expect(
      settings.copyWith(autoUpdate: false).shouldPromptForUpdate('1.0.1'),
      isFalse,
    );
  });
}
