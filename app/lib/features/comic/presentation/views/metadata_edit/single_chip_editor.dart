import 'package:eromi/design-system/design_system.dart' show AppIconButton;
import 'package:eromi/features/comic/presentation/view_models/single_chip_session.dart';
import 'package:eromi/features/comic/domain/smart_facet_match.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/comic_metadata/public/ui/owner_chip_rows.dart';
import 'package:eromi/features/comic/presentation/view_models/comic_metadata_smart_facet_providers.dart';
import 'package:eromi/features/comic_metadata/public/contracts.dart';
import 'package:eromi/shared/presentation/providers/app_navigator_provider.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';

export 'package:eromi/features/comic/presentation/view_models/single_chip_session.dart';

class SingleChipEditor extends ConsumerStatefulWidget {
  const SingleChipEditor({
    super.key,
    required this.session,
    required this.scope,
  });
  final SingleChipSession session;
  final ComicMetadataSmartFacetScope scope;
  @override
  ConsumerState<SingleChipEditor> createState() => _SingleChipEditorState();
}

class _SingleChipEditorState extends ConsumerState<SingleChipEditor> {
  SingleChipSession get session => widget.session;
  bool busy = false;
  Future<void> _run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        showErrorSnackbar(context, context.l10n.commonSaveFailedToast);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _newCatalog() async {
    final l = context.l10n;
    var name = '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.chipEditNew),
        content: TextField(autofocus: true, onChanged: (v) => name = v.trim()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name),
            child: Text(l.commonAdd),
          ),
        ],
      ),
    );
    if (result == null || result.isEmpty || !mounted) return;
    final created = await session.repository.createCatalog(result);
    session.catalogs = [...session.catalogs, created];
  }

  Future<void> _pick(ChipCatalog catalog) async {
    Future<MetadataChip> create(String name) async {
      final chip = await session.repository.createChip(catalog.id, name);
      session.chips[chip.id] = chip;
      return chip;
    }

    final picked = await showDialog<Set<int>>(
      context: context,
      builder: (_) => Consumer(
        builder: (context, ref, child) {
          final provider = switch (catalog.semantic) {
            'Character' => charactersSmartForComicMetadataFormProvider(
              widget.scope,
            ),
            'Parody' => parodiesSmartForComicMetadataFormProvider(widget.scope),
            'Tag' => tagsSmartForComicMetadataFormProvider(widget.scope),
            _ => null,
          };
          final smart = provider == null
              ? <String>{}
              : {
                  for (final candidate
                      in ref.watch(provider).asData?.value ??
                          const <SmartFacetMatchCandidate>[])
                    if (candidate.smartMatched) candidate.name,
                };
          return MetadataChipPicker(
            catalog: catalog,
            chips: session.chips.values,
            smart: smart,
            create: create,
          );
        },
      ),
    );
    if (picked == null) return;
    session.update(catalog.id, {
      if (!catalog.singleSelect) ...session.selected(catalog.id),
      ...picked,
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return FutureBuilder(
      future: session.ready,
      builder: (context, result) {
        if (result.hasError) return Text(l.chipEditUnavailable);
        if (result.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        return AbsorbPointer(
          absorbing: busy,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final c in session.catalogs)
                if (c.visible) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            alignment: Alignment.centerLeft,
                          ),
                          icon: const Icon(Icons.add),
                          onPressed: () => _run(() => _pick(c)),
                          label: Text(
                            [
                              c.icon,
                              c.name,
                            ].where((s) => s.isNotEmpty).join(' '),
                          ),
                        ),
                      ),
                      if (session.locks[c.id] ??
                              session.initial(c.id)?.locked ??
                              false
                          case final locked)
                        AppIconButton(
                          icon: Icon(locked ? Icons.lock : Icons.lock_open),
                          tooltip: locked
                              ? context.l10n.chipEditUnlock
                              : context.l10n.chipEditLock,
                          onPressed: () => _run(() async {
                            await session.repository.setLock(
                              session.id,
                              c.id,
                              !locked,
                            );
                            session.locks[c.id] = !locked;
                          }),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final id in session.selected(c.id))
                        InputChip(
                          label: Text(session.chips[id]?.name ?? '#$id'),
                          onDeleted: () => setState(
                            () => session.update(
                              c.id,
                              session
                                  .selected(c.id)
                                  .where((value) => value != id)
                                  .toSet(),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              Wrap(
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: Text(l.chipEditNew),
                    onPressed: () => _run(_newCatalog),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.tune),
                    label: Text(l.chipEditManage),
                    onPressed: () => ref
                        .read(appNavigatorProvider)
                        .pushMetadata(tab: 'tags'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
