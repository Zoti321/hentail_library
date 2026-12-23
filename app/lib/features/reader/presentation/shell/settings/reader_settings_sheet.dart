import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hentai_library/features/app_settings/public/providers/app_settings_providers.dart';
import 'package:hentai_library/features/app_settings/public/reading_preferences_schema.dart';
import 'package:hentai_library/features/reader/application/reading_preferences_acl.dart';
import 'package:hentai_library/features/reader/domain/auto_play_interval.dart';
import 'package:hentai_library/features/reader/domain/auto_play_mode.dart';
import 'package:hentai_library/features/reader/domain/reading_mode.dart';
import 'package:hentai_library/features/reader/domain/reading_preferences.dart';
import 'package:hentai_library/features/reader/presentation/l10n/reading_preference_l10n.dart';
import 'package:hentai_library/features/reader/presentation/shell/chrome/reader_adaptive_panel.dart';
import 'package:hentai_library/features/reader/presentation/providers/reading_preferences_providers.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// 阅读设置面板（MD3E）：与设置页「阅读」分类共用唯一写入口
/// [readingPreferencesControllerProvider]（ADR-0046）。
abstract final class ReaderSettingsSheet {
  ReaderSettingsSheet._();

  static Future<void> show(
    BuildContext context, {
    bool seriesAutoPlayModes = true,
  }) {
    return ReaderAdaptivePanel.show<void>(
      context,
      // expanded+ side sheet 仍需 title（dialog 名）；关闭钮与 bottom 全屏头关闭。
      title: context.l10n.readerSettingsTitle,
      expandToFullScreen: false,
      showCloseButton: false,
      scrollable: false,
      body: _ReaderSettingsBody(seriesAutoPlayModes: seriesAutoPlayModes),
    );
  }
}

class _ReaderSettingsBody extends ConsumerStatefulWidget {
  const _ReaderSettingsBody({this.seriesAutoPlayModes = true});

  final bool seriesAutoPlayModes;

  @override
  ConsumerState<_ReaderSettingsBody> createState() =>
      _ReaderSettingsBodyState();
}

class _ReaderSettingsBodyState extends ConsumerState<_ReaderSettingsBody> {
  void _selectReadingCategory(ReaderModeCategory value) {
    final ReadingMode mode = ref.read(readingPreferencesProvider).readingMode;
    final PagedLayout layout = mode.pagedLayout ?? PagedLayout.single;
    _applyReadingMode(switch (value) {
      ReaderModeCategory.paged => layout.toReadingMode(),
      ReaderModeCategory.webtoon => ReadingMode.webtoon,
    });
  }

  void _applyReadingMode(ReadingMode value) {
    final ReadingPreferences prefs = ref.read(readingPreferencesProvider);
    unawaited(
      ref
          .read(readingPreferencesControllerProvider)
          .setReadingModeId(
            ReadingPreferencesAcl.encode(prefs.copyWith(readingMode: value))
                .readingModeId,
          ),
    );
  }

  void _selectZoomMode(ReaderZoomMode value) {
    final ReadingPreferences prefs = ref.read(readingPreferencesProvider);
    unawaited(
      ref
          .read(readingPreferencesControllerProvider)
          .setZoomModeId(
            ReadingPreferencesAcl.encode(prefs.copyWith(zoomMode: value))
                .zoomModeId,
          ),
    );
  }

  void _selectAutoPlayMode(AutoPlayMode value) {
    final ReadingPreferences prefs = ref.read(readingPreferencesProvider);
    unawaited(
      ref
          .read(readingPreferencesControllerProvider)
          .setAutoPlayModeId(
            ReadingPreferencesAcl.encode(prefs.copyWith(autoPlayMode: value))
                .autoPlayModeId,
          ),
    );
  }

  void _selectPagedLayout(PagedLayout value) {
    _applyReadingMode(value.toReadingMode());
  }

  void _selectPageReadingDirection(PageReadingDirection value) {
    final ReadingPreferences prefs = ref.read(readingPreferencesProvider);
    unawaited(
      ref
          .read(readingPreferencesControllerProvider)
          .setPageReadingDirectionId(
            ReadingPreferencesAcl.encode(
              prefs.copyWith(pageReadingDirection: value),
            ).pageReadingDirectionId,
          ),
    );
  }

  Future<void> _setWebtoonSideMarginPercent(int value) => ref
      .read(readingPreferencesControllerProvider)
      .setWebtoonSideMarginPercent(value);

  Future<void> _setWebtoonPageGapEnabled(bool value) => ref
      .read(readingPreferencesControllerProvider)
      .setWebtoonPageGapEnabled(value);

  void _decrementAutoPlayInterval() {
    _adjustAutoPlayInterval(-1);
  }

  void _incrementAutoPlayInterval() {
    _adjustAutoPlayInterval(1);
  }

  void _adjustAutoPlayInterval(int delta) {
    final int interval = ref
        .read(readingPreferencesProvider)
        .autoPlayIntervalSeconds;
    unawaited(
      ref
          .read(readingPreferencesControllerProvider)
          .setAutoPlayIntervalSeconds(interval + delta),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData m3e = M3ETheme.of(context);
    final M3ESpacing spacing = m3e.spacing;
    final ReadingPreferences prefs = ref.watch(readingPreferencesProvider);
    final List<AutoPlayMode> autoPlayOptions = widget.seriesAutoPlayModes
        ? AutoPlayMode.values
        : const <AutoPlayMode>[AutoPlayMode.comicOnce, AutoPlayMode.comicLoop];

    final ReadingMode mode = prefs.readingMode;
    final ReaderModeCategory category = mode.category;
    final PagedLayout pagedLayout = mode.pagedLayout ?? PagedLayout.single;
    final int interval = prefs.autoPlayIntervalSeconds;
    final bool showPagedOptions = category == ReaderModeCategory.paged;
    final bool showWebtoonOptions = category == ReaderModeCategory.webtoon;
    final AutoPlayMode selectedAutoPlay =
        autoPlayOptions.contains(prefs.autoPlayMode)
        ? prefs.autoPlayMode
        : AutoPlayMode.comicOnce;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        spacing.md,
        spacing.sm,
        spacing.md,
        spacing.lg,
      ),
      children: <Widget>[
        _ReaderSettingSection(
          title: l10n.readerSettingsReadingMode,
          child: _ReaderSettingChipGroup<ReaderModeCategory>(
            options: ReaderModeCategory.values,
            selected: category,
            labelOf: l10n.readerModeCategoryLabel,
            onSelected: _selectReadingCategory,
          ),
        ),
        SizedBox(height: spacing.lg),
        _ReaderSettingSection(
          title: l10n.readerSettingsZoomMode,
          child: _ReaderSettingChipGroup<ReaderZoomMode>(
            options: ReaderZoomMode.values,
            selected: prefs.zoomMode,
            labelOf: l10n.readerZoomModeLabel,
            onSelected: _selectZoomMode,
          ),
        ),
        if (showWebtoonOptions) ...<Widget>[
          SizedBox(height: spacing.lg),
          _ReaderSettingSection(
            title: l10n.readerSettingsWebtoonOptions,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _AutoPlayIntervalRow(
                  label: l10n.readerAutoScroll,
                  interval: prefs.autoScrollSecondsPerScreen,
                  secondsSuffix: l10n.readerSecondsPerScreen,
                  onDecrement:
                      prefs.autoScrollSecondsPerScreen <=
                          ReadingPreferenceSchema.minAutoScrollSecondsPerScreen
                      ? null
                      : () => ref
                            .read(readingPreferencesControllerProvider)
                            .setAutoScrollSecondsPerScreen(
                              prefs.autoScrollSecondsPerScreen - 1,
                            ),
                  onIncrement:
                      prefs.autoScrollSecondsPerScreen >=
                          ReadingPreferenceSchema.maxAutoScrollSecondsPerScreen
                      ? null
                      : () => ref
                            .read(readingPreferencesControllerProvider)
                            .setAutoScrollSecondsPerScreen(
                              prefs.autoScrollSecondsPerScreen + 1,
                            ),
                ),
                SizedBox(height: spacing.md),
                _WebtoonSideMarginSlider(
                  percent: prefs.webtoonSideMarginPercent,
                  onCommit: _setWebtoonSideMarginPercent,
                ),
                SizedBox(height: spacing.md),
                _WebtoonPageGapRow(
                  enabled: prefs.webtoonPageGapEnabled,
                  onChanged: _setWebtoonPageGapEnabled,
                ),
              ],
            ),
          ),
        ],
        if (showPagedOptions) ...<Widget>[
          SizedBox(height: spacing.lg),
          _ReaderSettingSection(
            title: l10n.readerSettingsAutoPlay,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _ReaderSettingChipGroup<AutoPlayMode>(
                  options: autoPlayOptions,
                  selected: selectedAutoPlay,
                  labelOf: l10n.autoPlayModeLabel,
                  onSelected: _selectAutoPlayMode,
                ),
                SizedBox(height: spacing.md),
                _AutoPlayIntervalRow(
                  label: l10n.readerSettingsPlayInterval,
                  interval: interval,
                  secondsSuffix: l10n.readerSettingsSecondsSuffix,
                  onDecrement: interval <= kReaderAutoPlayIntervalMin
                      ? null
                      : _decrementAutoPlayInterval,
                  onIncrement: interval >= kReaderAutoPlayIntervalMax
                      ? null
                      : _incrementAutoPlayInterval,
                ),
              ],
            ),
          ),
          SizedBox(height: spacing.lg),
          _ReaderSettingSection(
            title: l10n.readerSettingsPagedOptions,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _ReaderSettingSubheader(title: l10n.readerSettingsPageLayout),
                SizedBox(height: spacing.sm),
                _ReaderSettingChipGroup<PagedLayout>(
                  options: PagedLayout.values,
                  selected: pagedLayout,
                  labelOf: l10n.pagedLayoutLabel,
                  onSelected: _selectPagedLayout,
                ),
                SizedBox(height: spacing.md),
                _ReaderSettingSubheader(
                  title: l10n.readerSettingsPageDirection,
                ),
                SizedBox(height: spacing.sm),
                _ReaderSettingChipGroup<PageReadingDirection>(
                  options: PageReadingDirection.values,
                  selected: prefs.pageReadingDirection,
                  labelOf: l10n.pageReadingDirectionLabel,
                  onSelected: _selectPageReadingDirection,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ReaderSettingSection extends StatelessWidget {
  const _ReaderSettingSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData m3e = M3ETheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            title,
            style: m3e.typeScale.titleSmall.copyWith(
              color: m3e.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        SizedBox(height: m3e.spacing.sm),
        child,
      ],
    );
  }
}

class _ReaderSettingSubheader extends StatelessWidget {
  const _ReaderSettingSubheader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData m3e = M3ETheme.of(context);
    return Text(
      title,
      style: m3e.typeScale.bodyMedium.copyWith(
        color: m3e.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _ReaderSettingChipGroup<T> extends StatelessWidget {
  const _ReaderSettingChipGroup({
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    this.enabled = true,
  });

  final List<T> options;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final M3ESpacing spacing = M3ETheme.of(context).spacing;
    return Wrap(
      spacing: spacing.sm,
      runSpacing: spacing.sm,
      children: <Widget>[
        for (final T option in options)
          M3EChip(
            label: labelOf(option),
            type: M3EChipType.filter,
            selected: option == selected,
            onPressed: enabled ? () => onSelected(option) : null,
          ),
      ],
    );
  }
}

class _AutoPlayIntervalRow extends StatelessWidget {
  const _AutoPlayIntervalRow({
    required this.label,
    required this.interval,
    required this.secondsSuffix,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String label;
  final int interval;
  final String secondsSuffix;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData m3e = M3ETheme.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: m3e.typeScale.bodyLarge.copyWith(
              color: m3e.colorScheme.onSurface,
            ),
          ),
        ),
        IconButton(icon: const Icon(Symbols.remove), onPressed: onDecrement),
        Text(
          '$interval $secondsSuffix',
          style: m3e.typeScale.bodyLarge.copyWith(
            color: m3e.colorScheme.onSurface,
          ),
        ),
        IconButton(icon: const Icon(Symbols.add), onPressed: onIncrement),
      ],
    );
  }
}

class _WebtoonSideMarginSlider extends StatefulWidget {
  const _WebtoonSideMarginSlider({
    required this.percent,
    required this.onCommit,
  });

  final int percent;
  final Future<void> Function(int percent) onCommit;

  @override
  State<_WebtoonSideMarginSlider> createState() =>
      _WebtoonSideMarginSliderState();
}

class _WebtoonSideMarginSliderState extends State<_WebtoonSideMarginSlider> {
  double? _dragValue;

  void _handleChanged(double value) {
    setState(() => _dragValue = value);
  }

  void _handleChangeEnd(double value) {
    final double resolved = _dragValue ?? value;
    setState(() => _dragValue = null);
    unawaited(
      widget.onCommit(
        ReadingPreferenceSchema.clampWebtoonSideMarginPercent(resolved.round()),
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _WebtoonSideMarginSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.percent != widget.percent) {
      _dragValue = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData m3e = M3ETheme.of(context);
    final int display = (_dragValue ?? widget.percent.toDouble()).round().clamp(
      0,
      ReadingPreferenceSchema.maxWebtoonSideMarginPercent,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                l10n.readerSettingsSideMargin,
                style: m3e.typeScale.bodyLarge.copyWith(
                  color: m3e.colorScheme.onSurface,
                ),
              ),
            ),
            Text(
              l10n.readerSettingsMarginPercent(display),
              style: m3e.typeScale.bodyLarge.copyWith(
                color: m3e.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        SizedBox(height: m3e.spacing.sm),
        M3ESlider(
          value: display.toDouble(),
          min: 0,
          max: ReadingPreferenceSchema.maxWebtoonSideMarginPercent.toDouble(),
          divisions: ReadingPreferenceSchema.maxWebtoonSideMarginPercent,
          haptic: M3EHapticFeedback.light,
          onChanged: _handleChanged,
          onChangeEnd: _handleChangeEnd,
        ),
      ],
    );
  }
}

class _WebtoonPageGapRow extends StatelessWidget {
  const _WebtoonPageGapRow({required this.enabled, required this.onChanged});

  final bool enabled;
  final Future<void> Function(bool value) onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData m3e = M3ETheme.of(context);
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            l10n.readerSettingsPageGap,
            style: m3e.typeScale.bodyLarge.copyWith(
              color: m3e.colorScheme.onSurface,
            ),
          ),
        ),
        M3ESwitch(
          value: enabled,
          onChanged: (bool value) => unawaited(onChanged(value)),
        ),
      ],
    );
  }
}
