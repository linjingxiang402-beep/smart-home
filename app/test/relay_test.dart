import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smarthome/relay/relay_io.dart';

/// 假服务器：接受 /api/relay 的 WebSocket，记下连接信息，能给中转发请求、收回复
class FakeServer {
  late HttpServer _server;
  final connections = StreamController<WebSocket>.broadcast();
  final replies = StreamController<Map<String, dynamic>>.broadcast();
  final seen = <HttpHeaders>[];
  final paths = <Uri>[];
  WebSocket? current;
  int status = 101;
  bool answerPing = true;

  String get url => 'http://127.0.0.1:${_server.port}';

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((req) async {
      seen.add(req.headers);
      paths.add(req.uri);
      if (status != 101) {
        req.response.statusCode = status;
        await req.response.close();
        return;
      }
      final ws = await WebSocketTransformer.upgrade(req);
      current = ws;
      connections.add(ws);
      ws.listen((d) {
        if (d == 'ping') {
          if (answerPing) ws.add('pong');
          return;
        }
        replies.add(jsonDecode(d as String) as Map<String, dynamic>);
      });
    });
  }

  Future<Map<String, dynamic>> ask(Map<String, Object?> req) {
    final f = replies.stream.firstWhere((r) => r['id'] == req['id']);
    current!.add(jsonEncode({'t': 'req', ...req}));
    return f.timeout(const Duration(seconds: 5));
  }

  Future<void> close() async {
    await current?.close();
    await _server.close(force: true);
  }
}

void main() {
  late FakeServer server;
  final tuyaCalls = <http.Request>[];
  final tuya = MockClient((req) async {
    tuyaCalls.add(req);
    return http.Response(jsonEncode({'success': true, 'path': req.url.path, 'echo': req.body}), 200);
  });

  setUp(() async {
    tuyaCalls.clear();
    server = FakeServer();
    await server.start();
  });
  tearDown(() => server.close());

  TuyaRelay make({Duration ping = const Duration(seconds: 25)}) =>
      TuyaRelay(serverUrl: server.url, token: 'tok123', name: '一楼 · 安卓', client: tuya, pingInterval: ping);

  Future<void> waitOnline(TuyaRelay r) async {
    for (var i = 0; i < 100 && r.status != RelayStatus.online; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(r.status, RelayStatus.online);
  }

  test('wsUri 把 http/https 换成 ws/wss', () {
    final a = TuyaRelay(serverUrl: 'https://x.example.com', token: 't', name: '一楼');
    expect(a.wsUri.toString(), 'wss://x.example.com/api/relay?name=%E4%B8%80%E6%A5%BC');
    final b = TuyaRelay(serverUrl: 'http://127.0.0.1:8787', token: 't', name: 'a');
    expect(b.wsUri.toString(), 'ws://127.0.0.1:8787/api/relay?name=a');
  });

  test('只允许转发到涂鸦中国区 https', () {
    expect(isTuyaHost(Uri.parse('https://openapi.tuyacn.com/v1.0/token')), isTrue);
    expect(isTuyaHost(Uri.parse('http://openapi.tuyacn.com/v1.0/token')), isFalse);
    expect(isTuyaHost(Uri.parse('https://evil.com/?openapi.tuyacn.com')), isFalse);
    expect(isTuyaHost(Uri.parse('https://openapi.tuyacn.com.evil.com/')), isFalse);
    expect(isTuyaHost(Uri.parse('https://192.168.1.1/')), isFalse);
  });

  test('连上服务器，带着登录凭证和名字，转发签好名的请求', () async {
    final r = make()..start();
    await waitOnline(r);
    expect(server.seen.single.value('authorization'), 'Bearer tok123');
    expect(server.paths.single.path, '/api/relay');
    expect(server.paths.single.queryParameters['name'], '一楼 · 安卓');

    final res = await server.ask({
      'id': 'a1',
      'method': 'POST',
      'url': 'https://openapi.tuyacn.com/v1.0/iot-03/devices/abc/commands',
      'headers': {'client_id': 'cid', 'sign': 'SIG', 'content-type': 'application/json', 'content-length': '99'},
      'body': '{"commands":[{"code":"switch_led","value":true}]}',
    });
    expect(res['t'], 'res');
    expect(res['status'], 200);
    final body = jsonDecode(res['body'] as String) as Map<String, dynamic>;
    expect(body['path'], '/v1.0/iot-03/devices/abc/commands');
    expect(body['echo'], contains('switch_led'));

    final call = tuyaCalls.single;
    expect(call.method, 'POST');
    expect(call.headers['sign'], 'SIG');
    expect(call.headers['client_id'], 'cid');
    expect(r.forwarded, 1);
    r.dispose();
  });

  test('拒绝转发到别的地址，涂鸦一次都不会被调用', () async {
    final r = make()..start();
    await waitOnline(r);
    final res = await server.ask({'id': 'x', 'method': 'GET', 'url': 'https://example.com/steal', 'headers': {}});
    expect(res['error'], isNotNull);
    expect(res['status'], isNull);
    expect(tuyaCalls, isEmpty);
    expect(r.forwarded, 0);
    r.dispose();
  });

  test('涂鸦请求出错时回 error，不会卡住', () async {
    final failing = MockClient((_) async => throw const SocketException('down'));
    final r = TuyaRelay(serverUrl: server.url, token: 't', name: 'n', client: failing)..start();
    await waitOnline(r);
    final res = await server.ask({'id': 'e', 'method': 'GET', 'url': 'https://openapi.tuyacn.com/v1.0/token'});
    expect(res['error'], contains('转发失败'));
    r.dispose();
  });

  test('服务器断开后自动重连', () async {
    final r = make()..start();
    await waitOnline(r);
    final again = server.connections.stream.first;
    await server.current!.close(4001);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(r.status, RelayStatus.error);
    await again.timeout(const Duration(seconds: 8));
    await waitOnline(r);
    r.dispose();
  });

  test('服务器不回 pong（连接假死）时主动断开重连', () async {
    server.answerPing = false;
    final r = make(ping: const Duration(milliseconds: 100))..start();
    await waitOnline(r);
    for (var i = 0; i < 50 && r.status == RelayStatus.online; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(r.status, RelayStatus.error);
    expect(r.lastError, contains('回应'));
    r.dispose();
  });

  test('登录失效（401）显示原因，关掉后状态为未开启', () async {
    server.status = 401;
    final r = make()..start();
    for (var i = 0; i < 100 && r.status != RelayStatus.error; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(r.status, RelayStatus.error);
    expect(r.lastError, '登录已失效');
    r.stop();
    expect(r.status, RelayStatus.off);
    r.dispose();
  });
}
