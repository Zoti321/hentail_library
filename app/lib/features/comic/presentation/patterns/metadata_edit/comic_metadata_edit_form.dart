import 'package:flutter/material.dart';
import 'package:eromi/core/util/list_edit.dart';
import 'package:eromi/design-system/design_system.dart';
import 'package:eromi/l10n/app_localizations.dart';
import 'package:eromi/shared/ui/l10n/app_localizations_x.dart';
import 'package:eromi/features/comic/presentation/patterns/metadata_edit/comic_metadata_edit_draft.dart';
import 'package:eromi/features/comic/presentation/patterns/metadata_edit/comic_metadata_locks_pane.dart';
import 'package:eromi/features/comic/presentation/widgets/comic_language_quick_pick.dart';
import 'package:eromi/features/comic/domain/value_objects/comic_meta_locks.dart';
import 'package:eromi/features/comic/application/load_comic_smart_facet_candidates_use_case.dart'
    show ComicMetadataSmartFacetScope;
import 'package:eromi/features/comic/presentation/views/widgets/form/library_facet_multi_select_field.dart';
import 'package:eromi/features/comic_metadata/public/comic_metadata_form.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:eromi/shared/ui/catalog/metadata_edit/metadata_lock_callbacks.dart';

/// 漫画元数据编辑表单主体（常规 + 作者&标签），字段对齐生产 [EditMetadataDialog]。
class ComicMetadataEditForm extends StatefulWidget {
  const ComicMetadataEditForm({
    super.key,
    this.profile,
    this.catalogs,
    required this.draft,
    required this.onDraftChanged,
    required this.locks,
    required this.onLockChanged,
    required this.smartFacetScope,
    this.titleError,
    this.publishedDateAssist,
  });

  final Widget? profile;
  final Widget? catalogs;
  final ComicMetadataEditDraft draft;
  final ValueChanged<ComicMetadataEditDraft> onDraftChanged;
  final ComicMetaLocks locks;
  final ComicMetadataLockChanged onLockChanged;
  final ComicMetadataSmartFacetScope smartFacetScope;
  final String? titleError;
  final Widget? publishedDateAssist;

  @override
  State<ComicMetadataEditForm> createState() => _ComicMetadataEditFormState();
}

class _ComicMetadataEditFormState extends State<ComicMetadataEditForm> {
  int _tabIndex = 0;

  void _update(ComicMetadataEditDraft Function(ComicMetadataEditDraft d) fn) {
    widget.onDraftChanged(fn(widget.draft));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final WindowSizeClass sizeClass = windowSizeClassOf(context);
    final double gap = MetadataEditFormMetrics.sectionGap(sizeClass);
    final ComicMetadataEditDraft draft = widget.draft;

    return MetadataEditTabbedShell(
      selectedIndex: _tabIndex,
      onSelected: (int index) => setState(() => _tabIndex = index),
      tabs: <MetadataEditTab>[
        (
          label: l10n.dialogEditMetadataTabGeneral,
          body: _GeneralFields(
            publishedDateAssist: widget.publishedDateAssist,
            draft: draft,
            titleError: widget.titleError,
            gap: gap,
            onTitleChanged: (String v) => _update((d) => d.copyWith(title: v)),
            onDescriptionChanged: (String v) =>
                _update((d) => d.copyWith(description: v)),
            onPublishedChanged: (String v) =>
                _update((d) => d.copyWith(publishedLabel: v)),
            onR18Changed: (bool v) => _update((d) => d.copyWith(isR18: v)),
            onLanguageAdded: (String v) =>
                _update((d) => d.copyWith(languages: <String>[v])),
            onLanguageRemoved: (String v) =>
                _update((d) => d.copyWith(languages: const <String>[])),
            onSortOrderChanged: (String v) =>
                _update((d) => d.copyWith(seriesSortOrderText: v)),
          ),
        ),
        (
          label: l10n.dialogEditMetadataTabAuthorsTags,
          body: _AuthorsTagsFields(
            catalogs: widget.catalogs,
            draft: draft,
            gap: gap,
            l10n: l10n,
            scope: widget.smartFacetScope,
            onParodiesChanged: (List<String> v) =>
                _update((d) => d.copyWith(parodies: v)),
            onAuthorsChanged: (List<String> v) =>
                _update((d) => d.copyWith(authors: v)),
            onCharactersChanged: (List<String> v) =>
                _update((d) => d.copyWith(characters: v)),
            onTagsChanged: (List<String> v) =>
                _update((d) => d.copyWith(tags: v)),
          ),
        ),
        (
          label: l10n.dialogEditMetadataTabFieldLocks,
          body: ComicMetadataLocksPane(
            includeNamedFacets: widget.catalogs == null,
            locks: widget.locks,
            onLockChanged: widget.onLockChanged,
          ),
        ),
        if (widget.profile case final Widget profile)
          (label: l10n.catalogProfile, body: profile),
      ],
    );
  }
}

class _GeneralFields extends StatelessWidget {
  const _GeneralFields({
    required this.draft,
    required this.titleError,
    required this.gap,
    required this.onTitleChanged,
    required this.onDescriptionChanged,
    required this.onPublishedChanged,
    required this.onR18Changed,
    required this.onLanguageAdded,
    required this.onLanguageRemoved,
    required this.onSortOrderChanged,
    this.publishedDateAssist,
  });

  final ComicMetadataEditDraft draft;
  final Widget? publishedDateAssist;
  final String? titleError;
  final double gap;
  final ValueChanged<String> onSortOrderChanged;
  final ValueChanged<String> onTitleChanged;
  final ValueChanged<String> onDescriptionChanged;
  final ValueChanged<String> onPublishedChanged;
  final ValueChanged<bool> onR18Changed;
  final ValueChanged<String> onLanguageAdded;
  final ValueChanged<String> onLanguageRemoved;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OutlinedTextField(
          label: l10n.formComicTitleLabel,
          initialValue: draft.title,
          errorText: titleError,
          onChanged: onTitleChanged,
        ),
        SizedBox(height: gap),
        OutlinedTextField(
          label: l10n.formComicDescriptionLabel,
          initialValue: draft.description,
          maxLines: 4,
          onChanged: onDescriptionChanged,
        ),
        SizedBox(height: gap),
        PublishedDateTextField(
          label: l10n.formPublishedDateLabel,
          value: draft.publishedLabel,
          onChanged: onPublishedChanged,
        ),
        ?publishedDateAssist,
        SizedBox(height: gap),
        ContentSection.group(
          title: l10n.formAgeRestrictionLabel,
          children: <Widget>[
            SettingsSwitchTile(
              leading: Symbols.eighteen_up_rating,
              title: Text(draft.isR18 ? 'R18' : l10n.filterAgeAllAges),
              description: Text(l10n.formAgeRestrictionLabel),
              value: draft.isR18,
              onChanged: onR18Changed,
            ),
          ],
        ),
        SizedBox(height: gap),
        MetadataFieldLabelRow(label: l10n.formLanguagesLabel),
        SizedBox(height: M3ETheme.of(context).spacing.sm),
        ComicLanguageQuickPick(
          selected: draft.languages,
          onCanonicalToggled: _handleCanonicalToggled,
        ),
        if (draft.seriesSortOrderText != null) ...<Widget>[
          SizedBox(height: gap),
          OutlinedTextField(
            label: l10n.formSeriesItemSortOrderLabel,
            initialValue: draft.seriesSortOrderText!,
            hintText: l10n.formSeriesItemSortOrderHint,
            onChanged: onSortOrderChanged,
          ),
        ],
      ],
    );
  }

  void _handleCanonicalToggled(String canonical) {
    if (draft.languages.contains(canonical)) {
      onLanguageRemoved(canonical);
      return;
    }
    onLanguageAdded(canonical);
  }
}

class _AuthorsTagsFields extends ConsumerWidget {
  const _AuthorsTagsFields({
    this.catalogs,
    required this.draft,
    required this.gap,
    required this.l10n,
    required this.scope,
    required this.onParodiesChanged,
    required this.onAuthorsChanged,
    required this.onCharactersChanged,
    required this.onTagsChanged,
  });

  final Widget? catalogs;
  final ComicMetadataEditDraft draft;
  final double gap;
  final AppLocalizations l10n;
  final ComicMetadataSmartFacetScope scope;
  final ValueChanged<List<String>> onParodiesChanged;
  final ValueChanged<List<String>> onAuthorsChanged;
  final ValueChanged<List<String>> onCharactersChanged;
  final ValueChanged<List<String>> onTagsChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LibraryFacetMultiSelectField(
          kind: NamedFacetFormKind.author,
          label: l10n.comicDetailAuthors,
          scope: scope,
          selectedNames: draft.authors,
          onAdd: (String v) =>
              onAuthorsChanged(listWithAdded(draft.authors, v)),
          onRemove: (String v) =>
              onAuthorsChanged(listWithRemoved(draft.authors, v)),
          onClearAll: () => onAuthorsChanged(const <String>[]),
        ),
        SizedBox(height: gap),
        if (catalogs case final Widget dynamicFields)
          dynamicFields
        else ...[
          LibraryFacetMultiSelectField(
            kind: NamedFacetFormKind.parody,
            label: l10n.comicDetailParodies,
            scope: scope,
            selectedNames: draft.parodies,
            onAdd: (String v) =>
                onParodiesChanged(listWithAdded(draft.parodies, v)),
            onRemove: (String v) =>
                onParodiesChanged(listWithRemoved(draft.parodies, v)),
            onClearAll: () => onParodiesChanged(const <String>[]),
          ),
          SizedBox(height: gap),
          LibraryFacetMultiSelectField(
            kind: NamedFacetFormKind.character,
            label: l10n.comicDetailCharacters,
            scope: scope,
            selectedNames: draft.characters,
            onAdd: (String v) =>
                onCharactersChanged(listWithAdded(draft.characters, v)),
            onRemove: (String v) =>
                onCharactersChanged(listWithRemoved(draft.characters, v)),
            onClearAll: () => onCharactersChanged(const <String>[]),
          ),
          SizedBox(height: gap),
          LibraryFacetMultiSelectField(
            kind: NamedFacetFormKind.tag,
            label: l10n.comicDetailTags,
            scope: scope,
            selectedNames: draft.tags,
            onAdd: (String v) => onTagsChanged(listWithAdded(draft.tags, v)),
            onRemove: (String v) =>
                onTagsChanged(listWithRemoved(draft.tags, v)),
            onClearAll: () => onTagsChanged(const <String>[]),
          ),
        ],
      ],
    );
  }
}
