import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'adapters/adapter.dart';
import 'models.dart';

/// 设备状态：每隔几秒向适配器读一次；下发指令时先更新界面（乐观更新），再以读到的为准。
class HomeController extends ChangeNotifier {
  HomeController(
    this.adapter, {
    required this.onError,
    required this.onAuthLost,
    this.interval = const Duration(seconds: 5),
  }) {
    _lifecycle = AppLifecycleListener(onResume: refresh);
    refresh();
    _timer = Timer.periodic(interval, (_) {
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) refresh();
    });
  }

  final DeviceAdapter adapter;
  final Duration interval;
  final void Function(String message) onError;
  final VoidCallback onAuthLost;

  StateMap _states = const {};
  String _statesJson = '';
  DateTime? _updatedAt;
  String? _error;

  /// 正在发送的指令数；有指令在途时丢掉轮询结果，免得界面闪回旧状态
  int _pending = 0;
  late final Timer _timer;
  late final AppLifecycleListener _lifecycle;
  bool _disposed = false;

  StateMap get states => _states;
  DateTime? get updatedAt => _updatedAt;
  String? get error => _error;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() async {
    final startedWith = _pending;
    try {
      final next = await adapter.getStates();
      if (_pending == 0 && startedWith == 0) {
        // 状态没变就不通知界面，动画中途不会因为轮询卡一下
        final json = jsonEncode({for (final e in next.entries) e.key: e.value.toJson()});
        final changed = json != _statesJson;
        if (changed) {
          _states = next;
          _statesJson = json;
        }
        final hadError = _error != null;
        _updatedAt = DateTime.now();
        _error = null;
        if (changed || hadError) {
          _notify();
        } else {
          _syncTick.value++;
        }
      }
    } on AuthError {
      onAuthLost();
    } catch (e) {
      _error = e is AppError ? e.message : '连接失败';
      _notify();
    }
  }

  /// 只有「已同步 12:00:05」这行字需要跟着每次轮询刷新
  final ValueNotifier<int> _syncTick = ValueNotifier(0);
  ValueListenable<int> get syncTick => _syncTick;

  Future<bool> send(Command cmd, [StateMap Function(StateMap s)? optimistic]) async {
    _pending++;
    if (optimistic != null) {
      _states = optimistic(_states);
      _statesJson = '';
      _notify();
    }
    var ok = true;
    try {
      await adapter.send(cmd);
    } on AuthError {
      ok = false;
      onAuthLost();
    } catch (e) {
      ok = false;
      onError('操作失败：${e is AppError ? e.message : '未知错误'}');
    } finally {
      _pending--;
    }
    await refresh();
    return ok;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer.cancel();
    _lifecycle.dispose();
    _syncTick.dispose();
    super.dispose();
  }
}

/// 把开关状态按条件改掉（用于先更新界面）
StateMap setSwitches(StateMap states, bool Function(String deviceId, String code) match, bool on) {
  final next = Map.of(states);
  states.forEach((id, s) {
    if (s is! SwitchState) return;
    final gangs = {for (final e in s.gangs.entries) e.key: match(id, e.key) ? on : e.value};
    next[id] = SwitchState(online: s.online, gangs: gangs);
  });
  return next;
}
