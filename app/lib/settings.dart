import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';
import 'models.dart';
import 'platform.dart';

/// 本机设置（每部中控屏各自独立）
@immutable
class Settings {
  const Settings({required this.kiosk, required this.homeFloor, required this.name, required this.relay});

  /// 中控屏模式：大字大按钮、屏幕常亮
  final bool kiosk;

  /// 本机默认楼层：打开 App 和闲置后回到这一层
  final FloorId homeFloor;

  /// 问候语里的称呼，例如「爸妈」，可以留空
  final String name;

  /// 家里中转：这台设备替服务器连涂鸦（涂鸦中国数据中心不接受国外的服务器）
  final bool relay;

  Settings copyWith({bool? kiosk, FloorId? homeFloor, String? name, bool? relay}) => Settings(
    kiosk: kiosk ?? this.kiosk,
    homeFloor: homeFloor ?? this.homeFloor,
    name: name ?? this.name,
    relay: relay ?? this.relay,
  );

  Map<String, dynamic> toJson() => {'kiosk': kiosk, 'homeFloor': homeFloor, 'name': name, 'relay': relay};
}

class SettingsStore extends ChangeNotifier {
  SettingsStore._(this._prefs, this._value);

  static const _key = 'settings-v1';
  final SharedPreferences _prefs;
  Settings _value;
  Settings get value => _value;

  static Future<SettingsStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    // 安卓 App 主要用来当墙上中控屏，默认打开中控屏模式
    // 家里的安卓中控屏同时当中转
    var s = Settings(kiosk: isAndroid, homeFloor: home.floors.first.id, name: '', relay: isAndroid);
    try {
      final j = jsonDecode(prefs.getString(_key) ?? '{}') as Map<String, dynamic>;
      final floor = j['homeFloor'];
      s = s.copyWith(
        kiosk: j['kiosk'] is bool ? j['kiosk'] as bool : null,
        homeFloor: home.floors.any((f) => f.id == floor) ? floor as String : null,
        name: j['name'] is String ? j['name'] as String : null,
        relay: j['relay'] is bool ? j['relay'] as bool : null,
      );
    } catch (_) {
      // 忽略损坏的设置
    }
    return SettingsStore._(prefs, s);
  }

  void update(Settings Function(Settings) change) {
    _value = change(_value);
    _prefs.setString(_key, jsonEncode(_value.toJson()));
    notifyListeners();
  }
}
