import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models.dart';
import 'adapter.dart';

/// 模拟适配器：所有状态存在本机，不连接任何真实设备。
/// 带一点随机延迟，模拟网络请求。
class MockAdapter implements DeviceAdapter {
  MockAdapter._(this._prefs, this._db);

  static const _storageKey = 'mock-db-v1';
  static const _mockToken = 'mock-token';

  final SharedPreferences _prefs;
  final _MockDb _db;
  String? _token;
  final _rand = Random();

  static Future<MockAdapter> create() async {
    final prefs = await SharedPreferences.getInstance();
    return MockAdapter._(prefs, _MockDb.load(prefs.getString(_storageKey)));
  }

  /// 清空模拟数据，回到初始状态
  Future<void> reset() async {
    await _prefs.remove(_storageKey);
    final fresh = _MockDb.initial();
    _db
      ..switches = fresh.switches
      ..ac = fresh.ac
      ..tv = fresh.tv
      ..pc = fresh.pc;
  }

  @override
  String get label => '模拟数据（未连接真实设备）';

  @override
  bool get isMock => true;

  Future<void> _latency() => Future.delayed(Duration(milliseconds: 120 + _rand.nextInt(280)));

  void _save() => _prefs.setString(_storageKey, jsonEncode(_db.toJson()));

  void _requireAuth() {
    if (_token != _mockToken) throw const AuthError();
  }

  @override
  Future<String> login(String password) async {
    await _latency();
    if (password.trim().isEmpty) throw const AppError('请输入密码');
    return _mockToken;
  }

  @override
  Future<bool> checkToken(String token) async => token == _mockToken;

  @override
  void setToken(String? token) => _token = token;

  @override
  Future<StateMap> getStates() async {
    await _latency();
    _requireAuth();
    final now = DateTime.now().millisecondsSinceEpoch;
    final out = <String, DeviceState>{};
    _db.switches.forEach((id, gangs) => out[id] = SwitchState(online: true, gangs: Map.of(gangs)));
    _db.ac.forEach((id, s) => out[id] = AcState(online: true, last: s.last, lastAt: s.lastAt));
    _db.tv.forEach((id, s) => out[id] = TvState(online: true, lastKey: s.lastKey, lastAt: s.lastAt));
    _db.pc.forEach((id, s) {
      final cycling = s.cycleUntil != null && now < s.cycleUntil!;
      if (s.cycleUntil != null && !cycling) {
        // 断电结束，插座重新通电，电脑来电自动开机
        s.plugOn = true;
        s.runningSince = s.cycleUntil;
        s.cycleUntil = null;
        _save();
      }
      var powerW = 0;
      if (s.plugOn && !cycling) {
        powerW = s.runningSince != null ? 85 + _rand.nextInt(20) : 1 + _rand.nextInt(2);
      }
      out[id] = PcState(online: true, plugOn: s.plugOn && !cycling, powerW: powerW, cycling: cycling);
    });
    return out;
  }

  @override
  Future<void> send(Command cmd) async {
    await _latency();
    _requireAuth();
    final now = DateTime.now().millisecondsSinceEpoch;
    switch (cmd) {
      case SwitchCommand(:final deviceId, :final code, :final on):
        final gangs = _db.switches[deviceId];
        if (gangs == null || !gangs.containsKey(code)) throw const AppError('找不到这个开关');
        gangs[code] = on;
      case SwitchesCommand(:final items):
        for (final it in items) {
          if (!(_db.switches[it.deviceId]?.containsKey(it.code) ?? false)) throw const AppError('找不到这个开关');
        }
        for (final it in items) {
          _db.switches[it.deviceId]![it.code] = it.on;
        }
      case LightsOffCommand(:final floor):
        for (final d in switchesOn(floor)) {
          final gangs = _db.switches[d.id];
          if (gangs == null) continue;
          for (final code in gangs.keys.toList()) {
            gangs[code] = false;
          }
        }
      case AcCommand(:final deviceId, :final setting):
        if (!_db.ac.containsKey(deviceId)) throw const AppError('找不到这台空调');
        _db.ac[deviceId] = _AcRec(setting, now);
      case TvCommand(:final deviceId, :final key):
        if (!_db.tv.containsKey(deviceId)) throw const AppError('找不到这台电视');
        _db.tv[deviceId] = _TvRec(key, now);
      case PcPowerOnCommand(:final deviceId):
        final pc = _db.pc[deviceId];
        final cfg = home.devices.whereType<PcDevice>().where((d) => d.id == deviceId).firstOrNull;
        if (pc == null || cfg == null) throw const AppError('找不到这台电脑');
        if (pc.cycleUntil != null && now < pc.cycleUntil!) throw const AppError('正在开机中，请稍候');
        pc.plugOn = false;
        pc.runningSince = null;
        pc.cycleUntil = now + cfg.offSeconds * 1000;
    }
    _save();
  }
}

class _AcRec {
  _AcRec(this.last, this.lastAt);
  final AcSetting? last;
  final int? lastAt;
}

class _TvRec {
  _TvRec(this.lastKey, this.lastAt);
  final TvKey? lastKey;
  final int? lastAt;
}

class _PcRec {
  _PcRec({required this.plugOn, this.cycleUntil, this.runningSince});
  bool plugOn;
  int? cycleUntil;
  int? runningSince;
}

class _MockDb {
  _MockDb(this.switches, this.ac, this.tv, this.pc);
  Map<String, Map<String, bool>> switches;
  Map<String, _AcRec> ac;
  Map<String, _TvRec> tv;
  Map<String, _PcRec> pc;

  factory _MockDb.initial() {
    final db = _MockDb({}, {}, {}, {});
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final d in home.devices) {
      switch (d) {
        case SwitchDevice():
          db.switches[d.id] = {for (final g in d.gangs) g.code: false};
        case AcDevice():
          db.ac[d.id] = _AcRec(null, null);
        case TvDevice():
          db.tv[d.id] = _TvRec(null, null);
        case PcDevice():
          db.pc[d.id] = _PcRec(plugOn: true);
      }
    }
    // 演示用：开几盏灯、一台空调有过设置
    const demoOn = [('f1-hall-a', 'switch_1'), ('f1-hall-a', 'switch_2'), ('f2-corridor', 'switch_1')];
    for (final (id, code) in demoOn) {
      if (db.switches[id]?.containsKey(code) ?? false) db.switches[id]![code] = true;
    }
    if (db.ac.isNotEmpty) {
      db.ac[db.ac.keys.first] = _AcRec(
        const AcSetting(power: true, mode: AcMode.cool, temp: 26, fan: AcFan.auto),
        now - 20 * 60000,
      );
    }
    return db;
  }

  /// 读取保存的数据：只保留设备清单里还存在的设备，新加的设备用初始值
  factory _MockDb.load(String? raw) {
    final db = _MockDb.initial();
    if (raw == null) return db;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final sw = (j['switches'] as Map?) ?? {};
      for (final id in db.switches.keys) {
        final saved = sw[id];
        if (saved is! Map) continue;
        for (final code in db.switches[id]!.keys.toList()) {
          if (saved[code] is bool) db.switches[id]![code] = saved[code] as bool;
        }
      }
      final ac = (j['ac'] as Map?) ?? {};
      for (final id in db.ac.keys.toList()) {
        final s = ac[id];
        if (s is Map) {
          db.ac[id] = _AcRec(
            s['last'] == null ? null : AcSetting.fromJson(Map<String, dynamic>.from(s['last'] as Map)),
            (s['lastAt'] as num?)?.toInt(),
          );
        }
      }
      final tv = (j['tv'] as Map?) ?? {};
      for (final id in db.tv.keys.toList()) {
        final s = tv[id];
        if (s is Map) db.tv[id] = _TvRec(TvKey.fromCode(s['lastKey'] as String?), (s['lastAt'] as num?)?.toInt());
      }
      final pc = (j['pc'] as Map?) ?? {};
      for (final id in db.pc.keys.toList()) {
        final s = pc[id];
        if (s is Map) {
          db.pc[id] = _PcRec(
            plugOn: s['plugOn'] as bool? ?? true,
            cycleUntil: (s['cycleUntil'] as num?)?.toInt(),
            runningSince: (s['runningSince'] as num?)?.toInt(),
          );
        }
      }
    } catch (_) {
      return _MockDb.initial();
    }
    return db;
  }

  Map<String, dynamic> toJson() => {
        'switches': switches,
        'ac': {
          for (final e in ac.entries) e.key: {'last': e.value.last?.toJson(), 'lastAt': e.value.lastAt},
        },
        'tv': {
          for (final e in tv.entries) e.key: {'lastKey': e.value.lastKey?.code, 'lastAt': e.value.lastAt},
        },
        'pc': {
          for (final e in pc.entries)
            e.key: {'plugOn': e.value.plugOn, 'cycleUntil': e.value.cycleUntil, 'runningSince': e.value.runningSince},
        },
      };
}
