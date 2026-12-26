import 'package:eromi/features/comic_metadata/domain/chip_catalog.dart';
import 'package:eromi/features/comic_metadata/presentation/providers/comic_metadata_repository_providers.dart';
import 'package:eromi/features/comic_metadata/presentation/providers/chip_presenters.dart';
export 'package:eromi/features/comic_metadata/presentation/providers/chip_presenters.dart'
    show ownerChipsProvider, OwnerChipData;
import 'package:eromi/shared/presentation/providers/app_navigator_provider.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'metadata/chip_management_dialogs.dart';

/// Stable IDs are used for both navigation and filtering, including duplicate names.
class OwnerChipRows extends ConsumerStatefulWidget {
  const OwnerChipRows({
    super.key,
    required this.kind,
    required this.ownerId,
    this.libraryId,
    this.fallback = const SizedBox.shrink(),
  });
  final String kind;
  final String ownerId;
  final String? libraryId;
  final Widget fallback;
  @override
  ConsumerState<OwnerChipRows> createState() => _OwnerChipRowsState();
}

class _OwnerChipRowsState extends ConsumerState<OwnerChipRows> {
  final expanded = <int>{};
  Future<void> actions(MetadataChip chip) async {
    final l = context.l10n;
    final copy = await chipDialog<bool>(
      context,
      chip.name,
      content: (_, finish) => [
        ListTile(
          leading: const Icon(Icons.copy),
          title: Text(MaterialLocalizations.of(context).copyButtonLabel),
          onTap: () => finish(true),
        ),
        if (widget.libraryId != null || widget.kind == 'Comic')
          ListTile(
            leading: const Icon(Icons.filter_alt_outlined),
            title: Text(l.libraryFilterSection),
            onTap: () => finish(false),
          ),
      ],
    );
    if (copy == null || !mounted) return;
    try {
      if (copy) {
        await Clipboard.setData(ClipboardData(text: chip.name));
        return;
      }
      final library =
          widget.libraryId ??
          await ref.read(chipLibraryProvider)(widget.ownerId);
      if (!mounted) return;
      await ref.read(applyChipBrowseFilterProvider)(
        libraryId: library,
        catalogId: chip.catalogId,
        chipId: chip.id,
        imageSet: widget.kind == 'ImageSet' || widget.kind == 'Artwork',
      );
      if (mounted) ref.read(appNavigatorProvider).goLibrary(library);
    } catch (error) {
      if (mounted) showErrorSnackbar(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref
        .watch(ownerChipsProvider((kind: widget.kind, id: widget.ownerId)))
        .asData
        ?.value;
    if (data == null) return widget.fallback;
    final groups = <int, List<MetadataChip>>{};
    final lookup = {for (final c in data.chips) c.id: c};
    for (final id in data.counts.keys) {
      final c = lookup[id];
      if (c != null) groups.putIfAbsent(c.catalogId, () => []).add(c);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final category in data.catalogs)
          if (category.visible && groups.containsKey(category.id))
            _OwnerChipGroup(
              category,
              groups[category.id]!,
              data.counts,
              actions: actions,
              showCounts: widget.kind == 'Author',
              open: expanded.contains(category.id),
              onToggle: () => _toggle(category.id),
            ),
      ],
    );
  }

  void _toggle(int categoryId) => setState(() {
    if (!expanded.add(categoryId)) expanded.remove(categoryId);
  });
}

class _OwnerChipGroup extends ConsumerWidget {
  const _OwnerChipGroup(
    this.category,
    this.chips,
    this.counts, {
    required this.actions,
    required this.showCounts,
    required this.open,
    required this.onToggle,
  });
  final ChipCatalog category;
  final List<MetadataChip> chips;
  final Map<int, int> counts;
  final ValueChanged<MetadataChip> actions;
  final bool showCounts;
  final bool open;
  final VoidCallback onToggle;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final value = int.tryParse(category.color.replaceFirst('#', ''), radix: 16);
    final color = value == null
        ? Theme.of(context).colorScheme.primary
        : Color(0xff000000 | value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (category.icon.isNotEmpty)
                Text(category.icon)
              else
                Icon(Icons.label_outline, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  category.name,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final chip in chips.take(open ? chips.length : 8))
                GestureDetector(
                  onSecondaryTap: () => actions(chip),
                  onLongPress: () => actions(chip),
                  child: ActionChip(
                    backgroundColor: color.withValues(alpha: 0.1),
                    label: Text(
                      showCounts
                          ? '${chip.name} ${counts[chip.id]}'
                          : chip.name,
                    ),
                    onPressed: () => ref
                        .read(appNavigatorProvider)
                        .pushMetadata(tab: 'chip-${chip.id}'),
                  ),
                ),
              if (chips.length > 8)
                TextButton(
                  onPressed: onToggle,
                  child: Text(
                    open
                        ? l.imageSetFacetLess
                        : l.imageSetFacetMore(chips.length - 8),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
