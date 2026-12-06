import 'dart:async';

import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'outlined_text_field_selection_scope.dart';

import 'package:material_3_expressive/components/text_fields/components/m3e_text_field_container_painter.dart';
import 'package:material_3_expressive/components/text_fields/components/m3e_text_field_label.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:motor/motor.dart';

/// Builds the editable region inside [OutlinedTextFieldShell].
typedef OutlinedTextFieldInputBuilder = Widget Function(
  BuildContext context,
  M3ETextFieldColors colors,
  M3ETextFieldTheme fieldTheme,
  TextStyle inputStyle,
);

typedef OutlinedTextFieldTrailingBuilder = Widget Function(
  BuildContext context,
  M3ETextFieldColors colors,
  M3ETextFieldTheme fieldTheme,
);

/// Outlined `M3ETextField` shell with a custom input slot.
///
/// Container paint, notch, floating label, hover, and keyboard focus ring follow
/// `material_3_expressive` `M3ETextField` (outlined). Used for composable
/// inputs ([TagInputField]); ordinary fields use [OutlinedTextField].
class OutlinedTextFieldShell extends StatefulWidget {
  const OutlinedTextFieldShell({
    super.key,
    required this.label,
    required this.focusNode,
    required this.inputBuilder,
    this.enabled = true,
    this.isPopulated = false,
    this.leading,
    this.trailing,
    this.trailingBuilder,
    this.onTapOutside,
    this.fieldTheme,
    this.selectionController,
    this.editableTextKey,
    this.iconSlotAlignment = M3ETextFieldSlotAlignment.center,
    this.chipFirstLineLayout = false,
    this.appearanceFocused = false,
    this.tapRegionGroupId,
  });

  final String label;
  final FocusNode focusNode;
  final OutlinedTextFieldInputBuilder inputBuilder;
  final bool enabled;
  final bool isPopulated;
  final Widget? leading;
  final Widget? trailing;
  final OutlinedTextFieldTrailingBuilder? trailingBuilder;
  final TapRegionCallback? onTapOutside;
  final M3ETextFieldTheme? fieldTheme;
  final TextEditingController? selectionController;
  final GlobalKey<EditableTextState>? editableTextKey;
  final M3ETextFieldSlotAlignment iconSlotAlignment;

  /// Chip + 内联输入：内容区自管 inset，trailing 与 M3E 一致（固定 min 高度槽 + Center）。
  final bool chipFirstLineLayout;

  /// 为 true 时描边/容器色按 focused 解析（浮层选 chip 时避免失焦闪一下）。
  final bool appearanceFocused;

  /// 与浮层候选面板共用的 [TapRegion] group，避免点选选项触发 tap-outside 失焦。
  final Object? tapRegionGroupId;

  @override
  State<OutlinedTextFieldShell> createState() => _OutlinedTextFieldShellState();
}

class _OutlinedTextFieldShellState extends State<OutlinedTextFieldShell>
    with TickerProviderStateMixin {
  bool _hovered = false;
  bool _focused = false;
  bool _showFocusRing = false;
  late final SingleMotionController _labelMotion = SingleMotionController(
    motion: _springOf(M3EMotion.spatialFast),
    vsync: this,
  );
  late final SingleMotionController _effectsMotion = SingleMotionController(
    motion: _springOf(M3EMotion.effectsFast),
    vsync: this,
    initialValue: 1,
  );
  late final Listenable _motion = Listenable.merge(<Listenable>[
    _labelMotion,
    _effectsMotion,
  ]);
  double? _floatTarget;
  M3ETextFieldColors? _fromColors;
  M3ETextFieldColors? _toColors;

  static SpringMotion _springOf(M3ESpring spring) =>
      SpringMotion(spring.toDescription(), snapToEnd: true);

  @override
  void initState() {
    super.initState();
    _focused = widget.focusNode.hasFocus;
    widget.focusNode.addListener(_handleFocusChange);
    FocusManager.instance.addHighlightModeListener(_handleHighlightModeChange);
    M3EFocusInteraction.instance.addListener(_handleFocusInteractionChanged);
    _showFocusRing = _resolveShowFocusRing();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_toColors == null) {
      _syncVisuals(animate: false);
    }
  }

  @override
  void didUpdateWidget(OutlinedTextFieldShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.appearanceFocused != widget.appearanceFocused) {
      _syncVisuals(animate: false);
    }
    if (oldWidget.enabled != widget.enabled) {
      _syncVisuals();
      return;
    }
    if (oldWidget.isPopulated != widget.isPopulated) {
      _syncVisuals(animate: false);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_handleFocusChange);
    FocusManager.instance.removeHighlightModeListener(
      _handleHighlightModeChange,
    );
    M3EFocusInteraction.instance.removeListener(_handleFocusInteractionChanged);
    _labelMotion.dispose();
    _effectsMotion.dispose();
    super.dispose();
  }

  /// [appearanceFocused] 也抬起缺口标签，避免浮层/chip 操作瞬间失焦时标签掉进字段再浮起。
  bool get _floating =>
      ((_focused || widget.appearanceFocused) && widget.enabled) ||
      widget.isPopulated;

  M3ETextFieldColors get _currentColors {
    final M3ETextFieldColors to = _toColors!;
    return M3ETextFieldColors.lerp(
      _fromColors ?? to,
      to,
      _effectsMotion.value.clamp(0, 1),
    );
  }

  M3ETextFieldTheme _fieldThemeOf(M3EThemeData theme) =>
      widget.fieldTheme ?? theme.textFieldTheme;

  /// Chip 组合字段已有 outlined 聚焦描边；再画 [M3EFocusRing] 会像「双边框」（尤其 ↑/↓ 切到 keyboard highlight 时）。
  bool _resolveShowFocusRing() {
    if (widget.chipFirstLineLayout) {
      return false;
    }
    return M3EFocusRing.shouldShow(widget.focusNode, context);
  }

  M3ETextFieldStates get _states => M3ETextFieldStates(
    enabled: widget.enabled,
    hovered: _hovered,
    focused: _focused || widget.appearanceFocused,
    error: false,
  );

  void _syncVisuals({bool animate = true}) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3ETextFieldTheme fieldTheme = _fieldThemeOf(theme);
    final bool instant =
        !animate || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    _labelMotion.motion = _springOf(fieldTheme.labelSpring);
    _effectsMotion.motion = _springOf(fieldTheme.effectsSpring);

    final double float = _floating ? 1 : 0;
    if (_floatTarget != float) {
      _floatTarget = float;
      if (instant) {
        _labelMotion.value = float;
      } else {
        unawaited(_labelMotion.animateTo(float));
      }
    }

    final M3ETextFieldColors colors = fieldTheme.resolveColors(
      theme.colorScheme,
      variant: M3ETextFieldVariant.outlined,
      states: _states,
    );
    if (colors == _toColors) {
      return;
    }
    _fromColors = _toColors == null ? colors : _currentColors;
    _toColors = colors;
    if (instant) {
      _effectsMotion.value = 1;
    } else {
      unawaited(_effectsMotion.animateTo(1, from: 0));
    }
  }

  void _handleFocusChange() {
    setState(() {
      _focused = widget.focusNode.hasFocus;
      _showFocusRing = _resolveShowFocusRing();
      _syncVisuals();
    });
  }

  void _handleHighlightModeChange(FocusHighlightMode mode) {
    if (!mounted) {
      return;
    }
    final bool show = _resolveShowFocusRing();
    if (show != _showFocusRing) {
      setState(() => _showFocusRing = show);
    }
  }

  void _handleFocusInteractionChanged() {
    if (!mounted) {
      return;
    }
    final bool show = _resolveShowFocusRing();
    if (_showFocusRing != show) {
      setState(() => _showFocusRing = show);
    }
  }

  void _updateHover({required bool hovered}) {
    if (_hovered == hovered) {
      return;
    }
    setState(() {
      _hovered = hovered;
      _syncVisuals();
    });
  }

  _TextFieldNotch _notch(
    M3EThemeData theme,
    M3ETextFieldTheme fieldTheme,
    double labelStart,
    double progress,
  ) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: M3ETextFieldLabel.compose(widget.label, isRequired: false),
        style: fieldTheme.resolveFloatingLabelStyle(theme.typeScale),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final double full = painter.width + fieldTheme.notchPadding * 2;
    painter.dispose();
    final double width = full * progress.clamp(0, 1);
    return _TextFieldNotch(
      labelStart - fieldTheme.notchPadding + (full - width) / 2,
      width,
    );
  }

  @override
  Widget build(BuildContext context) {
    final M3EThemeData theme = M3ETheme.of(context);
    final M3ETextFieldTheme fieldTheme = _fieldThemeOf(theme);
    final int density = fieldTheme.density;
    final double height = fieldTheme.heightFor(density);
    final double start = widget.leading == null
        ? fieldTheme.horizontalPadding
        : fieldTheme.iconSlotWidth + fieldTheme.iconSlotTextPadding;
    final double end =
        (widget.trailing == null && widget.trailingBuilder == null
        ? fieldTheme.horizontalPadding
        : fieldTheme.iconSlotWidth + fieldTheme.iconSlotTextPadding);

    final Widget container = ListenableBuilder(
      listenable: _motion,
      builder: (BuildContext context, Widget? _) {
        final M3ETextFieldColors colors = _currentColors;
        final double progress = _labelMotion.value;
        final _TextFieldNotch notch = _notch(
          theme,
          fieldTheme,
          start,
          progress,
        );
        final TextStyle inputStyle = fieldTheme
            .resolveInputStyle(theme.typeScale)
            .copyWith(color: colors.inputText);

        return CustomPaint(
          painter: M3ETextFieldContainerPainter(
            outlined: true,
            shape: fieldTheme.outlinedShape,
            containerColor: colors.container,
            stateLayerColor: colors.stateLayer,
            strokeColor: colors.stroke,
            strokeWidth: colors.strokeWidth,
            textDirection: Directionality.of(context),
            notchStart: notch.start,
            notchWidth: notch.width,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: height),
                child: Row(
                  crossAxisAlignment: _crossAxisFor(widget.iconSlotAlignment),
                  children: <Widget>[
                    _LeadingSlot(
                      fieldTheme: fieldTheme,
                      colors: colors,
                      height: height,
                      leading: widget.leading,
                    ),
                    Expanded(
                      child: _InputSlot(
                        fieldTheme: fieldTheme,
                        colors: colors,
                        height: height,
                        inputStyle: inputStyle,
                        alignment: widget.iconSlotAlignment,
                        chipFirstLineLayout: widget.chipFirstLineLayout,
                        inputBuilder: widget.inputBuilder,
                      ),
                    ),
                    _TrailingSlot(
                      fieldTheme: fieldTheme,
                      colors: colors,
                      height: height,
                      trailing: widget.trailing,
                      trailingBuilder: widget.trailingBuilder,
                    ),
                  ],
                ),
              ),
              _ShellLabel(
                theme: theme,
                fieldTheme: fieldTheme,
                colors: colors,
                label: widget.label,
                height: height,
                start: start,
                end: end,
                progress: progress,
              ),
            ],
          ),
        );
      },
    );

    final double floatingLine = M3ETextFieldTheme.lineHeightOf(
      fieldTheme.resolveFloatingLabelStyle(theme.typeScale),
    );

    final Widget shellSurface = widget.chipFirstLineLayout
        ? container
        : M3EFocusRing(
            focused: _showFocusRing,
            radius: fieldTheme.outlinedShape,
            color: _toColors?.focusRing,
            width: fieldTheme.focusRingWidth,
            gap: fieldTheme.focusRingGap,
            child: container,
          );

    final Widget interactive = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) =>
          M3EFocusInteraction.instance.notePointerInteraction(immediate: true),
      child: shellSurface,
    );

    final bool useSelectionGestures =
        widget.selectionController != null && widget.editableTextKey != null;

    return TextFieldTapRegion(
      enabled: widget.enabled,
      groupId: widget.tapRegionGroupId,
      onTapOutside:
          widget.onTapOutside ?? M3EFocus.tapOutsideHandler(widget.focusNode),
      child: Padding(
        padding: EdgeInsets.only(top: floatingLine / 2),
        child: ExcludeFocus(
          excluding: !widget.enabled,
          child: MouseRegion(
            cursor: widget.enabled
                ? SystemMouseCursors.text
                : SystemMouseCursors.basic,
            onEnter: (_) => _updateHover(hovered: true),
            onExit: (_) => _updateHover(hovered: false),
            child: useSelectionGestures
                ? OutlinedTextFieldSelectionScope(
                    focusNode: widget.focusNode,
                    controller: widget.selectionController!,
                    enabled: widget.enabled,
                    editableTextKey: widget.editableTextKey!,
                    child: interactive,
                  )
                : interactive,
          ),
        ),
      ),
    );
  }

  static CrossAxisAlignment _crossAxisFor(M3ETextFieldSlotAlignment alignment) {
    return switch (alignment) {
      M3ETextFieldSlotAlignment.firstLine => CrossAxisAlignment.start,
      M3ETextFieldSlotAlignment.center => CrossAxisAlignment.center,
      M3ETextFieldSlotAlignment.bottom => CrossAxisAlignment.end,
    };
  }
}

class _InputSlot extends StatelessWidget {
  const _InputSlot({
    required this.fieldTheme,
    required this.colors,
    required this.height,
    required this.inputStyle,
    required this.alignment,
    required this.chipFirstLineLayout,
    required this.inputBuilder,
  });

  final M3ETextFieldTheme fieldTheme;
  final M3ETextFieldColors colors;
  final double height;
  final TextStyle inputStyle;
  final M3ETextFieldSlotAlignment alignment;
  final bool chipFirstLineLayout;
  final OutlinedTextFieldInputBuilder inputBuilder;

  @override
  Widget build(BuildContext context) {
    final double inputLine = M3ETextFieldTheme.lineHeightOf(inputStyle);
    final double centered = (height - inputLine) / 2;
    final EdgeInsets padding = switch (alignment) {
      M3ETextFieldSlotAlignment.firstLine when chipFirstLineLayout =>
        EdgeInsets.zero,
      M3ETextFieldSlotAlignment.firstLine => EdgeInsets.symmetric(
        vertical: centered,
      ),
      M3ETextFieldSlotAlignment.center || M3ETextFieldSlotAlignment.bottom =>
        EdgeInsets.symmetric(vertical: centered),
    };
    return Padding(
      padding: padding,
      child: inputBuilder(context, colors, fieldTheme, inputStyle),
    );
  }
}

class _ShellLabel extends StatelessWidget {
  const _ShellLabel({
    required this.theme,
    required this.fieldTheme,
    required this.colors,
    required this.label,
    required this.height,
    required this.start,
    required this.end,
    required this.progress,
  });

  final M3EThemeData theme;
  final M3ETextFieldTheme fieldTheme;
  final M3ETextFieldColors colors;
  final String label;
  final double height;
  final double start;
  final double end;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final TextStyle resting = fieldTheme.resolveLabelStyle(theme.typeScale);
    final TextStyle floating = fieldTheme.resolveFloatingLabelStyle(
      theme.typeScale,
    );
    final double restingTop =
        (height - M3ETextFieldTheme.lineHeightOf(resting)) / 2;
    final double floatingTop = -M3ETextFieldTheme.lineHeightOf(floating) / 2;
    return PositionedDirectional(
      start: start,
      end: end,
      top: lerpDouble(restingTop, floatingTop, progress),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        heightFactor: 1,
        child: IgnorePointer(
          child: M3ETextFieldLabel(
            text: label,
            progress: progress,
            restingStyle: resting,
            floatingStyle: floating,
            color: colors.label,
          ),
        ),
      ),
    );
  }
}

class _LeadingSlot extends StatelessWidget {
  const _LeadingSlot({
    required this.fieldTheme,
    required this.colors,
    required this.height,
    required this.leading,
  });

  final M3ETextFieldTheme fieldTheme;
  final M3ETextFieldColors colors;
  final double height;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final Widget? slot = leading;
    if (slot == null) {
      return SizedBox(width: fieldTheme.horizontalPadding);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: fieldTheme.iconSlotWidth,
          height: height,
          child: Center(
            child: IconTheme.merge(
              data: IconThemeData(
                color: colors.leadingIcon,
                size: fieldTheme.iconSize,
              ),
              child: slot,
            ),
          ),
        ),
        SizedBox(width: fieldTheme.iconSlotTextPadding),
      ],
    );
  }
}

class _TrailingSlot extends StatelessWidget {
  const _TrailingSlot({
    required this.fieldTheme,
    required this.colors,
    required this.height,
    required this.trailing,
    required this.trailingBuilder,
  });

  final M3ETextFieldTheme fieldTheme;
  final M3ETextFieldColors colors;
  final double height;
  final Widget? trailing;
  final OutlinedTextFieldTrailingBuilder? trailingBuilder;

  @override
  Widget build(BuildContext context) {
    final Widget? slot =
        trailingBuilder?.call(context, colors, fieldTheme) ?? trailing;
    if (slot == null) {
      return SizedBox(width: fieldTheme.horizontalPadding);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(width: fieldTheme.iconSlotTextPadding),
        SizedBox(
          width: fieldTheme.iconSlotWidth,
          height: height,
          child: Center(
            child: IconTheme.merge(
              data: IconThemeData(
                color: colors.trailingIcon,
                size: fieldTheme.iconSize,
              ),
              child: slot,
            ),
          ),
        ),
      ],
    );
  }
}

@immutable
class _TextFieldNotch {
  const _TextFieldNotch(this.start, this.width);

  final double start;
  final double width;
}
