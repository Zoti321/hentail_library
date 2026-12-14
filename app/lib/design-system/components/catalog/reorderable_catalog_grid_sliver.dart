import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../layout/catalog_grid.dart';
import '../../layout/catalog_grid_metrics.dart';
import '../../motion/app_motion.dart';
import '../lists/reorder_exclude.dart';
import '../overlays/overlay_route_scope.dart';

import 'reorderable_catalog_drag_proxy_scope.dart';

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
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final GlobalKey _gridKey = GlobalKey();
  final Map<Object, GlobalKey> _cellKeys = <Object, GlobalKey>{};

  late final AnimationController _lift = AnimationController.unbounded(
    vsync: this,
  );
  late final AnimationController _settle = AnimationController.unbounded(
    vsync: this,
  )..addStatusListener(_onSettleStatus);
  final Map<int, AnimationController> _offsets = <int, AnimationController>{};
  final Map<int, Offset> _offsetGoals = <int, Offset>{};

  DelayedMultiDragGestureRecognizer? _recognizer;
  List<Object>? _dragOrder;
  int? _dragIndex;
  int? _targetIndex;
  int? _dropFrom;
  int? _dropTo;
  bool _settling = false;
  Size _dragSize = Size.zero;

  Offset _grabGlobal = Offset.zero;
  Offset _settleFromGlobal = Offset.zero;
  Offset _settleToGlobal = Offset.zero;
  CatalogGridLayout? _layout;
  final ValueNotifier<Offset> _dragPosition = ValueNotifier(Offset.zero);
  OverlayEntry? _overlay;
  Ticker? _autoScrollTicker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() => _cancelDragHard();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _cancelDragHard();
  }

  @override
  void didUpdateWidget(covariant ReorderableCatalogGridSliver oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ids = List.generate(widget.itemCount, _idOf).toSet();
    _cellKeys.removeWhere((id, _) => !ids.contains(id));
    if (!_canDrag || (oldWidget.enabled && !widget.enabled) || !_sameOrder()) {
      _cancelDragHard();
    }
  }

  bool _sameOrder() {
    final order = _dragOrder;
    if (order == null) return true;
    if (order.length != widget.itemCount) return false;
    for (int i = 0; i < order.length; i++) {
      if (_idOf(i) != order[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recognizer?.dispose();
    _stopAutoScroll();
    _removeOverlay();
    _dragPosition.dispose();
    _lift.dispose();
    _settle.dispose();
    for (final AnimationController c in _offsets.values) {
      c.dispose();
    }
    super.dispose();
  }

  Object _idOf(int index) => widget.itemKeyOf?.call(index) ?? index;

  int? _findChildIndex(Key key) {
    if (key is! ValueKey) return null;
    final Object? id = key.value;
    for (int i = 0; i < widget.itemCount; i++) {
      if (_idOf(i) == id) return i;
    }
    return null;
  }

  GlobalKey _cellKey(Object id) => _cellKeys.putIfAbsent(id, GlobalKey.new);

  void _onSettleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _settling) {
      _finishDrag();
    }
  }

  AnimationController _offsetCtrl(int index) {
    return _offsets.putIfAbsent(index, () {
      final from = _dragIndex;
      if (from != null) {
        final shift = _shiftFor(index, from, _targetIndex!, _layout!);
        _offsetGoals[index] = _offsetFrom[index] = shift;
      }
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

  bool get _canDrag =>
      widget.itemCount > 1 &&
      (widget.enabled || widget.onEnterReorderMode != null);

  void _onCellPointerDown(int index, PointerDownEvent event) {
    if (_dragIndex != null || !_canDrag || event.buttons != kPrimaryButton) {
      return;
    }
    final Object id = _idOf(index);
    final BuildContext? cellContext = _cellKey(id).currentContext;
    if (cellContext == null ||
        isPointerInReorderExclude(cellContext, event.position)) {
      return;
    }
    // Participate in the arena so a scroll or card tap cannot also win.
    _recognizer?.dispose();
    _recognizer = DelayedMultiDragGestureRecognizer(debugOwner: this)
      ..gestureSettings = MediaQuery.gestureSettingsOf(context)
      ..onStart = (Offset down) {
        if (!_canDrag || index >= widget.itemCount || _idOf(index) != id) {
          return null;
        }
        return _startDrag(index, down);
      }
      ..addPointer(event);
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

  int _placementFor(Offset localInContent, CatalogGridLayout layout) {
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

  // Read the sliver itself, since auto-scroll can unmount the source card
  // and neighboring cards are visually translated during a reorder.
  Offset? _contentOriginGlobal() {
    final grid = _gridKey.currentContext?.findRenderObject() as RenderSliver?;
    if (grid == null || !grid.attached || grid.geometry == null) return null;
    return MatrixUtils.transformPoint(
      grid.getTransformTo(null),
      Offset(0, -grid.constraints.scrollOffset),
    );
  }

  // ---- drag ----

  Drag? _startDrag(int index, Offset down) {
    final CatalogGridLayout? layout = _layout;
    if (layout == null) return null;
    final RenderBox? box =
        _cellKey(_idOf(index)).currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    widget.onEnterReorderMode?.call();
    _dragSize = box.size;
    _dragPosition.value = down;
    final Offset cellGlobal = box.localToGlobal(Offset.zero);
    _grabGlobal = down - cellGlobal;

    _dragOrder = List.generate(widget.itemCount, _idOf);
    _dragIndex = index;
    _targetIndex = index;
    unawaited(HapticFeedback.mediumImpact());

    _lift.value = 0;
    if (!reduceMotionOf(context)) _springTo(_lift, 1, _liftSpring);
    _settle.value = 0;
    _offsetGoals.clear();
    for (final AnimationController c in _offsets.values) {
      c.value = 0;
    }

    _insertOverlay();
    setState(() {});
    return _GridDrag(this);
  }

  void _updateDrag(Offset global) {
    final int? from = _dragIndex;
    final CatalogGridLayout? layout = _layout;
    final Offset? contentOrigin = layout == null
        ? null
        : _contentOriginGlobal();
    if (from == null || _settling || layout == null || contentOrigin == null) {
      return;
    }
    _dragPosition.value = global;
    final Offset proxyTopLeft = global - _grabGlobal;
    final Offset centerGlobal = proxyTopLeft + _dragSize.center(Offset.zero);
    final Offset local = centerGlobal - contentOrigin;
    final int to = _placementFor(local, layout);
    if (to != _targetIndex) {
      _targetIndex = to;
      unawaited(HapticFeedback.selectionClick());
      _retarget(from, layout);
    }
  }

  final Map<int, Offset> _offsetFrom = <int, Offset>{};

  void _retarget(int from, CatalogGridLayout layout) {
    final int to = (_targetIndex ?? from).clamp(0, widget.itemCount - 1);
    for (final int i in _offsets.keys) {
      final target = _shiftFor(i, from, to, layout);
      if ((_offsetGoals[i] ?? Offset.zero) == target) {
        continue;
      }
      _springOffset(i, target);
    }
  }

  Offset _shiftFor(int index, int from, int to, CatalogGridLayout layout) {
    if (index > from && index <= to) {
      return _slotOrigin(index - 1, layout) - _slotOrigin(index, layout);
    }
    if (index < from && index >= to) {
      return _slotOrigin(index + 1, layout) - _slotOrigin(index, layout);
    }
    return Offset.zero;
  }

  void _springOffset(int index, Offset target) {
    final AnimationController c = _offsetCtrl(index);
    _offsetFrom[index] = _currentOffset(index);
    _offsetGoals[index] = target;
    if (reduceMotionOf(context)) {
      c.value = 1;
    } else {
      c.value = 0;
      _springTo(c, 1, _shiftSpring);
    }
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
    return (_dragPosition.value - _grabGlobal) +
        Offset(_kLiftOffset * lift, _kLiftOffset * lift);
  }

  void _endDrag(Velocity velocity) {
    _stopAutoScroll();
    final int? from = _dragIndex;
    final CatalogGridLayout? layout = _layout;
    if (from == null || _settling || layout == null) {
      return;
    }
    final int to = (_targetIndex ?? from).clamp(0, widget.itemCount - 1);
    final Offset? contentOrigin = _contentOriginGlobal();
    if (contentOrigin == null) {
      _finishDrag();
      return;
    }

    _settleFromGlobal = _proxyTopLeft(_lift.value.clamp(0.0, 1.0));
    _settleToGlobal = contentOrigin + _slotOrigin(to, layout);
    _dropFrom = from;
    _dropTo = to;

    final Offset travel = _settleToGlobal - _settleFromGlobal;
    setState(() => _settling = true);
    if (reduceMotionOf(context) || travel.distance <= 1) {
      _finishDrag();
      return;
    }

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
    _dragOrder = null;
    _dragIndex = null;
    _targetIndex = null;
    _dropFrom = null;
    _dropTo = null;
    _stopAutoScroll();
    _removeOverlay();

    _settle.stop();
    _lift.stop();
    // Reset animation values only at the next start. The overlay may still
    // have listeners while an ancestor rebuild cancels this session.
    _offsetGoals.clear();
    _offsetFrom.clear();
    for (final AnimationController c in _offsets.values) {
      c.stop();
    }

    if (from != null && to != null && from != to) {
      widget.onReorder(from, to > from ? to + 1 : to);
    }
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // A host rebuild can invalidate a drag. Notify ancestors after build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onDragSessionEnded?.call();
      });
    } else {
      widget.onDragSessionEnded?.call();
      setState(() {});
    }
  }

  void _cancelDragHard() {
    _recognizer?.dispose();
    _recognizer = null;
    if (_dragIndex == null) return;
    _dropFrom = null;
    _dropTo = null;
    _finishDrag();
  }

  // ---- overlay / auto-scroll ----

  void _insertOverlay() {
    _removeOverlay();
    final OverlayState? overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      return;
    }
    final scope = OverlayRouteScopeSnapshot.capture(context);
    _overlay = OverlayEntry(builder: (_) => _buildOverlayProxy(scope));
    overlay.insert(_overlay!);
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay?.dispose();
    _overlay = null;
  }

  Widget _buildOverlayProxy(OverlayRouteScopeSnapshot scope) {
    final int? from = _dragIndex;
    final CatalogGridLayout? layout = _layout;
    if (from == null || layout == null) {
      return const SizedBox.shrink();
    }
    final Widget content = IgnorePointer(
      child: ExcludeSemantics(
        child: ExcludeFocus(
          child: HeroMode(
            enabled: false,
            child: OverlayRouteScope(
              scope: scope,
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
            ),
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_lift, _settle, _dragPosition]),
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
    final RenderBox? box = scrollable.context.findRenderObject() as RenderBox?;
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
      final double t = (1 - (h - local.dy) / _kAutoScrollEdge).clamp(0.0, 1.0);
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
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _autoScrollTicker != null) {
            _updateDrag(_dragPosition.value);
          }
        });
      } else {
        _stopAutoScroll();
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
          textScaler: MediaQuery.textScalerOf(context),
        );
        _layout = layout;

        return SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: layout.horizontalMargin),
          sliver: SliverGrid(
            key: _gridKey,
            gridDelegate: catalogGridDelegate(layout),
            delegate: SliverChildBuilderDelegate(
              (BuildContext context, int index) {
                final Object id = _idOf(index);
                return CatalogGridCell(
                  key: ValueKey<Object>(id),
                  child: _GridCell(state: this, index: index, layout: layout),
                );
              },
              childCount: widget.itemCount,
              findChildIndexCallback: _findChildIndex,
              addAutomaticKeepAlives: true,
            ),
          ),
        );
      },
    );
  }
}

class _GridDrag extends Drag {
  _GridDrag(this.state);

  final _ReorderableCatalogGridSliverState state;

  @override
  void update(DragUpdateDetails details) {
    if (state._dragIndex == null || details.delta == Offset.zero) return;
    state._updateDrag(details.globalPosition);
    state._updateAutoScroll(details.globalPosition);
  }

  @override
  void end(DragEndDetails details) => state._endDrag(details.velocity);

  @override
  void cancel() => state._cancelDragHard();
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
      return IgnorePointer(child: Opacity(opacity: 0, child: listening));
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
