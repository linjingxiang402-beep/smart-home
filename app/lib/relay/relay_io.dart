import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'relay_status.dart';

export 'relay_status.dart';

/// 只转发到涂鸦中国区的接口，不能被拿来访问别的地址
bool isTuyaHost(Uri u) => u.scheme == 'https' && (u.host == 'openapi.tuyacn.com' || u.host.endsWith('.tuyacn.com'));

/// 家里中转：涂鸦中国数据中心不接受国外 IP，服务器（Cloudflare）在国外。
/// 这台设备在家里（国内），通过 WebSocket 连到服务器，收到「服务器已经签好名」的请求后，
/// 替它发给涂鸦，再把结果传回去。涂鸦的 Access Secret 只在服务器里，这里拿不到。
class TuyaRelay extends ChangeNotifier {
  TuyaRelay({
    required this.serverUrl,
    required this.token,
    required this.name,
    http.Client? client,
    this.allowHost = isTuyaHost,
    this.pingInterval = const Duration(seconds: 25),
    this.requestTimeout = const Duration(seconds: 9),
  }) : _client = client ?? http.Client();

  static const supported = true;

  final String serverUrl;
  final String token;
  final String name;
  final bool Function(Uri) allowHost;
  final Duration pingInterval;
  final Duration requestTimeout;
  final http.Client _client;

  RelayStatus _status = RelayStatus.off;
  RelayStatus get status => _status;
  String? _lastError;
  String? get lastError => _lastError;
  int _forwarded = 0;

  /// 已经转发了多少个请求
  int get forwarded => _forwarded;
  DateTime? _lastForwardAt;
  DateTime? get lastForwardAt => _lastForwardAt;

  WebSocket? _ws;
  Timer? _ping;
  Timer? _retry;
  int _failures = 0;
  DateTime _lastPong = DateTime.now();
  bool _running = false;
  bool _disposed = false;

  Uri get wsUri {
    final base = Uri.parse(serverUrl);
    return base.replace(
      scheme: base.scheme == 'http' ? 'ws' : 'wss',
      path: '${base.path}/api/relay',
      queryParameters: {'name': name},
    );
  }

  void _set(RelayStatus s, [String? error]) {
    _status = s;
    if (error != null || s == RelayStatus.online) _lastError = error;
    if (!_disposed) notifyListeners();
  }

  void start() {
    if (_running) return;
    _running = true;
    _connect();
  }

  void stop() {
    _running = false;
    _retry?.cancel();
    _ping?.cancel();
    _ws?.close(1000);
    _ws = null;
    _set(RelayStatus.off);
  }

  @override
  void dispose() {
    stop();
    _disposed = true;
    super.dispose();
  }

  Future<void> _connect() async {
    if (!_running) return;
    _set(RelayStatus.connecting);
    try {
      final ws = await WebSocket.connect(
        wsUri.toString(),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 15));
      if (!_running) {
        await ws.close(1000);
        return;
      }
      _ws = ws;
      _failures = 0;
      _set(RelayStatus.online);
      _lastPong = DateTime.now();
      _ping = Timer.periodic(pingInterval, (_) {
        // 服务器每次都会回 pong；太久没回说明连接已经「假死」（比如 Wi-Fi 断过），主动断开重连
        if (DateTime.now().difference(_lastPong) > pingInterval * 2.5) {
          ws.close(4000, 'no pong');
          _lost('太久没有收到服务器回应');
          return;
        }
        _send('ping');
      });
      ws.listen(
        _onData,
        onDone: () {
          if (identical(_ws, ws)) _lost(_closeReason(ws));
        },
        onError: (Object e) {
          if (identical(_ws, ws)) _lost('$e');
        },
        cancelOnError: true,
      );
    } catch (_) {
      _lost(await _whyFailed());
    }
  }

  /// WebSocket 连不上时看不到原因，问一下 /api/session：是登录失效还是网络问题
  Future<String> _whyFailed() async {
    try {
      final base = Uri.parse(serverUrl);
      // 这里问的是我们自己的服务器，不用转发涂鸦的那个 client
      final res = await http
          .get(base.replace(path: '${base.path}/api/session'), headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 401) return '登录已失效';
      return '连不上服务器';
    } catch (_) {
      return '连不上服务器';
    }
  }

  String? _closeReason(WebSocket ws) => ws.closeCode == null || ws.closeCode == 1000 ? null : '连接断开（${ws.closeCode}）';

  void _lost(String? reason) {
    _ping?.cancel();
    _ws = null;
    if (!_running) return;
    _failures++;
    _set(RelayStatus.error, reason ?? '连接断开');
    // 2、4、8…秒后重连，最长 1 分钟，加一点随机避免几台设备同时重连
    final secs = min(60, pow(2, min(_failures, 6)).toInt()) + Random().nextInt(3);
    _retry?.cancel();
    _retry = Timer(Duration(seconds: secs), _connect);
  }

  void _send(String data) {
    try {
      _ws?.add(data);
    } catch (_) {
      // 连接已断，等重连
    }
  }

  void _onData(dynamic data) {
    if (data is! String) return;
    if (data == 'pong') {
      _lastPong = DateTime.now();
      return;
    }
    Map<String, dynamic> m;
    try {
      m = jsonDecode(data) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    if (m['t'] == 'req' && m['id'] is String) _handle(m);
  }

  Future<void> _handle(Map<String, dynamic> m) async {
    final id = m['id'] as String;
    void reply(Map<String, Object?> r) => _send(jsonEncode({'t': 'res', 'id': id, ...r}));

    final uri = Uri.tryParse(m['url'] as String? ?? '');
    if (uri == null || !allowHost(uri)) {
      reply({'error': '不允许转发到这个地址'});
      return;
    }
    try {
      final req = http.Request((m['method'] as String?) ?? 'GET', uri);
      final headers = m['headers'];
      if (headers is Map) {
        headers.forEach((k, v) {
          // 长度由 http 自己算；host 由 uri 决定
          final key = '$k'.toLowerCase();
          if (key != 'content-length' && key != 'host') req.headers['$k'] = '$v';
        });
      }
      final body = m['body'];
      if (body is String && body.isNotEmpty) req.bodyBytes = utf8.encode(body);
      final res = await http.Response.fromStream(await _client.send(req).timeout(requestTimeout))
          .timeout(requestTimeout);
      reply({'status': res.statusCode, 'body': utf8.decode(res.bodyBytes, allowMalformed: true)});
      _forwarded++;
      _lastForwardAt = DateTime.now();
      if (!_disposed) notifyListeners();
    } on TimeoutException {
      reply({'error': '涂鸦没有回应'});
    } catch (e) {
      reply({'error': '转发失败：$e'});
    }
  }
}
