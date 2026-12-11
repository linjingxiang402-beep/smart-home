import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// 毛玻璃卡片的外观：半透明 + 上亮下暗的光泽 + 细边框 + 柔和阴影。
/// 不做实时背景模糊（每帧都要重新模糊，旧手机会掉帧），背景本身是柔和的渐变，看起来一样。
BoxDecoration glassDecoration({
  double radius = R.card,
  Color top = C.glassTop,
  Color bottom = C.glass,
  Color border = C.glassLine,
  bool shadow = true,
}) =>
    BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [top, bottom],
        stops: const [0, 0.55],
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border),
      boxShadow: shadow ? const [BoxShadow(color: Color(0x29000000), blurRadius: 28, offset: Offset(0, 8))] : null,
    );

class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.padding, this.radius = R.card, this.shadow = true});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) =>
      DecoratedBox(decoration: glassDecoration(radius: radius, shadow: shadow), child: Padding(padding: padding ?? EdgeInsets.zero, child: child));
}

/// 卡片：外观随状态（开着 / 关着 / 离线）平滑渐变
class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.tint, this.dim = false});
  final Widget child;

  /// 开着时的色调，例如开灯时的暖黄
  final Color? tint;
  final bool dim;

  @override
  Widget build(BuildContext context) {
    final t = tint;
    return AnimatedOpacity(
      opacity: dim ? 0.5 : 1,
      duration: Motion.color,
      curve: Motion.std,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Motion.std,
        padding: const EdgeInsets.all(14),
        decoration: glassDecoration(
          top: t == null ? C.glassTop : t.withValues(alpha: 0.15),
          bottom: t == null ? C.glass : t.withValues(alpha: 0.09),
          border: t == null ? C.glassLine : t.withValues(alpha: 0.28),
        ),
        child: child,
      ),
    );
  }
}

/// 按下去很快缩一下，松手按强调曲线慢慢弹回，和原生 App 一样的手感
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.95,
    this.enabled = true,
    this.behavior = HitTestBehavior.opaque,
    this.semanticLabel,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool enabled;
  final HitTestBehavior behavior;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, value: 0);

  bool get _active => widget.enabled && (widget.onTap != null || widget.onLongPress != null);

  void _down(PointerDownEvent _) {
    if (!_active) return;
    _c.animateTo(1, duration: Motion.press, curve: Curves.easeOut);
  }

  void _up([PointerEvent? _]) {
    _c.animateTo(0, duration: Motion.release, curve: Motion.ease);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = Tween<double>(begin: 1, end: widget.scale).animate(_c);
    return Semantics(
      button: true,
      enabled: _active,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: _active ? SystemMouseCursors.click : MouseCursor.defer,
        child: Listener(
          onPointerDown: _down,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: GestureDetector(
            behavior: widget.behavior,
            onTap: _active ? widget.onTap : null,
            onLongPress: _active ? widget.onLongPress : null,
            onTapCancel: _up,
            child: ScaleTransition(scale: scale, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// 鼠标移上去时为 true（只有电脑上有）
class HoverBuilder extends StatefulWidget {
  const HoverBuilder({super.key, required this.builder});
  final Widget Function(BuildContext context, bool hovered) builder;

  @override
  State<HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<HoverBuilder> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (e) {
          if (e.kind == PointerDeviceKind.mouse) setState(() => _hover = true);
        },
        onExit: (_) => setState(() => _hover = false),
        child: widget.builder(context, _hover),
      );
}

/// 颜色平滑渐变（图标和文字一起变）
class AnimatedFg extends StatelessWidget {
  const AnimatedFg({super.key, required this.color, required this.child, this.duration = Motion.color});
  final Color color;
  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: duration,
        curve: Motion.std,
        builder: (context, c, child) => IconTheme.merge(
          data: IconThemeData(color: c),
          child: DefaultTextStyle.merge(style: TextStyle(color: c), child: child!),
        ),
        child: child,
      );
}

enum BtnKind { normal, primary, danger, dangerOutline }

/// 普通按钮（.btn）
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.kind = BtnKind.normal,
    this.large = false,
    this.expand = false,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final BtnKind kind;
  final bool large;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final (bg, bgHover, border, fg, weight) = switch (kind) {
      BtnKind.normal => (C.chip, C.chipHover, C.glassLine, C.text, FontWeight.w400),
      BtnKind.primary => (C.cool, const Color(0xFF86C6FF), C.cool, C.coolInk, FontWeight.w600),
      BtnKind.danger => (C.danger, const Color(0xFFFF8579), C.danger, C.dangerInk, FontWeight.w600),
      BtnKind.dangerOutline => (Colors.transparent, const Color(0x1FFF6B5E), C.danger, C.danger, FontWeight.w600),
    };
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: large ? 20 : 18, color: fg), const SizedBox(width: 6)],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: large ? 17 : 15, fontWeight: weight, color: fg),
          ),
        ),
      ],
    );
    return AnimatedOpacity(
      opacity: enabled ? 1 : 0.4,
      duration: Motion.color,
      curve: Motion.std,
      child: Pressable(
        onTap: onPressed,
        enabled: enabled,
        child: HoverBuilder(
          builder: (context, hover) => AnimatedContainer(
            duration: Motion.fade,
            curve: Motion.std,
            constraints: BoxConstraints(minHeight: large ? 52 : 44),
            padding: EdgeInsets.symmetric(horizontal: large ? 22 : 18, vertical: 8),
            alignment: expand ? Alignment.center : null,
            decoration: BoxDecoration(
              color: hover && enabled ? bgHover : bg,
              borderRadius: BorderRadius.circular(R.sm),
              border: Border.all(color: kind == BtnKind.normal && hover && enabled ? const Color(0x2EFFFFFF) : border),
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// 小字说明，左边一个 ⓘ
class Note extends StatelessWidget {
  const Note(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2, right: 6),
              child: Icon(Icons.info_outline_rounded, size: 14, color: C.faint),
            ),
            Expanded(child: Text(text, style: T.note)),
          ],
        ),
      );
}

/// 背景：深色渐变 + 三团柔和的彩色光。只画一次（RepaintBoundary），滚动和动画时不重画。
///
/// 换背景图：把图片放到 app/assets/wallpaper.jpg，在 pubspec.yaml 的 assets 里加上它，
/// 然后把下面的 wallpaperAsset 改成 'assets/wallpaper.jpg'。图片会整体模糊一次并压暗。
const String? wallpaperAsset = null;

class Background extends StatelessWidget {
  const Background({super.key});

  @override
  Widget build(BuildContext context) {
    Widget glow(Alignment at, Color color) => Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(center: at, radius: 1.1, colors: [color, color.withValues(alpha: 0)], stops: const [0, 0.6]),
            ),
          ),
        );
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-0.6, -1),
                end: Alignment(0.6, 1),
                colors: [C.bg1, C.bg2, C.bg3],
              ),
            ),
          ),
          glow(const Alignment(-0.8, -1.2), const Color(0x29F7C59F)),
          glow(const Alignment(1, -0.4), const Color(0x246CB8FF)),
          glow(const Alignment(-0.4, 1.2), const Color(0x24B9A2FF)),
          if (wallpaperAsset != null) ...[
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Transform.scale(scale: 1.08, child: Image.asset(wallpaperAsset!, fit: BoxFit.cover)),
            ),
            const ColoredBox(color: Color(0x800A0C14)),
          ],
        ],
      ),
    );
  }
}

/// 整个界面按比例放大（中控屏模式字和按钮都大一号）。
/// 做法是让界面以为屏幕小一点，排好版后再整体放大，所有尺寸一起变。
class UiScale extends StatelessWidget {
  const UiScale({super.key, required this.scale, required this.child});
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (scale == 1) return child;
    final mq = MediaQuery.of(context);
    return LayoutBuilder(builder: (context, c) {
      final size = Size(c.maxWidth / scale, c.maxHeight / scale);
      return MediaQuery(
        data: mq.copyWith(
          size: size,
          padding: mq.padding / scale,
          viewPadding: mq.viewPadding / scale,
          viewInsets: mq.viewInsets / scale,
        ),
        child: FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(size: size, child: child),
        ),
      );
    });
  }
}
