import '../actions/app_icon_button.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../layout/breakpoints.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

/// 管理/列表页 dense 搜索：compact 近全宽；其余断点左对齐并限制最大宽度。
///
/// 有 [matchCountLabel] 时在搜索框右侧渲染过滤结果数。
///
/// **Clear 同步**：自绘尾部清除钮只调 [TextEditingController.clear]，不走
/// [M3ESearchBar.onChanged]；因此本组件监听 [controller]，保证清空也会通知业务层。
///
/// **[notifyOnChange]**：为 true（默认）时每次文本变化都调用 [onChanged]；为 false 时
/// 仅在清空或 [onSubmitted]（回车）时通知，供「回车搜索」场景使用。
///
/// **指针再聚焦**：桌面 [EditableText.selectAllOnFocus] 默认为 true；MD3E 在
/// `onPointerDown` 里先 [FocusNode.requestFocus]（外部聚焦），会先全选。
/// 外层 [Listener] 晚于内层收到同一 pointerDown，故在外层回调里（此时往往已
/// 聚焦并全选）立刻收成末尾折叠选区，避免闪一下全选；Tab 聚焦无 pointer，保留全选。
class AppDenseSearchBar extends StatefulWidget {
  const AppDenseSearchBar({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    this.onSubmitted,
    this.notifyOnChange = true,
    this.matchCountLabel,
    this.focusNode,
  });

  /// 非 compact 最大宽度（短于 MD3E 默认 720）。
  static const double maxWidth = 360;

  /// 容器高度。过低会被 [M3ESliverSearchBar] 的 ClipRect 裁切字与 clear 按钮。
  static const double height = 48;

  /// 尾部清除图标尺寸（小于默认 md IconButton）。
  static const double clearIconSize = 16;

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hintText;
  final ValueChanged<String> onChanged;

  /// 回车提交；为 null 时不挂 [M3ESearchBar.onSubmitted]。
  final ValueChanged<String>? onSubmitted;

  /// 为 false 时不在逐字输入时调用 [onChanged]（清空仍通知）。
  final bool notifyOnChange;

  /// 过滤中时展示在搜索框右侧；为 null 时不占位。
  final String? matchCountLabel;

  @override
  State<AppDenseSearchBar> createState() => _AppDenseSearchBarState();
}

class _AppDenseSearchBarState extends State<AppDenseSearchBar> {
  late String _lastEmitted;
  FocusNode? _ownedFocusNode;
  bool _pointerDown = false;
  bool _collapseSelectAllForPointerFocus = false;
  bool _focusListenerAttached = false;

  FocusNode get _focusNode => widget.focusNode ?? _ownedFocusNode!;

  @override
  void initState() {
    super.initState();
    _lastEmitted = widget.controller.text;
    widget.controller.addListener(_handleControllerTick);
    if (widget.focusNode == null) {
      _ownedFocusNode = FocusNode(debugLabel: 'denseSearch');
    }
    // 等 [M3ESearchBar]/EditableText 注册完 focus listener 后再挂，才能在全选之后改选区。
    SchedulerBinding.instance.addPostFrameCallback(
      (_) => _ensureFocusListener(),
    );
  }

  @override
  void didUpdateWidget(covariant AppDenseSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleControllerTick);
      _lastEmitted = widget.controller.text;
      widget.controller.addListener(_handleControllerTick);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      _detachFocusListener(oldWidget.focusNode ?? _ownedFocusNode);
      if (widget.focusNode == null && _ownedFocusNode == null) {
        _ownedFocusNode = FocusNode(debugLabel: 'denseSearch');
      } else if (widget.focusNode != null && _ownedFocusNode != null) {
        _ownedFocusNode!.dispose();
        _ownedFocusNode = null;
      }
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => _ensureFocusListener(),
      );
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerTick);
    _detachFocusListener(_focusNode);
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  void _ensureFocusListener() {
    if (!mounted || _focusListenerAttached) {
      return;
    }
    _focusNode.addListener(_handleFocusForPointerRefocus);
    _focusListenerAttached = true;
  }

  void _detachFocusListener(FocusNode? node) {
    if (!_focusListenerAttached || node == null) {
      return;
    }
    node.removeListener(_handleFocusForPointerRefocus);
    _focusListenerAttached = false;
  }

  void _handleControllerTick() {
    if (_collapseSelectAllForPointerFocus) {
      _collapseSelectAllIfNeeded();
    }
    final String text = widget.controller.text;
    if (text == _lastEmitted) {
      return;
    }
    _lastEmitted = text;
    if (widget.notifyOnChange || text.isEmpty) {
      widget.onChanged(text);
    }
  }

  void _handleFocusForPointerRefocus() {
    if (!_focusNode.hasFocus) {
      _pointerDown = false;
      _collapseSelectAllForPointerFocus = false;
      return;
    }
    // 仅当外层 pointer 已先置位时处理（少见：事件序与 MD3E 相反）。
    // 常见路径见 [_handlePointerDown]：内层先聚焦全选，外层再收选区。
    if (!_pointerDown) {
      return;
    }
    _armPointerSelectAllCollapse();
  }

  /// MD3E 内层 `onPointerDown` 先于外层触发：通常已 requestFocus 并全选。
  /// 外层回调里立刻收选区，赶在本帧绘制前消除闪烁。
  void _handlePointerDown(PointerDownEvent _) {
    _pointerDown = true;
    if (_focusNode.hasFocus) {
      _armPointerSelectAllCollapse();
    }
  }

  void _armPointerSelectAllCollapse() {
    _collapseSelectAllForPointerFocus = true;
    _collapseSelectAllIfNeeded();
    scheduleMicrotask(() {
      if (!mounted) {
        return;
      }
      _collapseSelectAllIfNeeded();
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _collapseSelectAllForPointerFocus = false;
        _pointerDown = false;
      });
    });
  }

  void _collapseSelectAllIfNeeded() {
    final String text = widget.controller.text;
    if (text.isEmpty) {
      return;
    }
    final TextSelection selection = widget.controller.selection;
    final bool looksLikeSelectAll =
        selection.baseOffset == 0 && selection.extentOffset == text.length;
    if (!looksLikeSelectAll) {
      return;
    }
    widget.controller.selection = TextSelection.collapsed(offset: text.length);
  }

  void _handleSubmitted(String value) {
    widget.onSubmitted?.call(value);
  }

  void _clear() {
    widget.controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3ESearchBarTheme denseBarTheme = theme.searchBarTheme.copyWith(
      minHeight: AppDenseSearchBar.height,
      maxWidth: AppDenseSearchBar.maxWidth,
      iconSize: AppDenseSearchBar.clearIconSize,
      tapTargetSize: 32,
      leadingSpace: 4,
      trailingSpace: 4,
    );
    final TextStyle denseLabel = theme.typeScale.bodyMedium.copyWith(
      color: theme.colorScheme.onSurface,
    );
    final TextStyle denseHint = theme.typeScale.bodyMedium.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final TextStyle matchStyle = theme.typeScale.labelLarge.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

    return M3ETheme(
      data: theme.copyWith(searchBarTheme: denseBarTheme),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final String? matchLabel = widget.matchCountLabel;
          final bool showMatch = matchLabel != null && matchLabel.isNotEmpty;
          const double matchGap = 12;
          final double available = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : math.min(
                  AppDenseSearchBar.maxWidth,
                  MediaQuery.sizeOf(context).width,
                );
          final TextPainter countMeasure = TextPainter(
            text: TextSpan(text: matchLabel ?? '', style: matchStyle),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          final double countWidth = countMeasure.width.ceilToDouble();
          countMeasure.dispose();
          final double minimumBarWidth = math.min(available, 240);
          final bool stackCount =
              showMatch && available < minimumBarWidth + matchGap + countWidth;
          final double matchReserve = showMatch && !stackCount
              ? matchGap + countWidth
              : 0;
          final double desiredBarWidth = math.max(0, available - matchReserve);
          final double barWidth = available < Breakpoints.medium
              ? desiredBarWidth
              : math.min(AppDenseSearchBar.maxWidth, desiredBarWidth);
          final double height = AppDenseSearchBar.height;

          final Widget searchBar = Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _handlePointerDown,
            child: SizedBox(
              width: barWidth,
              height: height,
              child: ListenableBuilder(
                listenable: widget.controller,
                builder: (BuildContext context, Widget? _) {
                  final bool showClear = widget.controller.text.isNotEmpty;
                  return M3ESearchBar(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    hintText: widget.hintText,
                    leading: const Icon(M3EIcons.search, size: 20),
                    trailing: showClear
                        ? <Widget>[
                            AppIconButton(
                              variant: M3EIconButtonVariant.standard,
                              size: M3EIconButtonSize.xs,
                              icon: const Icon(
                                M3EIcons.close,
                                size: AppDenseSearchBar.clearIconSize,
                              ),
                              tooltip: MaterialLocalizations.of(context)
                                  .clearButtonTooltip,
                              onPressed: _clear,
                            ),
                          ]
                        : null,
                    enabled: true,
                    expandOnFocus: true,
                    showClearButton: false,
                    margin: 0,
                    focusedMargin: 0,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _handleSubmitted,
                    textStyle: WidgetStatePropertyAll<TextStyle>(denseLabel),
                    hintStyle: WidgetStatePropertyAll<TextStyle>(denseHint),
                    constraints: BoxConstraints(
                      minWidth: barWidth,
                      maxWidth: barWidth,
                      minHeight: height,
                      maxHeight: height,
                    ),
                  );
                },
              ),
            ),
          );

          final Widget? count = showMatch
              ? Text(matchLabel, style: matchStyle, softWrap: true)
              : null;
          if (stackCount) {
            return SizedBox(
              width: available,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  searchBar,
                  const SizedBox(height: 8),
                  count!,
                ],
              ),
            );
          }
          return SizedBox(
            width: available,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                searchBar,
                if (count != null) ...<Widget>[
                  const SizedBox(width: matchGap),
                  Flexible(child: count),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
