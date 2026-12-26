import 'package:flutter/material.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/comic_metadata/domain/chip_catalog.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';

class MetadataChipPicker extends StatefulWidget {
  const MetadataChipPicker({
    required this.catalog,
    super.key,
    required this.chips,
    required this.create,
    this.smart = const {},
  });
  final ChipCatalog catalog;
  final Iterable<MetadataChip> chips;
  final Future<MetadataChip> Function(String name) create;
  final Set<String> smart;
  @override
  State<MetadataChipPicker> createState() => _MetadataChipPickerState();
}

class _MetadataChipPickerState extends State<MetadataChipPicker> {
  String query = '';
  bool busy = false;
  String? error;
  late final choices = widget.chips
      .where((c) => c.catalogId == widget.catalog.id)
      .toList();
  late final index = buildNamePinyinIndex([
    for (final c in choices) ...[c.name, ...c.aliases.map((a) => a.name)],
  ]);

  Future<void> _paste() async {
    final names = query
        .split(RegExp(r'[,，、;；\n\r]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet();
    if (names.isEmpty || busy) return;
    if (widget.catalog.singleSelect && names.length > 1) {
      setState(() => error = context.l10n.chipEditOne);
      return;
    }
    setState(() => busy = true);
    final ids = <int>{};
    try {
      final l = context.l10n;
      final create = <String>[];
      for (final name in names) {
        final existing = choices.where((c) => c.name == name).firstOrNull;
        if (existing != null) {
          ids.add(existing.id);
          continue;
        }
        final aliases = choices
            .where((c) => c.aliases.any((a) => a.name == name))
            .toList();
        if (aliases.isNotEmpty) {
          if (!mounted) return;
          final result = await showDialog<int>(
            context: context,
            builder: (context) => SimpleDialog(
              title: Text(name),
              children: [
                for (final c in aliases)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, c.id),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Text(c.name), Text(l.chipEditAlias)],
                    ),
                  ),
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, 0),
                  child: Text(l.chipEditCreate),
                ),
              ],
            ),
          );
          if (result == null) return;
          if (result != 0) {
            ids.add(result);
            continue;
          }
        }
        create.add(name);
      }
      for (final name in create) {
        final chip = await widget.create(name);
        choices.add(chip);
        ids.add(chip.id);
      }
      if (mounted) Navigator.pop(context, ids);
    } catch (_) {
      if (mounted) setState(() => error = context.l10n.commonSaveFailedToast);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final smart = widget.smart;
    return AlertDialog(
      title: Text(widget.catalog.name),
      content: SizedBox(
        width: 480,
        height: 370,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              enabled: !busy,
              minLines: 1,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: l.chipEditSearch,
                hintText: l.chipEditPaste,
                errorText: error,
              ),
              onChanged: (v) => setState(() {
                query = v.trim();
                error = null;
              }),
            ),
            Expanded(
              child: FutureBuilder(
                future: index,
                builder: (context, snapshot) {
                  final matches = choices
                      .where(
                        (c) =>
                            query.isEmpty ||
                            snapshot.data?.matches(c.name, query) == true ||
                            c.aliases.any(
                              (a) =>
                                  snapshot.data?.matches(a.name, query) == true,
                            ),
                      )
                      .toList();
                  int rank(MetadataChip c) =>
                      c.aliases.any((a) => a.name == query)
                      ? 0
                      : smart.contains(c.name)
                      ? 1
                      : 2;
                  matches.sort((a, b) {
                    final byRank = rank(a).compareTo(rank(b));
                    return byRank != 0
                        ? byRank
                        : b.usageCount.compareTo(a.usageCount);
                  });
                  return ListView.builder(
                    itemCount: matches.length,
                    itemBuilder: (_, i) {
                      final c = matches[i];
                      return ListTile(
                        title: Text(c.name),
                        subtitle: c.aliases.isEmpty
                            ? null
                            : Text(c.aliases.map((a) => a.name).join(', ')),
                        leading: smart.contains(c.name)
                            ? const Icon(Icons.auto_awesome)
                            : null,
                        onTap: busy
                            ? null
                            : () => Navigator.pop(context, {c.id}),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          onPressed: busy || query.isEmpty ? null : _paste,
          child: Text(l.commonAdd),
        ),
      ],
    );
  }
}
