import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// 楼层位置：0 = 第一层，1 = 第二层……（拖动时是小数）
///
/// 楼层标签的高亮块和翻页共用这一个值，所以手指划的时候高亮块也跟着走。
class FloorPagerController extends ChangeNotifier {
  FloorPagerController({required TickerProvider vsync, required this.count, required int initial})
    : index = initial,
      position = AnimationController.unbounded(vsync: vsync, value: initial.toDouble());

  final int count;

  /// 当前（或正在滑向的）楼层
  int index;

  final AnimationController position;

  /// 临界阻尼弹簧：不回弹，起步自然，收尾很柔；松手时带着手指的速度继续走
  static final _spring = SpringDescription.withDampingRatio(mass: 1, stiffness: 170, ratio: 1);

  /// 一页的宽度（页面宽 + 空隙），由 FloorPager 排版时写进来，手势换算用
  double pageWidth = 1;
  int _dragStart = 0;

  void dragStart() {
    position.stop();
    _dragStart = position.value.round();
  }

  /// 拖动了多少「层」：正数 = 往下一层方向
  void dragUpdate(double pages) {
    final v = position.value;
    var delta = pages;
    // 第一层再往回拉、最后一层再往前拉：像橡皮筋，越拉越拉不动
    final over = v < 0 ? -v : (v > count - 1 ? v - (count - 1) : 0.0);
    final pushingOut = (v <= 0 && delta < 0) || (v >= count - 1 && delta > 0);
    if (pushingOut) delta *= 0.45 * (1 - over * 2).clamp(0.1, 1.0);
    position.value = v + delta;
  }

  /// 松手：velocity 是每秒几层（正数 = 往下一层方向）
  void dragEnd(double velocity) {
    final v = position.value;
    int target;
    if (velocity.abs() > 0.5) {
      target = velocity > 0 ? v.floor() + 1 : v.ceil() - 1;
    } else {
      target = v.round();
    }
    // 一次最多翻一层
    target = target.clamp(_dragStart - 1, _dragStart + 1).clamp(0, count - 1);
    animateTo(target, velocity: velocity);
  }

  void dragCancel() => animateTo(position.value.round());

  void animateTo(int i, {double velocity = 0}) {
    i = i.clamp(0, count - 1);
    if (i != index) {
      index = i;
      notifyListeners();
    }
    position.animateWith(SpringSimulation(_spring, position.value, i.toDouble(), velocity));
  }

  @override
  void dispose() {
    position.dispose();
    super.dispose();
  }
}

/// 楼层翻页：所有楼层的页面一直都在，并排放着；切换时只是平移，不会临时生成页面。
/// 手指左右划时页面跟手，松手后按速度用弹簧滑到位。
class FloorPager extends StatefulWidget {
  const FloorPager({super.key, required this.controller, required this.builder, this.gap = 40, this.bleed = 16});
  final FloorPagerController controller;
  final Widget Function(BuildContext context, int index) builder;

  /// 页面之间的空隙
  final double gap;

  /// 左右多显示一点，卡片阴影不会被切掉
  final double bleed;

  @override
  State<FloorPager> createState() => _FloorPagerState();
}

class _FloorPagerState extends State<FloorPager> {
  double get _pageWidth => c.pageWidth;

  /// 每层一个固定的 key：切换楼层时页面只是换个位置，不会重新生成（不卡、状态也不丢）
  late final List<GlobalKey> _keys = List.generate(widget.controller.count, (_) => GlobalKey());

  FloorPagerController get c => widget.controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        c.pageWidth = w + widget.gap;
        return ClipRect(
          clipper: _BleedClipper(widget.bleed),
          child: ListenableBuilder(
            listenable: c,
            builder: (context, _) =>
                Stack(clipBehavior: Clip.none, children: [for (var k = 0; k < c.count; k++) _page(context, k, w)]),
          ),
        );
      },
    );
  }

  Widget _page(BuildContext context, int k, double w) {
    final page = RepaintBoundary(child: widget.builder(context, k));
    final moving = AnimatedBuilder(
      key: _keys[k],
      animation: c.position,
      child: page,
      builder: (context, child) {
        // 下一层放在右边：手往左推时，当前楼层跟着手指往左移，下一层从右边进来
        final offset = (k - c.position.value) * _pageWidth;
        // 看不见的楼层不画（当前楼层始终参与排版，它决定高度）
        final visible = k == c.index || offset.abs() < _pageWidth - 0.5;
        return Offstage(
          offstage: !visible,
          child: TickerMode(
            enabled: visible,
            child: Transform.translate(offset: Offset(offset, 0), child: child),
          ),
        );
      },
    );
    // 当前楼层决定整个翻页区域的高度；其它楼层叠在上面
    if (k == c.index) return moving;
    return Positioned(top: 0, left: 0, width: w, child: moving);
  }
}

/// 左右划换楼层的手势区域。包住整个页面（不只是卡片），
/// 这样在卡片之间的空隙、问候语、楼层标签上划也能换楼层。
class FloorSwipe extends StatelessWidget {
  const FloorSwipe({super.key, required this.controller, required this.child});
  final FloorPagerController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    dragStartBehavior: DragStartBehavior.down,
    onHorizontalDragStart: (_) => controller.dragStart(),
    // 页面跟着手指走：手往左推 = 去下一层（下一层在右边）
    onHorizontalDragUpdate: (d) => controller.dragUpdate(-d.delta.dx / controller.pageWidth),
    onHorizontalDragEnd: (d) => controller.dragEnd(-d.velocity.pixelsPerSecond.dx / controller.pageWidth),
    onHorizontalDragCancel: controller.dragCancel,
    child: child,
  );
}

class _BleedClipper extends CustomClipper<Rect> {
  const _BleedClipper(this.bleed);
  final double bleed;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-bleed, -60, size.width + bleed, size.height + 60);

  @override
  bool shouldReclip(_BleedClipper old) => old.bleed != bleed;
}

/// 电脑上用鼠标滚轮时平滑滚动（Flutter 默认每格滚轮直接跳一段）
class SmoothWheel extends StatefulWidget {
  const SmoothWheel({super.key, required this.controller, required this.child, this.enabled = true});
  final ScrollController controller;
  final Widget child;
  final bool enabled;

  @override
  State<SmoothWheel> createState() => _SmoothWheelState();
}

class _SmoothWheelState extends State<SmoothWheel> {
  double? _target;
  int _seq = 0;

  void _onSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || e.kind != PointerDeviceKind.mouse) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (event) {
      final ctrl = widget.controller;
      if (!ctrl.hasClients) return;
      final pos = ctrl.position;
      final base = _target ?? pos.pixels;
      final target = (base + (event as PointerScrollEvent).scrollDelta.dy * 1.1).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      if (target == _target) return;
      _target = target;
      final seq = ++_seq;
      ctrl.animateTo(target, duration: const Duration(milliseconds: 380), curve: Motion.ease).whenComplete(() {
        if (seq == _seq) _target = null;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Listener(behavior: HitTestBehavior.translucent, onPointerSignal: _onSignal, child: widget.child);
  }
}
