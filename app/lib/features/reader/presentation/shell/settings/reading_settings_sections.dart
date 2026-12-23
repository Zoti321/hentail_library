import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/app_settings/public/providers/app_settings_providers.dart';
import 'package:hentai_library/features/app_settings/public/reading_preferences_schema.dart';
import 'package:hentai_library/features/reader/domain/auto_play_interval.dart';
import 'package:hentai_library/features/reader/domain/auto_play_mode.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/domain/reading_preferences.dart';
import 'package:hentai_library/features/reader/presentation/l10n/reading_preference_l10n.dart';
import 'package:hentai_library/features/reader/application/reading_preferences_acl.dart';
import 'package:hentai_library/features/reader/presentation/providers/reading_preferences_providers.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// 设置页「阅读」分类的分区（owner = `reader`，ADR-0046 §6）。
///
/// 与阅读器内面板共用同一读入口（[readingPreferencesProvider]）与唯一写入口
/// （[readingPreferencesControllerProvider]）；外观独立，不合并 UI。
List<Widget> readerSettingsSections(BuildContext context) {
  return const <Widget>[
    SettingsSection(
      title: _ReadingModeSectionTitle(),
      tiles: <Widget>[_ReadingModeCategoryTile()],
    ),
    SettingsSection(
      title: _ZoomModeSectionTitle(),
      tiles: <Widget>[_ZoomModeTile()],
    ),
    _PagedOnlySections(),
    _WebtoonOnlySections(),
  ];
}

class _ReadingModeSectionTitle extends StatelessWidget {
  const _ReadingModeSectionTitle();

  @override
  Widget build(BuildContext context) {
    return Text(context.l10n.readerSettingsReadingMode);
  }
}

class _ZoomModeSectionTitle extends StatelessWidget {
  const _ZoomModeSectionTitle();

  @override
  Widget build(BuildContext context) {
    return Text(context.l10n.readerSettingsZoomMode);
  }
}

class _AutoPlaySectionTitle extends StatelessWidget {
  const _AutoPlaySectionTitle();

  @override
  Widget build(BuildContext context) {
    return Text(context.l10n.readerSettingsAutoPlay);
  }
}

class _PagedOptionsSectionTitle extends StatelessWidget {
  const _PagedOptionsSectionTitle();

  @override
  Widget build(BuildContext context) {
    return Text(context.l10n.readerSettingsPagedOptions);
  }
}

class _WebtoonOptionsSectionTitle extends StatelessWidget {
  const _WebtoonOptionsSectionTitle();

  @override
  Widget build(BuildContext context) {
    return Text(context.l10n.readerSettingsWebtoonOptions);
  }
}

/// 翻页独有分区：当前为条漫时不占位。
class _PagedOnlySections extends ConsumerWidget {
  const _PagedOnlySections();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReaderModeCategory category = ref.watch(
      readingPreferencesProvider.select(
        (ReadingPreferences p) => p.readingMode.category,
      ),
    );
    if (category != ReaderModeCategory.paged) {
      return const SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: const <Widget>[
        SettingsSection(
          title: _AutoPlaySectionTitle(),
          tiles: <Widget>[_AutoPlayModeTile(), _AutoPlayIntervalTile()],
        ),
        SettingsSection(
          title: _PagedOptionsSectionTitle(),
          tiles: <Widget>[_PagedLayoutTile(), _PageReadingDirectionTile()],
        ),
      ],
    );
  }
}

/// 条漫独有分区：当前为翻页时不占位。
class _WebtoonOnlySections extends ConsumerWidget {
  const _WebtoonOnlySections();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ReaderModeCategory category = ref.watch(
      readingPreferencesProvider.select(
        (ReadingPreferences p) => p.readingMode.category,
      ),
    );
    if (category != ReaderModeCategory.webtoon) {
      return const SizedBox.shrink();
    }
    return const SettingsSection(
      title: _WebtoonOptionsSectionTitle(),
      tiles: <Widget>[
        _AutoPlayIntervalTile(autoScroll: true),
        _WebtoonSideMarginTile(),
        _WebtoonPageGapTile(),
      ],
    );
  }
}

void _writeReadingMode(WidgetRef ref, ReadingMode mode) {
  unawaited(
    ref
        .read(readingPreferencesControllerProvider)
        .setReadingModeId(
          ReadingPreferencesAcl.encode(
            ref.read(readingPreferencesProvider).copyWith(readingMode: mode),
          ).readingModeId,
        ),
  );
}

void _writeZoomMode(WidgetRef ref, ReaderZoomMode mode) {
  unawaited(
    ref
        .read(readingPreferencesControllerProvider)
        .setZoomModeId(
          ReadingPreferencesAcl.encode(
            ref.read(readingPreferencesProvider).copyWith(zoomMode: mode),
          ).zoomModeId,
        ),
  );
}

void _writePageReadingDirection(WidgetRef ref, PageReadingDirection direction) {
  unawaited(
    ref
        .read(readingPreferencesControllerProvider)
        .setPageReadingDirectionId(
          ReadingPreferencesAcl.encode(
            ref
                .read(readingPreferencesProvider)
                .copyWith(pageReadingDirection: direction),
          ).pageReadingDirectionId,
        ),
  );
}

void _writeAutoPlayMode(WidgetRef ref, AutoPlayMode mode) {
  unawaited(
    ref
        .read(readingPreferencesControllerProvider)
        .setAutoPlayModeId(
          ReadingPreferencesAcl.encode(
            ref.read(readingPreferencesProvider).copyWith(autoPlayMode: mode),
          ).autoPlayModeId,
        ),
  );
}

class _ReadingModeCategoryTile extends ConsumerWidget {
  const _ReadingModeCategoryTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final ReadingMode mode = ref.watch(
      readingPreferencesProvider.select(
        (ReadingPreferences p) => p.readingMode,
      ),
    );
    final ReaderModeCategory category = mode.category;
    final PagedLayout pagedLayout = mode.pagedLayout ?? PagedLayout.single;
    return SettingsNavigationTile(
      leading: Symbols.menu_book,
      title: Text(l10n.readerSettingsReadingMode),
      value: Text(l10n.readerModeCategoryLabel(category)),
      onTap: () => pickAnchoredOption<ReaderModeCategory>(
        context,
        options: ReaderModeCategory.values,
        selected: category,
        labelOf: l10n.readerModeCategoryLabel,
        onSelected: (ReaderModeCategory value) {
          _writeReadingMode(ref, switch (value) {
            ReaderModeCategory.paged => pagedLayout.toReadingMode(),
            ReaderModeCategory.webtoon => ReadingMode.webtoon,
          });
        },
      ),
    );
  }
}

class _ZoomModeTile extends ConsumerWidget {
  const _ZoomModeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final ReaderZoomMode zoomMode = ref.watch(
      readingPreferencesProvider.select((ReadingPreferences p) => p.zoomMode),
    );
    return SettingsNavigationTile(
      leading: Symbols.zoom_in,
      title: Text(l10n.readerSettingsZoomMode),
      value: Text(l10n.readerZoomModeLabel(zoomMode)),
      onTap: () => pickAnchoredOption<ReaderZoomMode>(
        context,
        options: ReaderZoomMode.values,
        selected: zoomMode,
        labelOf: l10n.readerZoomModeLabel,
        onSelected: (ReaderZoomMode value) {
          _writeZoomMode(ref, value);
        },
      ),
    );
  }
}

class _PagedLayoutTile extends ConsumerWidget {
  const _PagedLayoutTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final ReadingMode mode = ref.watch(
      readingPreferencesProvider.select(
        (ReadingPreferences p) => p.readingMode,
      ),
    );
    final PagedLayout pagedLayout = mode.pagedLayout ?? PagedLayout.single;
    return SettingsNavigationTile(
      leading: Symbols.view_day,
      title: Text(l10n.readerSettingsPageLayout),
      value: Text(l10n.pagedLayoutLabel(pagedLayout)),
      onTap: () => pickAnchoredOption<PagedLayout>(
        context,
        options: PagedLayout.values,
        selected: pagedLayout,
        labelOf: l10n.pagedLayoutLabel,
        onSelected: (PagedLayout value) {
          _writeReadingMode(ref, value.toReadingMode());
        },
      ),
    );
  }
}

class _PageReadingDirectionTile extends ConsumerWidget {
  const _PageReadingDirectionTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final PageReadingDirection direction = ref.watch(
      readingPreferencesProvider.select(
        (ReadingPreferences p) => p.pageReadingDirection,
      ),
    );
    return SettingsNavigationTile(
      leading: Symbols.swap_horiz,
      title: Text(l10n.readerSettingsPageDirection),
      value: Text(l10n.pageReadingDirectionLabel(direction)),
      onTap: () => pickAnchoredOption<PageReadingDirection>(
        context,
        options: PageReadingDirection.values,
        selected: direction,
        labelOf: l10n.pageReadingDirectionLabel,
        onSelected: (PageReadingDirection value) {
          _writePageReadingDirection(ref, value);
        },
      ),
    );
  }
}

class _AutoPlayModeTile extends ConsumerWidget {
  const _AutoPlayModeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AutoPlayMode mode = ref.watch(
      readingPreferencesProvider.select(
        (ReadingPreferences p) => p.autoPlayMode,
      ),
    );
    return SettingsNavigationTile(
      leading: Symbols.repeat,
      title: Text(l10n.readerSettingsAutoPlayMode),
      value: Text(l10n.autoPlayModeLabel(mode)),
      onTap: () => pickAnchoredOption<AutoPlayMode>(
        context,
        options: AutoPlayMode.values,
        selected: mode,
        labelOf: l10n.autoPlayModeLabel,
        onSelected: (AutoPlayMode value) {
          _writeAutoPlayMode(ref, value);
        },
      ),
    );
  }
}

class _AutoPlayIntervalTile extends ConsumerWidget {
  const _AutoPlayIntervalTile({this.autoScroll = false});

  final bool autoScroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final int interval = ref.watch(
      readingPreferencesProvider.select(
        (ReadingPreferences p) => autoScroll
            ? p.autoScrollSecondsPerScreen
            : p.autoPlayIntervalSeconds,
      ),
    );
    final ReadingPreferencesController controller = ref.read(
      readingPreferencesControllerProvider,
    );
    final int min = autoScroll
        ? ReadingPreferenceSchema.minAutoScrollSecondsPerScreen
        : kReaderAutoPlayIntervalMin;
    final int max = autoScroll
        ? ReadingPreferenceSchema.maxAutoScrollSecondsPerScreen
        : kReaderAutoPlayIntervalMax;
    final String suffix = autoScroll
        ? l10n.readerSecondsPerScreen
        : l10n.readerSettingsSecondsSuffix;
    final ValueChanged<int> update = autoScroll
        ? controller.setAutoScrollSecondsPerScreen
        : controller.setAutoPlayIntervalSeconds;
    return SettingsNavigationTile(
      leading: Symbols.timer,
      title: Text(
        autoScroll ? l10n.readerAutoScroll : l10n.readerSettingsPlayInterval,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            icon: const Icon(Symbols.remove),
            onPressed: interval <= min ? null : () => update(interval - 1),
          ),
          Text('$interval $suffix'),
          IconButton(
            icon: const Icon(Symbols.add),
            onPressed: interval >= max ? null : () => update(interval + 1),
          ),
        ],
      ),
    );
  }
}

class _WebtoonSideMarginTile extends ConsumerStatefulWidget {
  const _WebtoonSideMarginTile();

  @override
  ConsumerState<_WebtoonSideMarginTile> createState() =>
      _WebtoonSideMarginTileState();
}

class _WebtoonSideMarginTileState
    extends ConsumerState<_WebtoonSideMarginTile> {
  double? _dragValue;
  int? _lastSyncedPercent;

  void _handleChanged(double value) {
    setState(() => _dragValue = value);
  }

  void _handleChangeEnd(double value) {
    final double resolved = _dragValue ?? value;
    setState(() => _dragValue = null);
    unawaited(
      ref
          .read(readingPreferencesControllerProvider)
          .setWebtoonSideMarginPercent(
            ReadingPreferenceSchema.clampWebtoonSideMarginPercent(
              resolved.round(),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final int percent = ref.watch(
      readingPreferencesProvider.select(
        (ReadingPreferences p) => p.webtoonSideMarginPercent,
      ),
    );
    if (_lastSyncedPercent != percent) {
      _lastSyncedPercent = percent;
      _dragValue = null;
    }
    final int display = (_dragValue ?? percent.toDouble()).round().clamp(
      0,
      ReadingPreferenceSchema.maxWebtoonSideMarginPercent,
    );
    return SettingsNavigationTile(
      leading: Symbols.space_dashboard,
      title: Text(l10n.readerSettingsSideMargin),
      value: Text(l10n.readerSettingsMarginPercent(display)),
      description: M3ESlider(
        value: display.toDouble(),
        min: 0,
        max: ReadingPreferenceSchema.maxWebtoonSideMarginPercent.toDouble(),
        divisions: ReadingPreferenceSchema.maxWebtoonSideMarginPercent,
        haptic: M3EHapticFeedback.light,
        onChanged: _handleChanged,
        onChangeEnd: _handleChangeEnd,
      ),
    );
  }
}

class _WebtoonPageGapTile extends ConsumerStatefulWidget {
  const _WebtoonPageGapTile();

  @override
  ConsumerState<_WebtoonPageGapTile> createState() =>
      _WebtoonPageGapTileState();
}

class _WebtoonPageGapTileState extends ConsumerState<_WebtoonPageGapTile> {
  void _setPageGapEnabled(bool value) {
    unawaited(
      ref
          .read(readingPreferencesControllerProvider)
          .setWebtoonPageGapEnabled(value),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(
      readingPreferencesProvider.select(
        (ReadingPreferences p) => p.webtoonPageGapEnabled,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.view_agenda,
      title: Text(l10n.readerSettingsPageGap),
      value: enabled,
      onChanged: _setPageGapEnabled,
    );
  }
}
