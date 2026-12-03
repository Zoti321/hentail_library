import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/application/edit_image_set_metadata_use_case.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_metadata_form.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_named_facet_kind.dart';
import 'package:hentai_library/features/image_set_library/presentation/providers/image_set_library_providers.dart';
import 'package:hentai_library/features/image_set_library/presentation/views/image_set_facet_multi_select_field.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/application/errors/error_message.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/patterns/metadata_edit/metadata_edit_actions.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Image set 元数据编辑表（名称、名称锁、Author；T/P/C 只读 rollup，见 ADR-0079 §14）。
class ImageSetMetadataEditSheet extends ConsumerStatefulWidget {
  const ImageSetMetadataEditSheet({
    super.key,
    required this.imageSet,
    required this.initialFacets,
    this.presentation = MetadataEditPresentation.embedded,
    this.onCancel,
    this.onSaved,
  });

  final ImageSet imageSet;
  final ImageSetFacets initialFacets;
  final MetadataEditPresentation presentation;
  final VoidCallback? onCancel;
  final ValueChanged<ImageSet>? onSaved;

  @override
  ConsumerState<ImageSetMetadataEditSheet> createState() =>
      _ImageSetMetadataEditSheetState();
}

class _ImageSetMetadataEditSheetState
    extends ConsumerState<ImageSetMetadataEditSheet>
    implements MetadataEditSaveActions {
  late ImageSetMetadataForm _draft;
  bool _saving = false;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _draft = ImageSetMetadataForm.from(
      imageSet: widget.imageSet,
      facets: widget.initialFacets,
    );
  }

  bool get _canSave {
    final ImageSetMetadataDraftDiff diff = widget.imageSet.metadataDiffAgainst(
      _draft,
      currentFacets: widget.initialFacets,
    );
    return switch (diff) {
      ImageSetMetadataDraftChanges() => true,
      ImageSetMetadataDraftInvalid() || ImageSetMetadataDraftUnchanged() =>
        false,
    };
  }

  @override
  Future<void> saveAndPop() => _save();

  void _handleCancel() {
    widget.onCancel?.call();
    if (widget.onCancel == null && Navigator.canPop(context)) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _save() async {
    if (_saving || !_canSave) {
      return;
    }
    setState(() => _saving = true);
    try {
      final ImageSetMetadataApplyResult result =
          await EditImageSetMetadataUseCase(
            updateName: ref.read(imageSetUpdateNameCommandProvider),
            setNameLocked: ref.read(imageSetSetNameLockedCommandProvider),
            updateFacets: ref.read(imageSetUpdateFacetsCommandProvider),
          ).applyMetadataForm(
            original: widget.imageSet,
            currentFacets: widget.initialFacets,
            form: _draft,
          );
      if (!mounted) {
        return;
      }
      switch (result) {
        case ImageSetMetadataApplyInvalid():
          return;
        case ImageSetMetadataApplySucceeded(
          :final persisted,
          :final nameLocked,
        ):
          if (!persisted) {
            return;
          }
          final ImageSetMetadataForm ready = _draft.normalized;
          final ImageSet updated = widget.imageSet.copyWith(
            name: ready.name,
            nameLocked: nameLocked,
          );
          if (widget.onSaved != null) {
            widget.onSaved!(updated);
          } else {
            Navigator.of(context).pop(updated);
          }
      }
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(appErrorMessage(error))));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _addAuthor(String name) {
    if (_draft.authors.contains(name)) {
      return;
    }
    setState(() {
      _draft = _draft.copyWith(
        authors: <String>[..._draft.authors, name]..sort(),
      );
    });
  }

  void _removeAuthor(String name) {
    setState(() {
      _draft = _draft.copyWith(
        authors: _draft.authors.where((String n) => n != name).toList(),
      );
    });
  }

  void _clearAuthors() {
    setState(() => _draft = _draft.copyWith(authors: <String>[]));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final WindowSizeClass sizeClass = windowSizeClassOf(context);
    final double gap = MetadataEditFormMetrics.sectionGap(sizeClass);

    return MetadataEditSurface(
      title: l10n.imageSetMetadataEditTitle,
      presentation: widget.presentation,
      saving: _saving,
      saveEnabled: _canSave,
      onCancel: _handleCancel,
      onSave: _save,
      body: MetadataEditTabbedShell(
        selectedIndex: _tabIndex,
        onSelected: (int index) => setState(() => _tabIndex = index),
        tabs: <MetadataEditTab>[
          (
            label: l10n.dialogEditMetadataTabGeneral,
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                OutlinedTextField(
                  label: l10n.imageSetMetadataEditNameLabel,
                  initialValue: _draft.name,
                  onChanged: (String value) =>
                      setState(() => _draft = _draft.copyWith(name: value)),
                ),
                SizedBox(height: gap),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.imageSetMetadataEditNameLockLabel),
                    subtitle: Text(
                      l10n.imageSetMetadataEditNameLockHint,
                      style: theme.typeScale.bodySmall.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    value: _draft.nameLocked,
                    onChanged: (bool value) => setState(
                      () => _draft = _draft.copyWith(nameLocked: value),
                    ),
                  ),
                ),
              ],
            ),
          ),
          (
            label: l10n.comicDetailAuthors,
            body: ImageSetFacetMultiSelectField(
              kind: ImageSetNamedFacetKind.author,
              label: l10n.comicDetailAuthors,
              selectedNames: _draft.authors,
              onAdd: _addAuthor,
              onRemove: _removeAuthor,
              onClearAll: _clearAuthors,
            ),
          ),
        ],
      ),
    );
  }
}
