import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/comic_metadata/domain/chip_catalog.dart';
import 'package:eromi/features/comic_metadata/domain/managed_named_facet_kind.dart';
import 'package:eromi/features/comic_metadata/presentation/providers/chip_presenters.dart';
import 'package:eromi/shared/presentation/providers/app_navigator_provider.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/layout/app_shell_navigation.dart';
import 'package:eromi/shared/ui/navigation/pop_or_go_home.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';

import 'metadata_header.dart';

import 'package:eromi/shared/domain/library/library_age_restriction_filter.dart';
import 'package:eromi/shared/presentation/providers/catalog_state_providers.dart';

import 'chip_management_dialogs.dart';
import 'chip_exchange.dart';
import 'chip_source_settings.dart';
import 'patterns/management_catalog_toolbar.dart';
import 'patterns/management_facet_search_bar.dart';

class ChipManagement extends ConsumerStatefulWidget {
  const ChipManagement({super.key, this.tab});
  final String? tab;

  @override
  ConsumerState<ChipManagement> createState() => _ChipManagementState();
}

class _ChipManagementState extends ConsumerState<ChipManagement> {
  final search = TextEditingController();
  final selected = <int>{};
  Map<int, ChipCatalog> catalogs = {};
  Map<int, MetadataChip> chips = {};
  bool loading = true, busy = false, unused = false, byUsage = false;
  Object? failure;
  int? category;

  @override
  void initState() {
    super.initState();
    unawaited(load(initial: true));
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool initial = false}) async {
    try {
      final data = await ref.read(chipManagementActionsProvider).load();
      if (!mounted) return;
      setState(() {
        catalogs = {for (final c in data.$1) c.id: c};
        chips = {for (final c in data.$2) c.id: c};
        failure = null;
        loading = false;
        selected.clear();
        if (initial) {
          final tab = widget.tab ?? '';
          final semantic = switch (tab) {
            'characters' => 'Character',
            'parodies' => 'Parody',
            'tags' => 'Tag',
            _ => null,
          };
          category = tab.startsWith('catalog-')
              ? int.tryParse(tab.substring(8))
              : semantic == null
              ? null
              : catalogs.values
                    .where((c) => c.semantic == semantic)
                    .firstOrNull
                    ?.id;
        }
        if (!catalogs.containsKey(category)) category = null;
      });
      if (initial && widget.tab?.startsWith('chip-') == true) {
        final chip = chips[int.tryParse(widget.tab!.substring(5))];
        if (chip != null) await run(() => details(chip));
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          failure = error;
          loading = false;
        });
      }
    }
  }

  List<MetadataChip> get matches {
    final q = search.text.trim().toLowerCase();
    final items = chips.values
        .where(
          (c) =>
              (category == null || c.catalogId == category) &&
              (!unused || c.usageCount == 0) &&
              (q.isEmpty ||
                  c.name.toLowerCase().contains(q) ||
                  c.aliases.any(
                    (alias) => alias.name.toLowerCase().contains(q),
                  )),
        )
        .toList();
    items.sort((a, b) {
      if (byUsage && a.usageCount != b.usageCount) {
        return b.usageCount.compareTo(a.usageCount);
      }
      return a.name.compareTo(b.name);
    });
    return items;
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
    } catch (error) {
      if (mounted) showErrorSnackbar(context, error);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<int?> pickCatalog({int? exclude}) => chipDialog<int>(
    context,
    context.l10n.chipChooseCategory,
    content: (_, finish) => [
      for (final c in catalogs.values)
        if (c.id != exclude)
          ListTile(
            title: Text(c.name),
            leading: _CatalogBadge(c),
            onTap: () => finish(c.id),
          ),
    ],
  );

  Future<void> manage() async {
    final l = context.l10n;
    final values = catalogs.values.toList();
    final action = await chipDialog<(String, int)>(
      context,
      l.chipCatalogs,
      content: (_, finish) => [
        ListTile(
          title: Text(l.chipSourceSettings),
          leading: const Icon(Icons.cloud_outlined),
          onTap: () => finish(('sources', 0)),
        ),
        ListTile(
          title: Text(l.chipNewCatalog),
          leading: const Icon(Icons.add),
          onTap: () => finish(('new', 0)),
        ),
        for (final (i, c) in values.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(c.name),
            leading: _CatalogBadge(c),
            onTap: () => finish(('edit', i)),
            trailing: PopupMenuButton<String>(
              onSelected: (s) => finish((s, i)),
              itemBuilder: (_) => [
                if (i > 0)
                  PopupMenuItem(value: 'up', child: Text(l.chipMoveUp)),
                if (i < values.length - 1)
                  PopupMenuItem(value: 'down', child: Text(l.chipMoveDown)),
                PopupMenuItem(value: 'edit', child: Text(l.chipEditCategory)),
                if (c.semantic == null) ...[
                  PopupMenuItem(
                    value: 'merge',
                    child: Text(l.chipMergeCatalog),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(l.chipDeleteCatalog),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
    if (!mounted || action == null) return;
    final (key, i) = action;
    if (key == 'sources') return showChipSourceSettings(context);
    if (key == 'new') {
      final draft = await editCatalogDialog(context, null);
      if (draft == null || !mounted) return;
      category =
          (await ref
                  .read(chipManagementActionsProvider)
                  .createCatalog(draft.name))
              .id;
    } else {
      final c = values[i];
      switch (key) {
        case 'edit':
          final draft = await editCatalogDialog(context, c);
          if (draft == null || !mounted) return;
          final conflicts = await ref
              .read(chipManagementActionsProvider)
              .previewCatalog(draft);
          if (!mounted) return;
          if (conflicts.isEmpty) {
            await ref.read(chipManagementActionsProvider).updateCatalog(draft);
          } else {
            final answer = await confirmChipChange(
              context,
              {'single_conflicts': conflicts},
              chips,
              catalogs,
              subject: c.name,
            );
            if (answer == null || !mounted) return;
            await ref
                .read(chipManagementActionsProvider)
                .updateCatalog(draft, singles: answer.singles);
          }
        case 'delete':
          return change(
            {
              'DeleteCatalog': {'catalog_id': c.id},
            },
            deleting: true,
            subject: c.name,
          );
        case 'merge':
          final target = await pickCatalog(exclude: c.id);
          if (target == null || !mounted) return;
          return change({
            'MergeCatalog': {'source_id': c.id, 'target_id': target},
          }, subject: '${c.name} → ${catalogs[target]!.name}');
        case 'up':
        case 'down':
          values.insert(i + (key == 'up' ? -1 : 1), values.removeAt(i));
          await ref
              .read(chipManagementActionsProvider)
              .reorderCatalogs(values.map((c) => c.id).toList());
      }
    }
    if (mounted) await load();
  }

  Future<void> change(
    ChipJson request, {
    bool deleting = false,
    String? subject,
  }) async {
    final preview = await ref
        .read(chipManagementActionsProvider)
        .previewOperation(request);
    if (!mounted) return;
    final answer = await confirmChipChange(
      context,
      preview,
      chips,
      catalogs,
      deleting: deleting,
      subject: subject,
    );
    if (!mounted || answer == null) return;
    await ref
        .read(chipManagementActionsProvider)
        .applyOperation(
          request,
          confirmed: true,
          descriptions: answer.descriptions,
          singles: answer.singles,
        );
    if (mounted) await load();
  }

  Future<void> move(List<int> ids) async {
    final target = await pickCatalog(
      exclude: ids.length == 1 ? chips[ids.single]!.catalogId : null,
    );
    if (!mounted || target == null) return;
    final moving = ids.where((id) => chips[id]!.catalogId != target).toList();
    if (moving.isNotEmpty) {
      await change({
        'Move': {'chip_ids': moving, 'target_catalog_id': target},
      }, subject: catalogs[target]?.name);
    }
  }

  Future<void> merge(List<int> ids) async {
    final cat = chips[ids.first]!.catalogId;
    final candidates = ids.length > 1
        ? ids
        : chips.values
              .where((c) => c.catalogId == cat && c.id != ids.first)
              .map((c) => c.id);
    final l = context.l10n;
    final target = await chipDialog<int>(
      context,
      l.chipPickTarget,
      content: (_, finish) => [
        if (candidates.isEmpty) Text(l.chipNoResults),
        for (final id in candidates)
          ListTile(title: Text(chips[id]!.name), onTap: () => finish(id)),
      ],
    );
    if (!mounted || target == null) return;
    await change({
      'Merge': {
        'source_ids': ids.where((id) => id != target).toList(),
        'target_id': target,
      },
    });
  }

  Future<void> edit([MetadataChip? c]) async {
    final catalog = c?.catalogId ?? category ?? await pickCatalog();
    if (!mounted || catalog == null) return;
    final draft = await editChipDialog(context, c);
    if (!mounted || draft == null) return;
    final match = chips.values
        .where(
          (other) =>
              other.catalogId == catalog &&
              other.name == draft.name &&
              other.id != c?.id,
        )
        .firstOrNull;
    if (c == null) {
      if (match != null) return details(match);
      await ref
          .read(chipManagementActionsProvider)
          .createChip(
            catalog,
            draft.name,
            description: draft.description,
            aliases: draft.aliases,
          );
    } else if (match != null) {
      return change({
        'Merge': {
          'source_ids': [c.id],
          'target_id': match.id,
        },
      });
    } else {
      await ref
          .read(chipManagementActionsProvider)
          .updateChip(
            c.id,
            draft.name,
            description: draft.description,
            aliases: draft.aliases,
          );
    }
    if (mounted) await load();
  }

  Future<void> details(MetadataChip c) async {
    final l = context.l10n;
    final nav = ref.read(appNavigatorProvider);
    final show =
        ref.read(libraryComicAgeRestrictionStateProvider) !=
        LibraryAgeRestrictionFilter.allAges;
    final resources = await ref
        .read(chipManagementActionsProvider)
        .chipResources(c.id, showR18: show);
    if (!mounted) return;
    final choice = await chipDialog<Object>(
      context,
      c.name,
      content: (_, finish) => [
        Text(
          catalogs[c.catalogId]!.name,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        if (c.aliases.isNotEmpty)
          Text(c.aliases.map((a) => a.name).join(' · ')),
        if (c.description.isNotEmpty) Text(c.description),
        Wrap(
          children: [
            TextButton(
              onPressed: () => finish('edit'),
              child: Text(l.chipEdit),
            ),
            TextButton(
              onPressed: () => finish('move'),
              child: Text(l.chipMove),
            ),
            TextButton(
              onPressed: () => finish('merge'),
              child: Text(l.metadataMerge),
            ),
            TextButton(
              onPressed: () => finish('delete'),
              child: Text(l.metadataDelete),
            ),
          ],
        ),
        for (final artwork in [false, true]) ...[
          Text(
            '${artwork ? l.chipArtworks : l.chipComics} · ${resources.where((r) => (r.imageSetId != null) == artwork).length}',
          ),
          for (final r in resources)
            if ((r.imageSetId != null) == artwork)
              ListTile(
                title: Text(r.title.isEmpty ? r.id : r.title),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => finish(r),
              ),
        ],
      ],
    );
    if (!mounted) return;
    switch (choice) {
      case 'edit':
        return edit(c);
      case 'move':
        return move([c.id]);
      case 'merge':
        return merge([c.id]);
      case 'delete':
        return change({
          'DeleteChips': {
            'chip_ids': [c.id],
          },
        }, deleting: true);
      case ChipResource r:
        if (r.imageSetId == null) {
          nav.pushComicDetail(r.id);
        } else {
          nav.pushImageSetArtworkDetail(
            libraryId: r.libraryId,
            imageSetId: r.imageSetId!,
            artworkId: r.id,
          );
        }
    }
  }

  void _changeFacet(ManagedNamedFacetKind kind) {
    if (kind == ManagedNamedFacetKind.author) {
      ref.read(appNavigatorProvider).replaceMetadataTab('authors');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final items = matches;
    final h = PageLayoutSpec.of(context).horizontalInset;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
            run(edit),
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () =>
            run(edit),
      },
      child: Focus(
        autofocus: true,
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: h),
            child: Column(
              children: [
                MetadataHeader(
                  onOpenNavigation: appShellPageNavigationOpener(context),
                  onBack: () => popOrGoHome(context),
                ),
                ManagementCatalogToolbar(
                  facet: ManagedNamedFacetKind.tag,
                  compact: true,
                  facetCount: items.length,
                  onFacetChanged: _changeFacet,
                ),
                const SizedBox(height: 12),
                ManagementFacetSearchBar(
                  controller: search,
                  hintText: l.chipSearch,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text(l.chipAllCatalogs),
                        selected: category == null,
                        onSelected: (_) => setState(() => category = null),
                      ),
                      for (final c in catalogs.values)
                        ChoiceChip(
                          label: Text(c.name),
                          avatar: _CatalogBadge(c),
                          selected: category == c.id,
                          onSelected: (_) => setState(() => category = c.id),
                        ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    FilterChip(
                      label: Text(l.chipUnused),
                      selected: unused,
                      onSelected: (v) => setState(() => unused = v),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: l.chipCatalogs,
                      icon: const Icon(Icons.category_outlined),
                      onPressed: busy ? null : () => run(manage),
                    ),
                    IconButton(
                      tooltip: l.metadataImportTagDictionaryMenuLabel,
                      icon: const Icon(Icons.import_export),
                      onPressed: busy
                          ? null
                          : () => run(() async {
                              if (await showChipExchange(
                                    context,
                                    ref,
                                    category,
                                  ) &&
                                  mounted) {
                                await load();
                              }
                            }),
                    ),
                    IconButton(
                      tooltip: l.metadataAddTag,
                      icon: const Icon(Icons.add),
                      onPressed: busy ? null : () => run(edit),
                    ),
                    IconButton(
                      tooltip: byUsage ? l.metadataNameLabel : l.chipUsage,
                      icon: Icon(byUsage ? Icons.sort_by_alpha : Icons.sort),
                      onPressed: () => setState(() => byUsage = !byUsage),
                    ),
                  ],
                ),
                if (selected.isNotEmpty)
                  Row(
                    children: [
                      IconButton(
                        tooltip: l.commonCancel,
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(selected.clear),
                      ),
                      Text('${selected.length}'),
                      const Spacer(),
                      IconButton(
                        tooltip: l.chipMove,
                        icon: const Icon(Icons.drive_file_move_outline),
                        onPressed: () => run(() => move(selected.toList())),
                      ),
                      IconButton(
                        tooltip: l.metadataMerge,
                        icon: const Icon(Icons.merge),
                        onPressed:
                            selected
                                    .map((id) => chips[id]!.catalogId)
                                    .toSet()
                                    .length ==
                                1
                            ? () => run(() => merge(selected.toList()))
                            : null,
                      ),
                      IconButton(
                        tooltip: l.metadataDelete,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => run(
                          () => change({
                            'DeleteChips': {'chip_ids': selected.toList()},
                          }, deleting: true),
                        ),
                      ),
                    ],
                  ),
                Expanded(
                  child: loading
                      ? const Center(child: CircularProgressIndicator())
                      : failure != null
                      ? Center(
                          child: TextButton(
                            onPressed: () => load(initial: true),
                            child: Text(l.commonRetry),
                          ),
                        )
                      : items.isEmpty
                      ? Center(child: Text(l.chipNoResults))
                      : ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final c = items[i];
                            final cat = catalogs[c.catalogId];
                            void toggle() => setState(() {
                              if (!selected.add(c.id)) selected.remove(c.id);
                            });
                            return ListTile(
                              leading: Checkbox(
                                value: selected.contains(c.id),
                                onChanged: (_) => toggle(),
                              ),
                              title: Text(c.name),
                              subtitle: Text(
                                [
                                  if (cat != null) cat.name,
                                  ...c.aliases.map((a) => a.name),
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Text('${c.usageCount}'),
                              onLongPress: toggle,
                              onTap: selected.isNotEmpty
                                  ? toggle
                                  : () => run(() => details(c)),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CatalogBadge extends StatelessWidget {
  const _CatalogBadge(this.catalog);
  final ChipCatalog catalog;
  @override
  Widget build(BuildContext context) {
    final value = int.tryParse(catalog.color.replaceFirst('#', ''), radix: 16);
    final color = value == null ? null : Color(0xff000000 | value);
    if (!catalog.visible) {
      return const Icon(Icons.visibility_off_outlined, size: 16);
    }
    return CircleAvatar(
      backgroundColor: color,
      child: catalog.icon.isEmpty
          ? null
          : Text(catalog.icon, style: const TextStyle(fontSize: 12)),
    );
  }
}
