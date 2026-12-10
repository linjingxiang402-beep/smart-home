import raw from '../../shared/devices.json';
import type { DeviceConfig, FloorId, HomeConfig, SwitchDevice } from '../../shared/types';

function validate(cfg: HomeConfig): HomeConfig {
  const ids = new Set<string>();
  const floors = new Set(cfg.floors.map((f) => f.id));
  for (const d of cfg.devices) {
    if (ids.has(d.id)) throw new Error(`devices.json：设备 id 重复：${d.id}`);
    ids.add(d.id);
    if (!floors.has(d.floor)) throw new Error(`devices.json：设备 ${d.id} 的楼层 ${d.floor} 不存在`);
    if (d.type === 'switch') {
      const codes = new Set<string>();
      for (const g of d.gangs) {
        if (codes.has(g.code)) throw new Error(`devices.json：开关 ${d.id} 的路号重复：${g.code}`);
        codes.add(g.code);
      }
    }
  }
  return cfg;
}

export const home: HomeConfig = validate(raw as HomeConfig);

export function devicesOn(floor: FloorId): DeviceConfig[] {
  return home.devices.filter((d) => d.floor === floor);
}

export function switchesOn(floor?: FloorId): SwitchDevice[] {
  return home.devices.filter(
    (d): d is SwitchDevice => d.type === 'switch' && (floor === undefined || d.floor === floor),
  );
}

export function floorName(id: FloorId): string {
  return home.floors.find((f) => f.id === id)?.name ?? id;
}

export interface RoomGroup {
  room: string;
  devices: DeviceConfig[];
}

/** 一层楼按房间分组，顺序和 devices.json 里第一次出现的顺序一致 */
export function roomsOn(floor: FloorId): RoomGroup[] {
  const groups: RoomGroup[] = [];
  for (const d of devicesOn(floor)) {
    let g = groups.find((x) => x.room === d.room);
    if (!g) groups.push((g = { room: d.room, devices: [] }));
    g.devices.push(d);
  }
  return groups;
}
