import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// 背景图存成 App 支持目录里的 wallpaper.img（卸载 App 时一起删掉）
class WallpaperStorage {
  const WallpaperStorage();

  Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/wallpaper.img');

  Future<Uint8List?> read() async {
    try {
      final f = await _file();
      return await f.exists() ? await f.readAsBytes() : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> write(Uint8List? bytes) async {
    final f = await _file();
    if (bytes == null) {
      if (await f.exists()) await f.delete();
      return;
    }
    await f.parent.create(recursive: true);
    // 先写到临时文件再改名，写到一半断电也不会留下坏图
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(f.path);
  }
}
