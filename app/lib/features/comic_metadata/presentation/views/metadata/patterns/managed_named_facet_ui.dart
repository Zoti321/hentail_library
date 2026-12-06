import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_metadata/domain/named_facet_management_repository.dart';
import 'package:hentai_library/features/comic_metadata/presentation/l10n/comic_metadata_l10n.dart';

/// MD3E management toolbar helpers over [ManagedNamedFacetKind].
abstract final class ManagedNamedFacetUi {
  static List<ExpressiveSegmentedSegment> capsuleSegments(
    AppLocalizations l10n,
  ) {
    return kManagedNamedFacetTabOrder
        .map(
          (ManagedNamedFacetKind kind) =>
              ExpressiveSegmentedSegment(label: l10n.metadataTabLabel(kind)),
        )
        .toList();
  }

  static int indexOf(ManagedNamedFacetKind kind) {
    return kManagedNamedFacetTabOrder.indexOf(kind);
  }

  static ManagedNamedFacetKind facetAt(int index) {
    return kManagedNamedFacetTabOrder[index.clamp(
      0,
      kManagedNamedFacetTabOrder.length - 1,
    )];
  }

  static String countLabel(
    AppLocalizations l10n,
    ManagedNamedFacetKind kind,
    int count,
  ) {
    return l10n.managedNamedFacetCountLabel(kind, count);
  }
}
