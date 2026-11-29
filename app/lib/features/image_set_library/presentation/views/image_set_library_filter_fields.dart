part of 'image_set_library_filter_sheet.dart';

class _ImageSetFilterFields extends StatelessWidget {
  const _ImageSetFilterFields({
    required this.prefs,
    required this.authors,
    required this.tags,
    required this.parodies,
    required this.characters,
    required this.onFacetTextChanged,
    required this.onPrefsChanged,
    required this.onFacetPrefsChanged,
  });

  final ImageSetBrowsePreferences prefs;
  final TextEditingController authors;
  final TextEditingController tags;
  final TextEditingController parodies;
  final TextEditingController characters;
  final VoidCallback onFacetTextChanged;
  final Future<void> Function(ImageSetBrowsePreferences next) onPrefsChanged;
  final Future<void> Function(ImageSetBrowsePreferences base)
  onFacetPrefsChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _FilterAccordion(
          title: l10n.imageSetFilterRequireImages,
          child: _CheckboxOptionRow(
            label: l10n.imageSetFilterRequireImages,
            selected: prefs.requireImages,
            onTap: () => unawaited(
              onPrefsChanged(
                prefs.copyWith(requireImages: !prefs.requireImages),
              ),
            ),
          ),
        ),
        _FilterAccordion(
          title: l10n.imageSetFilterAuthors,
          child: _FacetAccordionBody(
            controller: authors,
            fieldLabel: l10n.imageSetFilterAuthors,
            unassignedLabel: l10n.imageSetFilterAuthorsUnassigned,
            unassigned: prefs.authors.unassigned,
            spacing: theme.spacing,
            onChanged: onFacetTextChanged,
            onUnassignedChanged: (bool value) => unawaited(
              onFacetPrefsChanged(
                prefs.copyWith(
                  authors: prefs.authors.copyWith(unassigned: value),
                ),
              ),
            ),
          ),
        ),
        _FilterAccordion(
          title: l10n.imageSetFilterTags,
          child: _FacetAccordionBody(
            controller: tags,
            fieldLabel: l10n.imageSetFilterTags,
            unassignedLabel: l10n.imageSetFilterTagsUnassigned,
            unassigned: prefs.tags.unassigned,
            spacing: theme.spacing,
            onChanged: onFacetTextChanged,
            onUnassignedChanged: (bool value) => unawaited(
              onFacetPrefsChanged(
                prefs.copyWith(tags: prefs.tags.copyWith(unassigned: value)),
              ),
            ),
          ),
        ),
        _FilterAccordion(
          title: l10n.imageSetFilterParodies,
          child: _FacetAccordionBody(
            controller: parodies,
            fieldLabel: l10n.imageSetFilterParodies,
            unassignedLabel: l10n.imageSetFilterParodiesUnassigned,
            unassigned: prefs.parodies.unassigned,
            spacing: theme.spacing,
            onChanged: onFacetTextChanged,
            onUnassignedChanged: (bool value) => unawaited(
              onFacetPrefsChanged(
                prefs.copyWith(
                  parodies: prefs.parodies.copyWith(unassigned: value),
                ),
              ),
            ),
          ),
        ),
        _FilterAccordion(
          title: l10n.imageSetFilterCharacters,
          child: _FacetAccordionBody(
            controller: characters,
            fieldLabel: l10n.imageSetFilterCharacters,
            unassignedLabel: l10n.imageSetFilterCharactersUnassigned,
            unassigned: prefs.characters.unassigned,
            spacing: theme.spacing,
            onChanged: onFacetTextChanged,
            onUnassignedChanged: (bool value) => unawaited(
              onFacetPrefsChanged(
                prefs.copyWith(
                  characters: prefs.characters.copyWith(unassigned: value),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Comic-aligned collapsible filter group (title + chevron).
class _FilterAccordion extends StatefulWidget {
  const _FilterAccordion({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  State<_FilterAccordion> createState() => _FilterAccordionState();
}

class _FilterAccordionState extends State<_FilterAccordion> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          overlayColor: m3eStateLayerOverlay(cs.onSurface),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: _kSectionInset,
              vertical: 10,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    widget.title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: _kFilterAccordionDuration,
                  curve: _kFilterAccordionCurve,
                  child: Icon(
                    LucideIcons.chevronDown,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: _kFilterAccordionDuration,
          curve: _kFilterAccordionCurve,
          alignment: Alignment.topCenter,
          child: _expanded ? widget.child : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _FacetAccordionBody extends StatelessWidget {
  const _FacetAccordionBody({
    required this.controller,
    required this.fieldLabel,
    required this.unassignedLabel,
    required this.unassigned,
    required this.spacing,
    required this.onChanged,
    required this.onUnassignedChanged,
  });

  final TextEditingController controller;
  final String fieldLabel;
  final String unassignedLabel;
  final bool unassigned;
  final M3ESpacing spacing;
  final VoidCallback onChanged;
  final ValueChanged<bool> onUnassignedChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        _kSectionInset,
        0,
        _kSectionInset,
        spacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: controller,
            decoration: InputDecoration(labelText: fieldLabel),
            onChanged: (_) => onChanged(),
          ),
          _CheckboxOptionRow(
            label: unassignedLabel,
            selected: unassigned,
            onTap: () => onUnassignedChanged(!unassigned),
            inset: false,
          ),
        ],
      ),
    );
  }
}

class _CheckboxOptionRow extends StatelessWidget {
  const _CheckboxOptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.inset = true,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool inset;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      overlayColor: m3eStateLayerOverlay(theme.colorScheme.onSurface),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: inset ? _kSectionInset : 0,
          vertical: 8,
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 20,
              height: 20,
              child: Checkbox(
                value: selected,
                onChanged: (_) => onTap(),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}
