part of 'named_facet_multi_select_field.dart';

double namedFacetMenuPanelMaxHeight(BuildContext context) {
  final M3EDropdownMenuTheme menuTheme = M3ETheme.of(context).dropdownMenuTheme;
  return math.min(
    _kNamedFacetMultiSelectMenuMaxHeight,
    math.min(
      menuTheme.panelMaxHeight,
      MediaQuery.sizeOf(context).height * 0.45,
    ),
  );
}

double namedFacetMenuBodyMinHeight(double panelMaxHeight) {
  return math.min(panelMaxHeight, _kNamedFacetMultiSelectMenuEmptyMinHeight);
}

class _NamedFacetMultiSelectMenuPanel<T> extends StatefulWidget {
  const _NamedFacetMultiSelectMenuPanel({
    super.key,
    required this.width,
    required this.maxHeight,
    required this.items,
    required this.isLoading,
    required this.hasLoadError,
    required this.selectedNames,
    required this.filterQuery,
    required this.scrollController,
    required this.highlightedIndexListenable,
    required this.highlightedRowKey,
    required this.onVisibleCandidatesChanged,
    required this.onHighlightIndex,
    required this.onAdd,
    required this.onRetry,
    required this.resolveName,
    required this.copy,
    this.resolveSmartMatched,
    this.smartMatchedTooltip,
  });

  final double width;
  final double maxHeight;
  final List<T> items;
  final bool isLoading;
  final bool hasLoadError;
  final List<String> selectedNames;
  final String filterQuery;
  final ScrollController scrollController;
  final ValueListenable<int?> highlightedIndexListenable;
  final GlobalKey highlightedRowKey;
  final ValueChanged<List<String>> onVisibleCandidatesChanged;
  final void Function(int index, {bool scrollIntoView}) onHighlightIndex;
  final ValueChanged<String> onAdd;
  final VoidCallback onRetry;
  final String Function(T item) resolveName;
  final NamedFacetMultiSelectCopy copy;
  final bool Function(T item)? resolveSmartMatched;
  final String? smartMatchedTooltip;

  @override
  State<_NamedFacetMultiSelectMenuPanel<T>> createState() =>
      _NamedFacetMultiSelectMenuPanelState<T>();
}

class _NamedFacetMultiSelectMenuPanelState<T>
    extends State<_NamedFacetMultiSelectMenuPanel<T>> {
  NamePinyinIndex? _pinyinIndex;
  List<T>? _indexedItems;
  List<T>? _buildingItems;
  int _indexBuildGeneration = 0;

  void _schedulePinyinIndexBuild(List<T> items, List<String> names) {
    if (identical(items, _indexedItems) && _pinyinIndex != null) {
      return;
    }
    if (identical(items, _buildingItems)) {
      return;
    }
    final int generation = ++_indexBuildGeneration;
    _buildingItems = items;
    unawaited(() async {
      final NamePinyinIndex index = await buildNamePinyinIndex(names);
      if (!mounted || generation != _indexBuildGeneration) {
        return;
      }
      setState(() {
        _indexedItems = items;
        _pinyinIndex = index;
        _buildingItems = null;
      });
    }());
  }

  @override
  Widget build(BuildContext context) {
    final double panelMaxHeight = math.min(
      widget.maxHeight,
      namedFacetMenuPanelMaxHeight(context),
    );
    final double bodyMinHeight = namedFacetMenuBodyMinHeight(panelMaxHeight);
    if (widget.isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onVisibleCandidatesChanged(const <String>[]);
      });
      return _NamedFacetMenuShell(
        width: widget.width,
        maxHeight: panelMaxHeight,
        minHeight: bodyMinHeight,
        child: SizedBox(
          width: double.infinity,
          height: bodyMinHeight,
          child: const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      );
    }
    if (widget.hasLoadError) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onVisibleCandidatesChanged(const <String>[]);
      });
      return _NamedFacetMenuShell(
        width: widget.width,
        maxHeight: panelMaxHeight,
        minHeight: bodyMinHeight,
        child: SizedBox(
          width: double.infinity,
          height: bodyMinHeight,
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: M3ETheme.of(context).spacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    widget.copy.listLoadFailed,
                    textAlign: TextAlign.center,
                    style: M3ETheme.of(context).typeScale.bodyMedium
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: M3ETheme.of(context).spacing.sm),
                  M3EButton(
                    onPressed: widget.onRetry,
                    style: M3EButtonStyle.text,
                    child: Text(widget.copy.retryLabel),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final List<T> items = widget.items;
    final List<String> catalogNames = items
        .map(widget.resolveName)
        .toList(growable: false);
    _schedulePinyinIndexBuild(items, catalogNames);

    final NamePinyinIndex? index = _pinyinIndex;
    final bool useIndex = index != null && identical(items, _indexedItems);
    final List<T> remaining = items.where((T item) {
      final String name = widget.resolveName(item);
      if (useIndex) {
        return index.matches(name, widget.filterQuery);
      }
      return nameMatchesPinyinAssistedFilter(name, widget.filterQuery);
    }).toList();
    final List<String> remainingNames = remaining
        .map(widget.resolveName)
        .toList(growable: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onVisibleCandidatesChanged(remainingNames);
    });
    return _NamedFacetMenuList<T>(
      width: widget.width,
      maxHeight: widget.maxHeight,
      items: remaining,
      selectedNames: widget.selectedNames.toSet(),
      allCatalogEmpty: items.isEmpty,
      scrollController: widget.scrollController,
      highlightedIndexListenable: widget.highlightedIndexListenable,
      highlightedRowKey: widget.highlightedRowKey,
      onHighlightIndex: widget.onHighlightIndex,
      onAdd: widget.onAdd,
      resolveName: widget.resolveName,
      resolveSmartMatched: widget.resolveSmartMatched,
      smartMatchedTooltip: widget.smartMatchedTooltip,
      copy: widget.copy,
    );
  }
}

class _NamedFacetMenuShell extends StatelessWidget {
  const _NamedFacetMenuShell({
    required this.width,
    required this.maxHeight,
    required this.child,
    this.minHeight = 0,
  });

  final double width;
  final double maxHeight;
  final double minHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EDropdownMenuTheme menuTheme = theme.dropdownMenuTheme;
    final BorderRadius optionRadius = theme.chipTheme.borderRadius;
    return Material(
      key: FacetMultiSelectField.menuPanelKey,
      elevation: menuTheme.panelElevation,
      // Highest 在 light 下偏暗一档；相对 dialog surface 用 High 更亮。
      color: theme.colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: optionRadius),
      clipBehavior: Clip.antiAlias,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: width > 0 ? width : 280,
            maxWidth: width > 0 ? width : 280,
            maxHeight: maxHeight,
            minHeight: minHeight,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _NamedFacetMenuList<T> extends StatelessWidget {
  const _NamedFacetMenuList({
    required this.width,
    required this.maxHeight,
    required this.items,
    required this.selectedNames,
    required this.allCatalogEmpty,
    required this.scrollController,
    required this.highlightedIndexListenable,
    required this.highlightedRowKey,
    required this.onHighlightIndex,
    required this.onAdd,
    required this.resolveName,
    required this.copy,
    this.resolveSmartMatched,
    this.smartMatchedTooltip,
  });

  final double width;
  final double maxHeight;
  final List<T> items;
  final Set<String> selectedNames;
  final bool allCatalogEmpty;
  final ScrollController scrollController;
  final ValueListenable<int?> highlightedIndexListenable;
  final GlobalKey highlightedRowKey;
  final void Function(int index, {bool scrollIntoView}) onHighlightIndex;
  final ValueChanged<String> onAdd;
  final String Function(T item) resolveName;
  final NamedFacetMultiSelectCopy copy;
  final bool Function(T item)? resolveSmartMatched;
  final String? smartMatchedTooltip;

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final double panelMaxHeight = math.min(
      maxHeight,
      namedFacetMenuPanelMaxHeight(context),
    );
    final double bodyMinHeight = namedFacetMenuBodyMinHeight(panelMaxHeight);

    return _NamedFacetMenuShell(
      width: width,
      maxHeight: panelMaxHeight,
      minHeight: items.isEmpty ? bodyMinHeight : 0,
      child: items.isEmpty
          ? SizedBox(
              width: double.infinity,
              height: bodyMinHeight,
              child: Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: theme.spacing.lg),
                  child: Text(
                    allCatalogEmpty ? copy.emptyCatalog : copy.emptyRemaining,
                    textAlign: TextAlign.center,
                    style: theme.typeScale.bodyMedium.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ),
            )
          : ValueListenableBuilder<int?>(
              valueListenable: highlightedIndexListenable,
              builder:
                  (BuildContext context, int? highlightedIndex, Widget? _) {
                    return ListView.separated(
                      controller: scrollController,
                      padding: EdgeInsets.all(theme.spacing.sm),
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          SizedBox(height: theme.spacing.xs),
                      itemBuilder: (BuildContext context, int index) {
                        final T item = items[index];
                        final String name = resolveName(item);
                        final bool highlighted = highlightedIndex == index;
                        final bool smartMatched =
                            resolveSmartMatched?.call(item) ?? false;
                        return _NamedFacetMenuRow(
                          key: highlighted ? highlightedRowKey : null,
                          displayName: name,
                          isHighlighted: highlighted,
                          isSelected: selectedNames.contains(name),
                          smartMatched: smartMatched,
                          smartMatchedTooltip: smartMatchedTooltip,
                          onSelect: () => onAdd(name),
                          onHover: () => onHighlightIndex(index),
                        );
                      },
                    );
                  },
            ),
    );
  }
}

class _NamedFacetMenuRow extends StatelessWidget {
  const _NamedFacetMenuRow({
    super.key,
    required this.displayName,
    required this.onSelect,
    required this.onHover,
    this.isHighlighted = false,
    this.isSelected = false,
    this.smartMatched = false,
    this.smartMatchedTooltip,
  });

  final String displayName;
  final VoidCallback onSelect;
  final VoidCallback onHover;
  final bool isHighlighted;
  final bool isSelected;
  final bool smartMatched;
  final String? smartMatchedTooltip;

  void _handleInteractionStateChanged(M3EInteractionState state) {
    if (state.hovered) onHover();
  }

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3EColorScheme scheme = theme.colorScheme;
    final BorderRadius optionRadius = theme.chipTheme.borderRadius;

    final TextStyle nameStyle = theme.typeScale.bodyMedium.copyWith(
      fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w500,
      color: isHighlighted ? scheme.primary : scheme.onSurface,
    );

    Widget nameText = Text(
      displayName,
      style: nameStyle,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );

    if (smartMatched) {
      final Widget hint = Icon(
        Symbols.auto_awesome,
        key: ValueKey<String>('_named_facet_smart_matched_$displayName'),
        size: 16,
        color: scheme.onSurfaceVariant,
      );
      final String? tip = smartMatchedTooltip;
      nameText = Row(
        children: <Widget>[
          Expanded(child: nameText),
          SizedBox(width: theme.spacing.sm),
          if (tip == null || tip.isEmpty)
            hint
          else
            AppTooltip(message: tip, expressiveMobile: true, child: hint),
        ],
      );
    }

    return Semantics(
      checked: isSelected,
      child: M3ETappable(
        onTap: onSelect,
        focusable: false,
        excludeSemantics: true,
        onStateChanged: _handleInteractionStateChanged,
        builder: (BuildContext context, M3EInteractionState state) {
          // Keyboard highlight uses hover-strength M3E state layer (not a
          // custom primary@0.12 wash). Pointer hover/press use state.opacity.
          final double alpha = math.max(
            state.opacity,
            isHighlighted ? M3EStateOpacity.hover : 0,
          );
          return DecoratedBox(
            decoration: BoxDecoration(
              color: alpha > 0
                  ? scheme.onSurface.withValues(alpha: alpha)
                  : Colors.transparent,
              borderRadius: optionRadius,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: theme.spacing.md,
                vertical: theme.spacing.sm,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: Row(
                  children: <Widget>[
                    // hitSize 须大于 box 对角，否则 CircleBorder+Clip 会裁掉方框上下边成「( )」。
                    ExcludeSemantics(
                      child: IgnorePointer(
                        child: M3ECheckbox(
                          value: isSelected,
                          onChanged: (_) {},
                          focusable: false,
                          boxSize: 18,
                          hitSize: 28,
                          targetSize: 28,
                        ),
                      ),
                    ),
                    SizedBox(width: theme.spacing.sm),
                    Expanded(child: nameText),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
