part of 'image_set_library_filter_sheet.dart';

class _ImageSetGroupingSection extends StatelessWidget {
  const _ImageSetGroupingSection({
    required this.grouping,
    required this.onSelected,
  });

  final ImageSetGrouping? grouping;
  final ValueChanged<ImageSetGrouping> onSelected;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _GroupingRow(
          label: l10n.libraryGroupNone,
          selected: grouping == ImageSetGrouping.none,
          onSelected: () => onSelected(ImageSetGrouping.none),
        ),
        _GroupingRow(
          label: l10n.imageSetFilterGroupByAuthor,
          selected: grouping == ImageSetGrouping.byAuthor,
          onSelected: () => onSelected(ImageSetGrouping.byAuthor),
        ),
      ],
    );
  }
}

class _GroupingRow extends StatelessWidget {
  const _GroupingRow({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onSelected,
      overlayColor: m3eStateLayerOverlay(theme.colorScheme.onSurface),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _kSectionInset,
          vertical: 8,
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 24,
              height: 24,
              child: RadioGroup<bool>(
                groupValue: selected,
                onChanged: (_) => onSelected(),
                child: Radio<bool>(value: true),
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

class _ImageSetSortRow extends StatelessWidget {
  const _ImageSetSortRow({
    required this.field,
    required this.sort,
    required this.onTap,
  });

  final ImageSetSortField field;
  final ImageSetSortOption sort;
  final VoidCallback onTap;

  String _label(AppLocalizations l10n) => switch (field) {
    ImageSetSortField.name => l10n.imageSetFilterSortName,
    ImageSetSortField.imageCount => l10n.imageSetFilterSortImageCount,
    ImageSetSortField.createdAt => l10n.imageSetFilterSortCreatedAt,
    ImageSetSortField.relativePath => l10n.imageSetFilterSortRelativePath,
  };

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme cs = theme.colorScheme;
    final bool isSelected = sort.field == field;
    final bool isAscending = !sort.descending;
    return InkWell(
      onTap: onTap,
      overlayColor: m3eStateLayerOverlay(cs.onSurface),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _kSectionInset,
          vertical: 8,
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: _kSortIconSlotWidth,
              child: isSelected
                  ? Icon(
                      isAscending
                          ? LucideIcons.chevronUp
                          : LucideIcons.chevronDown,
                      size: 14,
                      color: cs.primary,
                    )
                  : null,
            ),
            const SizedBox(width: _kSortIconLabelGap),
            Expanded(
              child: Text(
                _label(context.l10n),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
