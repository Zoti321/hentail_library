import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library/catalog_layout_explainer.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Returns `true` when the user continues into the create form.
Future<bool> showLibraryCreateLayoutWizard({
  required BuildContext context,
  required CatalogLayoutFocus focus,
}) async {
  final bool? continued = await LabDialogPresenter.showBasic<bool>(
    context,
    barrierDismissible: false,
    dialog: LibraryCreateLayoutWizardDialog(focus: focus),
  );
  return continued ?? false;
}

class LibraryCreateLayoutWizardDialog extends StatelessWidget {
  const LibraryCreateLayoutWizardDialog({super.key, required this.focus});

  final CatalogLayoutFocus focus;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.7;

    return M3EDialog(
      title: l10n.libraryCreateLayoutWizardTitle,
      content: SizedBox(
        width: double.infinity,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SingleChildScrollView(
            child: CatalogLayoutExplainer(focus: focus),
          ),
        ),
      ),
      bottomDivider: true,
      actions: <Widget>[
        DialogActionBar(
          onCancel: () => Navigator.of(context).pop(false),
          onConfirm: () => Navigator.of(context).pop(true),
          cancelLabel: l10n.commonCancel,
          confirmLabel: l10n.libraryCreateLayoutWizardContinue,
        ),
      ],
    );
  }
}
