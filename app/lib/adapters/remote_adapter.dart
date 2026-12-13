import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';
import 'adapter.dart';

/// 真实设备：通过我们自己的 Cloudflare Worker 连接涂鸦云。
/// App 里只有服务器地址和登录后的 token，涂鸦的密钥只在 Worker 里。
class RemoteAdapter implements DeviceAdapter {
  RemoteAdapter(String serverUrl, {http.Client? client, this.timeout = const Duration(seconds: 12)})
    : baseUrl = normalizeServerUrl(serverUrl),
      _client = client ?? http.Client();

  final String baseUrl;
  final Duration timeout;
  final http.Client _client;
  String? _token;

  @override
  String get label => '真实设备（服务器：${Uri.tryParse(baseUrl)?.host ?? baseUrl}）';

  @override
  bool get isMock => false;

  @override
  void setToken(String? token) => _token = token;

  /// 当前登录的 token（家里中转连服务器时用）
  String? get token => _token;

  /// 只在本机检查格式，不联网：打开 App 时不用等网络。
  /// token 真的失效时，读状态会收到 401，自动回到登录页。
  @override
  Future<bool> checkToken(String token) async => RegExp(r'^\d+\.[0-9a-f]{64}$').hasMatch(token);

  @override
  Future<String> login(String password) async {
    if (password.trim().isEmpty) throw const AppError('请输入密码');
    final data = await _call('POST', '/api/login', body: {'password': password}, auth: false);
    final token = data['token'];
    if (token is! String) throw const AppError('服务器返回的数据不对');
    return token;
  }

  @override
  Future<StateMap> getStates() async {
    final data = await _call('GET', '/api/states');
    final raw = data['states'];
    if (raw is! Map) throw const AppError('服务器返回的数据不对');
    final out = <String, DeviceState>{};
    raw.forEach((id, v) {
      if (v is Map<String, dynamic>) {
        final s = DeviceState.fromJson(v);
        if (s != null) out[id as String] = s;
      }
    });
    return out;
  }

  @override
  Future<void> send(Command cmd) async {
    await _call('POST', '/api/command', body: cmd.toJson());
  }

  Future<Map<String, dynamic>> _call(String method, String path, {Object? body, bool auth = true}) async {
    if (auth && _token == null) throw const AuthError();
    final req = http.Request(method, Uri.parse('$baseUrl$path'));
    req.headers['Accept'] = 'application/json';
    if (auth) req.headers['Authorization'] = 'Bearer $_token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }

    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req).timeout(timeout)).timeout(timeout);
    } on TimeoutException {
      throw const AppError('服务器没有回应，请检查网络');
    } on http.ClientException {
      throw const AppError('连不上服务器，请检查网络');
    }

    Map<String, dynamic> data = const {};
    try {
      final j = jsonDecode(utf8.decode(res.bodyBytes));
      if (j is Map<String, dynamic>) data = j;
    } catch (_) {
      // 不是 JSON（比如地址填错了，打开的是别的网页）
    }
    final error = data['error'] is String ? data['error'] as String : null;

    if (res.statusCode == 401) {
      if (!auth) throw AppError(error ?? '密码不对');
      throw AuthError(error ?? '登录已失效，请重新登录');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      if (res.statusCode == 404 && error == null) throw const AppError('服务器地址不对（找不到接口）');
      throw AppError(error ?? '服务器出错（${res.statusCode}）');
    }
    if (error == null && data.isEmpty) throw const AppError('服务器地址不对（返回的不是我们的数据）');
    return data;
  }
}

/// 「smart-home-api.xxx.workers.dev/」→「https://smart-home-api.xxx.workers.dev」
String normalizeServerUrl(String input) {
  var s = input.trim();
  if (s.isEmpty) return '';
  if (!RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(s)) s = 'https://$s';
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}
