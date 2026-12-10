/**
 * 前端（/web）和 Worker（/worker）共用的类型定义。
 * 设备配置写在 devices.json，结构见 HomeConfig。
 */

export type FloorId = 'f1' | 'f2' | 'f3';

export interface FloorConfig {
  id: FloorId;
  name: string;
}

/** 开关面板上的一路（一个按键） */
export interface Gang {
  /** 涂鸦的指令码，例如 switch_1、switch_2 */
  code: string;
  /** 界面上显示的名字，例如「大厅灯带 1」 */
  name: string;
}

interface BaseDevice {
  /** App 内部 ID，自己起，全局唯一，不要改动 */
  id: string;
  /** 面板 / 设备名称 */
  name: string;
  floor: FloorId;
  room: string;
  /** 备注，例如「待确认」 */
  note?: string;
}

/** 涂鸦智能开关面板（一个设备、多路开关） */
export interface SwitchDevice extends BaseDevice {
  type: 'switch';
  /** 涂鸦 device_id，设备装好后填写 */
  tuyaDeviceId: string;
  gangs: Gang[];
}

/** 红外遥控的空调（中央空调） */
export interface AcDevice extends BaseDevice {
  type: 'ac';
  /** 涂鸦红外遥控器（万能遥控）的 device_id */
  infraredId: string;
  /** 在红外遥控器里添加的空调遥控 remote_id */
  remoteId: string;
}

/** 红外遥控的电视 */
export interface TvDevice extends BaseDevice {
  type: 'tv';
  infraredId: string;
  remoteId: string;
}

/** 插在智能插座上的电脑 */
export interface PcDevice extends BaseDevice {
  type: 'pc';
  /** 智能插座的 device_id */
  tuyaDeviceId: string;
  /** 插座开关的指令码，一般是 switch_1 */
  switchCode: string;
  /** 开机时断电多少秒再通电 */
  offSeconds: number;
}

export type DeviceConfig = SwitchDevice | AcDevice | TvDevice | PcDevice;

export interface HomeConfig {
  floors: FloorConfig[];
  devices: DeviceConfig[];
}

// ---------- 状态 ----------

export type AcMode = 'cool' | 'heat' | 'dry' | 'fan' | 'auto';
export type AcFan = 'auto' | 'low' | 'mid' | 'high';

export interface AcSetting {
  power: boolean;
  mode: AcMode;
  /** 摄氏度，16～30 */
  temp: number;
  fan: AcFan;
}

export type TvKey = 'power' | 'vol_up' | 'vol_down' | 'mute' | 'ch_up' | 'ch_down';

export interface SwitchState {
  type: 'switch';
  online: boolean;
  /** code -> 是否打开 */
  gangs: Record<string, boolean>;
}

/** 红外是单向的：只能记录最后一次发出的指令 */
export interface AcState {
  type: 'ac';
  online: boolean;
  last: AcSetting | null;
  lastAt: number | null;
}

export interface TvState {
  type: 'tv';
  online: boolean;
  lastKey: TvKey | null;
  lastAt: number | null;
}

export interface PcState {
  type: 'pc';
  online: boolean;
  /** 插座是否通电 */
  plugOn: boolean;
  /** 插座读到的功率（瓦），插座不支持计量时为 null */
  powerW: number | null;
  /** 正在执行「断电再通电」 */
  cycling: boolean;
}

export type DeviceState = SwitchState | AcState | TvState | PcState;

/** device.id -> 状态 */
export type StateMap = Record<string, DeviceState>;

// ---------- 指令 ----------

export type Command =
  | { kind: 'switch'; deviceId: string; code: string; on: boolean }
  /** 一次开关多路（例如一个房间的灯全开 / 全关） */
  | { kind: 'switches'; items: { deviceId: string; code: string; on: boolean }[] }
  /** 关灯：带 floor 只关这一层，不带就是全屋 */
  | { kind: 'lightsOff'; floor?: FloorId }
  | { kind: 'ac'; deviceId: string; setting: AcSetting }
  | { kind: 'tv'; deviceId: string; key: TvKey }
  /** 电脑开机：插座先断电再通电 */
  | { kind: 'pcPowerOn'; deviceId: string };
