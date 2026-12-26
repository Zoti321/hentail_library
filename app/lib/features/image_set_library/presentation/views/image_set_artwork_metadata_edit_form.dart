import 'package:flutter/foundation.dart';
import 'package:eromi/features/comic_metadata/public/contracts.dart';
import 'package:eromi/features/comic_metadata/public/ui/owner_chip_rows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/features/image_set_library/application/edit_image_set_artwork_use_case.dart';
import 'package:eromi/features/image_set_library/domain/artwork_link_specification.dart';
import 'package:eromi/features/image_set_library/domain/image_set_artwork.dart';
import 'package:eromi/features/image_set_library/domain/image_set_artwork_metadata_form.dart';
import 'package:eromi/features/image_set_library/domain/image_set_named_facet_kind.dart';
import 'package:eromi/features/image_set_library/presentation/providers/image_set_artwork_providers.dart';
import 'package:eromi/features/image_set_library/presentation/views/image_set_facet_multi_select_field.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/shared/ui/patterns/metadata_edit/metadata_edit_actions.dart';
import 'package:eromi/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Artwork 元数据编辑表（标题 / 外链 / Tag·Parody·Character）；供 adaptive dialog 使用。
class ImageSetArtworkMetadataEditForm extends ConsumerStatefulWidget {
  const ImageSetArtworkMetadataEditForm({
    super.key,
    required this.libraryId,
    required this.artwork,
    required this.initialFacets,
    this.presentation = MetadataEditPresentation.labFormBody,
  });

  final String libraryId;
  final ImageSetArtwork artwork;
  final ImageSetArtworkFacets initialFacets;
  final MetadataEditPresentation presentation;

  @override
  ConsumerState<ImageSetArtworkMetadataEditForm> createState() =>
      ImageSetArtworkMetadataEditFormState();
}

class ImageSetArtworkMetadataEditFormState
    extends ConsumerState<ImageSetArtworkMetadataEditForm>
    implements MetadataEditSaveActions {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _linkCtrl;
  late ImageSetArtworkMetadataForm _form;
  String? _linkError;
  bool _saving = false;
  final _changes = <int, List<int>>{};
  final _created = <int, MetadataChip>{};

  Future<void> _pick(ChipCatalog catalog, OwnerChipData data) async {
    final actions = ref.read(artworkChipActionsProvider);
    Future<MetadataChip> create(String name) async {
      final chip = await actions.create(catalog.id, name);
      _created[chip.id] = chip;
      return chip;
    }

    final picked = await showDialog<Set<int>>(
      context: context,
      builder: (context) => MetadataChipPicker(
        catalog: catalog,
        chips: {
          ...{for (final chip in data.chips) chip.id: chip},
          ..._created,
        }.values,
        create: create,
      ),
    );
    if (!mounted || picked == null) return;
    final initial = _initial(catalog.id, data);
    _update(catalog.id, initial, {
      if (!catalog.singleSelect) ...(_changes[catalog.id] ?? initial),
      ...picked,
    });
  }

  Set<int> _initial(int catalog, OwnerChipData data) => {
    for (final chip in data.chips)
      if (chip.catalogId == catalog && data.counts.containsKey(chip.id))
        chip.id,
  };

  void _update(int catalog, Set<int> initial, Set<int> next) {
    setState(() {
      if (setEquals(initial, next)) {
        _changes.remove(catalog);
      } else {
        _changes[catalog] = next.toList();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _form = ImageSetArtworkMetadataForm.fromArtwork(
      widget.artwork,
      widget.initialFacets,
    );
    _titleCtrl = TextEditingController(text: _form.title);
    _linkCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _linkCtrl.dispose();
    super.dispose();
  }

  ImageSetArtworkMetadataForm get _draftForm =>
      _form.copyWith(title: _titleCtrl.text);

  bool get _canSave {
    final ImageSetArtworkMetadataForm draft = _draftForm;
    if (!draft.validate().isValid) {
      return false;
    }
    return _changes.isNotEmpty ||
        widget.artwork.metadataDiffAgainst(
          draft,
          currentFacets: widget.initialFacets,
        ) is ImageSetArtworkMetadataDraftChanges;
  }

  @override
  Future<void> saveAndPop() => _save();

  Future<void> _save() async {
    final AppLocalizations l10n = context.l10n;
    if (_saving) {
      return;
    }
    final ImageSetArtworkMetadataForm draft = _draftForm;
    final ImageSetArtworkMetadataFormValidation validation = draft.validate();
    if (!validation.isValid) {
      setState(() {});
      return;
    }

    setState(() => _saving = true);
    try {
      final ImageSetArtworkMetadataApplyResult result = await ref
          .read(imageSetEditArtworkProvider)
          .applyMetadataForm(
            libraryId: widget.libraryId,
            original: widget.artwork,
            currentFacets: widget.initialFacets,
            form: draft,
          );
      if (!mounted) {
        return;
      }
      switch (result) {
        case ImageSetArtworkMetadataApplyInvalid():
          setState(() {});
          return;
        case ImageSetArtworkMetadataApplySucceeded():
          if (_changes.isNotEmpty) {
            await ref
                .read(artworkChipActionsProvider)
                .save(widget.libraryId, widget.artwork.artworkId, _changes);
            if (!mounted) return;
            ref.invalidate(ownerChipsProvider);
          }
          showSuccessSnackbar(context, l10n.artworkDetailSaved);
          if (Navigator.canPop(context)) {
            Navigator.of(context).pop();
          }
      }
    } catch (err) {
      if (mounted) {
        showErrorSnackbar(context, err);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _addLink() {
    final AppLocalizations l10n = context.l10n;
    final (:form, :error) = _form.tryAddLink(_linkCtrl.text);
    if (error != null) {
      setState(() {
        _linkError = switch (error) {
          ArtworkLinkIssue.empty => null,
          ArtworkLinkIssue.invalidUrl => l10n.artworkDetailLinkInvalid,
          ArtworkLinkIssue.limitReached => l10n.artworkDetailLinkLimit,
        };
      });
      return;
    }
    setState(() {
      _form = form;
      _linkCtrl.clear();
      _linkError = null;
    });
  }

  void _moveLink(int index, int delta) {
    final List<String> next = List<String>.of(_form.links);
    final String item = next.removeAt(index);
    next.insert(index + delta, item);
    setState(() => _form = _form.copyWith(links: next));
  }

  void _removeLink(int index) {
    setState(
      () => _form = _form.copyWith(
        links: List<String>.of(_form.links)..removeAt(index),
      ),
    );
  }

  void _setFacets(ImageSetArtworkFacets next) =>
      setState(() => _form = _form.copyWith(facets: next));

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final categories = ref.watch(
      ownerChipsProvider((kind: 'Artwork', id: widget.artwork.artworkId)),
    );
    final labels = {
      for (final chip in categories.value?.chips ?? const <MetadataChip>[])
        chip.id: chip,
      ..._created,
    };
    final WindowSizeClass sizeClass = windowSizeClassOf(context);
    final double gap = MetadataEditFormMetrics.sectionGap(sizeClass);
    final bool linkLimitReached = !ArtworkLinkSpecification.canAcceptAnother(
      _form.links.length,
    );

    final Widget body = ListView(
      padding: EdgeInsets.zero,
      children: <Widget>[
        OutlinedTextField(
          key: const Key('artworkDetailTitleField'),
          label: l10n.artworkDetailTitleLabel,
          controller: _titleCtrl,
          onChanged: (_) => setState(() {}),
          errorText: _titleCtrl.text.trim().isEmpty
              ? l10n.artworkDetailTitleEmpty
              : null,
        ),
        SizedBox(height: gap),
        Text(
          l10n.artworkDetailLinksTitle,
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.sm),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedTextField(
                key: const Key('artworkDetailLinkField'),
                label: l10n.artworkDetailLinksTitle,
                hintText: l10n.artworkDetailLinkHint,
                controller: _linkCtrl,
                enabled: !linkLimitReached,
                onChanged: (_) => setState(() => _linkError = null),
                onSubmitted: (_) => _addLink(),
                errorText: _linkError,
              ),
            ),
            SizedBox(width: theme.spacing.sm),
            M3EButton(
              key: const Key('artworkDetailAddLink'),
              onPressed: linkLimitReached ? null : _addLink,
              style: M3EButtonStyle.tonal,
              label: Text(l10n.commonAdd),
            ),
          ],
        ),
        SizedBox(height: theme.spacing.sm),
        if (_form.links.isEmpty)
          Text(
            l10n.artworkDetailLinksEmpty,
            style: theme.typeScale.bodyMedium.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        for (int i = 0; i < _form.links.length; i++)
          Row(
            key: ValueKey<String>('artworkLinkRow-$i'),
            children: <Widget>[
              Expanded(
                child: Text(
                  _form.links[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              AppIconButton(
                icon: const Icon(Symbols.arrow_upward),
                variant: M3EIconButtonVariant.standard,
                size: M3EIconButtonSize.md,
                tooltip: l10n.artworkDetailMoveUp,
                onPressed: i > 0 ? () => _moveLink(i, -1) : null,
              ),
              AppIconButton(
                icon: const Icon(Symbols.arrow_downward),
                variant: M3EIconButtonVariant.standard,
                size: M3EIconButtonSize.md,
                tooltip: l10n.artworkDetailMoveDown,
                onPressed: i < _form.links.length - 1
                    ? () => _moveLink(i, 1)
                    : null,
              ),
              AppIconButton(
                icon: const Icon(Symbols.close),
                variant: M3EIconButtonVariant.standard,
                size: M3EIconButtonSize.md,
                tooltip: l10n.artworkDetailRemoveLink,
                onPressed: () => _removeLink(i),
              ),
            ],
          ),
        SizedBox(height: gap),
        Text(
          l10n.artworkDetailFacetsTitle,
          style: theme.typeScale.titleMedium.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: theme.spacing.sm),
        if (categories.value case final data?)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final catalog in data.catalogs.where(
                (item) => item.visible,
              )) ...[
                TextButton.icon(
                  onPressed: _saving ? null : () => _pick(catalog, data),
                  icon: const Icon(Icons.add),
                  label: Text(catalog.name),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final id
                        in _changes[catalog.id] ?? _initial(catalog.id, data))
                      InputChip(
                        label: Text(labels[id]?.name ?? '#$id'),
                        onDeleted: _saving
                            ? null
                            : () {
                                final initial = _initial(catalog.id, data);
                                _update(
                                  catalog.id,
                                  initial,
                                  {...(_changes[catalog.id] ?? initial)}
                                    ..remove(id),
                                );
                              },
                      ),
                  ],
                ),
              ],
            ],
          )
        else if (categories.hasError) ...[
          _ArtworkFacetField(
            kind: ImageSetNamedFacetKind.tag,
            label: l10n.metadataTabTags,
            facets: _form.facets,
            onFacetsChanged: _setFacets,
          ),
          _ArtworkFacetField(
            kind: ImageSetNamedFacetKind.parody,
            label: l10n.metadataTabParodies,
            facets: _form.facets,
            onFacetsChanged: _setFacets,
          ),
          _ArtworkFacetField(
            kind: ImageSetNamedFacetKind.character,
            label: l10n.metadataTabCharacters,
            facets: _form.facets,
            onFacetsChanged: _setFacets,
          ),
        ] else
          const LinearProgressIndicator(),
      ],
    );

    return MetadataEditSurface(
      title: l10n.artworkMetadataEditTitle,
      presentation: widget.presentation,
      saving: _saving,
      saveEnabled: _canSave,
      onCancel: _cancelEdit,
      onSave: _save,
      body: body,
    );
  }

  void _cancelEdit() {
    if (Navigator.canPop(context)) Navigator.of(context).pop();
  }
}

class _ArtworkFacetField extends StatelessWidget {
  const _ArtworkFacetField({
    required this.kind,
    required this.label,
    required this.facets,
    required this.onFacetsChanged,
  });

  final ImageSetNamedFacetKind kind;
  final String label;
  final ImageSetArtworkFacets facets;
  final ValueChanged<ImageSetArtworkFacets> onFacetsChanged;

  void _addFacet(String name) {
    final List<String> selected = _selectedFacets;
    if (selected.contains(name)) return;
    onFacetsChanged(_withFacet(facets, kind, <String>[...selected, name]));
  }

  void _removeFacet(String name) {
    onFacetsChanged(
      _withFacet(
        facets,
        kind,
        _selectedFacets.where((String value) => value != name).toList(),
      ),
    );
  }

  void _clearFacets() {
    onFacetsChanged(_withFacet(facets, kind, const <String>[]));
  }

  List<String> get _selectedFacets => switch (kind) {
    ImageSetNamedFacetKind.tag => facets.tags,
    ImageSetNamedFacetKind.parody => facets.parodies,
    ImageSetNamedFacetKind.character => facets.characters,
    ImageSetNamedFacetKind.author => const <String>[],
  };

  @override
  Widget build(BuildContext context) {
    final List<String> selected = _selectedFacets;
    return Padding(
      padding: EdgeInsets.only(bottom: M3ETheme.of(context).spacing.sm),
      child: ImageSetFacetMultiSelectField(
        key: ValueKey<String>('artworkFacet-${kind.name}'),
        kind: kind,
        label: label,
        selectedNames: selected,
        onAdd: _addFacet,
        onRemove: _removeFacet,
        onClearAll: selected.isEmpty ? null : _clearFacets,
      ),
    );
  }

  static ImageSetArtworkFacets _withFacet(
    ImageSetArtworkFacets facets,
    ImageSetNamedFacetKind kind,
    List<String> values,
  ) => switch (kind) {
    ImageSetNamedFacetKind.tag => ImageSetArtworkFacets(
      tags: values,
      parodies: facets.parodies,
      characters: facets.characters,
    ),
    ImageSetNamedFacetKind.parody => ImageSetArtworkFacets(
      tags: facets.tags,
      parodies: values,
      characters: facets.characters,
    ),
    ImageSetNamedFacetKind.character => ImageSetArtworkFacets(
      tags: facets.tags,
      parodies: facets.parodies,
      characters: values,
    ),
    ImageSetNamedFacetKind.author => facets,
  };
}
