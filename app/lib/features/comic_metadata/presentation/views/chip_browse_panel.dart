import 'package:eromi/features/comic_metadata/domain/chip_browse.dart';
import 'package:eromi/features/comic_metadata/domain/chip_catalog.dart';
import 'package:eromi/features/comic_metadata/presentation/providers/chip_presenters.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ChipBrowsePanel extends ConsumerWidget {
  const ChipBrowsePanel({
    super.key,
    required this.value,
    required this.onChanged,
    required this.fallback,
  });
  final ChipBrowse value;
  final ValueChanged<ChipBrowse> onChanged;
  final Widget fallback;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dictionary = ref.watch(chipDictionaryProvider);
    if (dictionary.hasError) return fallback;
    if (dictionary.value case (final catalogs, final chips)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final c in catalogs)
            if (c.visible ||
                value.groupCatalogId == c.id ||
                value.filters.any((f) => f.catalogId == c.id))
              _CatalogFilter(
                key: ValueKey(c.id),
                catalog: c,
                chips: chips.where((chip) => chip.catalogId == c.id).toList(),
                value: value,
                onChanged: onChanged,
              ),
        ],
      );
    }
    return const LinearProgressIndicator();
  }
}

class _CatalogFilter extends StatefulWidget {
  const _CatalogFilter({
    super.key,
    required this.catalog,
    required this.chips,
    required this.value,
    required this.onChanged,
  });
  final ChipCatalog catalog;
  final List<MetadataChip> chips;
  final ChipBrowse value;
  final ValueChanged<ChipBrowse> onChanged;
  @override
  State<_CatalogFilter> createState() => _CatalogFilterState();
}

class _CatalogFilterState extends State<_CatalogFilter> {
  String search = '';
  ChipMode draft = ChipMode.any;
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final catalog = widget.catalog;
    final grouped = widget.value.groupCatalogId == catalog.id;
    final filters = widget.value.filters.where(
      (f) => f.catalogId == catalog.id,
    );
    final active =
        filters.where((filter) => filter.mode == draft).firstOrNull ??
        filters.firstOrNull;
    final ids = active?.ids ?? const <int>{};
    final mode = active?.mode ?? draft;
    final labels = {
      ChipMode.any: l.chipFilterAny,
      ChipMode.all: l.chipFilterAll,
      ChipMode.exclude: l.chipFilterExclude,
      ChipMode.unassigned: l.chipFilterUnassigned,
    };
    void change(ChipMode selection, Set<int> next) {
      setState(() => draft = selection);
      if (filters.length > 1 &&
          selection != mode &&
          filters.any((filter) => filter.mode == selection)) {
        return;
      }
      final condition = next.isEmpty && selection != ChipMode.unassigned
          ? null
          : ChipCondition(catalog.id, selection, next);
      if (filters.length < 2 || selection == ChipMode.unassigned) {
        widget.onChanged(widget.value.replace(catalog.id, condition));
        return;
      }
      widget.onChanged(
        ChipBrowse(
          groupCatalogId: widget.value.groupCatalogId,
          filters: [
            ...widget.value.filters.where((filter) => filter != active),
            ?condition,
          ],
        ),
      );
    }

    final matches = widget.chips
        .where(
          (chip) =>
              search.isEmpty ||
              chip.name.toLowerCase().contains(search) ||
              chip.aliases.any((a) => a.name.toLowerCase().contains(search)),
        )
        .toList();
    return ExpansionTile(
      title: Text(catalog.name, style: Theme.of(context).textTheme.bodyMedium),
      subtitle: filters.isEmpty && !grouped
          ? null
          : Text(
              [
                if (grouped) l.chipFilterGroup,
                for (final f in filters)
                  [
                    labels[f.mode],
                    for (final c in widget.chips)
                      if (f.ids.contains(c.id)) c.name,
                  ].join(' · '),
              ].join(' / '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
      childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(l.chipFilterGroup),
          value: grouped,
          onChanged: (v) => widget.onChanged(
            widget.value.groupBy(v == true ? catalog.id : null),
          ),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final e in labels.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: mode == e.key,
                onSelected: (v) =>
                    change(e.key, e.key == ChipMode.unassigned ? <int>{} : ids),
              ),
          ],
        ),
        if (mode != ChipMode.unassigned) ...[
          TextField(
            decoration: InputDecoration(
              hintText: l.chipFilterSearch,
              isDense: true,
            ),
            onChanged: (v) => setState(() => search = v.trim().toLowerCase()),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 230),
            child: ListView.builder(
              shrinkWrap: true,
              primary: false,
              itemCount: matches.length,
              itemBuilder: (context, index) {
                final chip = matches[index];
                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(chip.name),
                  value: ids.contains(chip.id),
                  onChanged: (selected) => change(mode, {
                    for (final id in ids)
                      if (id != chip.id) id,
                    if (selected == true) chip.id,
                  }),
                );
              },
            ),
          ),
        ],
        if (filters.isNotEmpty)
          TextButton(
            onPressed: () => change(ChipMode.any, {}),
            child: Text(l.chipFilterClear),
          ),
      ],
    );
  }
}
