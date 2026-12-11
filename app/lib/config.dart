import 'dart:convert';

import 'package:flutter/services.dart';

import 'models.dart';

/// 设备清单（来自 shared/devices.json），App 启动时读一次
late final HomeConfig home;

Future<void> loadHome() async {
  final raw = await rootBundle.loadString('assets/devices.json');
  home = HomeConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}

List<DeviceConfig> devicesOn(FloorId floor) => home.devices.where((d) => d.floor == floor).toList();

List<SwitchDevice> switchesOn([FloorId? floor]) =>
    home.devices.whereType<SwitchDevice>().where((d) => floor == null || d.floor == floor).toList();

String floorName(FloorId id) {
  for (final f in home.floors) {
    if (f.id == id) return f.name;
  }
  return id;
}

class RoomGroup {
  RoomGroup(this.room);
  final String room;
  final List<DeviceConfig> devices = [];
}

/// 一层楼按房间分组，顺序和 devices.json 里第一次出现的顺序一致
List<RoomGroup> roomsOn(FloorId floor) {
  final groups = <RoomGroup>[];
  for (final d in devicesOn(floor)) {
    var g = groups.where((x) => x.room == d.room).firstOrNull;
    if (g == null) groups.add(g = RoomGroup(d.room));
    g.devices.add(d);
  }
  return groups;
}
