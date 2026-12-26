import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/comic_metadata/domain/chip_catalog.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

typedef ChipJson = Map<String, dynamic>;
typedef ChipDecisions = ({List<ChipJson> descriptions, List<ChipJson> singles});

Future<T?> chipDialog<T>(
  BuildContext context,
  String title, {
  required List<Widget> Function(StateSetter update, ValueChanged<T> finish)
  content,
  T? Function()? submit,
  String? submitLabel,
}) => LabDialogPresenter.showBasic<T>(
  context,
  dialog: StatefulBuilder(
    builder: (ctx, update) {
      final l = ctx.l10n;
      void finish(T result) => Navigator.of(ctx).pop(result);
      final value = submit?.call();
      return M3EDialog(
        title: title,
        content: Material(
          type: MaterialType.transparency,
          child: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: content(update, finish),
              ),
            ),
          ),
        ),
        actions: [
          M3EButton(
            style: M3EButtonStyle.text,
            onPressed: () => Navigator.of(ctx).pop(),
            label: Text(l.commonCancel),
          ),
          if (submit != null)
            M3EButton(
              style: M3EButtonStyle.filled,
              onPressed: value == null ? null : () => finish(value),
              label: Text(submitLabel ?? l.commonSave),
            ),
        ],
      );
    },
  ),
);

List<ChipJson> _rows(ChipJson data, String key) =>
    (data[key] as List<dynamic>? ?? const []).cast<ChipJson>();

Future<ChipDecisions?> confirmChipChange(
  BuildContext context,
  ChipJson preview,
  Map<int, MetadataChip> chips,
  Map<int, ChipCatalog> catalogs, {
  bool deleting = false,
  String? subject,
}) {
  final l = context.l10n;
  final descriptions = _rows(preview, 'description_conflicts');
  final singles = _rows(preview, 'single_conflicts');
  final moves = _rows(preview, 'identity_changes');
  final text = <int, String>{};
  final kept = <int, int>{};
  String label(int id) {
    final c = chips[id];
    return c == null ? '#$id' : '${catalogs[c.catalogId]?.name} / ${c.name}';
  }

  return chipDialog<ChipDecisions>(
    context,
    l.chipPreview,
    content: (update, finish) => [
      if (subject != null)
        Text(subject, style: Theme.of(context).textTheme.titleMedium),
      if (deleting) Text(l.chipDeleteNotice),
      if (preview.containsKey('identity_changes')) ...[
        Text('${l.metadataTabTags} · ${moves.length}'),
        Text(
          '${l.chipComics} · ${(preview['affected_comic_ids'] as List<dynamic>).length}    ${l.chipArtworks} · ${(preview['affected_artwork_ids'] as List<dynamic>).length}',
        ),
        for (final move in moves.take(20))
          Text(
            [
              label(move['old_id'] as int),
              if (move['new_id'] != null)
                move['new_id'] == move['old_id']
                    ? catalogs[move['target_catalog_id'] as int]!.name
                    : label(move['new_id'] as int),
            ].join(' → '),
          ),
        if (moves.length > 20) Text('+ ${moves.length - 20}'),
      ],
      for (final (i, c) in descriptions.indexed) ...[
        const Divider(),
        Text('${l.chipPickDescription} · ${label(c['source_id'] as int)}'),
        for (final desc in [
          c['source_description'] as String,
          c['target_description'] as String,
        ])
          ListTile(
            title: Text(desc),
            selected: text[i] == desc,
            leading: Icon(
              text[i] == desc
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
            ),
            onTap: () => update(() => text[i] = desc),
          ),
      ],
      for (final (i, c) in singles.indexed) ...[
        const Divider(),
        Text(
          '${l.chipKeep} · ${c['owner_kind'] == 'Comic' ? l.chipComics : l.chipArtworks} ${c['owner_id']}',
        ),
        for (final id in (c['chip_ids'] as List<dynamic>).cast<int>())
          ListTile(
            title: Text(label(id)),
            selected: kept[i] == id,
            leading: Icon(
              kept[i] == id
                  ? Icons.radio_button_checked
                  : Icons.radio_button_off,
            ),
            onTap: () => update(() => kept[i] = id),
          ),
      ],
    ],
    submitLabel: l.commonConfirm,
    submit: () =>
        text.length != descriptions.length || kept.length != singles.length
        ? null
        : (
            descriptions: [
              for (final (i, c) in descriptions.indexed)
                {
                  'source_id': c['source_id'],
                  'target_id': c['target_id'],
                  'description': text[i],
                },
            ],
            singles: [
              for (final (i, c) in singles.indexed)
                {
                  'owner_kind': c['owner_kind'],
                  'owner_id': c['owner_id'],
                  'catalog_id': c['catalog_id'],
                  'keep_chip_id': kept[i],
                },
            ],
          ),
  );
}

class _CatalogInput extends StatelessWidget {
  const _CatalogInput(
    this.label,
    this.initial,
    this.onChanged, {
    this.lines = 1,
  });
  final String label;
  final String initial;
  final ValueChanged<String> onChanged;
  final int lines;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextFormField(
      initialValue: initial,
      maxLines: lines,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}

Future<ChipCatalog?> editCatalogDialog(BuildContext context, ChipCatalog? old) {
  final l = context.l10n;
  var name = old?.name ?? '', icon = old?.icon ?? '', color = old?.color ?? '';
  var visible = old?.visible ?? true, single = old?.singleSelect ?? false;
  return chipDialog<ChipCatalog>(
    context,
    old == null ? l.chipNewCatalog : l.chipEditCategory,
    content: (update, finish) => [
      _CatalogInput(
        l.metadataNameLabel,
        name,
        (v) => update(() => name = v.trim()),
      ),
      if (old != null) ...[
        _CatalogInput(l.chipIcon, icon, (v) => update(() => icon = v.trim())),
        _CatalogInput(
          l.chipColor,
          color,
          (v) => update(() => color = v.trim()),
        ),
        SwitchListTile(
          title: Text(l.chipSingle),
          value: single,
          onChanged: (v) => update(() => single = v),
        ),
        SwitchListTile(
          title: Text(l.chipVisible),
          value: visible,
          onChanged: (v) => update(() => visible = v),
        ),
      ],
    ],
    submit: () =>
        name.isEmpty ||
            icon.characters.length > 1 ||
            color.isNotEmpty && !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)
        ? null
        : ChipCatalog(
            id: old?.id ?? 0,
            name: name,
            icon: icon,
            color: color,
            semantic: old?.semantic,
            visible: visible,
            singleSelect: single,
            sortOrder: old?.sortOrder ?? 0,
          ),
  );
}

typedef ChipFields = ({
  String name,
  String description,
  List<ChipAlias> aliases,
});
Future<ChipFields?> editChipDialog(BuildContext context, MetadataChip? old) {
  final l = context.l10n;
  var name = old?.name ?? '',
      description = old?.description ?? '',
      aliases = old?.aliases.map((a) => a.name).join('\n') ?? '';
  return chipDialog<ChipFields>(
    context,
    old == null ? l.metadataAddTag : l.chipEdit,
    content: (update, finish) => [
      _CatalogInput(
        l.metadataNameLabel,
        name,
        (v) => update(() => name = v.trim()),
      ),
      _CatalogInput(
        l.catalogAliases,
        aliases,
        (v) => update(() => aliases = v),
        lines: 3,
      ),
      _CatalogInput(
        l.catalogDescription,
        description,
        (v) => update(() => description = v),
        lines: 3,
      ),
    ],
    submit: () => name.isEmpty
        ? null
        : (
            name: name,
            description: description.trim(),
            aliases: aliases
                .split('\n')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toSet()
                .map(ChipAlias.new)
                .toList(),
          ),
  );
}
