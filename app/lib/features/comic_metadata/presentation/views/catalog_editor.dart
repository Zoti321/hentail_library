import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:eromi/design-system/design_system.dart'
    show showSuccessSnackbar;
import 'package:eromi/features/comic_metadata/domain/catalog_repository.dart';
import 'package:eromi/features/comic_metadata/presentation/providers/chip_presenters.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CatalogEditorButton extends ConsumerWidget {
  const CatalogEditorButton({
    super.key,
    required this.id,
    required this.series,
  });
  final String id;
  final bool series;
  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final target = (id: id, series: series);
    try {
      final (profile, cover, save) = await ref.read(loadCatalogEditorProvider)(
        target,
      );
      if (!context.mounted) return;
      final saved = await showDialog<bool>(
        context: context,
        builder: (_) =>
            _Editor(save: save, target: target, profile: profile, cover: cover),
      );
      if (context.mounted && saved == true) {
        showSuccessSnackbar(context, context.l10n.commonSavedToast);
      }
    } catch (_) {
      if (context.mounted) showErrorSnackbar(context, context.l10n.catalogLoad);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton.icon(
    onPressed: () => _open(context, ref),
    icon: const Icon(Icons.edit_outlined),
    label: Text(context.l10n.catalogProfile),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.save,
    required this.target,
    required this.profile,
    required this.cover,
  });
  final Future<void> Function(CatalogData, Uint8List?) save;
  final CatalogTarget target;
  final CatalogData profile;
  final Uint8List? cover;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final _changes = <String, String>{};
  final _locks = <String, bool>{};
  late final _initialLocks = (widget.profile['locks']! as List<Object?>)
      .cast<String>()
      .toSet();
  late String _preference = widget.profile['preference']! as String;
  bool _create = false;
  bool _busy = false;
  String? _error;
  Uint8List? _replacement;
  String _initial(String field) {
    final value = widget.profile[field];
    switch (field) {
      case 'authors':
        return (value! as List<Object?>)
            .cast<CatalogData>()
            .map((credit) => [credit['name'], credit['role']].join(' | '))
            .join('\n');
      case 'tags':
        return (value! as CatalogData).keys.join('\n');
      case 'aliases':
        return (value! as List<Object?>).join('\n');
      case 'published_at':
        return value == null
            ? ''
            : DateTime.fromMillisecondsSinceEpoch(
                value as int,
                isUtc: true,
              ).toIso8601String().split('T').first;
      default:
        return value as String? ?? '';
    }
  }

  Object _parse(String field, String value) {
    final lines = value
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty);
    switch (field) {
      case 'aliases':
      case 'tags':
        return lines.toList();
      case 'authors':
        return lines.map((line) {
          final parts = line.split('|');
          return {
            'name': parts.first.trim(),
            'role': parts.skip(1).join('|').trim(),
          };
        }).toList();
      case 'published_at':
        if (value.isEmpty) return -1;
        final date = DateTime.parse('${value}T00:00:00Z');
        if (date.toIso8601String().split('T').first != value) {
          throw const FormatException();
        }
        return date.millisecondsSinceEpoch;
      default:
        return value;
    }
  }

  Future<void> _pick() async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (picked == null) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null || bytes.isEmpty) throw const FormatException();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 160);
      try {
        (await codec.getNextFrame()).image.dispose();
      } finally {
        codec.dispose();
      }
      if (mounted) {
        setState(() {
          _replacement = bytes;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.catalogInvalid);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final patch = <String, Object?>{
        for (final entry in _changes.entries)
          entry.key: _parse(entry.key, entry.value.trim()),
        if (_locks.isNotEmpty) 'locks': _locks,
        if (_preference != widget.profile['preference'])
          'preference': _preference,
        if (_create && _changes.containsKey('tags')) 'create_tags': true,
      };
      if (patch.isEmpty && _replacement == null) {
        Navigator.pop(context);
        return;
      }
      await widget.save(patch, _replacement);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = context.l10n.catalogError;
        });
      }
    }
  }

  bool _isLocked(String field) =>
      _locks[field] ?? _initialLocks.contains(field);
  void _toggleLock(String field) => setState(() {
    final locked = _isLocked(field);
    if (!locked == _initialLocks.contains(field)) {
      _locks.remove(field);
    } else {
      _locks[field] = !locked;
    }
  });
  void _change(String field, String value) {
    if (value == _initial(field)) {
      _changes.remove(field);
    } else {
      _changes[field] = value;
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.l10n;
    final preview = _replacement ?? widget.cover;
    return AlertDialog(
      scrollable: true,
      title: Text(labels.catalogProfile),
      content: SizedBox(
        width: 460,
        child: AbsorbPointer(
          absorbing: _busy,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _preference,
                decoration: InputDecoration(
                  labelText: labels.catalogPreference,
                ),
                items: [
                  for (final entry in {
                    'chinese': labels.catalogChinese,
                    'original': labels.catalogOriginal,
                    'display': labels.catalogDisplay,
                  }.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (value) => setState(() => _preference = value!),
              ),
              for (final (field, label, multiline) in [
                ('title', labels.catalogDisplay, false),
                ('original', labels.catalogOriginal, false),
                ('chinese', labels.catalogChinese, false),
                if (!widget.target.series)
                  ('volume', labels.catalogVolume, false),
                ('aliases', labels.catalogAliases, true),
                ('description', labels.catalogDescription, true),
                ('published_at', labels.catalogPublished, false),
                ('authors', labels.catalogAuthors, true),
                ('tags', labels.catalogTags, true),
              ])
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextFormField(
                    key: ValueKey(field),
                    initialValue: _initial(field),
                    minLines: multiline ? 2 : 1,
                    maxLines: multiline ? 6 : 1,
                    decoration: InputDecoration(
                      labelText: label,
                      suffixIcon: _CatalogLock(
                        locked: _isLocked(field),
                        onToggle: () => _toggleLock(field),
                      ),
                    ),
                    onChanged: (value) => _change(field, value),
                  ),
                ),
              CheckboxListTile(
                value: _create,
                title: Text(labels.catalogCreateTags),
                onChanged: (value) => setState(() => _create = value!),
              ),
              if (preview != null && preview.isNotEmpty)
                Image.memory(
                  preview,
                  height: 140,
                  cacheWidth: 280,
                  errorBuilder: (_, _, _) => Text(labels.catalogInvalid),
                ),
              Wrap(
                children: [
                  TextButton(
                    onPressed: _pick,
                    child: Text(labels.catalogCover),
                  ),
                  TextButton(
                    onPressed: preview == null || preview.isEmpty
                        ? null
                        : () => setState(
                            () => _replacement = widget.cover == null
                                ? null
                                : Uint8List(0),
                          ),
                    child: Text(labels.catalogRestore),
                  ),
                  _CatalogLock(
                    locked: _isLocked('cover'),
                    onToggle: () => _toggleLock('cover'),
                  ),
                ],
              ),
              if (_error case final String message)
                Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(labels.commonCancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(labels.commonSave),
        ),
      ],
    );
  }
}

class _CatalogLock extends StatelessWidget {
  const _CatalogLock({required this.locked, required this.onToggle});
  final bool locked;
  final VoidCallback onToggle;
  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: context.l10n.catalogLock,
      isSelected: locked,
      icon: Icon(locked ? Icons.lock : Icons.lock_open),
      onPressed: onToggle,
    );
  }
}
