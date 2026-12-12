// 设备配置和状态的类型，和网页版 shared/types.ts 一一对应。
// 设备清单写在仓库根目录的 shared/devices.json，编译时复制到 app/assets/devices.json。

typedef FloorId = String;

class FloorConfig {
  const FloorConfig(this.id, this.name);
  final FloorId id;
  final String name;

  factory FloorConfig.fromJson(Map<String, dynamic> j) => FloorConfig(j['id'] as String, j['name'] as String);
}

/// 开关面板上的一路（一个按键）
class Gang {
  const Gang(this.code, this.name);

  /// 涂鸦的指令码，例如 switch_1
  final String code;

  /// 界面上显示的名字
  final String name;
}

sealed class DeviceConfig {
  const DeviceConfig({required this.id, required this.name, required this.floor, required this.room, this.note});
  final String id;
  final String name;
  final FloorId floor;
  final String room;
  final String? note;

  static DeviceConfig fromJson(Map<String, dynamic> j) {
    final id = j['id'] as String;
    final name = j['name'] as String;
    final floor = j['floor'] as String;
    final room = j['room'] as String;
    final note = j['note'] as String?;
    switch (j['type']) {
      case 'switch':
        return SwitchDevice(
          id: id,
          name: name,
          floor: floor,
          room: room,
          note: note,
          tuyaDeviceId: (j['tuyaDeviceId'] ?? '') as String,
          gangs: [for (final g in (j['gangs'] as List)) Gang((g as Map)['code'] as String, g['name'] as String)],
        );
      case 'ac':
        return AcDevice(id: id, name: name, floor: floor, room: room, note: note);
      case 'tv':
        return TvDevice(id: id, name: name, floor: floor, room: room, note: note);
      case 'pc':
        return PcDevice(
          id: id,
          name: name,
          floor: floor,
          room: room,
          note: note,
          switchCode: (j['switchCode'] ?? 'switch_1') as String,
          offSeconds: (j['offSeconds'] as num?)?.toInt() ?? 5,
        );
      default:
        throw FormatException('devices.json：设备 $id 的类型 ${j['type']} 不认识');
    }
  }
}

/// 涂鸦智能开关面板（一个设备、多路开关）
class SwitchDevice extends DeviceConfig {
  const SwitchDevice({
    required super.id,
    required super.name,
    required super.floor,
    required super.room,
    super.note,
    required this.tuyaDeviceId,
    required this.gangs,
  });
  final String tuyaDeviceId;
  final List<Gang> gangs;
}

/// 红外遥控的空调
class AcDevice extends DeviceConfig {
  const AcDevice({required super.id, required super.name, required super.floor, required super.room, super.note});
}

/// 红外遥控的电视
class TvDevice extends DeviceConfig {
  const TvDevice({required super.id, required super.name, required super.floor, required super.room, super.note});
}

/// 插在智能插座上的电脑
class PcDevice extends DeviceConfig {
  const PcDevice({
    required super.id,
    required super.name,
    required super.floor,
    required super.room,
    super.note,
    required this.switchCode,
    required this.offSeconds,
  });
  final String switchCode;

  /// 开机时断电多少秒再通电
  final int offSeconds;
}

class HomeConfig {
  HomeConfig(this.floors, this.devices) {
    _validate();
  }
  final List<FloorConfig> floors;
  final List<DeviceConfig> devices;

  factory HomeConfig.fromJson(Map<String, dynamic> j) => HomeConfig(
    [for (final f in j['floors'] as List) FloorConfig.fromJson(f as Map<String, dynamic>)],
    [for (final d in j['devices'] as List) DeviceConfig.fromJson(d as Map<String, dynamic>)],
  );

  void _validate() {
    final ids = <String>{};
    final floorIds = floors.map((f) => f.id).toSet();
    for (final d in devices) {
      if (!ids.add(d.id)) throw FormatException('devices.json：设备 id 重复：${d.id}');
      if (!floorIds.contains(d.floor)) throw FormatException('devices.json：设备 ${d.id} 的楼层 ${d.floor} 不存在');
      if (d is SwitchDevice) {
        final codes = <String>{};
        for (final g in d.gangs) {
          if (!codes.add(g.code)) throw FormatException('devices.json：开关 ${d.id} 的路号重复：${g.code}');
        }
      }
    }
  }
}

// ---------- 状态 ----------

enum AcMode {
  cool('制冷'),
  heat('制热'),
  dry('除湿'),
  fan('送风'),
  auto('自动');

  const AcMode(this.label);
  final String label;
}

enum AcFan {
  auto('自动'),
  low('低'),
  mid('中'),
  high('高');

  const AcFan(this.label);
  final String label;
}

const acTempMin = 16;
const acTempMax = 30;

class AcSetting {
  const AcSetting({required this.power, required this.mode, required this.temp, required this.fan});
  final bool power;
  final AcMode mode;

  /// 摄氏度，16～30
  final int temp;
  final AcFan fan;

  static const initial = AcSetting(power: false, mode: AcMode.cool, temp: 26, fan: AcFan.auto);

  AcSetting copyWith({bool? power, AcMode? mode, int? temp, AcFan? fan}) =>
      AcSetting(power: power ?? this.power, mode: mode ?? this.mode, temp: temp ?? this.temp, fan: fan ?? this.fan);

  Map<String, dynamic> toJson() => {'power': power, 'mode': mode.name, 'temp': temp, 'fan': fan.name};

  factory AcSetting.fromJson(Map<String, dynamic> j) => AcSetting(
    power: j['power'] as bool,
    mode: AcMode.values.byName(j['mode'] as String),
    temp: (j['temp'] as num).toInt(),
    fan: AcFan.values.byName(j['fan'] as String),
  );
}

enum TvKey {
  power('power', '电源'),
  volUp('vol_up', '音量 +'),
  volDown('vol_down', '音量 −'),
  mute('mute', '静音'),
  chUp('ch_up', '频道 +'),
  chDown('ch_down', '频道 −');

  const TvKey(this.code, this.label);

  /// 和 Worker 约定的指令名
  final String code;
  final String label;

  static TvKey? fromCode(String? code) {
    for (final k in values) {
      if (k.code == code) return k;
    }
    return null;
  }
}

sealed class DeviceState {
  const DeviceState({required this.online});
  final bool online;
  Map<String, dynamic> toJson();

  /// 解析 Worker 返回的状态；认不出的类型返回 null
  static DeviceState? fromJson(Map<String, dynamic> j) {
    final online = j['online'] == true;
    int? intOrNull(Object? v) => v is num ? v.toInt() : null;
    switch (j['type']) {
      case 'switch':
        final g = j['gangs'];
        return SwitchState(
          online: online,
          gangs: {
            if (g is Map)
              for (final e in g.entries) e.key as String: e.value == true,
          },
        );
      case 'ac':
        final last = j['last'];
        AcSetting? setting;
        if (last is Map<String, dynamic>) {
          try {
            setting = AcSetting.fromJson(last);
          } catch (_) {}
        }
        return AcState(online: online, last: setting, lastAt: intOrNull(j['lastAt']));
      case 'tv':
        return TvState(
          online: online,
          lastKey: TvKey.fromCode(j['lastKey'] as String?),
          lastAt: intOrNull(j['lastAt']),
        );
      case 'pc':
        return PcState(
          online: online,
          plugOn: j['plugOn'] == true,
          powerW: intOrNull(j['powerW']),
          cycling: j['cycling'] == true,
        );
      default:
        return null;
    }
  }
}

class SwitchState extends DeviceState {
  const SwitchState({required super.online, required this.gangs});

  /// code -> 是否打开
  final Map<String, bool> gangs;

  @override
  Map<String, dynamic> toJson() => {'type': 'switch', 'online': online, 'gangs': gangs};
}

/// 红外是单向的：只能记录最后一次发出的指令
class AcState extends DeviceState {
  const AcState({required super.online, required this.last, required this.lastAt});
  final AcSetting? last;
  final int? lastAt;

  @override
  Map<String, dynamic> toJson() => {'type': 'ac', 'online': online, 'last': last?.toJson(), 'lastAt': lastAt};
}

class TvState extends DeviceState {
  const TvState({required super.online, required this.lastKey, required this.lastAt});
  final TvKey? lastKey;
  final int? lastAt;

  @override
  Map<String, dynamic> toJson() => {'type': 'tv', 'online': online, 'lastKey': lastKey?.code, 'lastAt': lastAt};
}

class PcState extends DeviceState {
  const PcState({required super.online, required this.plugOn, required this.powerW, required this.cycling});

  /// 插座是否通电
  final bool plugOn;

  /// 插座读到的功率（瓦），插座不支持计量时为 null
  final int? powerW;

  /// 正在执行「断电再通电」
  final bool cycling;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'pc',
    'online': online,
    'plugOn': plugOn,
    'powerW': powerW,
    'cycling': cycling,
  };
}

/// device.id -> 状态
typedef StateMap = Map<String, DeviceState>;

// ---------- 指令 ----------

class SwitchItem {
  const SwitchItem(this.deviceId, this.code, this.on);
  final String deviceId;
  final String code;
  final bool on;
  Map<String, dynamic> toJson() => {'deviceId': deviceId, 'code': code, 'on': on};
}

sealed class Command {
  const Command();
  Map<String, dynamic> toJson();
}

class SwitchCommand extends Command {
  const SwitchCommand(this.deviceId, this.code, this.on);
  final String deviceId;
  final String code;
  final bool on;
  @override
  Map<String, dynamic> toJson() => {'kind': 'switch', 'deviceId': deviceId, 'code': code, 'on': on};
}

/// 一次开关多路（例如一个房间的灯全开 / 全关）
class SwitchesCommand extends Command {
  const SwitchesCommand(this.items);
  final List<SwitchItem> items;
  @override
  Map<String, dynamic> toJson() => {
    'kind': 'switches',
    'items': [for (final i in items) i.toJson()],
  };
}

/// 关灯：带 floor 只关这一层，不带就是全屋
class LightsOffCommand extends Command {
  const LightsOffCommand([this.floor]);
  final FloorId? floor;
  @override
  Map<String, dynamic> toJson() => {'kind': 'lightsOff', if (floor != null) 'floor': floor};
}

class AcCommand extends Command {
  const AcCommand(this.deviceId, this.setting);
  final String deviceId;
  final AcSetting setting;
  @override
  Map<String, dynamic> toJson() => {'kind': 'ac', 'deviceId': deviceId, 'setting': setting.toJson()};
}

class TvCommand extends Command {
  const TvCommand(this.deviceId, this.key);
  final String deviceId;
  final TvKey key;
  @override
  Map<String, dynamic> toJson() => {'kind': 'tv', 'deviceId': deviceId, 'key': key.code};
}

/// 电脑开机：插座先断电再通电
class PcPowerOnCommand extends Command {
  const PcPowerOnCommand(this.deviceId);
  final String deviceId;
  @override
  Map<String, dynamic> toJson() => {'kind': 'pcPowerOn', 'deviceId': deviceId};
}
