import 'dart:async';

import 'package:eromi/features/comic_metadata/public/ui/chip_browse_panel.dart';
import 'package:eromi/features/comic_metadata/public/contracts.dart'
    show ChipBrowse;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/image_set_library/domain/image_set_catalog_query.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_browse_providers.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

part 'image_set_library_filter_fields.dart';
part 'image_set_library_filter_grouping_sort.dart';

const double _kSectionInset = 16;
const double _kSortIconSlotWidth = 20;
const double _kSortIconLabelGap = 8;
const double _kFilterFacetSearchHeight = 36;
const double _kFilterFacetSearchIconSize = 18;
const Duration _kFilterAccordionDuration = Duration(milliseconds: 200);
const Curve _kFilterAccordionCurve = Curves.easeOutCubic;

/// Adaptive filter/sort sheet for Image set browse (owner query; not Comic facade).
abstract final class ImageSetLibraryFilterSheet {
  ImageSetLibraryFilterSheet._();

  static Future<void> show(BuildContext context, {required String libraryId}) {
    final double viewportWidth = MediaQuery.sizeOf(context).width;
    final AppLocalizations l10n = context.l10n;
    final OverlayRouteScopeSnapshot scope = OverlayRouteScopeSnapshot.capture(
      context,
    );
    final M3EThemeData m3e = withAppFontFamily(M3ETheme.of(context));
    // Align sheet chrome title with comic library browse filter sheet.
    final String title = l10n.libraryFilterSortTooltip;
    final Widget body = OverlayRouteScope(
      scope: scope,
      child: M3ETheme(
        data: m3e,
        child: _ImageSetFilterSortBody(libraryId: libraryId),
      ),
    );

    if (libraryFilterSortPrefersBottomSheetForViewport(viewportWidth)) {
      return M3EBottomSheet.show<void>(
        context,
        useRootNavigator: true,
        expandToFullScreen: true,
        initialValue: M3EBottomSheetValue.fullScreen,
        fullScreenTitle: title,
        theme: m3e.bottomSheetTheme,
        builder: (BuildContext sheetContext) {
          return PrimaryScrollController.none(
            child: SingleChildScrollView(child: body),
          );
        },
      );
    }

    return M3ESideSheet.show<void>(
      context,
      title: title,
      width: libraryFilterSortSideSheetWidthForViewport(viewportWidth),
      detached: libraryFilterSortSideSheetDetachedForViewport(viewportWidth),
      theme: libraryFilterSortSideSheetTheme(m3e),
      scrollable: true,
      useRootNavigator: true,
      body: body,
    );
  }
}

class _ImageSetFilterSortBody extends ConsumerStatefulWidget {
  const _ImageSetFilterSortBody({required this.libraryId});

  final String libraryId;

  @override
  ConsumerState<_ImageSetFilterSortBody> createState() =>
      _ImageSetFilterSortBodyState();
}

class _ImageSetFilterSortBodyState
    extends ConsumerState<_ImageSetFilterSortBody> {
  late TextEditingController _authors;
  late TextEditingController _tags;
  late TextEditingController _parodies;
  late TextEditingController _characters;
  Timer? _facetDebounce;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _authors = TextEditingController();
    _tags = TextEditingController();
    _parodies = TextEditingController();
    _characters = TextEditingController();
    unawaited(_hydrate());
  }

  Future<void> _hydrate() async {
    final ImageSetBrowsePreferences loaded = await ref.read(
      imageSetBrowsePreferencesProvider(widget.libraryId).future,
    );
    if (!mounted) {
      return;
    }
    _syncFacetControllers(loaded);
    setState(() => _ready = true);
    // Drop legacy prefs whose controls were removed from UI.
    final bool dropUnassigned =
        loaded.authors.unassigned ||
        loaded.tags.unassigned ||
        loaded.parodies.unassigned ||
        loaded.characters.unassigned;
    final bool dropRequireImagesOff = !loaded.requireImages;
    if (dropUnassigned || dropRequireImagesOff) {
      unawaited(
        _replace(
          loaded.copyWith(
            authors: ImageSetFacetFilter(any: loaded.authors.any),
            tags: ImageSetFacetFilter(any: loaded.tags.any),
            parodies: ImageSetFacetFilter(any: loaded.parodies.any),
            characters: ImageSetFacetFilter(any: loaded.characters.any),
            requireImages: true,
          ),
        ),
      );
    }
  }

  void _syncFacetControllers(ImageSetBrowsePreferences prefs) {
    _authors.text = prefs.authors.any.join(', ');
    _tags.text = prefs.tags.any.join(', ');
    _parodies.text = prefs.parodies.any.join(', ');
    _characters.text = prefs.characters.any.join(', ');
  }

  @override
  void dispose() {
    _facetDebounce?.cancel();
    _authors.dispose();
    _tags.dispose();
    _parodies.dispose();
    _characters.dispose();
    super.dispose();
  }

  Set<String> _parseNames(String raw) => raw
      .split(RegExp(r'[,，]'))
      .map((String s) => s.trim())
      .where((String s) => s.isNotEmpty)
      .toSet();

  ImageSetBrowsePreferences _composeFacets(ImageSetBrowsePreferences base) =>
      base.copyWith(
        authors: ImageSetFacetFilter(any: _parseNames(_authors.text)),
        tags: ImageSetFacetFilter(any: _parseNames(_tags.text)),
        parodies: ImageSetFacetFilter(any: _parseNames(_parodies.text)),
        characters: ImageSetFacetFilter(any: _parseNames(_characters.text)),
        requireImages: true,
      );

  Future<void> _replace(ImageSetBrowsePreferences next) async {
    final ImageSetBrowsePreferencesNotifier prefs = ref.read(
      imageSetBrowsePreferencesProvider(widget.libraryId).notifier,
    );
    final ImageSetCatalogPageIndexNotifier pageIndex = ref.read(
      imageSetCatalogPageIndexProvider.notifier,
    );
    await prefs.replace(next);
    if (!mounted) {
      return;
    }
    pageIndex.setPage(widget.libraryId, 1);
  }

  Future<void> _replaceFromFacets(ImageSetBrowsePreferences base) async {
    await _replace(_composeFacets(base));
  }

  void _scheduleFacetCommit() {
    _facetDebounce?.cancel();
    _facetDebounce = Timer(
      const Duration(milliseconds: 300),
      _commitFacetsIfMounted,
    );
  }

  void _commitFacetsIfMounted() {
    if (!mounted) {
      return;
    }
    final ImageSetBrowsePreferences base = ref
        .read(imageSetBrowsePreferencesProvider(widget.libraryId))
        .requireValue;
    unawaited(_replaceFromFacets(base));
  }

  Future<void> _reset() async {
    _facetDebounce?.cancel();
    final ImageSetBrowsePreferencesNotifier prefs = ref.read(
      imageSetBrowsePreferencesProvider(widget.libraryId).notifier,
    );
    final ImageSetCatalogPageIndexNotifier pageIndex = ref.read(
      imageSetCatalogPageIndexProvider.notifier,
    );
    await prefs.reset();
    if (!mounted) {
      return;
    }
    pageIndex.setPage(widget.libraryId, 1);
    setState(() => _syncFacetControllers(ImageSetBrowsePreferences.defaults));
  }

  void _setSortField(ImageSetBrowsePreferences prefs, ImageSetSortField field) {
    final ImageSetSortOption existing = prefs.sort;
    final ImageSetSortOption next = existing.field == field
        ? existing.copyWith(descending: !existing.descending)
        : ImageSetSortOption(field: field, descending: false);
    unawaited(_replace(prefs.copyWith(sort: next)));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme cs = Theme.of(context).colorScheme;
    final AsyncValue<ImageSetBrowsePreferences> prefsAsync = ref.watch(
      imageSetBrowsePreferencesProvider(widget.libraryId),
    );

    if (!_ready || prefsAsync.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final ImageSetBrowsePreferences prefs =
        prefsAsync.asData?.value ?? ImageSetBrowsePreferences.defaults;
    final bool isDefault = prefs == ImageSetBrowsePreferences.defaults;

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        key: const ValueKey<String>('imageSetFilterSortBody'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _kSectionInset),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.libraryFilterSection,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
                AppIconButton(
                  key: const ValueKey<String>('imageSetFilterReset'),
                  icon: const Icon(Symbols.settings_backup_restore, size: 20),
                  tooltip: l10n.libraryResetAllFilters,
                  semanticLabel: l10n.libraryResetAllFilters,
                  onPressed: isDefault ? null : _reset,
                  variant: M3EIconButtonVariant.standard,
                  size: M3EIconButtonSize.sm,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _ImageSetFilterFields(
            chips: prefs.chips,
            onChips: (chips) => _replace(
              prefs.copyWith(
                chips: chips,
                grouping: chips.groupCatalogId == null
                    ? prefs.grouping
                    : ImageSetGrouping.none,
              ),
            ),
            authors: _authors,
            tags: _tags,
            parodies: _parodies,
            characters: _characters,
            onFacetTextChanged: _scheduleFacetCommit,
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.only(left: _kSectionInset),
            child: Text(
              l10n.libraryGroupSection,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          _ImageSetGroupingSection(
            grouping: prefs.chips.groupCatalogId == null
                ? prefs.grouping
                : null,
            onSelected: (ImageSetGrouping grouping) => unawaited(
              _replace(
                prefs.copyWith(
                  chips: prefs.chips.groupBy(null),
                  grouping: grouping,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.only(left: _kSectionInset),
            child: Text(
              l10n.librarySortSection,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final ImageSetSortField field in ImageSetSortField.values)
                _ImageSetSortRow(
                  field: field,
                  sort: prefs.sort,
                  onTap: () => _setSortField(prefs, field),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
