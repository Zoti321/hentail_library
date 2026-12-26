import 'dart:convert';

import 'package:eromi/features/comic_metadata/presentation/providers/chip_presenters.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<bool> showChipExchange(
  BuildContext context,
  WidgetRef ref,
  int? catalogId,
) async {
  final strings = context.l10n;
  final repo = ref.read(chipExchangeProvider);
  final importing = await showDialog<bool>(
    context: context,
    builder: (dialog) => SimpleDialog(
      children: [
        ListTile(
          leading: const Icon(Icons.file_open_outlined),
          title: Text(strings.metadataImportTagDictionaryMenuLabel),
          onTap: () => Navigator.pop(dialog, true),
        ),
        ListTile(
          leading: const Icon(Icons.save_alt),
          title: Text(strings.settingsMetadataBackupExportLabel),
          subtitle: const Text('eromi-chips.json'),
          onTap: () => Navigator.pop(dialog, false),
        ),
      ],
    ),
  );
  if (importing == null || !context.mounted) return false;
  try {
    if (importing) {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: true,
      );
      if (result == null) return false;
      final bytes = result.files.single.bytes;
      if (bytes == null) {
        throw FormatException(strings.metadataImportTagDictionaryInvalidFile);
      }
      await repo.importDictionary(utf8.decode(bytes), catalogId);
      return true;
    }
    final bytes = utf8.encode(await repo.exportDictionary());
    await FilePicker.saveFile(
      fileName: 'eromi-chips.json',
      bytes: bytes,
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
  } on Object catch (error) {
    if (context.mounted) showErrorSnackbar(context, error.toString());
  }
  return false;
}
