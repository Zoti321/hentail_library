import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_admin/public/contracts.dart';
import 'package:hentai_library/features/library_admin/public/providers.dart';
import 'package:hentai_library/features/library_browse/public.dart';
import 'package:hentai_library/features/resource_analysis/domain/observation_gateway.dart';
import 'package:hentai_library/features/resource_analysis/presentation/observation_providers.dart';
import 'package:hentai_library/features/resource_analysis/presentation/patterns/media_volume_storage.dart';
import 'package:hentai_library/features/resource_analysis/presentation/patterns/media_volume_storage_bars.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:intl/intl.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

class MediaAnalysisOverview {
  const MediaAnalysisOverview({
    required this.accounting,
    required this.findings,
    required this.volumeBars,
    required this.remoteLibraries,
    required this.unavailableLibraries,
    this.lastCheckedAt,
  });

  final StorageAccountingSummary accounting;
  final List<ReconciliationFinding> findings;
  final List<VolumeStorageBar> volumeBars;
  final List<LibraryStorageSummary> remoteLibraries;
  final List<LibraryStorageSummary> unavailableLibraries;
  final int? lastCheckedAt;

  int findingCount(ReconciliationFindingKind kind) =>
      findings.where((ReconciliationFinding f) => f.kind == kind).length;
}

final mediaAnalysisOverviewProvider = FutureProvider.autoDispose
    .family<MediaAnalysisOverview, bool>((ref, showR18) async {
      final ObservationGateway gateway = ref.watch(observationGatewayProvider);
      final StorageAccountingSummary accounting = await gateway
          .storageAccounting(showR18: showR18);
      final List<ReconciliationFinding> findings = await gateway
          .reconciliationFindings(showR18: showR18);
      final List<MediaObservation> observations = await gateway.query(
        showR18: showR18,
      );
      int? lastCheckedAt;
      for (final MediaObservation row in observations) {
        final int at = row.lastCheckedAt;
        if (lastCheckedAt == null || at > lastCheckedAt) {
          lastCheckedAt = at;
        }
      }

      final LibrariesState? librariesState = ref
          .watch(librariesProvider)
          .asData
          ?.value;
      final List<LocalLibrary> scoped =
          (librariesState?.libraries ?? const <LocalLibrary>[])
              .where(_isResourceAnalysisScope)
              .toList(growable: false);

      final List<LibraryVolumeContribution> contributions =
          <LibraryVolumeContribution>[];
      final remoteLibraries = <LibraryStorageSummary>[];
      final unavailableLibraries = <LibraryStorageSummary>[];
      for (final LocalLibrary library in scoped) {
        final StorageAccountingSummary perLibrary = await gateway
            .storageAccounting(showR18: showR18, libraryId: library.libraryId);
        final summary = LibraryStorageSummary(
          libraryId: library.libraryId,
          displayName: localLibraryDisplayName(library),
          resourceTotalSizeKnown: perLibrary.resourceTotalSizeKnown,
          resourceTotalSizeUnknownCount:
              perLibrary.resourceTotalSizeUnknownCount,
        );
        if (isRemoteLibrary(library)) {
          remoteLibraries.add(summary);
          continue;
        }
        try {
          final VolumeSpace volume = await gateway.volumeSpace(
            library.rootPath,
          );
          contributions.add(
            LibraryVolumeContribution(
              library: library,
              resourceTotalSizeKnown: perLibrary.resourceTotalSizeKnown,
              resourceTotalSizeUnknownCount:
                  perLibrary.resourceTotalSizeUnknownCount,
              volume: volume,
            ),
          );
        } catch (_) {
          unavailableLibraries.add(summary);
        }
      }

      return MediaAnalysisOverview(
        accounting: accounting,
        findings: findings,
        volumeBars: groupVolumeStorageBars(contributions),
        remoteLibraries: List.unmodifiable(remoteLibraries),
        unavailableLibraries: List.unmodifiable(unavailableLibraries),
        lastCheckedAt: lastCheckedAt,
      );
    });

/// Media overview 中的资源状态 / 存储 / 对账与显式 Check（ADR-0070）。
class MediaAnalysisSection extends ConsumerStatefulWidget {
  const MediaAnalysisSection({super.key});

  @override
  ConsumerState<MediaAnalysisSection> createState() =>
      _MediaAnalysisSectionState();
}

class _MediaAnalysisSectionState extends ConsumerState<MediaAnalysisSection> {
  bool _checking = false;
  String? _checkError;

  Future<void> _runCheck() async {
    if (_checking) {
      return;
    }
    setState(() {
      _checking = true;
      _checkError = null;
    });
    var checkedAny = false;
    try {
      final ObservationGateway gateway = ref.read(observationGatewayProvider);
      final LibrariesState? libraries = ref
          .read(librariesProvider)
          .asData
          ?.value;
      final Iterable<String> ids =
          (libraries?.libraries ?? const <LocalLibrary>[])
              .where(_isResourceAnalysisScope)
              .map((LocalLibrary library) => library.libraryId);
      for (final String libraryId in ids) {
        await gateway.checkLibrary(libraryId);
        checkedAny = true;
      }
      if (!mounted) {
        return;
      }
      final bool showR18 =
          ref.read(ageBrowsingPreferencesProvider).asData?.value.healthyMode !=
          true;
      ref.invalidate(mediaAnalysisOverviewProvider(showR18));
    } catch (_) {
      if (mounted) {
        setState(() => _checkError = context.l10n.mediaCheckFailed);
        // Partial Check may have written observations; refresh even on failure.
        if (checkedAny) {
          final bool showR18 =
              ref
                  .read(ageBrowsingPreferencesProvider)
                  .asData
                  ?.value
                  .healthyMode !=
              true;
          ref.invalidate(mediaAnalysisOverviewProvider(showR18));
        }
      }
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = M3ETheme.of(context);
    final bool showR18 =
        ref.watch(ageBrowsingPreferencesProvider).asData?.value.healthyMode !=
        true;
    final overview = ref.watch(mediaAnalysisOverviewProvider(showR18));
    final NumberFormat format = NumberFormat.decimalPattern(
      Localizations.localeOf(context).toLanguageTag(),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (overview.hasError && overview.hasValue) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.mediaAnalysisRefreshFailed,
              style: theme.typeScale.bodyMedium.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
          SizedBox(height: theme.spacing.sm),
        ],
        overview.when(
          skipLoadingOnReload: true,
          skipError: true,
          data: (MediaAnalysisOverview data) => _AnalysisBody(
            overview: data,
            format: format,
            checking: _checking,
            checkError: _checkError,
            onCheck: _runCheck,
            onRetryStorage: overview.isLoading
                ? null
                : () => ref.invalidate(mediaAnalysisOverviewProvider(showR18)),
          ),
          loading: () => const Padding(
            padding: EdgeInsets.all(16),
            child: M3EProgressIndicator.linear(),
          ),
          error: (Object error, StackTrace stack) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.shellLoadFailed),
              SizedBox(height: theme.spacing.md),
              M3EButton(
                onPressed: () =>
                    ref.invalidate(mediaAnalysisOverviewProvider(showR18)),
                label: Text(l10n.commonRetry),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// ADR-0070 analysis scope: Local/Remote Comic and Local Image set only.
bool _isResourceAnalysisScope(LocalLibrary library) {
  if (library.kind != 'local' && library.kind != 'remote') {
    return false;
  }
  if (library.catalogKind == 'image_set') {
    return library.kind == 'local';
  }
  return true;
}

class _AnalysisBody extends StatelessWidget {
  const _AnalysisBody({
    required this.overview,
    required this.format,
    required this.checking,
    required this.checkError,
    required this.onCheck,
    required this.onRetryStorage,
  });

  final MediaAnalysisOverview overview;
  final NumberFormat format;
  final bool checking;
  final String? checkError;
  final VoidCallback onCheck;
  final VoidCallback? onRetryStorage;

  @override
  Widget build(BuildContext context) {
    final theme = M3ETheme.of(context);
    final StorageAccountingSummary accounting = overview.accounting;
    final gap = theme.spacing.lg;
    final storage = TonalSurface(
      padding: EdgeInsets.all(gap),
      child: MediaVolumeStorageBars(
        volumes: overview.volumeBars,
        resourceTotalSizeKnown: accounting.resourceTotalSizeKnown,
        remoteLibraries: overview.remoteLibraries,
        unavailableLibraries: overview.unavailableLibraries,
        onRetry: onRetryStorage,
        resourceTotalSizeUnknownCount: accounting.resourceTotalSizeUnknownCount,
      ),
    );
    final checks = TonalSurface(
      padding: EdgeInsets.all(gap),
      child: _CheckOverview(
        overview: overview,
        format: format,
        checking: checking,
        checkError: checkError,
        onCheck: onCheck,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        if (constraints.maxWidth >= 960 && scale <= 1.5) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: storage),
              SizedBox(width: gap),
              Expanded(child: checks),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            storage,
            SizedBox(height: gap),
            checks,
          ],
        );
      },
    );
  }
}

class _CheckOverview extends StatelessWidget {
  const _CheckOverview({
    required this.overview,
    required this.format,
    required this.checking,
    required this.checkError,
    required this.onCheck,
  });

  final MediaAnalysisOverview overview;
  final NumberFormat format;
  final bool checking;
  final String? checkError;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = M3ETheme.of(context);
    final scheme = theme.colorScheme;
    final lastCheckedAt = overview.lastCheckedAt;
    final lastCheckedLabel = lastCheckedAt == null
        ? l10n.mediaLastCheckedNever
        : l10n.mediaLastChecked(
            DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag())
                .add_Hm()
                .format(DateTime.fromMillisecondsSinceEpoch(lastCheckedAt)),
          );
    final findings = <(String, int)>[
      (
        l10n.mediaFindingUnchecked,
        overview.findingCount(ReconciliationFindingKind.unchecked),
      ),
      (
        l10n.mediaFindingMissing,
        overview.findingCount(ReconciliationFindingKind.missingResource),
      ),
      (
        l10n.mediaFindingChanged,
        overview.findingCount(ReconciliationFindingKind.observationChanged),
      ),
      (
        l10n.mediaFindingInaccessible,
        overview.findingCount(ReconciliationFindingKind.inaccessible),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSectionHeader(title: Text(l10n.mediaReconciliationSection)),
        SizedBox(height: theme.spacing.sm),
        Text(
          lastCheckedLabel,
          style: theme.typeScale.bodyMedium.copyWith(color: scheme.onSurface),
        ),
        SizedBox(height: theme.spacing.xs),
        Text(
          l10n.mediaObservationCached,
          style: theme.typeScale.bodySmall.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        SizedBox(height: theme.spacing.md),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: M3EButton(
            onPressed: checking ? null : onCheck,
            label: Text(checking ? l10n.mediaChecking : l10n.mediaCheckAction),
          ),
        ),
        if (checkError != null) ...[
          SizedBox(height: theme.spacing.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              checkError!,
              style: theme.typeScale.bodyMedium.copyWith(color: scheme.error),
            ),
          ),
        ],
        SizedBox(height: theme.spacing.md),
        for (final finding in findings)
          Padding(
            padding: EdgeInsets.symmetric(vertical: theme.spacing.sm),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    finding.$1,
                    style: theme.typeScale.bodyMedium.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                SizedBox(width: theme.spacing.sm),
                Text(
                  format.format(finding.$2),
                  style: theme.typeScale.titleMedium.copyWith(
                    color: scheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        _AnalysisHelp(
          title: l10n.mediaCheckHelp,
          description: l10n.mediaObservationExplainer,
        ),
      ],
    );
  }
}

class _AnalysisHelp extends StatefulWidget {
  const _AnalysisHelp({required this.title, required this.description});

  final String title;
  final String description;

  @override
  State<_AnalysisHelp> createState() => _AnalysisHelpState();
}

class _AnalysisHelpState extends State<_AnalysisHelp> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = M3ETheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          expanded: _expanded,
          child: TextButton.icon(
            onPressed: () => setState(() => _expanded = !_expanded),
            icon: Icon(_expanded ? Symbols.expand_less : Symbols.expand_more),
            label: Text(widget.title),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.primary,
            ),
          ),
        ),
        if (_expanded)
          Padding(
            padding: EdgeInsets.only(top: theme.spacing.xs),
            child: Text(
              widget.description,
              style: theme.typeScale.bodySmall.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
