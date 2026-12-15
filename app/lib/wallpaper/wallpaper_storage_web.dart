import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

/// 网页版：存在浏览器本地存储里（选图时已经缩小过，不会太大）
class WallpaperStorage {
  const WallpaperStorage();

  static const _key = 'wallpaper-b64';

  Future<Uint8List?> read() async {
    final s = (await SharedPreferences.getInstance()).getString(_key);
    if (s == null) return null;
    try {
      return base64Decode(s);
    } catch (_) {
      return null;
    }
  }

  Future<void> write(Uint8List? bytes) async {
    final p = await SharedPreferences.getInstance();
    if (bytes == null) {
      await p.remove(_key);
    } else {
      await p.setString(_key, base64Encode(bytes));
    }
  }
}
