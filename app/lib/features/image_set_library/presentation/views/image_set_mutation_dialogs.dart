import 'package:flutter/material.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';

Future<bool> confirmDeleteImageSetImagesOnDisk(
  BuildContext context, {
  required int count,
}) {
  final AppLocalizations l10n = context.l10n;
  return showConfirmDialog(
    context,
    title: l10n.imageSetMutationDeleteOnDiskTitle,
    content: Text(l10n.imageSetMutationDeleteOnDiskBody(count)),
    confirmLabel: l10n.imageSetMutationDeleteOnDiskConfirm,
    destructive: true,
  );
}
