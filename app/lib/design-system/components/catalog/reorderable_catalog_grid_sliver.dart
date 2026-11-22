import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../layout/catalog_grid.dart';
import '../../layout/catalog_grid_metrics.dart';
import '../lists/reorder_exclude.dart';

SpringDescription _spring(double stiffness, double ratio) {
  return SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: stiffness,
    ratio: ratio,
  );
}

final SpringDescription _liftSpring = _spring(3800, 1);
final SpringDescription _shiftSpring = _spring(380, 0.8);

const double _kLiftOffset = 12;
const double _kAutoScrollEdge = 56;
const double _kAutoScrollMaxStep = 18;

/// Marks the overlay proxy build of [ReorderableCatalogGridSliver.itemBuilder].
///
/// Item builders that render [ComicCard] / [M3ECard] should set `dragged: true`
/// (e.g. [ComicCardVisualState.dragged]) when [active] is true.
class ReorderableCatalogDragProxyScope extends InheritedWidget {
  const ReorderableCatalogDragProxyScope({
    super.key,
    required this.active,
    required super.child,
  });

  final bool active;

  static bool maybeOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<
              ReorderableCatalogDragProxyScope
            >()
            ?.active ??
        false;
  }

  @override
  bool updateShouldNotify(ReorderableCatalogDragProxyScope oldWidget) {
    return active != oldWidget.active;
  }
}

/// 页内可拖拽排序的书库网格（[CatalogGridSliver] 几何 + 自研长按拖拽）。
///
/// - 长按 [kLongPressTimeout] 开始拖拽；按下后位移超过 [kTouchSlop] 取消。
/// - 槽位由固定 [CatalogGridLayout] 推算（均匀 cell），不依赖全量 GlobalKey。
/// - [onReorder] 使用 Flutter [ReorderCallback] 约定（配合 `applyReorder`）。
/// - [onEnterReorderMode]：浏览态长按时先回调（可同步进入模式），同一手势继续拖拽。
/// - [onDragSessionEnded]：投放 settle / 硬取消结束后调用（无论是否触发 [onReorder]）。
/// - 子项以 [itemKeyOf] 为 [ValueKey] + [SliverChildBuilderDelegate.findChildIndexCallback]
///   重排，避免按 index 原地更新导致封面 State 互换闪烁。
class ReorderableCatalogGridSliver extends StatefulWidget {
  const ReorderableCatalogGridSliver({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.onReorder,
    this.itemKeyOf,
    this.enabled = true,
    this.onEnterReorderMode,
    this.onDragSessionEnded,
    this.horizontalMargin,
    this.hasSubtitle = true,
  });

  final int itemCount;
  final CatalogGridItemBuilder itemBuilder;
  final ReorderCallback onReorder;
  final Object Function(int index)? itemKeyOf;

  /// 为 false 时不开始拖拽；仍可触发 [onEnterReorderMode]。
  final bool enabled;

  /// 长按且尚未处于可拖状态时调用（例如进入 Series reorder mode）。
  final VoidCallback? onEnterReorderMode;

  /// 拖拽会话结束（放下 settle 完成或硬取消）。在可选的 [onReorder] 之后调用。
  final VoidCallback? onDragSessionEnded;

  final double? horizontalMargin;
  final bool hasSubtitle;

  @override
  State<ReorderableCatalogGridSliver> createState() =>
      _ReorderableCatalogGridSliverState();
}

class _ReorderableCatalogGridSliverState
    extends State<ReorderableCatalogGridSliver>
    with TickerProviderStateMixin {
  final Map<Object, GlobalKey> _cellKeys = <Object, GlobalKey>{};

  late final AnimationController _lift = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _settle = AnimationController.unbounded(
    vsync: this,
  )..addStatusListener(_onSettleStatus);
  final Map<int, AnimationController> _offsets = <int, AnimationController>{};
  final Map<int, Offset> _offsetGoals = <int, Offset>{};

  int? _activePointer;
  Offset? _downGlobal;
  int? _downIndex;
  PointerDeviceKind _deviceKind = PointerDeviceKind.touch;
  Timer? _longPressTimer;
  VelocityTracker _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);

  int? _dragIndex;
  int? _targetIndex;
  int? _dropFrom;
  int? _dropTo;
  bool _settling = false;
  Size _dragSize = Size.zero;
  Offset _pointerGlobal = Offset.zero;
  Offset _grabGlobal = Offset.zero;
  Offset _settleFromGlobal = Offset.zero;
  Offset _settleToGlobal = Offset.zero;
  CatalogGridLayout? _layout;
  OverlayEntry? _overlay;
  Ticker? _autoScrollTicker;

  @override
  void didUpdateWidget(covariant ReorderableCatalogGridSliver oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemCount != widget.itemCount && _dragIndex != null) {
      _cancelDragHard();
    }
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    _detachPointerRouter();
    _stopAutoScroll();
    _removeOverlay();
    _lift.dispose();
    _settle.dispose();
    for (final AnimationController c in _offsets.values) {
      c.dispose();
    }
    super.dispose();
  }

  Object _idOf(int index) => widget.itemKeyOf?.call(index) ?? index;

  GlobalKey _cellKey(Object id) => _cellKeys.putIfAbsent(id, GlobalKey.new);

  void _onSettleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _settling) {
      _finishDrag();
    }
  }

  AnimationController _offsetCtrl(int index) {
    return _offsets.putIfAbsent(index, () {
      return AnimationController.unbounded(vsync: this);
    });
  }

  void _springTo(
    AnimationController controller,
    double target,
    SpringDescription spring,
  ) {
    controller.animateWith(
      SpringSimulation(spring, controller.value, target, controller.velocity),
    );
  }

  // ---- pointer ----

  bool _routingPointers = false;

  void _attachPointerRouter() {
    if (_routingPointers) {
      return;
    }
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointer);
    _routingPointers = true;
  }

  void _detachPointerRouter() {
    if (!_routingPointers) {
      return;
    }
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onGlobalPointer);
    _routingPointers = false;
  }

  void _onGlobalPointer(PointerEvent event) {
    if (event.pointer != _activePointer) {
      return;
    }
    if (event is PointerMoveEvent) {
      _onPointerMove(event);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _onPointerUp(event);
    }
  }

  void _onCellPointerDown(int index, PointerDownEvent event) {
    if (_dragIndex != null || _settling || widget.itemCount <= 1) {
      return;
    }
    final BuildContext? cellContext = _cellKey(_idOf(index)).currentContext;
    if (cellContext == null ||
        isPointerInReorderExclude(cellContext, event.position)) {
      return;
    }
    _activePointer = event.pointer;
    _downGlobal = event.position;
    _downIndex = index;
    _deviceKind = event.kind;
    _attachPointerRouter();
    _longPressTimer?.cancel();
    _longPressTimer = Timer(kLongPressTimeout, _onLongPressTimeout);
  }

  void _onLongPressTimeout() {
    final int? index = _downIndex;
    if (!mounted || _activePointer == null || index == null) {
      return;
    }
    widget.onEnterReorderMode?.call();
    if (!widget.enabled && widget.onEnterReorderMode == null) {
      return;
    }
    _startDrag(index);
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer || _settling) {
      return;
    }
    if (_dragIndex != null) {
      _velocity.addPosition(event.timeStamp, event.position);
      _updateDrag(event.position);
      _updateAutoScroll(event.position);
      return;
    }
    final Offset? down = _downGlobal;
    if (down != null && (event.position - down).distance > kTouchSlop) {
      _cancelLongPress();
    }
  }

  void _onPointerUp(PointerEvent event) {
    if (event.pointer != _activePointer) {
      return;
    }
    _cancelLongPress();
    _stopAutoScroll();
    _detachPointerRouter();
    _activePointer = null;
    _downGlobal = null;
    _downIndex = null;
    if (_dragIndex != null && !_settling) {
      _endDrag();
    }
  }

  void _cancelLongPress() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
  }

  // ---- geometry ----

  Offset _slotOrigin(int index, CatalogGridLayout layout) {
    final int cols = layout.crossAxisCount;
    final int row = index ~/ cols;
    final int col = index % cols;
    return Offset(
      col * (layout.cellWidth + layout.gutter),
      row * (layout.mainAxisExtent + layout.gutter),
    );
  }

  /// [from] 放到视觉槽 [to] 后，各逻辑下标的槽原点（相对网格内容区左上）。
  List<Offset> _layoutOrigins(int from, int to, CatalogGridLayout layout) {
    final List<int> order = <int>[
      for (int i = 0; i < widget.itemCount; i++)
        if (i != from) i,
    ]..insert(to.clamp(0, widget.itemCount - 1), from);
    final List<Offset> origins = List<Offset>.filled(
      widget.itemCount,
      Offset.zero,
    );
    for (int slot = 0; slot < order.length; slot++) {
      origins[order[slot]] = _slotOrigin(slot, layout);
    }
    return origins;
  }

  int _placementFor(int from, Offset localInContent, CatalogGridLayout layout) {
    final int cols = layout.crossAxisCount;
    final double strideX = layout.cellWidth + layout.gutter;
    final double strideY = layout.mainAxisExtent + layout.gutter;
    final int col = strideX <= 0
        ? 0
        : (localInContent.dx / strideX).floor().clamp(0, cols - 1);
    final int rows = (widget.itemCount + cols - 1) ~/ cols;
    final int row = strideY <= 0
        ? 0
        : (localInContent.dy / strideY).floor().clamp(0, math.max(0, rows - 1));
    return (row * cols + col).clamp(0, widget.itemCount - 1);
  }

  /// 网格内容区左上角全局坐标：由任一已挂载 cell 反推（Sliver 无 RenderBox host）。
  ///
  /// Cell 外包 [Transform.translate]；[RenderBox.localToGlobal] 含让位偏移，
  /// 必须减去 [_currentOffset]，否则拖到页首时 settle 目标会叠到第二槽。
  Offset? _contentOriginGlobal(CatalogGridLayout layout) {
    // Prefer the dragged cell: its shift offset is kept at zero during drag.
    final int? prefer = _dragIndex;
    final List<int> order = <int>[
      if (prefer != null) prefer,
      for (int i = 0; i < widget.itemCount; i++)
        if (i != prefer) i,
    ];
    for (final int i in order) {
      final RenderBox? box =
          _cellKey(_idOf(i)).currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize || !box.attached) {
        continue;
      }
      return box.localToGlobal(Offset.zero) -
          _slotOrigin(i, layout) -
          _currentOffset(i);
    }
    return null;
  }

  // ---- drag ----

  void _startDrag(int index) {
    final Offset? down = _downGlobal;
    final CatalogGridLayout? layout = _layout;
    if (down == null ||
        layout == null ||
        index < 0 ||
        index >= widget.itemCount) {
      return;
    }
    final RenderBox? box =
        _cellKey(_idOf(index)).currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return;
    }
    _dragSize = box.size;
    _pointerGlobal = down;
    final Offset cellGlobal = box.localToGlobal(Offset.zero);
    _grabGlobal = down - cellGlobal;
    _velocity = VelocityTracker.withKind(_deviceKind);

    _dragIndex = index;
    _targetIndex = index;
    unawaited(HapticFeedback.mediumImpact());

    _lift.value = 0;
    _springTo(_lift, 1, _liftSpring);
    _settle.value = 0;
    _offsetGoals.clear();
    for (final AnimationController c in _offsets.values) {
      c.value = 0;
    }
    _retarget(index, layout);
    _insertOverlay();
    setState(() {});
  }

  void _updateDrag(Offset global) {
    final int? from = _dragIndex;
    final CatalogGridLayout? layout = _layout;
    final Offset? contentOrigin = layout == null
        ? null
        : _contentOriginGlobal(layout);
    if (from == null || _settling || layout == null || contentOrigin == null) {
      return;
    }
    _pointerGlobal = global;
    final Offset proxyTopLeft = global - _grabGlobal;
    final Offset centerGlobal =
        proxyTopLeft + _dragSize.center(Offset.zero);
    final Offset local = centerGlobal - contentOrigin;
    final int to = _placementFor(from, local, layout);
    if (to != _targetIndex) {
      _targetIndex = to;
      unawaited(HapticFeedback.selectionClick());
      _retarget(from, layout);
    }
    _overlay?.markNeedsBuild();
    setState(() {});
  }

  final Map<int, Offset> _offsetFrom = <int, Offset>{};

  void _retarget(int from, CatalogGridLayout layout) {
    final int to = (_targetIndex ?? from).clamp(0, widget.itemCount - 1);
    final List<Offset> next = _layoutOrigins(from, to, layout);
    for (int i = 0; i < widget.itemCount; i++) {
      final Offset target = i == from
          ? Offset.zero
          : next[i] - _slotOrigin(i, layout);
      if (_offsetGoals[i] == target) {
        continue;
      }
      _springOffset(i, target);
    }
  }

  void _springOffset(int index, Offset target) {
    final AnimationController c = _offsetCtrl(index);
    _offsetFrom[index] = _currentOffset(index);
    _offsetGoals[index] = target;
    c.value = 0;
    _springTo(c, 1, _shiftSpring);
  }

  Offset _currentOffset(int index) {
    final AnimationController c = _offsetCtrl(index);
    return Offset.lerp(
          _offsetFrom[index] ?? Offset.zero,
          _offsetGoals[index] ?? Offset.zero,
          c.value.clamp(0.0, 1.0),
        ) ??
        Offset.zero;
  }

  Offset _proxyTopLeft(double lift) {
    return (_pointerGlobal - _grabGlobal) +
        Offset(_kLiftOffset * lift, _kLiftOffset * lift);
  }

  void _endDrag() {
    final int? from = _dragIndex;
    final CatalogGridLayout? layout = _layout;
    if (from == null || _settling || layout == null) {
      return;
    }
    final int to = (_targetIndex ?? from).clamp(0, widget.itemCount - 1);
    final Offset? contentOrigin = _contentOriginGlobal(layout);
    if (contentOrigin == null) {
      _finishDrag();
      return;
    }
    final List<Offset> next = _layoutOrigins(from, to, layout);
    _settleFromGlobal = _proxyTopLeft(_lift.value.clamp(0.0, 1.0));
    _settleToGlobal = contentOrigin + next[from];
    _dropFrom = from;
    _dropTo = to;

    final Offset travel = _settleToGlobal - _settleFromGlobal;
    setState(() => _settling = true);
    _overlay?.markNeedsBuild();
    if (travel.distance <= 1) {
      _finishDrag();
      return;
    }

    final Velocity velocity = _velocity.getVelocity();
    final double along =
        (velocity.pixelsPerSecond.dx * travel.dx +
            velocity.pixelsPerSecond.dy * travel.dy) /
        travel.distance;
    _settle.value = 0;
    _settle.animateWith(
      SpringSimulation(
        _shiftSpring,
        0,
        1,
        (along / travel.distance).clamp(-10.0, 10.0),
      ),
    );
  }

  void _finishDrag() {
    final int? from = _dropFrom;
    final int? to = _dropTo;
    if (!mounted) {
      return;
    }
    _settling = false;
    _dragIndex = null;
    _targetIndex = null;
    _dropFrom = null;
    _dropTo = null;
    _stopAutoScroll();
    _removeOverlay();

    _settle.stop();
    _settle.value = 0;
    _lift.stop();
    _lift.value = 0;
    // Clear goals before zeroing controllers: `_currentOffset` lerps from/to by
    // controller value; setting value=0 first would snap to `_offsetFrom`.
    _offsetGoals.clear();
    _offsetFrom.clear();
    for (final AnimationController c in _offsets.values) {
      c.stop();
      c.value = 0;
    }

    if (from != null && to != null && from != to) {
      widget.onReorder(from, to > from ? to + 1 : to);
    }
    widget.onDragSessionEnded?.call();
    setState(() {});
  }

  void _cancelDragHard() {
    final bool hadSession = _dragIndex != null || _settling;
    _cancelLongPress();
    _detachPointerRouter();
    _stopAutoScroll();
    _settling = false;
    _dragIndex = null;
    _targetIndex = null;
    _dropFrom = null;
    _dropTo = null;
    _activePointer = null;
    _downGlobal = null;
    _downIndex = null;
    _removeOverlay();
    _lift.stop();
    _lift.value = 0;
    _settle.stop();
    _settle.value = 0;
    _offsetGoals.clear();
    _offsetFrom.clear();
    for (final AnimationController c in _offsets.values) {
      c.stop();
      c.value = 0;
    }
    if (hadSession) {
      widget.onDragSessionEnded?.call();
    }
  }

  // ---- overlay / auto-scroll ----

  void _insertOverlay() {
    _removeOverlay();
    final OverlayState? overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      return;
    }
    _overlay = OverlayEntry(builder: _buildOverlayProxy);
    overlay.insert(_overlay!);
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
  }

  Widget _buildOverlayProxy(BuildContext overlayContext) {
    final int? from = _dragIndex;
    final CatalogGridLayout? layout = _layout;
    if (from == null || layout == null) {
      return const SizedBox.shrink();
    }
    final Widget content = IgnorePointer(
      child: ReorderableCatalogDragProxyScope(
        active: true,
        child: Builder(
          builder: (BuildContext proxyContext) {
            return SizedBox(
              width: _dragSize.width,
              height: _dragSize.height,
              child: widget.itemBuilder(proxyContext, from, layout),
            );
          },
        ),
      ),
    );

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_lift, _settle]),
      child: content,
      builder: (BuildContext context, Widget? child) {
        final double lift = _lift.value.clamp(0.0, 1.0);
        final Offset global = _settling
            ? (Offset.lerp(
                    _settleFromGlobal,
                    _settleToGlobal,
                    _settle.value.clamp(0.0, 1.0),
                  ) ??
                  _settleToGlobal)
            : _proxyTopLeft(lift);
        final OverlayState? overlay = Overlay.maybeOf(
          this.context,
          rootOverlay: true,
        );
        final RenderBox? overlayBox =
            overlay?.context.findRenderObject() as RenderBox?;
        final Offset local = overlayBox == null
            ? global
            : overlayBox.globalToLocal(global);
        return Positioned(
          left: local.dx,
          top: local.dy,
          width: _dragSize.width,
          height: _dragSize.height,
          child: child!,
        );
      },
    );
  }

  void _updateAutoScroll(Offset global) {
    final ScrollableState? scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) {
      _stopAutoScroll();
      return;
    }
    final RenderBox? box =
        scrollable.context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      _stopAutoScroll();
      return;
    }
    final Offset local = box.globalToLocal(global);
    final double h = box.size.height;
    double delta = 0;
    if (local.dy < _kAutoScrollEdge) {
      final double t = (1 - local.dy / _kAutoScrollEdge).clamp(0.0, 1.0);
      delta = -_kAutoScrollMaxStep * t;
    } else if (local.dy > h - _kAutoScrollEdge) {
      final double t =
          (1 - (h - local.dy) / _kAutoScrollEdge).clamp(0.0, 1.0);
      delta = _kAutoScrollMaxStep * t;
    }
    if (delta.abs() < 0.5) {
      _stopAutoScroll();
      return;
    }
    _autoScrollDelta = delta;
    _autoScrollTicker ??= createTicker((_) {
      final ScrollableState? s = Scrollable.maybeOf(context);
      if (s == null || _dragIndex == null) {
        _stopAutoScroll();
        return;
      }
      final ScrollPosition position = s.position;
      final double next = (position.pixels + _autoScrollDelta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (next != position.pixels) {
        position.jumpTo(next);
        _updateDrag(_pointerGlobal);
      }
    })..start();
  }

  double _autoScrollDelta = 0;

  void _stopAutoScroll() {
    _autoScrollTicker?.dispose();
    _autoScrollTicker = null;
    _autoScrollDelta = 0;
  }

  // ---- build ----

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (BuildContext context, constraints) {
        final M3ESpacing spacing = M3ETheme.of(context).spacing;
        final CatalogGridLayout layout = CatalogGridMetrics.resolve(
          viewportWidth: constraints.crossAxisExtent,
          spacing: spacing,
          horizontalMargin: widget.horizontalMargin,
          hasSubtitle: widget.hasSubtitle,
        );
        _layout = layout;

        return SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: layout.horizontalMargin),
          sliver: SliverGrid(
            gridDelegate: catalogGridDelegate(layout),
            delegate: SliverChildBuilderDelegate(
              (BuildContext context, int index) {
                final Object id = _idOf(index);
                return CatalogGridCell(
                  key: ValueKey<Object>(id),
                  child: _GridCell(
                    state: this,
                    index: index,
                    layout: layout,
                  ),
                );
              },
              childCount: widget.itemCount,
              findChildIndexCallback: (Key key) {
                if (key is! ValueKey) {
                  return null;
                }
                final Object? id = key.value;
                for (int i = 0; i < widget.itemCount; i++) {
                  if (_idOf(i) == id) {
                    return i;
                  }
                }
                return null;
              },
              addAutomaticKeepAlives: true,
            ),
          ),
        );
      },
    );
  }
}

class _GridCell extends StatelessWidget {
  const _GridCell({
    required this.state,
    required this.index,
    required this.layout,
  });

  final _ReorderableCatalogGridSliverState state;
  final int index;
  final CatalogGridLayout layout;

  @override
  Widget build(BuildContext context) {
    final Object id = state._idOf(index);
    final Widget card = KeyedSubtree(
      key: state._cellKey(id),
      child: state.widget.itemBuilder(context, index, layout),
    );
    final Widget listening = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (PointerDownEvent event) =>
          state._onCellPointerDown(index, event),
      child: card,
    );

    if (state._dragIndex == index) {
      return IgnorePointer(
        child: Opacity(opacity: 0, child: listening),
      );
    }
    return AnimatedBuilder(
      animation: state._offsetCtrl(index),
      child: listening,
      builder: (BuildContext context, Widget? child) {
        return Transform.translate(
          offset: state._currentOffset(index),
          child: child,
        );
      },
    );
  }
}
