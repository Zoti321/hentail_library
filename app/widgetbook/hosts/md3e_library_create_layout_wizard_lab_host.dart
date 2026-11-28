import 'package:flutter/material.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library/catalog_layout_explainer.dart';
import 'package:hentai_library/features/library_admin/presentation/views/library/library_create_layout_wizard.dart';

/// Lab / Widgetbook：建库布局向导；不打开后续库表单。
class LibraryCreateLayoutWizardLabHost extends StatelessWidget {
  const LibraryCreateLayoutWizardLabHost({
    super.key,
    this.focus = CatalogLayoutFocus.comic,
  });

  final CatalogLayoutFocus focus;

  @override
  Widget build(BuildContext context) {
    return Center(child: LibraryCreateLayoutWizardDialog(focus: focus));
  }
}
