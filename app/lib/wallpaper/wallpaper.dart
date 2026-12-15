import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'wallpaper_storage.dart';

export 'wallpaper_storage.dart';

/// 背景亮度 / 模糊程度的三个档
enum BgLevel {
  low('亮一点', '清楚一点'),
  mid('适中', '适中'),
  high('暗一点', '很模糊');

  const BgLevel(this.dimLabel, this.blurLabel);
  final String dimLabel;
  final String blurLabel;

  static BgLevel parse(String? s) => values.firstWhere((v) => v.name == s, orElse: () => mid);
}

/// 自定义背景图（每台设备各自保存）：从相册选一张照片，比如风景照。
/// 显示时整体模糊、压暗，卡片是半透明的，会隐约透出照片的颜色。
class WallpaperStore extends ChangeNotifier {
  WallpaperStore({this.storage = const WallpaperStorage(), ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final WallpaperStorage storage;
  final ImagePicker _picker;

  static const _dimKey = 'wallpaper-dim';
  static const _blurKey = 'wallpaper-blur';

  Uint8List? _bytes;

  /// 自定义背景图；null = 用默认的抽象背景
  Uint8List? get bytes => _bytes;
  bool get custom => _bytes != null;

  BgLevel _dim = BgLevel.mid;
  BgLevel get dim => _dim;
  BgLevel _blur = BgLevel.mid;
  BgLevel get blur => _blur;

  /// 启动时读出来（读不到就是默认背景，不影响打开 App）
  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      _dim = BgLevel.parse(p.getString(_dimKey));
      _blur = BgLevel.parse(p.getString(_blurKey));
      final b = await storage.read();
      if (b != null && await isImage(b)) _bytes = b;
    } catch (_) {
      // 忽略：用默认背景
    }
    notifyListeners();
  }

  /// 从相册选一张。返回 null 表示成功或取消，否则是出错原因（中文）
  Future<String?> pick() async {
    XFile? f;
    try {
      // 手机和网页上先缩小、压缩一下；背景本来就要模糊，不需要原图那么大
      f = await _picker.pickImage(source: ImageSource.gallery, maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
    } catch (e) {
      return '没能打开相册（$e）。请在系统设置里允许「我的家」访问照片';
    }
    if (f == null) return null; // 取消了
    final b = await f.readAsBytes();
    if (!await isImage(b)) return '这个文件不是能用的图片，请换一张（支持 JPG、PNG 等常见格式）';
    return set(b);
  }

  /// 直接设一张图（测试和以后从服务器同步时也用这个）
  Future<String?> set(Uint8List b) async {
    try {
      await storage.write(b);
    } catch (e) {
      return '保存背景图失败（$e）';
    }
    _bytes = b;
    notifyListeners();
    return null;
  }

  Future<void> clear() async {
    _bytes = null;
    notifyListeners();
    try {
      await storage.write(null);
    } catch (_) {}
  }

  Future<void> setDim(BgLevel v) async {
    _dim = v;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_dimKey, v.name);
  }

  Future<void> setBlur(BgLevel v) async {
    _blur = v;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_blurKey, v.name);
  }

  /// 能不能解码成图片（顺便防止存进坏文件，导致每次打开都出错）
  static Future<bool> isImage(Uint8List b) async {
    if (b.isEmpty) return false;
    try {
      final codec = await ui.instantiateImageCodec(b, targetWidth: 16);
      final frame = await codec.getNextFrame();
      frame.image.dispose();
      codec.dispose();
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// 让界面上任何地方都能拿到背景图设置（背景、设置对话框）
class WallpaperScope extends InheritedNotifier<WallpaperStore> {
  const WallpaperScope({super.key, required WallpaperStore store, required super.child}) : super(notifier: store);

  static WallpaperStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WallpaperScope>()?.notifier;
}
