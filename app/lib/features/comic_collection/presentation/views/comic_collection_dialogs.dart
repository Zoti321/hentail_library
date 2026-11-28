import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_collection/domain/comic_user_collection.dart';
import 'package:hentai_library/features/comic_collection/presentation/providers/comic_collection_providers.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

Future<String?> showComicCollectionNameDialog({
  required BuildContext context,
  required String title,
  required String fieldLabel,
  String initialName = '',
  bool requireNonEmptyName = false,
}) async {
  return LabDialogPresenter.showBasic<String>(
    context,
    dialog: _ComicCollectionNameDialog(
      title: title,
      fieldLabel: fieldLabel,
      initialName: initialName,
      requireNonEmptyName: requireNonEmptyName,
    ),
  );
}

class _ComicCollectionNameDialog extends StatefulWidget {
  const _ComicCollectionNameDialog({
    required this.title,
    required this.fieldLabel,
    required this.initialName,
    required this.requireNonEmptyName,
  });

  final String title;
  final String fieldLabel;
  final String initialName;
  final bool requireNonEmptyName;

  @override
  State<_ComicCollectionNameDialog> createState() =>
      _ComicCollectionNameDialogState();
}

class _ComicCollectionNameDialogState
    extends State<_ComicCollectionNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final String value = _controller.text.trim();
    if (widget.requireNonEmptyName && value.isEmpty) {
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final bool confirmEnabled =
        !widget.requireNonEmptyName || _controller.text.trim().isNotEmpty;

    return M3EDialog(
      title: widget.title,
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.fieldLabel),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
      bottomDivider: true,
      actions: <Widget>[
        DialogActionBar(
          onCancel: () => Navigator.of(context).pop(),
          onConfirm: _submit,
          confirmEnabled: confirmEnabled,
          cancelLabel: l10n.commonCancel,
          confirmLabel: l10n.commonSave,
        ),
      ],
    );
  }
}

Future<bool> showComicCollectionDeleteConfirmDialog({
  required BuildContext context,
  required String collectionName,
}) async {
  final AppLocalizations l10n = context.l10n;
  return showConfirmDialog(
    context,
    title: l10n.comicCollectionDeleteTitle,
    content: Text(l10n.comicCollectionDeleteBody(collectionName)),
    confirmLabel: l10n.commonDelete,
    destructive: true,
  );
}

Future<ComicUserCollection?> showComicCollectionPickDialog({
  required BuildContext context,
  required List<ComicUserCollection> collections,
}) {
  final AppLocalizations l10n = context.l10n;
  if (collections.isEmpty) {
    return Future<ComicUserCollection?>.value(null);
  }
  return LabDialogPresenter.showBasic<ComicUserCollection>(
    context,
    dialog: M3EDialog(
      title: l10n.comicCollectionPickTitle,
      content: SizedBox(
        width: double.maxFinite,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: collections.length,
          itemBuilder: (BuildContext context, int index) {
            final ComicUserCollection collection = collections[index];
            return ListTile(
              title: Text(collection.name),
              subtitle: Text(
                l10n.comicCollectionMemberCount(collection.memberCount),
              ),
              onTap: () => Navigator.of(context).pop(collection),
            );
          },
        ),
      ),
      actions: <Widget>[
        Align(
          alignment: Alignment.centerRight,
          child: M3EButton(
            onPressed: () => Navigator.of(context).pop(),
            style: M3EButtonStyle.text,
            label: Text(l10n.commonCancel),
          ),
        ),
      ],
    ),
  );
}

Future<void> openAddComicsToComicCollectionFlow({
  required BuildContext context,
  required WidgetRef ref,
  required String libraryId,
  required List<String> comicIds,
}) async {
  if (comicIds.isEmpty) {
    return;
  }
  final AppLocalizations l10n = context.l10n;
  final List<ComicUserCollection> collections = await ref.read(
    comicCollectionsForLibraryProvider(libraryId).future,
  );
  if (!context.mounted) {
    return;
  }
  if (collections.isEmpty) {
    await LabDialogPresenter.showBasic<void>(
      context,
      dialog: M3EDialog(
        title: l10n.comicCollectionPickTitle,
        content: Text(l10n.comicCollectionLibraryEmpty),
        actions: <Widget>[
          M3EButton(
            onPressed: () => Navigator.of(context).pop(),
            style: M3EButtonStyle.text,
            label: Text(l10n.commonClose),
          ),
        ],
      ),
    );
    return;
  }
  final ComicUserCollection? picked = await showComicCollectionPickDialog(
    context: context,
    collections: collections,
  );
  if (picked == null || !context.mounted) {
    return;
  }
  await ref.read(comicCollectionAddMembersCommandProvider)(
    libraryId,
    picked.collectionId,
    comicIds,
  );
}
