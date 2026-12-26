part of 'image_set_library_filter_sheet.dart';

class _ImageSetFilterFields extends StatelessWidget {
  const _ImageSetFilterFields({
    required this.chips,
    required this.onChips,
    required this.authors,
    required this.tags,
    required this.parodies,
    required this.characters,
    required this.onFacetTextChanged,
  });

  final ChipBrowse chips;
  final ValueChanged<ChipBrowse> onChips;
  final TextEditingController authors;
  final TextEditingController tags;
  final TextEditingController parodies;
  final TextEditingController characters;
  final VoidCallback onFacetTextChanged;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    // Accordion titles + compact search bar match comic library metadata
    // filters. Facet order: author → parody → character → tag.
    // requireImages stays default-true with no UI toggle.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _FilterAccordion(
          title: l10n.libraryAuthorFilter,
          child: _FacetAccordionBody(
            controller: authors,
            spacing: theme.spacing,
            onChanged: onFacetTextChanged,
          ),
        ),
        ChipBrowsePanel(
          value: chips,
          onChanged: onChips,
          fallback: Column(
            children: [
              _FilterAccordion(
                title: l10n.libraryParodyFilter,
                child: _FacetAccordionBody(
                  controller: parodies,
                  spacing: theme.spacing,
                  onChanged: onFacetTextChanged,
                ),
              ),
              _FilterAccordion(
                title: l10n.libraryCharacterFilter,
                child: _FacetAccordionBody(
                  controller: characters,
                  spacing: theme.spacing,
                  onChanged: onFacetTextChanged,
                ),
              ),
              _FilterAccordion(
                title: l10n.libraryTagFilter,
                child: _FacetAccordionBody(
                  controller: tags,
                  spacing: theme.spacing,
                  onChanged: onFacetTextChanged,
                ),
              ),
            ],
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
    required this.spacing,
    required this.onChanged,
  });

  final TextEditingController controller;
  final M3ESpacing spacing;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        _kSectionInset,
        8,
        _kSectionInset,
        spacing.sm,
      ),
      child: _CompactFacetSearchBar(
        controller: controller,
        onChanged: (_) => onChanged(),
      ),
    );
  }
}

/// Comic-aligned compact [M3ESearchBar] inside a filter accordion.
class _CompactFacetSearchBar extends StatefulWidget {
  const _CompactFacetSearchBar({
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  State<_CompactFacetSearchBar> createState() => _CompactFacetSearchBarState();
}

class _CompactFacetSearchBarState extends State<_CompactFacetSearchBar> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleControllerTick);
  }

  @override
  void didUpdateWidget(covariant _CompactFacetSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerTick);
      widget.controller.addListener(_handleControllerTick);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerTick);
    super.dispose();
  }

  void _handleControllerTick() {
    if (mounted) {
      setState(() {});
    }
  }

  void _clear() {
    widget.controller.clear();
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3ESearchBarTheme compactTheme = theme.searchBarTheme.copyWith(
      minHeight: _kFilterFacetSearchHeight,
      maxWidth: double.infinity,
      minWidth: 0,
      iconSize: _kFilterFacetSearchIconSize,
      tapTargetSize: _kFilterFacetSearchHeight,
      leadingSpace: 4,
      trailingSpace: 4,
      expandOnFocus: false,
    );
    final TextStyle textStyle = theme.typeScale.bodySmall.copyWith(
      color: theme.colorScheme.onSurface,
    );
    final bool showClear = widget.controller.text.isNotEmpty;
    final String clearLabel = MaterialLocalizations.of(context)
        .deleteButtonTooltip;

    return M3ETheme(
      data: theme.copyWith(searchBarTheme: compactTheme),
      child: SizedBox(
        height: _kFilterFacetSearchHeight,
        child: M3ESearchBar(
          controller: widget.controller,
          onChanged: widget.onChanged,
          leading: const Icon(
            M3EIcons.search,
            size: _kFilterFacetSearchIconSize,
          ),
          trailing: showClear
              ? <Widget>[
                  AppIconButton(
                    icon: const Icon(M3EIcons.close, size: 16),
                    tooltip: clearLabel,
                    semanticLabel: clearLabel,
                    onPressed: _clear,
                    variant: M3EIconButtonVariant.standard,
                    size: M3EIconButtonSize.xs,
                  ),
                ]
              : null,
          expandOnFocus: false,
          showClearButton: false,
          margin: 0,
          focusedMargin: 0,
          textStyle: WidgetStatePropertyAll<TextStyle>(textStyle),
          constraints: const BoxConstraints(
            minWidth: 0,
            minHeight: _kFilterFacetSearchHeight,
            maxHeight: _kFilterFacetSearchHeight,
          ),
        ),
      ),
    );
  }
}
