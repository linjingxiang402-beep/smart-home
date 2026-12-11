import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'basics.dart';

/// 拖动松手后滑到位用的弹簧（不回弹，收尾柔和）
final _thumbSpring = SpringDescription.withDampingRatio(mass: 1, stiffness: 320, ratio: 1);

/// 大号「关 | 开」开关：滑块可以点，也可以用手指拖（往右拖 = 开，往左拖 = 关）
class OnOffSwitch extends StatefulWidget {
  const OnOffSwitch({
    super.key,
    required this.on,
    required this.onChanged,
    this.enabled = true,
    this.offText = '关',
    this.onText = '开',
    this.height = 52,
  });

  /// null = 部分开着，两边都不选中
  final bool? on;
  final ValueChanged<bool> onChanged;
  final bool enabled;
  final String offText;
  final String onText;
  final double height;

  @override
  State<OnOffSwitch> createState() => _OnOffSwitchState();
}

class _OnOffSwitchState extends State<OnOffSwitch> with SingleTickerProviderStateMixin {
  /// 滑块位置：0 = 关，1 = 开，0.5 = 部分开着（滑块藏起来）
  late final _t = AnimationController.unbounded(vsync: this, value: _target);
  bool _dragging = false;
  double _travel = 1;

  double get _target => widget.on == true ? 1 : (widget.on == false ? 0 : 0.5);

  void _settle(double to, [double velocity = 0]) =>
      _t.animateWith(SpringSimulation(_thumbSpring, _t.value, to, velocity));

  @override
  void didUpdateWidget(OnOffSwitch old) {
    super.didUpdateWidget(old);
    if (!_dragging && old.on != widget.on) _settle(_target);
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _select(bool value) {
    if (value != widget.on) {
      HapticFeedback.lightImpact();
      widget.onChanged(value);
    }
  }

  void _dragStart(DragStartDetails _) {
    _t.stop();
    setState(() => _dragging = true);
  }

  void _dragUpdate(DragUpdateDetails d) {
    // 拉过头一点点会变「重」，像橡皮筋
    var v = _t.value + d.delta.dx / _travel;
    if (v < 0) v = -0.12 * (1 - 1 / (1 - v * 4));
    if (v > 1) v = 1 + 0.12 * (1 - 1 / (1 + (v - 1) * 4));
    _t.value = v;
  }

  void _dragEnd(DragEndDetails d) {
    final velocity = d.velocity.pixelsPerSecond.dx / _travel;
    final value = velocity.abs() > 1.5 ? velocity > 0 : _t.value >= 0.5;
    setState(() => _dragging = false);
    _settle(value ? 1 : 0, velocity);
    _select(value);
  }

  void _dragCancel() {
    setState(() => _dragging = false);
    _settle(_target);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    final thumbShown = widget.on != null || _dragging;

    Widget side(bool value, Widget label) => Expanded(
      child: Pressable(
        enabled: enabled,
        scale: 0.94,
        onTap: () => _select(value),
        child: SizedBox(
          height: widget.height,
          child: Center(child: label),
        ),
      ),
    );

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: C.well, borderRadius: BorderRadius.circular(R.sm)),
      child: LayoutBuilder(
        builder: (context, c) {
          _travel = c.maxWidth / 2;
          return GestureDetector(
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: enabled ? _dragStart : null,
            onHorizontalDragUpdate: enabled ? _dragUpdate : null,
            onHorizontalDragEnd: enabled ? _dragEnd : null,
            onHorizontalDragCancel: enabled ? _dragCancel : null,
            child: AnimatedBuilder(
              animation: _t,
              builder: (context, _) {
                final t = _t.value;
                final k = t.clamp(0.0, 1.0);
                final onSide = thumbShown && t >= 0.5;
                final offSide = thumbShown && t < 0.5;
                return Stack(
                  children: [
                    // 滑块：跟着手指走，越往「开」那边越亮
                    Positioned.fill(
                      child: Align(
                        alignment: Alignment(-1 + 2 * t, 0),
                        child: FractionallySizedBox(
                          widthFactor: 0.5,
                          heightFactor: 1,
                          child: AnimatedScale(
                            scale: thumbShown ? 1 : 0.6,
                            duration: Motion.move,
                            curve: Motion.ease,
                            child: AnimatedOpacity(
                              opacity: thumbShown ? 1 : 0,
                              duration: Motion.color,
                              curve: Motion.std,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Color.lerp(const Color(0x29FFFFFF), C.warm, k),
                                  borderRadius: BorderRadius.circular(13),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xB3F7C59F).withValues(alpha: 0.7 * k),
                                      blurRadius: 18,
                                      spreadRadius: -4,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    DefaultTextStyle.merge(
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                      child: Row(
                        children: [
                          side(false, AnimatedFg(color: offSide ? C.text : C.muted, child: Text(widget.offText))),
                          side(
                            true,
                            AnimatedFg(
                              color: onSide ? C.warmInk : C.muted,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.lightbulb_outline_rounded, size: 19),
                                  const SizedBox(width: 4),
                                  Text(widget.onText),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// 分段选择（风速）：选中的底色可以点，也可以用手指拖过去
class Segmented<V> extends StatefulWidget {
  const Segmented({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    this.enabled = true,
  });
  final List<V> values;
  final V selected;
  final String Function(V) label;
  final ValueChanged<V> onChanged;
  final bool enabled;

  @override
  State<Segmented<V>> createState() => _SegmentedState<V>();
}

class _SegmentedState<V> extends State<Segmented<V>> with SingleTickerProviderStateMixin {
  late final _t = AnimationController.unbounded(vsync: this, value: _index.toDouble());
  bool _dragging = false;
  double _step = 1;

  int get _index => widget.values.indexOf(widget.selected).clamp(0, widget.values.length - 1);

  void _settle(double to, [double velocity = 0]) =>
      _t.animateWith(SpringSimulation(_thumbSpring, _t.value, to, velocity));

  @override
  void didUpdateWidget(Segmented<V> old) {
    super.didUpdateWidget(old);
    if (!_dragging && old.selected != widget.selected) _settle(_index.toDouble());
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  void _select(int i) {
    final v = widget.values[i];
    if (v != widget.selected) {
      HapticFeedback.selectionClick();
      widget.onChanged(v);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.values.length;
    final enabled = widget.enabled;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: C.well, borderRadius: BorderRadius.circular(14)),
      child: LayoutBuilder(
        builder: (context, c) {
          _step = c.maxWidth / n;
          return GestureDetector(
            dragStartBehavior: DragStartBehavior.down,
            onHorizontalDragStart: !enabled
                ? null
                : (_) {
                    _t.stop();
                    _dragging = true;
                  },
            onHorizontalDragUpdate: !enabled
                ? null
                : (d) => _t.value = (_t.value + d.delta.dx / _step).clamp(-0.15, n - 0.85),
            onHorizontalDragEnd: !enabled
                ? null
                : (d) {
                    _dragging = false;
                    final velocity = d.velocity.pixelsPerSecond.dx / _step;
                    var i = _t.value.round();
                    if (velocity.abs() > 2) i = velocity > 0 ? _t.value.floor() + 1 : _t.value.ceil() - 1;
                    i = i.clamp(0, n - 1);
                    _settle(i.toDouble(), velocity);
                    _select(i);
                  },
            onHorizontalDragCancel: !enabled
                ? null
                : () {
                    _dragging = false;
                    _settle(_index.toDouble());
                  },
            child: AnimatedBuilder(
              animation: _t,
              builder: (context, _) {
                final at = _t.value.round().clamp(0, n - 1);
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Align(
                        alignment: Alignment(n == 1 ? 0 : -1 + 2 * _t.value / (n - 1), 0),
                        child: FractionallySizedBox(
                          widthFactor: 1 / n,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0x29FFFFFF),
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < n; i++)
                          Expanded(
                            child: Pressable(
                              enabled: enabled,
                              scale: 0.94,
                              onTap: () => _select(i),
                              child: SizedBox(
                                height: 40,
                                child: Center(
                                  child: AnimatedFg(
                                    color: i == at ? C.text : C.muted,
                                    child: Text(
                                      widget.label(widget.values[i]),
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: i == at ? FontWeight.w600 : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// 滑动确认（电脑开机）：把左边的圆钮拖到最右边才算数，中途松手会弹回去
class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm({
    super.key,
    required this.label,
    required this.icon,
    required this.onConfirmed,
    this.enabled = true,
    this.color = C.cool,
    this.ink = C.coolInk,
  });
  final String label;
  final IconData icon;

  /// 滑到头之后调用；返回的 Future 结束后圆钮再滑回来
  final Future<void> Function() onConfirmed;
  final bool enabled;
  final Color color;
  final Color ink;

  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm> with SingleTickerProviderStateMixin {
  static const _h = 60.0;
  static const _pad = 4.0;

  /// 0 = 在最左边，1 = 拖到头
  late final _t = AnimationController.unbounded(vsync: this);
  double _travel = 1;
  bool _busy = false;

  void _settle(double to, [double velocity = 0]) =>
      _t.animateWith(SpringSimulation(_thumbSpring, _t.value, to, velocity));

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  bool get _active => widget.enabled && !_busy;

  Future<void> _done(double velocity) async {
    setState(() => _busy = true);
    HapticFeedback.mediumImpact();
    _settle(1, velocity);
    try {
      await widget.onConfirmed();
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _settle(0);
      }
    }
  }

  /// 点一下：圆钮往右探一下再回来，提示要拖
  Future<void> _nudge() async {
    if (!_active || _t.isAnimating) return;
    await _t.animateTo(0.18, duration: const Duration(milliseconds: 200), curve: Motion.ease);
    if (mounted) _settle(0);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: widget.enabled ? 1 : 0.4,
      duration: Motion.color,
      child: Container(
        height: _h,
        padding: const EdgeInsets.all(_pad),
        decoration: BoxDecoration(color: C.well, borderRadius: BorderRadius.circular(R.sm)),
        child: LayoutBuilder(
          builder: (context, c) {
            const knob = _h - _pad * 2;
            _travel = (c.maxWidth - knob).clamp(1, double.infinity);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onTap: _nudge,
              onHorizontalDragStart: _active ? (_) => _t.stop() : null,
              onHorizontalDragUpdate: _active
                  ? (d) => _t.value = (_t.value + d.delta.dx / _travel).clamp(0.0, 1.0)
                  : null,
              onHorizontalDragEnd: _active
                  ? (d) {
                      final velocity = d.velocity.pixelsPerSecond.dx / _travel;
                      if (_t.value > 0.85 || (_t.value > 0.5 && velocity > 2)) {
                        _done(velocity);
                      } else {
                        _settle(0, velocity);
                      }
                    }
                  : null,
              onHorizontalDragCancel: _active ? () => _settle(0) : null,
              child: AnimatedBuilder(
                animation: _t,
                builder: (context, _) {
                  final t = _t.value.clamp(0.0, 1.0);
                  return Stack(
                    children: [
                      // 走过的路涂上颜色
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: knob + t * _travel,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: widget.color.withValues(alpha: 0.18 + 0.3 * t),
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                      ),
                      // 提示文字：越拖越淡
                      Positioned.fill(
                        left: knob,
                        child: Center(
                          child: Opacity(
                            opacity: (1 - t * 1.6).clamp(0.0, 1.0),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.label,
                                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: C.text),
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.keyboard_double_arrow_right_rounded, size: 20, color: C.muted),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: t * _travel,
                        top: 0,
                        width: knob,
                        height: knob,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: widget.color,
                            borderRadius: BorderRadius.circular(13),
                            boxShadow: [
                              BoxShadow(
                                color: widget.color.withValues(alpha: 0.5),
                                blurRadius: 16,
                                spreadRadius: -4,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Icon(widget.icon, color: widget.ink, size: 26),
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 卡片头部：左边圆形图标（开着时亮起带光晕），右边标题和状态
class CardHead extends StatelessWidget {
  const CardHead({
    super.key,
    required this.icon,
    required this.title,
    this.sub,
    this.color = C.warm,
    this.active = false,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? sub;
  final Color color;
  final bool active;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final head = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            curve: Motion.std,
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? const Color(0x1FFFFFFF) : const Color(0x14FFFFFF),
              boxShadow: [
                BoxShadow(
                  color: active ? color.withValues(alpha: 0.85) : color.withValues(alpha: 0),
                  blurRadius: 18,
                  spreadRadius: -4,
                ),
              ],
            ),
            child: AnimatedFg(color: active ? color : C.muted, child: Icon(icon, size: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: T.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (sub != null) ...[
                  const SizedBox(height: 2),
                  AnimatedSwitcher(
                    duration: Motion.fade,
                    switchInCurve: Motion.std,
                    switchOutCurve: Motion.std,
                    layoutBuilder: (current, previous) =>
                        Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                    child: Text(sub!, key: ValueKey(sub), style: T.sub),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
    if (onTap == null) return head;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: head),
    );
  }
}

/// − / + 按钮
class StepButton extends StatelessWidget {
  const StepButton({super.key, required this.label, required this.onTap, required this.semantic});
  final String label;
  final VoidCallback? onTap;
  final String semantic;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: onTap == null ? 0.3 : 1,
    duration: Motion.color,
    child: Pressable(
      onTap: onTap,
      enabled: onTap != null,
      scale: 0.9,
      semanticLabel: semantic,
      child: HoverBuilder(
        builder: (context, hover) => AnimatedContainer(
          duration: Motion.fade,
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: hover && onTap != null ? C.chip : Colors.transparent,
            borderRadius: BorderRadius.circular(R.sm),
          ),
          child: Text(label, style: const TextStyle(fontSize: 28, height: 1, color: C.text)),
        ),
      ),
    ),
  );
}

/// 设置里的开关（iOS 风格的拨动开关）
class Toggle extends StatelessWidget {
  const Toggle({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Pressable(
    scale: 0.94,
    onTap: () => onChanged(!value),
    child: AnimatedContainer(
      duration: Motion.color,
      curve: Motion.std,
      width: 52,
      height: 30,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: value ? C.cool : C.chip,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: value ? C.cool : C.glassLine),
      ),
      child: AnimatedAlign(
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        duration: Motion.move,
        curve: Motion.ease,
        child: AnimatedContainer(
          duration: Motion.color,
          width: 22,
          height: 22,
          decoration: BoxDecoration(shape: BoxShape.circle, color: value ? Colors.white : C.muted),
        ),
      ),
    ),
  );
}

/// 设置里的选项片（楼层）
class ChoiceChipX extends StatelessWidget {
  const ChoiceChipX({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: AnimatedContainer(
      duration: Motion.color,
      curve: Motion.std,
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: selected ? const Color(0x336CB8FF) : C.chip,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: selected ? C.cool : C.glassLine),
      ),
      child: AnimatedFg(
        color: selected ? C.cool : C.text,
        child: Text(label, style: TextStyle(fontSize: 15, fontWeight: selected ? FontWeight.w600 : FontWeight.w400)),
      ),
    ),
  );
}
