import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_facets_patch.dart';
import 'package:hentai_library/features/image_set_library/domain/image_set_named_facet_kind.dart';
import 'package:hentai_library/features/image_set_library/presentation/patterns/metadata_edit/image_set_metadata_edit_draft.dart';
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
  late ImageSetMetadataEditDraft _draft;
  bool _saving = false;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _draft = ImageSetMetadataEditDraft.from(
      imageSet: widget.imageSet,
      facets: widget.initialFacets,
    );
  }

  bool get _nameChanged => _draft.name.trim() != widget.imageSet.name;

  bool get _lockChanged => _draft.nameLocked != widget.imageSet.nameLocked;

  bool get _facetsChanged {
    final ImageSetFacets baseline = widget.initialFacets;
    bool listEq(List<String> a, List<String> b) {
      if (a.length != b.length) {
        return false;
      }
      for (int i = 0; i < a.length; i++) {
        if (a[i] != b[i]) {
          return false;
        }
      }
      return true;
    }

    return !listEq(_draft.authors, baseline.authors);
  }

  bool get _dirty => _nameChanged || _lockChanged || _facetsChanged;

  @override
  Future<void> saveAndPop() => _save();

  void _handleCancel() {
    widget.onCancel?.call();
    if (widget.onCancel == null && Navigator.canPop(context)) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _save() async {
    if (_saving || !_dirty) {
      return;
    }
    final String trimmedName = _draft.name.trim();
    if (trimmedName.isEmpty) {
      return;
    }
    setState(() => _saving = true);
    try {
      if (_nameChanged) {
        await ref.read(imageSetUpdateNameCommandProvider)(
          widget.imageSet.imageSetId,
          trimmedName,
        );
      } else if (_lockChanged) {
        await ref.read(imageSetSetNameLockedCommandProvider)(
          widget.imageSet.imageSetId,
          locked: _draft.nameLocked,
        );
      }
      if (_facetsChanged) {
        await ref.read(imageSetUpdateFacetsCommandProvider)(
          widget.imageSet.imageSetId,
          ImageSetFacetsPatch(authors: List<String>.from(_draft.authors)),
        );
      }
      if (!mounted) {
        return;
      }
      final bool nameLocked = _nameChanged ? true : _draft.nameLocked;
      final ImageSet updated = widget.imageSet.copyWith(
        name: trimmedName,
        nameLocked: nameLocked,
      );
      if (widget.onSaved != null) {
        widget.onSaved!(updated);
      } else {
        Navigator.of(context).pop(updated);
      }
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(appErrorMessage(error))));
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
      saveEnabled: _dirty && _draft.name.trim().isNotEmpty,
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
