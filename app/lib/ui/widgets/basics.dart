import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../wallpaper/wallpaper.dart';
import '../theme.dart';

/// 毛玻璃卡片的外观：半透明 + 上亮下暗的光泽 + 细边框 + 柔和阴影。
/// 不做实时背景模糊（每帧都要重新模糊，旧手机会掉帧），背景本身是柔和的渐变，看起来一样。
BoxDecoration glassDecoration({
  double radius = R.card,
  Color top = C.glassTop,
  Color bottom = C.glass,
  Color border = C.glassLine,
  bool shadow = true,
}) => BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [top, bottom],
    stops: const [0, 0.55],
  ),
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: border),
  boxShadow: shadow ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 16, offset: Offset(0, 4))] : null,
);

class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.padding, this.radius = R.card, this.shadow = true});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: glassDecoration(radius: radius, shadow: shadow),
    child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
  );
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
          // 开着时卡片还是灰的，只有边框带一点点颜色
          top: t == null ? C.glassTop : Color.alphaBlend(t.withValues(alpha: 0.03), C.glassTop),
          bottom: t == null ? C.glass : Color.alphaBlend(t.withValues(alpha: 0.02), C.glass),
          border: t == null ? C.glassLine : t.withValues(alpha: 0.14),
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
      child: DefaultTextStyle.merge(
        style: TextStyle(color: c),
        child: child!,
      ),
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

/// 背景：深灰底 + 一张图，整体模糊、压暗。卡片是半透明的，滚动时能隐约透出后面的颜色，像毛玻璃。
/// 图默认是「画出来的」抽象壁纸；在设置 → 背景图 里可以换成自己的照片（每台设备各自保存）。
/// 只画一次（RepaintBoundary），滚动和动画时不重画。
class Background extends StatelessWidget {
  const Background({super.key});

  static const _blurSigma = {BgLevel.low: 6.0, BgLevel.mid: 14.0, BgLevel.high: 28.0};
  // 照片往往比默认背景亮，压暗多一点，保证白字看得清
  static const _dimAlpha = {BgLevel.low: 0x66, BgLevel.mid: 0x8C, BgLevel.high: 0xB3};

  @override
  Widget build(BuildContext context) {
    final w = WallpaperScope.maybeOf(context);
    final bytes = w?.bytes;
    final level = w?.dim ?? BgLevel.mid;
    final sigma = _blurSigma[w?.blur ?? BgLevel.mid]!;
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
          if (bytes != null)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              // 放大一点，免得模糊后边缘发黑；解码时缩小，省内存
              child: Transform.scale(
                scale: 1.06,
                child: Image(
                  image: ResizeImage(MemoryImage(bytes), width: 1440, height: 1440, policy: ResizeImagePolicy.fit),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            )
          else ...[
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 50, sigmaY: 50, tileMode: TileMode.decal),
              child: const CustomPaint(painter: _BlobsPainter()),
            ),
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: sigma / 5, sigmaY: sigma / 5, tileMode: TileMode.decal),
              child: const CustomPaint(painter: _LinesPainter()),
            ),
          ],
          // 压暗，保证文字看得清
          AnimatedContainer(
            duration: Motion.color,
            color: C.bg1.withAlpha(bytes != null ? _dimAlpha[level]! : _dimAlpha[level]! - 0x18),
          ),
        ],
      ),
    );
  }
}

/// 几团大色块：灰玫瑰、灰蓝、暖沙色，模糊后像一张失焦的照片
class _BlobsPainter extends CustomPainter {
  const _BlobsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, m = w < h ? w : h;
    void blob(double x, double y, double r, Color c) =>
        canvas.drawCircle(Offset(w * x, h * y), m * r, Paint()..color = c);
    blob(0.95, 0.10, 0.50, const Color(0xB3964B5A));
    blob(0.02, 0.40, 0.55, const Color(0x8C4E5664));
    blob(0.80, 0.66, 0.38, const Color(0x8C8E3F4E));
    blob(0.30, 0.95, 0.50, const Color(0x66595A62));
    blob(0.50, 0.28, 0.28, const Color(0x59BDB8BC));
    blob(0.15, 0.75, 0.22, const Color(0x40BDB8BC));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 几道细细的斜线和弧线，像插画里的线稿，让玻璃后面有点「东西」
class _LinesPainter extends CustomPainter {
  const _LinesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x40FFFFFF);
    void curve(List<double> pts, double width) {
      final path = Path()..moveTo(w * pts[0], h * pts[1]);
      path.cubicTo(w * pts[2], h * pts[3], w * pts[4], h * pts[5], w * pts[6], h * pts[7]);
      canvas.drawPath(path, p..strokeWidth = width);
    }

    curve([-0.1, 0.18, 0.3, 0.05, 0.6, 0.35, 1.1, 0.22], 2.2);
    curve([0.2, -0.05, 0.35, 0.3, 0.15, 0.55, 0.4, 0.8], 1.6);
    curve([1.1, 0.45, 0.7, 0.5, 0.6, 0.75, 0.85, 1.05], 2.4);
    curve([-0.1, 0.7, 0.25, 0.62, 0.45, 0.9, 0.7, 0.85], 1.4);
    curve([0.6, -0.05, 0.75, 0.15, 0.95, 0.1, 1.1, 0.35], 1.2);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
    return LayoutBuilder(
      builder: (context, c) {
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
      },
    );
  }
}
