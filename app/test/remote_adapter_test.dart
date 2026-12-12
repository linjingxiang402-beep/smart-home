import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smarthome/adapters/adapter.dart';
import 'package:smarthome/adapters/remote_adapter.dart';
import 'package:smarthome/models.dart';

const _token = '1800000000.0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});

void main() {
  test('服务器地址自动补全', () {
    expect(normalizeServerUrl(' smart-home-api.abc.workers.dev/ '), 'https://smart-home-api.abc.workers.dev');
    expect(normalizeServerUrl('http://192.168.1.5:8787'), 'http://192.168.1.5:8787');
    expect(normalizeServerUrl(''), '');
  });

  test('登录、读状态、发指令', () async {
    final seen = <http.Request>[];
    final client = MockClient((req) async {
      seen.add(req);
      switch (req.url.path) {
        case '/api/login':
          final pw = (jsonDecode(req.body) as Map)['password'];
          return pw == '对的' ? _json({'token': _token}) : _json({'error': '密码不对'}, 401);
        case '/api/states':
          if (req.headers['Authorization'] != 'Bearer $_token') return _json({'error': '请先登录'}, 401);
          return _json({
            'at': 1,
            'states': {
              'hall': {
                'type': 'switch',
                'online': true,
                'gangs': {'switch_1': true, 'switch_2': false},
              },
              'ac': {
                'type': 'ac',
                'online': true,
                'last': {'power': true, 'mode': 'heat', 'temp': 27, 'fan': 'high'},
                'lastAt': 5,
              },
              'ac2': {'type': 'ac', 'online': false, 'last': null, 'lastAt': null},
              'tv': {'type': 'tv', 'online': true, 'lastKey': 'vol_up', 'lastAt': 7},
              'pc': {'type': 'pc', 'online': true, 'plugOn': true, 'powerW': 85.4, 'cycling': false},
              'weird': {'type': 'robot', 'online': true},
            },
          });
        case '/api/command':
          return _json({'ok': true});
      }
      return http.Response('not found', 404);
    });

    final a = RemoteAdapter('api.example.com', client: client);
    expect(a.isMock, false);
    expect(a.label, contains('api.example.com'));

    await expectLater(a.login('错的'), throwsA(isA<AppError>().having((e) => e.message, 'message', '密码不对')));
    final token = await a.login('对的');
    expect(token, _token);
    expect(await a.checkToken(token), true);
    expect(await a.checkToken('mock-token'), false);

    await expectLater(a.getStates(), throwsA(isA<AuthError>()));
    a.setToken(token);
    final s = await a.getStates();
    expect((s['hall'] as SwitchState).gangs, {'switch_1': true, 'switch_2': false});
    final ac = s['ac'] as AcState;
    expect(ac.last!.mode, AcMode.heat);
    expect(ac.last!.temp, 27);
    expect((s['ac2'] as AcState).last, isNull);
    expect((s['tv'] as TvState).lastKey, TvKey.volUp);
    expect((s['pc'] as PcState).powerW, 85);
    expect(s.containsKey('weird'), false);

    await a.send(const AcCommand('ac', AcSetting(power: true, mode: AcMode.cool, temp: 24, fan: AcFan.low)));
    final last = seen.last;
    expect(last.url.toString(), 'https://api.example.com/api/command');
    expect(last.method, 'POST');
    expect(jsonDecode(last.body), {
      'kind': 'ac',
      'deviceId': 'ac',
      'setting': {'power': true, 'mode': 'cool', 'temp': 24, 'fan': 'low'},
    });
  });

  test('出错时给出中文提示', () async {
    Future<Object?> err(http.Response Function(http.Request) handler) async {
      final a = RemoteAdapter('api.example.com', client: MockClient((r) async => handler(r)))..setToken(_token);
      try {
        await a.send(const LightsOffCommand());
        return null;
      } catch (e) {
        return e;
      }
    }

    expect(
      await err((_) => _json({'error': '涂鸦接口出错：permission deny（1106）'}, 502)),
      isA<AppError>().having((e) => e.message, 'message', contains('1106')),
    );
    expect(await err((_) => _json({'error': '登录已过期，请重新登录'}, 401)), isA<AuthError>());
    expect(
      await err((_) => http.Response('<html>', 404)),
      isA<AppError>().having((e) => e.message, 'message', contains('服务器地址不对')),
    );
    expect(
      await err((_) => http.Response('<html>hi</html>', 200)),
      isA<AppError>().having((e) => e.message, 'message', contains('服务器地址不对')),
    );
    expect(
      await err((_) => throw http.ClientException('boom')),
      isA<AppError>().having((e) => e.message, 'message', contains('连不上服务器')),
    );
  });
}
