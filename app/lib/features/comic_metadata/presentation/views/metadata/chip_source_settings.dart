import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/features/comic_metadata/domain/chip_catalog.dart';
import 'package:eromi/features/comic_metadata/presentation/providers/chip_presenters.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';

Future<void> showChipSourceSettings(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _SourceSettings());

class _SourceSettings extends ConsumerStatefulWidget {
  const _SourceSettings();
  @override
  ConsumerState<_SourceSettings> createState() => _SourceSettingsState();
}

class _SourceSettingsState extends ConsumerState<_SourceSettings> {
  late final settings = ref.read(chipSourceSettingsProvider);
  late final data = settings.load();
  final source = TextEditingController();
  final field = TextEditingController();
  int target = -1;
  String policy = 'Append';
  bool allowCreate = false;
  bool saving = false;
  int revision = 0;

  @override
  void dispose() {
    source.dispose();
    field.dispose();
    super.dispose();
  }

  void load(Map<String, dynamic> rule) {
    source.text = rule['source'] as String;
    field.text = rule['field'] as String;
    final dest = rule['target'];
    setState(() {
      revision++;
      target = dest is Map<String, dynamic>
          ? dest['Catalog'] as int
          : dest == 'Author'
          ? 0
          : -1;
      policy = rule['policy'] as String;
      allowCreate = rule['allow_create'] == true;
    });
  }

  Future<void> save() async {
    if (saving || source.text.trim().isEmpty || field.text.trim().isEmpty) {
      return;
    }
    setState(() => saving = true);
    try {
      await settings.save({
        'source': source.text.trim(),
        'field': field.text.trim(),
        'target': target == -1
            ? 'Ignore'
            : target == 0
            ? 'Author'
            : {'Catalog': target},
        'policy': policy,
        'allow_create': target >= 0 && policy != 'Block' && allowCreate,
      });
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        showErrorSnackbar(context, context.l10n.commonSaveFailedToast);
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return FutureBuilder(
      future: data,
      builder: (context, snapshot) {
        final loaded = snapshot.data;
        final items = loaded?.$1 ?? const <ChipCatalog>[];
        final rules = loaded?.$2 ?? const <Map<String, dynamic>>[];
        final targets = {
          -1: l.chipSourceIgnore,
          0: l.comicDetailAuthors,
          for (final c in items) c.id: c.name,
        };
        final policies = {
          'Block': l.chipSourceDeny,
          'Fill': l.chipSourceFill,
          'Append': l.chipSourceAppend,
          'Replace': l.chipSourceReplace,
        };
        return AlertDialog(
          title: Text(l.chipSourceSettings),
          content: SizedBox(
            width: 520,
            child: loaded == null
                ? snapshot.hasError
                      ? Text(l.shellLoadFailed)
                      : const LinearProgressIndicator()
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l.chipSourceHint),
                        if (rules.isNotEmpty)
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final r in rules)
                                ActionChip(
                                  label: Text('${r['source']} · ${r['field']}'),
                                  onPressed: () => load(r),
                                ),
                            ],
                          ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: source,
                          decoration: InputDecoration(
                            labelText: l.chipSourceName,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: field,
                          decoration: InputDecoration(
                            labelText: l.chipSourceField,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                          key: ValueKey(('target', revision)),
                          initialValue: target,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: l.chipSourceTarget,
                          ),
                          items: [
                            for (final entry in targets.entries)
                              DropdownMenuItem(
                                value: entry.key,
                                child: Text(entry.value),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => target = value ?? -1),
                        ),
                        if (target >= 0) ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            key: ValueKey(('policy', revision)),
                            initialValue: policy,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: l.chipSourcePolicy,
                            ),
                            items: [
                              for (final entry in policies.entries)
                                DropdownMenuItem(
                                  value: entry.key,
                                  child: Text(entry.value),
                                ),
                            ],
                            onChanged: (value) =>
                                setState(() => policy = value ?? 'Append'),
                          ),
                          if (policy != 'Block')
                            SwitchListTile(
                              title: Text(l.chipSourceCreate),
                              value: allowCreate,
                              onChanged: (v) => setState(() => allowCreate = v),
                            ),
                        ],
                      ],
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(context),
              child: Text(l.commonCancel),
            ),
            FilledButton(
              onPressed:
                  loaded != null &&
                      !saving &&
                      source.text.trim().isNotEmpty &&
                      field.text.trim().isNotEmpty
                  ? save
                  : null,
              child: Text(l.commonSave),
            ),
          ],
        );
      },
    );
  }
}
