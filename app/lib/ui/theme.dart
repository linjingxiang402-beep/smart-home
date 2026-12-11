import 'package:material_ui/material_ui.dart';

/// 颜色：和网页版一致的深色 + 半透明毛玻璃风格
abstract final class C {
  static const bg1 = Color(0xFF0F1420);
  static const bg2 = Color(0xFF1B1D2E);
  static const bg3 = Color(0xFF2A2238);

  static const glass = Color(0x12FFFFFF); // 7% 白
  static const glassTop = Color(0x1CFFFFFF); // 卡片上沿稍亮一点，像玻璃反光
  static const glassStrong = Color(0x1CFFFFFF);
  static const glassLine = Color(0x1AFFFFFF);
  static const chip = Color(0x14FFFFFF);
  static const chipHover = Color(0x24FFFFFF);
  static const well = Color(0x2E000000); // 开关、温度条的凹槽

  static const text = Color(0xFFF3F4F7);
  static const muted = Color(0x9EEBEEF5);
  static const faint = Color(0x61EBEEF5);

  static const warm = Color(0xFFF7C59F);
  static const warmInk = Color(0xFF4A2A10);
  static const cool = Color(0xFF6CB8FF);
  static const coolInk = Color(0xFF08223A);
  static const heat = Color(0xFFFF9B5E);
  static const dry = Color(0xFF4FD1C5);
  static const fan = Color(0xFF8FD47F);
  static const auto = Color(0xFFB9A2FF);
  static const ok = Color(0xFF5FD39A);
  static const danger = Color(0xFFFF6B5E);
  static const dangerInk = Color(0xFF2A0905);
}

/// 动画：参考 Material 3 / Kazumi
/// - ease：强调减速曲线，起步快、收尾长而柔，所有移动都用它
/// - std：标准曲线，颜色、透明度用它
abstract final class Motion {
  static const ease = Cubic(0.2, 0.8, 0.2, 1);
  static const std = Cubic(0.2, 0, 0, 1);
  static const easeIn = Cubic(0.3, 0, 0.8, 0.15);

  static const fade = Duration(milliseconds: 220);
  static const color = Duration(milliseconds: 280);
  static const move = Duration(milliseconds: 420);
  static const press = Duration(milliseconds: 90);
  static const release = Duration(milliseconds: 420);
}

abstract final class R {
  static const card = 24.0;
  static const sm = 16.0;
  static const gap = 14.0;
}

const _fontFallback = ['PingFang SC', 'Hiragino Sans GB', 'Microsoft YaHei', 'Noto Sans CJK SC', 'Noto Sans SC'];

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: const ColorScheme.dark(
      primary: C.cool,
      onPrimary: C.coolInk,
      secondary: C.warm,
      surface: C.bg2,
      onSurface: C.text,
      error: C.danger,
    ),
    scaffoldBackgroundColor: C.bg1,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    fontFamilyFallback: _fontFallback,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.text, displayColor: C.text, fontFamilyFallback: _fontFallback),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: C.cool, selectionColor: Color(0x556CB8FF)),
  );
}

/// 常用文字样式
abstract final class T {
  static const title = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: C.text);
  static const sub = TextStyle(fontSize: 13, color: C.muted, height: 1.35);
  static const note = TextStyle(fontSize: 12, color: C.faint, height: 1.5);
  static const body = TextStyle(fontSize: 15, color: C.text, height: 1.55);
}
