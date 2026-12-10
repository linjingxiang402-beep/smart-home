import type { AcSetting, Command, StateMap, TvKey } from '../../../shared/types';
import { home } from '../config';
import { AuthError, type DeviceAdapter } from './types';

/**
 * 模拟适配器：所有状态存在浏览器 localStorage 里，不连接任何真实设备。
 * 带一点随机延迟，模拟网络请求。
 */

const STORAGE_KEY = 'mock-db-v1';
const MOCK_TOKEN = 'mock-token';

interface MockDb {
  switches: Record<string, Record<string, boolean>>;
  ac: Record<string, { last: AcSetting | null; lastAt: number | null }>;
  tv: Record<string, { lastKey: TvKey | null; lastAt: number | null }>;
  pc: Record<string, { plugOn: boolean; cycleUntil: number | null; runningSince: number | null }>;
}

function initialDb(): MockDb {
  const db: MockDb = { switches: {}, ac: {}, tv: {}, pc: {} };
  const now = Date.now();
  for (const d of home.devices) {
    switch (d.type) {
      case 'switch':
        db.switches[d.id] = Object.fromEntries(d.gangs.map((g) => [g.code, false]));
        break;
      case 'ac':
        db.ac[d.id] = { last: null, lastAt: null };
        break;
      case 'tv':
        db.tv[d.id] = { lastKey: null, lastAt: null };
        break;
      case 'pc':
        db.pc[d.id] = { plugOn: true, cycleUntil: null, runningSince: null };
        break;
    }
  }
  // 演示用：开几盏灯、一台空调有过设置
  const demoOn: [string, string][] = [
    ['f1-hall-a', 'switch_1'],
    ['f1-hall-a', 'switch_2'],
    ['f2-corridor', 'switch_1'],
  ];
  for (const [id, code] of demoOn) if (db.switches[id]) db.switches[id][code] = true;
  const firstAc = Object.keys(db.ac)[0];
  if (firstAc) db.ac[firstAc] = { last: { power: true, mode: 'cool', temp: 26, fan: 'auto' }, lastAt: now - 20 * 60_000 };
  return db;
}

function loadDb(): MockDb {
  const fresh = initialDb();
  try {
    const saved = JSON.parse(localStorage.getItem(STORAGE_KEY) ?? 'null') as MockDb | null;
    if (!saved) return fresh;
    // 只保留设备清单里还存在的设备，新加的设备用初始值
    for (const k of Object.keys(fresh.switches)) {
      if (saved.switches?.[k]) {
        for (const code of Object.keys(fresh.switches[k])) {
          if (typeof saved.switches[k][code] === 'boolean') fresh.switches[k][code] = saved.switches[k][code];
        }
      }
    }
    for (const k of Object.keys(fresh.ac)) if (saved.ac?.[k]) fresh.ac[k] = saved.ac[k];
    for (const k of Object.keys(fresh.tv)) if (saved.tv?.[k]) fresh.tv[k] = saved.tv[k];
    for (const k of Object.keys(fresh.pc)) if (saved.pc?.[k]) fresh.pc[k] = saved.pc[k];
    return fresh;
  } catch {
    return fresh;
  }
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const latency = () => sleep(120 + Math.random() * 280);

export class MockAdapter implements DeviceAdapter {
  readonly label = '模拟数据（未连接真实设备）';
  readonly isMock = true;
  private db: MockDb = loadDb();
  private token: string | null = null;

  /** 清空模拟数据，回到初始状态 */
  static reset() {
    localStorage.removeItem(STORAGE_KEY);
  }

  private save() {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(this.db));
  }

  private requireAuth() {
    if (this.token !== MOCK_TOKEN) throw new AuthError();
  }

  async login(password: string): Promise<string> {
    await latency();
    if (!password.trim()) throw new Error('请输入密码');
    return MOCK_TOKEN;
  }

  async checkToken(token: string): Promise<boolean> {
    return token === MOCK_TOKEN;
  }

  setToken(token: string | null) {
    this.token = token;
  }

  async getStates(): Promise<StateMap> {
    await latency();
    this.requireAuth();
    const now = Date.now();
    const out: StateMap = {};
    for (const [id, gangs] of Object.entries(this.db.switches)) {
      out[id] = { type: 'switch', online: true, gangs: { ...gangs } };
    }
    for (const [id, s] of Object.entries(this.db.ac)) out[id] = { type: 'ac', online: true, ...s };
    for (const [id, s] of Object.entries(this.db.tv)) out[id] = { type: 'tv', online: true, ...s };
    for (const [id, s] of Object.entries(this.db.pc)) {
      const cycling = s.cycleUntil !== null && now < s.cycleUntil;
      if (s.cycleUntil !== null && !cycling) {
        // 断电结束，插座重新通电，电脑来电自动开机
        s.plugOn = true;
        s.runningSince = s.cycleUntil;
        s.cycleUntil = null;
        this.save();
      }
      let powerW = 0;
      if (s.plugOn && !cycling) {
        // 开机后功率逐渐升高；没开机时是待机功率
        powerW = s.runningSince ? Math.round(85 + Math.random() * 20) : Math.round(1 + Math.random() * 2);
      }
      out[id] = { type: 'pc', online: true, plugOn: s.plugOn && !cycling, powerW, cycling };
    }
    return out;
  }

  async send(cmd: Command): Promise<void> {
    await latency();
    this.requireAuth();
    const now = Date.now();
    switch (cmd.kind) {
      case 'switch': {
        const gangs = this.db.switches[cmd.deviceId];
        if (!gangs || !(cmd.code in gangs)) throw new Error('找不到这个开关');
        gangs[cmd.code] = cmd.on;
        break;
      }
      case 'switches': {
        for (const it of cmd.items) {
          const gangs = this.db.switches[it.deviceId];
          if (!gangs || !(it.code in gangs)) throw new Error('找不到这个开关');
        }
        for (const it of cmd.items) this.db.switches[it.deviceId][it.code] = it.on;
        break;
      }
      case 'lightsOff': {
        for (const d of home.devices) {
          if (d.type !== 'switch' || (cmd.floor && d.floor !== cmd.floor)) continue;
          for (const code of Object.keys(this.db.switches[d.id])) this.db.switches[d.id][code] = false;
        }
        break;
      }
      case 'ac': {
        if (!this.db.ac[cmd.deviceId]) throw new Error('找不到这台空调');
        this.db.ac[cmd.deviceId] = { last: { ...cmd.setting }, lastAt: now };
        break;
      }
      case 'tv': {
        if (!this.db.tv[cmd.deviceId]) throw new Error('找不到这台电视');
        this.db.tv[cmd.deviceId] = { lastKey: cmd.key, lastAt: now };
        break;
      }
      case 'pcPowerOn': {
        const pc = this.db.pc[cmd.deviceId];
        const cfg = home.devices.find((d) => d.id === cmd.deviceId);
        if (!pc || !cfg || cfg.type !== 'pc') throw new Error('找不到这台电脑');
        if (pc.cycleUntil !== null && now < pc.cycleUntil) throw new Error('正在开机中，请稍候');
        pc.plugOn = false;
        pc.runningSince = null;
        pc.cycleUntil = now + cfg.offSeconds * 1000;
        break;
      }
    }
    this.save();
  }
}
