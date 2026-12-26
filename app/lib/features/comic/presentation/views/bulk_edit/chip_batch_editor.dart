import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/comic/presentation/widgets/comic_language_quick_pick.dart';
import 'package:eromi/features/comic/presentation/l10n/comic_l10n.dart';
import 'package:eromi/features/comic_metadata/public/contracts.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:eromi/l10n/app_localizations.dart';

import 'chip_draft.dart';

class ChipBatchData {
  ChipBatchData({
    required this.baseline,
    required this.titles,
    required this.catalogs,
    required this.authors,
    required this.chips,
  });
  final ComicChipSelection baseline;
  final Map<String, String> titles;
  final List<ChipCatalog> catalogs;
  final Map<int, String> authors;
  final List<MetadataChip> chips;
  late final byId = {for (final chip in chips) chip.id: chip};
  late final byField = {for (final c in catalogs) ChipField.catalog(c.id): c};
  Map<ChipField, String> labels(AppLocalizations l) => {
    ChipField.authors: l.comicDetailAuthors,
    for (final e in byField.entries)
      if (e.value.visible)
        e.key: [
          e.value.icon,
          e.value.name,
        ].where((s) => s.isNotEmpty).join(' '),
    ChipField.rating: l.formAgeRestrictionLabel,
    ChipField.languages: l.formLanguagesLabel,
    ChipField.date: l.formPublishedDateLabel,
    ChipField.description: l.formComicDescriptionLabel,
  };
  String label(AppLocalizations l, ChipField f, Object v) => switch (f) {
    ChipField.authors => authors[v as int] ?? '#$v',
    ChipField.languages => l.comicLanguageLabel(v as String),
    ChipField.rating =>
      v == 'r18'
          ? 'R18'
          : v == 'safe'
          ? l.filterAgeAllAges
          : l.chipEditUnset,
    ChipField.date => DateTime.fromMillisecondsSinceEpoch(
      v as int,
    ).toIso8601String().substring(0, 10),
    ChipField.description => v.toString(),
    _ => byId[v as int]?.name ?? '#$v',
  };
}

typedef PreviewDrafts = Future<ComicChipPreview> Function(List<ComicChipDraft>);
typedef SaveDrafts = Future<void> Function(List<ComicChipDraft>, bool);

class ChipBatchEditor extends StatefulWidget {
  const ChipBatchEditor({
    super.key,
    required this.data,
    required this.preview,
    required this.save,
  });
  final ChipBatchData data;
  final PreviewDrafts preview;
  final SaveDrafts save;

  @override
  State<ChipBatchEditor> createState() => _ChipBatchEditorState();
}

enum _Action { replace, clear, revert }

class _ChipBatchEditorState extends State<ChipBatchEditor> {
  ChipBatchData get data => widget.data;
  late final draft = ChipDraft(data.baseline);
  ChipField field = ChipField.authors;
  Object? expanded;
  String query = '';
  bool saving = false;
  int get total => data.baseline.comics.length;
  bool get single => data.byField[field]?.singleSelect ?? false;
  AppLocalizations get l => context.l10n;
  Map<ChipField, String> get fields => data.labels(l);
  String label(Object value) => data.label(l, field, value);
  List<int> get choices => field == ChipField.authors
      ? data.authors.keys.toList()
      : [
          for (final chip in data.chips)
            if (chip.catalogId == field.id) chip.id,
        ];
  late final searchIndex = buildNamePinyinIndex([
    ...data.authors.values,
    for (final c in data.chips) ...[c.name, ...c.aliases.map((a) => a.name)],
  ]);

  void select(ChipField f) => setState(() {
    field = f;
    expanded = null;
    query = '';
  });

  Future<void> submit({bool previewOnly = false}) async {
    if (saving || draft.affected == 0) return;
    setState(() => saving = true);
    try {
      final changes = draft.changes;
      final preview = await widget.preview(changes);
      if (!mounted) return;
      final confirm = previewOnly || preview.requiresConfirmation;
      if (confirm) {
        final approved = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l.chipEditPreview),
            content: SizedBox(
              width: 560,
              child: ListView(
                shrinkWrap: true,
                children: [
                  Text(l.chipEditLockNotice),
                  for (final diff in preview.changes) ...[
                    const Divider(),
                    Text(
                      data.titles[diff.before.comicId] ?? diff.before.comicId,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final entry in fields.entries)
                      if (_delta(entry.key, diff) case final String change)
                        Text('${entry.value}  $change'),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l.commonCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l.commonSave),
              ),
            ],
          ),
        );
        if (approved != true || !mounted) return;
      }
      await widget.save(changes, confirm);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) showErrorSnackbar(context, l.commonSaveFailedToast);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String? _delta(ChipField f, ComicChipDiff diff) {
    final before = f.read(diff.before), after = f.read(diff.after);
    final add = after.difference(before), remove = before.difference(after);
    if (add.isEmpty && remove.isEmpty) return null;
    String format(Object v) => data.label(l, f, v);
    if (f.id < 0 || data.byField[f]?.singleSelect == true) {
      String show(Set<Object> s) =>
          s.isEmpty ? l.chipEditUnset : s.map(format).join(', ');
      return '${show(before)} → ${show(after)}';
    }
    return [
      for (final v in add) '+ ${format(v)}',
      for (final v in remove) '− ${format(v)}',
    ].join('  ');
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (saving ||
        event is! KeyDownEvent ||
        !HardwareKeyboard.instance.isControlPressed ||
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<EditableText>() !=
            null) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyZ) {
      setState(draft.undo);
    } else if (event.logicalKey == LogicalKeyboardKey.keyY) {
      setState(draft.redo);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final count = draft.affected;
    final nav = [
      for (final e in fields.entries)
        if (wide)
          ListTile(
            selected: e.key == field,
            selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
            title: Text(e.value),
            trailing: draft.changed(e.key)
                ? const Icon(Icons.edit_outlined)
                : null,
            onTap: () => select(e.key),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ChoiceChip(
              label: Text(e.value),
              selected: e.key == field,
              onSelected: (_) => select(e.key),
              avatar: draft.changed(e.key)
                  ? const Icon(Icons.edit_outlined)
                  : null,
            ),
          ),
    ];
    final body = Focus(
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.bulkEditMetadataTitle(total)),
          actions: [
            AppIconButton(
              icon: const Icon(Icons.undo),
              tooltip: l.chipEditUndo,
              onPressed: draft.canUndo ? () => setState(draft.undo) : null,
            ),
            AppIconButton(
              icon: const Icon(Icons.redo),
              tooltip: l.chipEditRedo,
              onPressed: draft.canRedo ? () => setState(draft.redo) : null,
            ),
            const SizedBox(width: 12),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (count > 0)
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final entry in fields.entries)
                      if (draft.changed(entry.key))
                        for (final value
                            in entry.key.id < 0 ||
                                    data.byField[entry.key]?.singleSelect ==
                                        true
                                ? <Object?>[null]
                                : draft.changedValues(entry.key))
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Center(
                              child: InputChip(
                                label: Text(
                                  value == null
                                      ? entry.value
                                      : '${entry.value} · ${data.label(l, entry.key, value)}',
                                ),
                                onDeleted: () => setState(
                                  () => draft.revert(entry.key, value: value),
                                ),
                              ),
                            ),
                          ),
                  ],
                ),
              ),
            if (!wide)
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: nav,
                ),
              ),
            Expanded(
              child: Row(
                children: [
                  if (wide) ...[
                    SizedBox(width: 210, child: ListView(children: nav)),
                    const VerticalDivider(width: 1),
                  ],
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  fields[field]!,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                              PopupMenuButton<_Action>(
                                onSelected: _action,
                                itemBuilder: (_) => [
                                  if (field.id >= 0)
                                    PopupMenuItem(
                                      value: _Action.replace,
                                      child: Text(l.chipEditReplace),
                                    ),
                                  if (field != ChipField.rating)
                                    PopupMenuItem(
                                      value: _Action.clear,
                                      child: Text(l.chipEditClear),
                                    ),
                                  PopupMenuItem(
                                    value: _Action.revert,
                                    child: Text(l.chipEditRevert),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Expanded(
                            child: Builder(
                              builder: field.id >= 0 ? _options : _scalar,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l.chipEditTotal(count, total - count)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: count == 0
                          ? null
                          : () => submit(previewOnly: true),
                      child: Text(l.chipEditPreview),
                    ),
                    FilledButton(
                      onPressed: count == 0 ? null : submit,
                      child: Text(l.commonSave),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !saving,
      child: AbsorbPointer(
        absorbing: saving,
        child: wide
            ? Dialog(
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 1120,
                    maxHeight: 820,
                  ),
                  child: body,
                ),
              )
            : body,
      ),
    );
  }

  Widget _options(BuildContext context) => Column(
    children: [
      TextField(
        key: ValueKey(field),
        decoration: InputDecoration(
          hintText: l.chipEditSearch,
          prefixIcon: const Icon(Icons.search),
        ),
        onChanged: (v) => setState(() => query = v.trim()),
      ),
      if (single)
        ListTile(
          title: Text(l.chipEditUnset),
          trailing: Text('${draft.count(field, null)}/$total'),
          onTap: () => setState(() => draft.replace(field, {})),
        ),
      Expanded(
        child: FutureBuilder(
          future: searchIndex,
          builder: (context, snapshot) {
            final index = snapshot.data;
            final filtered = choices
                .where(
                  (id) =>
                      query.isEmpty ||
                      index?.matches(label(id), query) == true ||
                      field.id > 0 &&
                          (data.byId[id]?.aliases.any(
                                (a) => index?.matches(a.name, query) == true,
                              ) ??
                              false),
                )
                .toList();
            return ListView.builder(
              key: ValueKey(field),
              itemCount: filtered.length,
              itemBuilder: (_, i) => _option(filtered[i]),
            );
          },
        ),
      ),
    ],
  );

  Widget _option(int id) {
    final n = draft.count(field, id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(label(id), style: Theme.of(context).textTheme.titleSmall),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  onPressed: () =>
                      setState(() => expanded = expanded == id ? null : id),
                  child: Text('$n/$total'),
                ),
                if (n == total)
                  Text(l.chipEditAlready)
                else
                  TextButton(
                    onPressed: () => setState(
                      () => draft.toggle(field, id, true, single: single),
                    ),
                    child: Text(
                      single
                          ? l.chipEditSet
                          : n == 0
                          ? l.chipEditAddAll
                          : l.chipEditFill(total - n),
                    ),
                  ),
                if (n > 0)
                  TextButton(
                    onPressed: () =>
                        setState(() => draft.toggle(field, id, false)),
                    child: Text(l.commonRemove),
                  ),
              ],
            ),
          ],
        ),
        if (expanded == id)
          for (final c in data.baseline.comics)
            CheckboxListTile(
              title: Text(data.titles[c.comicId] ?? c.comicId),
              value: draft.values(c, field).contains(id),
              onChanged: (v) => setState(
                () => draft.toggle(
                  field,
                  id,
                  v == true,
                  comic: c.comicId,
                  single: single,
                ),
              ),
            ),
      ],
    );
  }

  Future<void> _action(_Action action) async {
    if (action == _Action.revert) {
      setState(() => draft.revert(field));
      return;
    }
    if (action == _Action.clear) {
      setState(() => draft.replace(field, {}));
      return;
    }
    final chosen = <int>{};
    final items = choices;
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text(l.chipEditReplace),
          content: SizedBox(
            width: 440,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: items.length,
              itemBuilder: (_, i) {
                final id = items[i];
                return CheckboxListTile(
                  title: Text(label(id)),
                  value: chosen.contains(id),
                  onChanged: (v) => refresh(() {
                    if (single) chosen.clear();
                    if (v == true) {
                      chosen.add(id);
                    } else {
                      chosen.remove(id);
                    }
                  }),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.commonCancel),
            ),
            FilledButton(
              onPressed: chosen.isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              child: Text(l.commonConfirm),
            ),
          ],
        ),
      ),
    );
    if (mounted && approved == true) {
      setState(() => draft.replace(field, chosen));
    }
  }

  Widget _scalar(BuildContext context) {
    final values = {
      for (final c in data.baseline.comics) ...draft.values(c, field),
    };
    final common = values.length == 1 && draft.count(field, null) == 0
        ? values.single
        : null;
    return ListView(
      children: [
        if (field == ChipField.languages)
          ComicLanguageQuickPick(
            selected: common == null ? [] : [common as String],
            onCanonicalToggled: (v) =>
                setState(() => draft.replace(field, {if (v != common) v})),
          ),
        if (field == ChipField.date || field == ChipField.description)
          OutlinedButton(
            onPressed: () => _setScalar(common),
            child: Text(l.chipEditSet),
          ),
        for (final v in [
          if (field == ChipField.rating) ...<Object>{
            'safe',
            'r18',
            ...values,
          } else
            ...values,
          if (field != ChipField.rating) null,
        ])
          ListTile(
            title: Text(
              v == null ? l.chipEditUnset : label(v),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Text('${draft.count(field, v)}/$total'),
            onTap: field == ChipField.rating && v != 'unknown' && v != null
                ? () => setState(() => draft.replace(field, {v}))
                : null,
          ),
      ],
    );
  }

  Future<void> _setScalar(Object? common) async {
    if (field == ChipField.date) {
      final date = await showDatePicker(
        context: context,
        firstDate: DateTime(1970),
        lastDate: DateTime(9999),
        initialDate: common is int && common >= 0
            ? DateTime.fromMillisecondsSinceEpoch(common)
            : DateTime.now(),
      );
      if (mounted && date != null) {
        setState(() => draft.replace(field, {date.millisecondsSinceEpoch}));
      }
    } else {
      var value = common?.toString() ?? '';
      final text = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l.formComicDescriptionLabel),
          content: TextFormField(
            initialValue: value,
            maxLines: 5,
            onChanged: (v) => value = v,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, value.trim()),
              child: Text(l.commonConfirm),
            ),
          ],
        ),
      );
      if (mounted && text != null) {
        setState(() => draft.replace(field, {if (text.isNotEmpty) text}));
      }
    }
  }
}
