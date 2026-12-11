import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smarthome/models.dart';

void main() {
  test('devices.json 能正确读取，id 不重复', () {
    final raw = File('../shared/devices.json').readAsStringSync();
    final cfg = HomeConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    expect(cfg.floors, isNotEmpty);
    expect(cfg.devices.whereType<SwitchDevice>(), isNotEmpty);
  });

  test('重复的设备 id 会报错', () {
    expect(
      () => HomeConfig.fromJson({
        'floors': [
          {'id': 'f1', 'name': '一楼'},
        ],
        'devices': [
          {'id': 'a', 'type': 'ac', 'name': '空调', 'floor': 'f1', 'room': '客厅'},
          {'id': 'a', 'type': 'ac', 'name': '空调', 'floor': 'f1', 'room': '客厅'},
        ],
      }),
      throwsFormatException,
    );
  });
}
