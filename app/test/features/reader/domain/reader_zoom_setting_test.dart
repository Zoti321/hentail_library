import 'package:flutter_test/flutter_test.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting.dart';
import 'package:hentai_library/features/app_settings/domain/reading_preferences_schema.dart';
import 'package:hentai_library/features/app_settings/presentation/view_models/settings_notifier.dart';
import 'package:hentai_library/features/app_settings/public/providers/app_settings_providers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod/misc.dart' show Override;

import '../../../support/fakes/settings_test_fakes.dart';

void main() {
  group('Reader zoom / direction persistence', () {
    test('missing json keys fall back to schema defaults', () {
      final AppSetting setting = AppSetting.fromJson(<String, dynamic>{});
      expect(setting.zoomModeId, ReadingPreferenceSchema.defaultZoomModeId);
      expect(
        setting.pageReadingDirectionId,
        ReadingPreferenceSchema.defaultPageReadingDirectionId,
      );
    });

    test('legacy webtoonZoomMode migrates to zoomMode', () {
      final AppSetting setting = AppSetting.fromJson(<String, dynamic>{
        'webtoonZoomMode': ReadingPreferenceSchema.zoomOriginalSizeId,
      });
      expect(setting.zoomModeId, ReadingPreferenceSchema.zoomOriginalSizeId);
    });

    test('setZoomModeId persists and reloads', () async {
      final MemoryAppSettingRepository repo = MemoryAppSettingRepository(
        roundTripJsonOnSave: true,
      );
      ProviderContainer create() => ProviderContainer(
        overrides: <Override>[
          appSettingRepositoryProvider.overrideWithValue(repo),
        ],
      );

      final ProviderContainer container = create();
      addTearDown(container.dispose);

      await container.read(settingsProvider.future);
      await container
          .read(readingPreferencesControllerProvider)
          .setZoomModeId(ReadingPreferenceSchema.zoomOriginalSizeId);

      final ProviderContainer reloaded = create();
      addTearDown(reloaded.dispose);

      final AppSetting loaded = await reloaded.read(settingsProvider.future);
      expect(loaded.zoomModeId, ReadingPreferenceSchema.zoomOriginalSizeId);
    });

    test('setPageReadingDirectionId persists and reloads', () async {
      final MemoryAppSettingRepository repo = MemoryAppSettingRepository(
        roundTripJsonOnSave: true,
      );
      ProviderContainer create() => ProviderContainer(
        overrides: <Override>[
          appSettingRepositoryProvider.overrideWithValue(repo),
        ],
      );

      final ProviderContainer container = create();
      addTearDown(container.dispose);

      await container.read(settingsProvider.future);
      await container
          .read(readingPreferencesControllerProvider)
          .setPageReadingDirectionId(
            ReadingPreferenceSchema.pageReadingDirectionRtlId,
          );

      final ProviderContainer reloaded = create();
      addTearDown(reloaded.dispose);

      final AppSetting loaded = await reloaded.read(settingsProvider.future);
      expect(
        loaded.pageReadingDirectionId,
        ReadingPreferenceSchema.pageReadingDirectionRtlId,
      );
    });
  });
}
