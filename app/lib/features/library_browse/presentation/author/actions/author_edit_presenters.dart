import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/library_browse/presentation/author/views/author_edit/author_edit_form.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';

/// 打开 Author 编辑：[showAdaptiveFormDialog]（窄全屏，宽基础弹窗）。
Future<void> showAuthorEditDialog({
  required BuildContext context,
  required AuthorDetail detail,
}) {
  final GlobalKey<AuthorEditFormState> formKey =
      GlobalKey<AuthorEditFormState>();
  final l10n = context.l10n;

  return showAdaptiveFormDialog<void>(
    context,
    title: l10n.authorDetailEditTitle,
    form: AuthorEditForm(key: formKey, detail: detail),
    confirmLabel: l10n.commonSave,
    dismissLabel: l10n.commonCancel,
    onConfirm: () {
      final AuthorEditFormState? state = formKey.currentState;
      if (state != null) {
        unawaited(state.save());
      }
    },
    basicMaxWidth: MetadataEditFormMetrics.seriesMaxWidth,
  );
}
