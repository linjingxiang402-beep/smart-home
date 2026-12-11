import 'package:flutter/foundation.dart';

bool get isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
bool get isWindows => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

/// 电脑（用鼠标）：Windows / Linux。macOS 的鼠标滚动本来就是平滑的
bool get isDesktopWheel =>
    !kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux);

String get platformLabel {
  if (kIsWeb) return '浏览器';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => '安卓 App',
    TargetPlatform.iOS => 'iOS App',
    TargetPlatform.windows => 'Windows 版',
    TargetPlatform.macOS => 'Mac 版',
    _ => '电脑版',
  };
}
