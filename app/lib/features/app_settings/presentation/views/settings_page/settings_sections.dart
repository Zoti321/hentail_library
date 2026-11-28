import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/features/app_settings/presentation/log_export_flow.dart';
import 'package:hentai_library/features/app_settings/presentation/view_models/app_update_controller.dart';
import 'package:hentai_library/features/app_settings/presentation/providers/installed_app_version_providers.dart';
import 'package:hentai_library/features/app_settings/presentation/view_models/diagnostic_mode_notifier.dart';
import 'package:hentai_library/features/app_settings/presentation/view_models/settings_notifier.dart';
import 'package:hentai_library/features/app_settings/presentation/patterns/settings/appearance_preference_schema.dart';
import 'package:hentai_library/features/app_settings/presentation/patterns/settings/settings_catalog.dart';
import 'package:hentai_library/features/app_settings/presentation/patterns/settings/settings_enum_navigation_tile.dart';
import 'package:hentai_library/features/app_settings/presentation/views/dialogs/color_scheme_picker_dialog.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/shared/ui/l10n/library_display_target_l10n.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting.dart';
import 'package:hentai_library/features/app_settings/domain/app_setting_defaults.dart';
import 'package:hentai_library/shared/domain/models/enums.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:hentai_library/features/app_settings/presentation/l10n/app_settings_l10n.dart';

/// 生产设置页某分类的 MD3E section 列表。
///
/// 状态由各 tile（ConsumerWidget）自行 watch，section 本身无状态。
/// 外观枚举项由 [AppearancePreferenceSchema] 驱动；配色对话框与动态色开关仍专用。
List<Widget> settingsSectionsFor(
  SettingsCategory category,
  BuildContext context,
) {
  final AppLocalizations l10n = context.l10n;
  return switch (category) {
    SettingsCategory.appearance => const <Widget>[
      SettingsSection(
        tiles: <Widget>[
          _AppearanceEnumNavTile(AppearanceEnumPreferenceKind.theme),
          _ColorSchemeTile(),
          _DynamicColorTile(),
          _AppearanceEnumNavTile(AppearanceEnumPreferenceKind.font),
          _AppearanceEnumNavTile(AppearanceEnumPreferenceKind.locale),
        ],
      ),
    ],
    SettingsCategory.interface => const <Widget>[
      SettingsSection(tiles: <Widget>[_DefaultLibraryDisplayTargetTile()]),
    ],
    SettingsCategory.reading => const <Widget>[],
    SettingsCategory.libraryBrowse => const <Widget>[
      SettingsSection(
        tiles: <Widget>[
          _SmartFacetMatchTile(),
          _HealthyModeTile(),
          _PreferLibraryRootSeriesTile(),
          // Library resource probe hint preference lives here (not General):
          // only refreshes Home probe alerts, never auto Library sync.
          _LibraryResourceProbeHintsTile(),
        ],
      ),
    ],
    // 「元数据备份」分区由 metadata_backup 提供，组合根经 sectionsBuilder 注入。
    SettingsCategory.metadataBackup => const <Widget>[],
    SettingsCategory.about => const <Widget>[_AboutVersionSection()],
    SettingsCategory.updates => const <Widget>[
      SettingsSection(tiles: <Widget>[_AutoUpdateTile(), _CheckUpdateTile()]),
    ],
    SettingsCategory.storageAndLogs => <Widget>[
      SettingsSection(
        title: Text(l10n.settingsSectionDiagnostics),
        tiles: const <Widget>[_DiagnosticModeTile(), _ExportLogsTile()],
      ),
    ],
  };
}

class _AppearanceEnumNavTile extends ConsumerWidget {
  const _AppearanceEnumNavTile(this.kind);

  final AppearanceEnumPreferenceKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final SettingsNotifier notifier = ref.read(settingsProvider.notifier);
    return switch (kind) {
      AppearanceEnumPreferenceKind.theme => SettingsEnumNavigationTile<
        AppThemePreference
      >(
        leading: AppearancePreferenceSchema.leading(kind),
        title: Text(AppearancePreferenceSchema.titleOf(kind, l10n)),
        preference: ref.watch(
          settingsProvider.select(
            (AsyncValue<AppSetting> async) =>
                async.asData?.value.themePreference ??
                AppSettingDefaults.themePreference,
          ),
        ),
        options: AppThemePreference.values,
        labelOf: l10n.themePreferenceLabel,
        onSelected: notifier.setThemePreference,
      ),
      AppearanceEnumPreferenceKind.font => SettingsEnumNavigationTile<
        AppFontPreference
      >(
        leading: AppearancePreferenceSchema.leading(kind),
        title: Text(AppearancePreferenceSchema.titleOf(kind, l10n)),
        preference: ref.watch(
          settingsProvider.select(
            (AsyncValue<AppSetting> async) =>
                async.asData?.value.fontPreference ??
                AppSettingDefaults.fontPreference,
          ),
        ),
        options: AppFontPreference.values,
        labelOf: l10n.fontPreferenceLabel,
        onSelected: notifier.setFontPreference,
      ),
      AppearanceEnumPreferenceKind.locale => SettingsEnumNavigationTile<
        AppLocalePreference
      >(
        leading: AppearancePreferenceSchema.leading(kind),
        title: Text(AppearancePreferenceSchema.titleOf(kind, l10n)),
        preference: ref.watch(
          settingsProvider.select(
            (AsyncValue<AppSetting> async) =>
                async.asData?.value.localePreference ??
                AppSettingDefaults.localePreference,
          ),
        ),
        options: AppLocalePreference.values,
        labelOf: l10n.localePreferenceLabel,
        onSelected: notifier.setLocalePreference,
      ),
    };
  }
}

class _AboutVersionSection extends ConsumerWidget {
  const _AboutVersionSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<String> versionAsync = ref.watch(
      installedAppVersionProvider,
    );
    final String versionLabel = versionAsync.maybeWhen(
      data: (String version) => l10n.settingsCurrentVersion(version),
      orElse: () => l10n.settingsCurrentVersionLoading,
    );
    return SettingsSection(
      tiles: <Widget>[
        SettingsNavigationTile(
          leading: Symbols.info,
          title: Text(l10n.settingsMetadataBackupImportManifestAppVersion),
          value: Text(versionLabel),
        ),
      ],
    );
  }
}

class _DynamicColorTile extends ConsumerWidget {
  const _DynamicColorTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(
      settingsProvider.select(
        (AsyncValue<AppSetting> async) =>
            async.asData?.value.useDynamicColor ??
            AppSettingDefaults.useDynamicColor,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.wallpaper,
      title: Text(l10n.settingsDynamicColorLabel),
      description: Text(l10n.settingsDynamicColorDescription),
      value: enabled,
      onChanged: (bool value) =>
          ref.read(settingsProvider.notifier).setUseDynamicColor(value),
    );
  }
}

class _ColorSchemeTile extends ConsumerWidget {
  const _ColorSchemeTile();

  Future<void> _handleTap(
    BuildContext context,
    WidgetRef ref,
    AppColorSchemePreference current,
  ) async {
    final AppColorSchemePreference? picked = await showColorSchemePickerDialog(
      context: context,
      selected: current,
    );
    if (picked == null || picked == current) {
      return;
    }
    await ref.read(settingsProvider.notifier).setColorSchemePreference(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final ({AppColorSchemePreference preference, bool useDynamicColor}) state =
        ref.watch(
          settingsProvider.select((AsyncValue<AppSetting> async) {
            final AppSetting? setting = async.asData?.value;
            return (
              preference:
                  setting?.colorSchemePreference ??
                  AppSettingDefaults.colorSchemePreference,
              useDynamicColor:
                  setting?.useDynamicColor ?? AppSettingDefaults.useDynamicColor,
            );
          }),
        );
    return SettingsNavigationTile(
      leading: Symbols.palette,
      title: Text(l10n.settingsColorSchemeLabel),
      value: Text(l10n.colorSchemePreferenceLabel(state.preference)),
      enabled: !state.useDynamicColor,
      onTap: () => _handleTap(context, ref, state.preference),
    );
  }
}

class _DefaultLibraryDisplayTargetTile extends ConsumerWidget {
  const _DefaultLibraryDisplayTargetTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final LibraryDisplayTarget preference = ref.watch(
      settingsProvider.select(
        (AsyncValue<AppSetting> async) =>
            async.asData?.value.defaultLibraryDisplayTarget ??
            AppSettingDefaults.defaultLibraryDisplayTarget,
      ),
    );
    return SettingsEnumNavigationTile<LibraryDisplayTarget>(
      leading: Symbols.tab,
      title: Text(l10n.settingsDefaultLibraryDisplayTargetLabel),
      description: Text(l10n.settingsDefaultLibraryDisplayTargetDescription),
      preference: preference,
      options: LibraryDisplayTarget.values,
      labelOf: l10n.libraryDisplayTargetTabLabel,
      onSelected: ref
          .read(settingsProvider.notifier)
          .setDefaultLibraryDisplayTarget,
    );
  }
}

class _SmartFacetMatchTile extends ConsumerWidget {
  const _SmartFacetMatchTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(
      settingsProvider.select(
        (AsyncValue<AppSetting> async) =>
            async.asData?.value.smartFacetMatchEnabled ?? true,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.auto_awesome,
      title: Text(l10n.smartFacetMatchToggleLabel),
      value: enabled,
      onChanged: (bool value) =>
          ref.read(settingsProvider.notifier).setSmartFacetMatchEnabled(value),
    );
  }
}

class _HealthyModeTile extends ConsumerWidget {
  const _HealthyModeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(
      settingsProvider.select(
        (AsyncValue<AppSetting> async) =>
            async.asData?.value.healthyMode ?? false,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.shield,
      title: Text(l10n.settingsHealthyModeLabel),
      description: Text(l10n.settingsHealthyModeDescription),
      value: enabled,
      onChanged: (bool value) =>
          ref.read(settingsProvider.notifier).setHealthyMode(value),
    );
  }
}

class _LibraryResourceProbeHintsTile extends ConsumerWidget {
  const _LibraryResourceProbeHintsTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(
      settingsProvider.select(
        (AsyncValue<AppSetting> async) =>
            async.asData?.value.libraryResourceProbeHintsEnabled ?? false,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.manage_search,
      title: Text(l10n.settingsLibraryResourceProbeHintsLabel),
      description: Text(l10n.settingsLibraryResourceProbeHintsDescription),
      value: enabled,
      onChanged: (bool value) => ref
          .read(settingsProvider.notifier)
          .setLibraryResourceProbeHintsEnabled(value),
    );
  }
}

class _PreferLibraryRootSeriesTile extends ConsumerWidget {
  const _PreferLibraryRootSeriesTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(
      settingsProvider.select(
        (AsyncValue<AppSetting> async) =>
            async.asData?.value.preferLibraryRootSeries ?? true,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.low_priority,
      title: Text(l10n.settingsPreferLibraryRootSeriesLabel),
      description: Text(l10n.settingsPreferLibraryRootSeriesDescription),
      value: enabled,
      onChanged: (bool value) =>
          ref.read(settingsProvider.notifier).setPreferLibraryRootSeries(value),
    );
  }
}

class _DiagnosticModeTile extends ConsumerWidget {
  const _DiagnosticModeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool enabled = ref.watch(diagnosticModeProvider);
    return SettingsSwitchTile(
      leading: Symbols.bug_report,
      title: Text(l10n.settingsDiagnosticModeLabel),
      description: Text(
        enabled
            ? l10n.settingsDiagnosticModeDescriptionEnabled
            : l10n.settingsDiagnosticModeDescriptionDisabled,
      ),
      value: enabled,
      onChanged: (bool value) =>
          ref.read(diagnosticModeProvider.notifier).setEnabled(value),
    );
  }
}

class _ExportLogsTile extends ConsumerWidget {
  const _ExportLogsTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    return SettingsActionTile(
      leading: Symbols.article,
      title: Text(l10n.settingsExportLogsLabel),
      description: Text(l10n.settingsExportLogsDescription),
      onTap: () => runLogExportFlow(
        context,
        ref,
        diagnosticVerbose: ref.read(diagnosticModeProvider),
      ),
    );
  }
}

class _AutoUpdateTile extends ConsumerWidget {
  const _AutoUpdateTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final bool autoUpdate = ref.watch(
      settingsProvider.select(
        (AsyncValue<AppSetting> async) =>
            async.asData?.value.autoUpdate ?? true,
      ),
    );
    return SettingsSwitchTile(
      leading: Symbols.download,
      title: Text(l10n.settingsAutoUpdateLabel),
      value: autoUpdate,
      onChanged: (bool value) =>
          ref.read(settingsProvider.notifier).setAutoUpdate(value),
    );
  }
}

class _CheckUpdateTile extends ConsumerWidget {
  const _CheckUpdateTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<String> versionAsync = ref.watch(
      installedAppVersionProvider,
    );
    final String versionLabel = versionAsync.maybeWhen(
      data: (String version) => l10n.settingsCurrentVersion(version),
      orElse: () => l10n.settingsCurrentVersionLoading,
    );
    return SettingsActionTile(
      leading: Symbols.system_update,
      title: Text(l10n.settingsCheckForUpdatesLabel),
      value: Text(versionLabel),
      onTap: versionAsync.isLoading
          ? null
          : () => ref
                .read(appUpdateControllerProvider.notifier)
                .runManualCheck(feedback: appUpdateFeedback(context)),
    );
  }
}
