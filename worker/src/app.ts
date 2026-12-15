/**
 * 家庭控制 API 的全部逻辑（index.ts 只负责把设备清单传进来）。
 *
 *   GET  /api/health          不用登录：服务是否正常、密钥是否设置好
 *   POST /api/login           {password} → {token}
 *   GET  /api/session         检查 token 是否有效
 *   GET  /api/states          所有设备的状态
 *   POST /api/command         下发指令（开关、关灯、空调、电视、电脑开机）
 *   GET  /setup               安装时用的网页：输入密码，列出所有设备编号
 *   GET  /api/setup/devices   安装时用：列出涂鸦账号下的所有设备和红外遥控，方便填 devices.json
 *   GET  /api/relay           家里中控屏连上来当中转（WebSocket），见 relay.ts
 *
 * 涂鸦密钥只在这里（Cloudflare 的 Secrets），绝不下发给 App。
 */
import type {
  AcFan,
  AcMode,
  AcSetting,
  Command,
  DeviceConfig,
  DeviceState,
  HomeConfig,
  PcDevice,
  StateMap,
  SwitchDevice,
  TvDevice,
  TvKey,
} from '../../shared/types.ts';
import { type AttemptResult, guardStub, LoginGuard } from './guard.ts';
import { RelayOfflineError, RelayTimeoutError, relayFetch, relayStub } from './relay.ts';
import { type FetchFn, hmacHex, TuyaClient, TuyaError } from './tuya.ts';

export interface Env {
  TUYA_BASE_URL: string;
  ALLOWED_ORIGINS: string;
  TUYA_CLIENT_ID?: string;
  TUYA_CLIENT_SECRET?: string;
  APP_PASSWORD?: string;
  /** 保存空调 / 电视最后一次指令（红外读不到实际状态）。没绑定时只存在内存里 */
  STATE?: KVNamespace;
  /** "true"：通过家里的中控屏连涂鸦（涂鸦中国数据中心不接受国外 IP） */
  TUYA_VIA_RELAY?: string;
  /** 家里中转用的 Durable Object */
  RELAY?: DurableObjectNamespace;
  /** 防猜密码计数用的 Durable Object（没绑定时退回到内存计数） */
  GUARD?: DurableObjectNamespace;
}

export interface Deps {
  fetch?: FetchFn;
  now?: () => number;
  sleep?: (ms: number) => Promise<void>;
}

/** 状态缓存几毫秒：几块屏幕同时轮询时，只问涂鸦一次 */
const STATES_TTL = 4000;
/** 登录有效期：400 天（中控屏一直保持登录） */
const TOKEN_DAYS = 400;

// ---------------------------------------------------------------- 红外编码

/** 涂鸦红外空调「场景指令」的编码 */
const AC_MODE: Record<AcMode, number> = { cool: 0, heat: 1, auto: 2, fan: 3, dry: 4 };
const AC_WIND: Record<AcFan, number> = { auto: 0, low: 1, mid: 2, high: 3 };

/** 电视按键：先按名字找，找不到再用涂鸦标准按键编号 */
const TV_KEYS: Record<TvKey, { names: string[]; ids: number[] }> = {
  power: { names: ['power', 'poweron', 'onoff', '电源'], ids: [1] },
  vol_up: { names: ['volumeup', 'volup', 'volume+', 'vol+', '音量+'], ids: [50] },
  vol_down: { names: ['volumedown', 'voldown', 'volume-', 'vol-', '音量-'], ids: [51] },
  mute: { names: ['mute', '静音'], ids: [106] },
  ch_up: { names: ['channelup', 'chup', 'channel+', 'ch+', '频道+'], ids: [43] },
  ch_down: { names: ['channeldown', 'chdown', 'channel-', 'ch-', '频道-'], ids: [44] },
};

const normKey = (s: string) => s.toLowerCase().replace(/[\s_]/g, '');

// ---------------------------------------------------------------- 本地记忆（空调 / 电视 / 电脑）

interface Memory {
  ac: Record<string, { last: AcSetting; lastAt: number }>;
  tv: Record<string, { lastKey: TvKey; lastAt: number }>;
  pc: Record<string, { cycleUntil: number }>;
}

const MEMORY_KEY = 'memory-v1';
let memoryFallback: Memory = { ac: {}, tv: {}, pc: {} };

async function loadMemory(env: Env): Promise<Memory> {
  if (!env.STATE) return memoryFallback;
  const m = await env.STATE.get<Memory>(MEMORY_KEY, 'json');
  return { ac: m?.ac ?? {}, tv: m?.tv ?? {}, pc: m?.pc ?? {} };
}

async function saveMemory(env: Env, m: Memory) {
  if (!env.STATE) {
    memoryFallback = m;
    return;
  }
  await env.STATE.put(MEMORY_KEY, JSON.stringify(m));
}

// ---------------------------------------------------------------- 工具

class HttpError extends Error {
  readonly status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

function json(data: unknown, status: number, headers: Record<string, string> = {}) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...headers },
  });
}

function cors(req: Request, env: Env): Record<string, string> {
  const origin = req.headers.get('Origin') ?? '';
  const allowed = (env.ALLOWED_ORIGINS ?? '').split(',').map((s) => s.trim());
  if (!origin || !allowed.includes(origin)) return {};
  return {
    'Access-Control-Allow-Origin': origin,
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  };
}

/** 比较两个字符串，耗时和内容无关（防止按时间猜密码） */
function safeEqual(a: string, b: string): boolean {
  const ea = new TextEncoder().encode(a);
  const eb = new TextEncoder().encode(b);
  let diff = ea.length ^ eb.length;
  for (let i = 0; i < Math.max(ea.length, eb.length); i++) diff |= (ea[i] ?? 0) ^ (eb[i] ?? 0);
  return diff === 0;
}

function chunk<T>(list: T[], size: number): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < list.length; i += size) out.push(list.slice(i, i + size));
  return out;
}

const filled = (s: string | undefined): s is string => typeof s === 'string' && s.trim() !== '';

const viaRelay = (env: Env) => env.TUYA_VIA_RELAY === 'true';

// ---------------------------------------------------------------- App

export function createApp(home: HomeConfig, deps: Deps = {}) {
  const now = deps.now ?? Date.now;
  const sleep = deps.sleep ?? ((ms: number) => new Promise<void>((r) => setTimeout(r, ms)));
  const byId = new Map<string, DeviceConfig>(home.devices.map((d) => [d.id, d]));

  let statesCache: { at: number; data: StateMap } | null = null;
  const tvKeyCache = new Map<string, { categoryId: number | string; keys: { key: string; key_id: number; key_name?: string }[] }>();

  function tuya(env: Env): TuyaClient {
    if (!filled(env.TUYA_CLIENT_ID) || !filled(env.TUYA_CLIENT_SECRET)) {
      throw new HttpError(503, '服务器还没设置涂鸦密钥（TUYA_CLIENT_ID / TUYA_CLIENT_SECRET）');
    }
    let fetchFn: FetchFn = deps.fetch ?? fetch;
    if (viaRelay(env)) {
      if (!env.RELAY) throw new HttpError(503, '服务器设置不完整：缺少中转（RELAY）');
      fetchFn = relayFetch(env.RELAY);
    }
    return new TuyaClient(
      { baseUrl: env.TUYA_BASE_URL || 'https://openapi.tuyacn.com', clientId: env.TUYA_CLIENT_ID, secret: env.TUYA_CLIENT_SECRET },
      fetchFn,
      now,
    );
  }

  // ---------- 登录

  /** 签名用的钥匙：改了登录密码或涂鸦密钥，以前发的 token 全部失效 */
  const tokenKey = (env: Env) => `wojia|${env.APP_PASSWORD ?? ''}|${env.TUYA_CLIENT_SECRET ?? ''}`;

  async function issueToken(env: Env): Promise<string> {
    const iat = Math.floor(now() / 1000);
    return `${iat}.${await hmacHex(tokenKey(env), `v1.${iat}`)}`;
  }

  async function checkToken(req: Request, env: Env, allowQuery = false): Promise<void> {
    const auth = req.headers.get('Authorization') ?? '';
    let token = auth.startsWith('Bearer ') ? auth.slice(7).trim() : '';
    if (!token && allowQuery) token = new URL(req.url).searchParams.get('token') ?? '';
    const [iatStr, sig] = token.split('.');
    const iat = Number(iatStr);
    if (!filled(env.APP_PASSWORD) || !Number.isFinite(iat) || !sig) throw new HttpError(401, '请先登录');
    if (now() / 1000 - iat > TOKEN_DAYS * 86400) throw new HttpError(401, '登录已过期，请重新登录');
    if (!safeEqual(sig, await hmacHex(tokenKey(env), `v1.${iat}`))) throw new HttpError(401, '登录已失效，请重新登录');
  }

  // ---------- 防猜密码（见 guard.ts）

  const memGuard = new LoginGuard();

  async function guardCall(env: Env, action: 'attempt' | 'success'): Promise<AttemptResult> {
    if (!env.GUARD) {
      if (action === 'success') {
        memGuard.success();
        return { ok: true, left: 0 };
      }
      return memGuard.attempt(now());
    }
    const r = await guardStub(env.GUARD).fetch(`https://guard/${action}`, { method: 'POST' });
    return (await r.json()) as AttemptResult;
  }

  const duration = (ms: number) => {
    const m = Math.ceil(ms / 60000);
    return m < 60 ? `${m} 分钟` : `${Math.ceil(m / 60)} 小时`;
  };

  async function login(req: Request, env: Env) {
    if (!filled(env.APP_PASSWORD)) throw new HttpError(503, '服务器还没设置登录密码（APP_PASSWORD）');
    const body = (await req.json().catch(() => null)) as { password?: unknown } | null;
    const password = typeof body?.password === 'string' ? body.password : '';
    const g = await guardCall(env, 'attempt');
    if (!g.ok) {
      throw new HttpError(
        429,
        `密码错的次数太多，为了安全暂时不能登录，请 ${duration(g.retryAfterMs)}后再试（已经登录的设备照常能用）`,
      );
    }
    if (!safeEqual(password, env.APP_PASSWORD)) {
      await sleep(800); // 放慢猜密码
      if (g.lockMs) throw new HttpError(401, `密码不对。错的次数太多，登录已暂时锁住，请 ${duration(g.lockMs)}后再试`);
      if (g.left <= 3) throw new HttpError(401, `密码不对（再错 ${g.left} 次会暂时锁住登录）`);
      throw new HttpError(401, '密码不对');
    }
    await guardCall(env, 'success');
    return { token: await issueToken(env) };
  }

  // ---------- 状态

  /** 读涂鸦设备：在线状态和各项数据（code → value） */
  async function readDevices(client: TuyaClient, ids: string[]) {
    const online = new Map<string, boolean>();
    const status = new Map<string, Record<string, unknown>>();
    if (ids.length === 0) return { online, status };

    const toMap = (list: { code: string; value: unknown }[] | undefined) =>
      Object.fromEntries((list ?? []).map((s) => [s.code, s.value]));

    try {
      // 批量接口：一次最多 20 个
      for (const part of chunk(ids, 20)) {
        const q = { device_ids: part.join(',') };
        const [info, st] = await Promise.all([
          client.request<{ devices?: { id: string; online: boolean }[] }>('GET', '/v1.0/iot-03/devices', { query: q }),
          client.request<{ id: string; status: { code: string; value: unknown }[] }[]>('GET', '/v1.0/iot-03/devices/status', {
            query: q,
          }),
        ]);
        for (const d of info.devices ?? []) online.set(d.id, d.online);
        for (const d of st ?? []) status.set(d.id, toMap(d.status));
      }
    } catch (e) {
      if (!(e instanceof TuyaError)) throw e;
      // 批量接口没开通或没权限：改成一个一个查
      online.clear();
      status.clear();
      await Promise.all(
        ids.map(async (id) => {
          try {
            const d = await client.request<{ online: boolean; status: { code: string; value: unknown }[] }>(
              'GET',
              `/v1.0/devices/${id}`,
            );
            online.set(id, d.online);
            status.set(id, toMap(d.status));
          } catch (err) {
            if (!(err instanceof TuyaError)) throw err;
            online.set(id, false);
          }
        }),
      );
    }
    return { online, status };
  }

  async function getStates(env: Env): Promise<StateMap> {
    if (statesCache && now() - statesCache.at < STATES_TTL) return statesCache.data;
    const client = tuya(env);

    const ids = new Set<string>();
    for (const d of home.devices) {
      if ((d.type === 'switch' || d.type === 'pc') && filled(d.tuyaDeviceId)) ids.add(d.tuyaDeviceId);
      if ((d.type === 'ac' || d.type === 'tv') && filled(d.infraredId)) ids.add(d.infraredId);
    }
    const [{ online, status }, memory] = await Promise.all([readDevices(client, [...ids]), loadMemory(env)]);
    const t = now();

    const out: StateMap = {};
    for (const d of home.devices) {
      let s: DeviceState;
      switch (d.type) {
        case 'switch': {
          const st = status.get(d.tuyaDeviceId) ?? {};
          s = {
            type: 'switch',
            online: online.get(d.tuyaDeviceId) ?? false,
            gangs: Object.fromEntries(d.gangs.map((g) => [g.code, st[g.code] === true])),
          };
          break;
        }
        case 'ac': {
          const m = memory.ac[d.id];
          s = { type: 'ac', online: online.get(d.infraredId) ?? false, last: m?.last ?? null, lastAt: m?.lastAt ?? null };
          break;
        }
        case 'tv': {
          const m = memory.tv[d.id];
          s = { type: 'tv', online: online.get(d.infraredId) ?? false, lastKey: m?.lastKey ?? null, lastAt: m?.lastAt ?? null };
          break;
        }
        case 'pc': {
          const st = status.get(d.tuyaDeviceId) ?? {};
          const raw = st.cur_power;
          // 插座的功率一般以 0.1 瓦为单位
          const powerW = typeof raw === 'number' ? Math.round(raw / 10) : null;
          const cycling = (memory.pc[d.id]?.cycleUntil ?? 0) > t;
          s = { type: 'pc', online: online.get(d.tuyaDeviceId) ?? false, plugOn: cycling ? false : st[d.switchCode] === true, powerW, cycling };
          break;
        }
      }
      out[d.id] = s;
    }
    statesCache = { at: t, data: out };
    return out;
  }

  // ---------- 指令

  function device<T extends DeviceConfig['type']>(id: unknown, type: T): Extract<DeviceConfig, { type: T }> {
    const d = typeof id === 'string' ? byId.get(id) : undefined;
    if (!d || d.type !== type) throw new HttpError(400, `找不到设备：${String(id)}`);
    return d as Extract<DeviceConfig, { type: T }>;
  }

  function need(id: string | undefined, what: string): string {
    if (!filled(id)) throw new HttpError(409, `${what}还没填涂鸦设备编号（devices.json）`);
    return id;
  }

  async function sendDp(client: TuyaClient, deviceId: string, commands: { code: string; value: unknown }[]) {
    try {
      await client.request('POST', `/v1.0/iot-03/devices/${deviceId}/commands`, { body: { commands } });
    } catch (e) {
      if (!(e instanceof TuyaError)) throw e;
      // 有的项目只开通了旧版接口
      await client.request('POST', `/v1.0/devices/${deviceId}/commands`, { body: { commands } });
    }
  }

  /** 一批开关：同一个面板的几路合成一条指令 */
  async function setSwitches(client: TuyaClient, items: { device: SwitchDevice; code: string; on: boolean }[]) {
    const groups = new Map<string, { code: string; value: boolean }[]>();
    for (const it of items) {
      const id = need(it.device.tuyaDeviceId, it.device.name);
      if (!it.device.gangs.some((g) => g.code === it.code)) throw new HttpError(400, `${it.device.name} 没有 ${it.code}`);
      groups.set(id, [...(groups.get(id) ?? []), { code: it.code, value: it.on }]);
    }
    const results = await Promise.allSettled([...groups].map(([id, cmds]) => sendDp(client, id, cmds)));
    const failed = results.filter((r) => r.status === 'rejected');
    if (failed.length === results.length && failed.length > 0) throw (failed[0] as PromiseRejectedResult).reason;
    if (failed.length > 0) throw new HttpError(502, `有 ${failed.length} 个开关没有响应，其它已经执行`);
  }

  async function sendTvKey(client: TuyaClient, d: TvDevice, key: TvKey) {
    const ir = need(d.infraredId, `${d.name}的红外遥控器`);
    const remote = need(d.remoteId, `${d.name}的遥控（remoteId）`);
    const cacheKey = `${ir}/${remote}`;
    let info = tvKeyCache.get(cacheKey);
    if (!info) {
      const r = await client.request<{ category_id: number | string; key_list?: { key: string; key_id: number; key_name?: string }[] }>(
        'GET',
        `/v2.0/infrareds/${ir}/remotes/${remote}/keys`,
      );
      info = { categoryId: r.category_id, keys: r.key_list ?? [] };
      tvKeyCache.set(cacheKey, info);
    }
    const want = TV_KEYS[key];
    const found =
      info.keys.find((k) => want.names.includes(normKey(k.key)) || (k.key_name && want.names.includes(normKey(k.key_name)))) ??
      info.keys.find((k) => want.ids.includes(k.key_id));
    if (!found) throw new HttpError(409, `电视遥控里找不到「${key}」这个按键`);
    await client.request('POST', `/v2.0/infrareds/${ir}/remotes/${remote}/raw/command`, {
      body: { category_id: info.categoryId, key_id: found.key_id, key: found.key },
    });
  }

  async function pcPowerOn(client: TuyaClient, env: Env, d: PcDevice, ctx?: ExecutionContext) {
    const id = need(d.tuyaDeviceId, `${d.name}的插座`);
    const off = Math.max(3, Math.min(25, d.offSeconds || 10));
    const countdown = d.switchCode.replace(/^switch/, 'countdown');
    try {
      // 插座自带倒计时：断电后 off 秒自动通电（就算服务器这边出问题也会通电）
      await sendDp(client, id, [
        { code: d.switchCode, value: false },
        { code: countdown, value: off },
      ]);
    } catch (e) {
      if (!(e instanceof TuyaError)) throw e;
      // 插座不支持倒计时：先断电，等 off 秒再通电
      await sendDp(client, id, [{ code: d.switchCode, value: false }]);
      const on = sleep(off * 1000).then(() => sendDp(client, id, [{ code: d.switchCode, value: true }]));
      if (ctx) ctx.waitUntil(on);
      else await on;
    }
    const m = await loadMemory(env);
    m.pc[d.id] = { cycleUntil: now() + (off + 3) * 1000 };
    await saveMemory(env, m);
  }

  async function runCommand(cmd: Command, env: Env, ctx?: ExecutionContext) {
    const client = tuya(env);
    switch (cmd.kind) {
      case 'switch':
        return setSwitches(client, [{ device: device(cmd.deviceId, 'switch'), code: cmd.code, on: cmd.on === true }]);
      case 'switches':
        if (!Array.isArray(cmd.items) || cmd.items.length === 0) throw new HttpError(400, '没有要开关的灯');
        return setSwitches(
          client,
          cmd.items.map((i) => ({ device: device(i.deviceId, 'switch'), code: i.code, on: i.on === true })),
        );
      case 'lightsOff': {
        const items = home.devices
          .filter((d): d is SwitchDevice => d.type === 'switch' && (!cmd.floor || d.floor === cmd.floor) && filled(d.tuyaDeviceId))
          .flatMap((d) => d.gangs.map((g) => ({ device: d, code: g.code, on: false })));
        if (items.length === 0) throw new HttpError(409, '这里的开关都还没填涂鸦设备编号');
        return setSwitches(client, items);
      }
      case 'ac': {
        const d = device(cmd.deviceId, 'ac');
        const s = cmd.setting;
        if (!s || !(s.mode in AC_MODE) || !(s.fan in AC_WIND) || !Number.isInteger(s.temp) || s.temp < 16 || s.temp > 30) {
          throw new HttpError(400, '空调设置不对');
        }
        const ir = need(d.infraredId, `${d.name}的红外遥控器`);
        const remote = need(d.remoteId, `${d.name}的遥控（remoteId）`);
        await client.request('POST', `/v2.0/infrareds/${ir}/air-conditioners/${remote}/scenes/command`, {
          body: { power: s.power ? 1 : 0, mode: AC_MODE[s.mode], temp: s.temp, wind: AC_WIND[s.fan] },
        });
        const m = await loadMemory(env);
        m.ac[d.id] = { last: { power: s.power, mode: s.mode, temp: s.temp, fan: s.fan }, lastAt: now() };
        await saveMemory(env, m);
        return;
      }
      case 'tv': {
        const d = device(cmd.deviceId, 'tv');
        if (!(cmd.key in TV_KEYS)) throw new HttpError(400, '电视按键不对');
        await sendTvKey(client, d, cmd.key);
        const m = await loadMemory(env);
        m.tv[d.id] = { lastKey: cmd.key, lastAt: now() };
        await saveMemory(env, m);
        return;
      }
      case 'pcPowerOn':
        return pcPowerOn(client, env, device(cmd.deviceId, 'pc'), ctx);
      default:
        throw new HttpError(400, '不认识的指令');
    }
  }

  // ---------- 安装时用：列出涂鸦账号下的设备

  async function setupDevices(env: Env) {
    const client = tuya(env);
    const tried: string[] = [];
    type Dev = { id: string; name: string; category?: string; product_name?: string; online?: boolean };
    let devices: Dev[] | null = null;

    // 关联的 App 账号下的设备（不同项目类型开通的接口不一样，按顺序试）
    const attempts: [string, Record<string, string | number>, (r: any) => Dev[]][] = [
      ['/v1.0/iot-01/associated-users/devices', { size: 100 }, (r) => r?.devices ?? r?.list ?? []],
      ['/v1.3/iot-03/devices', { page_size: 100 }, (r) => r?.list ?? r?.devices ?? []],
      ['/v2.0/cloud/thing/device', { page_size: 20 }, (r) => (Array.isArray(r) ? r : (r?.list ?? []))],
      [`/v1.0/users/${await client.uid()}/devices`, {}, (r) => (Array.isArray(r) ? r : [])],
    ];
    for (const [path, query, pick] of attempts) {
      try {
        const list = pick(await client.request('GET', path, { query }));
        tried.push(`${path}：${list.length} 个`);
        if (list.length > 0) {
          devices = list;
          break;
        }
      } catch (e) {
        if (!(e instanceof TuyaError)) throw e;
        tried.push(`${path}：${e.code} ${e.message}`);
      }
    }

    const out = await Promise.all(
      (devices ?? []).map(async (d) => {
        const item: Record<string, unknown> = {
          id: d.id,
          name: d.name,
          category: d.category,
          product: d.product_name,
          online: d.online,
        };
        // 红外遥控器：列出里面添加的遥控（空调、电视）
        if (d.category === 'wnykq' || d.category === 'hwktwkq' || /红外|遥控|IR/i.test(d.name ?? '')) {
          try {
            item.remotes = await client.request('GET', `/v2.0/infrareds/${d.id}/remotes`);
          } catch (e) {
            if (e instanceof TuyaError) item.remotes = `读取失败：${e.code} ${e.message}`;
          }
        }
        // 开关面板 / 插座：列出现在的各路状态（看有几路、功率字段叫什么）
        if (!item.remotes) {
          try {
            item.status = await client.request('GET', `/v1.0/iot-03/devices/${d.id}/status`);
          } catch {
            try {
              item.status = (await client.request<{ status?: unknown }>('GET', `/v1.0/devices/${d.id}`)).status;
            } catch {
              // 忽略
            }
          }
        }
        return item;
      }),
    );
    return { devices: out, tried };
  }

  /** 中转状态（不用登录也能看，只给数量，不给设备名） */
  async function relayHealth(env: Env) {
    if (!viaRelay(env)) return { enabled: false };
    if (!env.RELAY) return { enabled: true, online: 0, error: '缺少 RELAY 绑定' };
    try {
      const r = (await (await relayStub(env.RELAY).fetch('https://relay/status')).json()) as { relays: { online: boolean }[] };
      return { enabled: true, online: r.relays.filter((x) => x.online).length };
    } catch {
      return { enabled: true, online: 0, error: '读取失败' };
    }
  }

  // ---------- 路由

  return {
    async fetch(req: Request, env: Env, ctx?: ExecutionContext): Promise<Response> {
      const h = cors(req, env);
      if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: h });
      const { pathname } = new URL(req.url);
      try {
        switch (`${req.method} ${pathname}`) {
          case 'GET /setup':
            return new Response(SETUP_PAGE, {
              headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', 'X-Frame-Options': 'DENY' },
            });
          case 'GET /api/health':
            return json(
              {
                ok: true,
                stage: 2,
                tuyaConfigured: filled(env.TUYA_CLIENT_ID) && filled(env.TUYA_CLIENT_SECRET),
                passwordConfigured: filled(env.APP_PASSWORD),
                storage: env.STATE ? 'kv' : 'memory',
                devices: home.devices.length,
                devicesWithId: home.devices.filter((d) =>
                  d.type === 'switch' || d.type === 'pc' ? filled(d.tuyaDeviceId) : filled(d.infraredId) && filled(d.remoteId),
                ).length,
                relay: await relayHealth(env),
              },
              200,
              h,
            );
          case 'POST /api/login':
            return json(await login(req, env), 200, h);
          case 'GET /api/session':
            await checkToken(req, env);
            return json({ ok: true }, 200, h);
          case 'GET /api/states':
            await checkToken(req, env);
            return json({ states: await getStates(env), at: now() }, 200, h);
          case 'POST /api/command': {
            await checkToken(req, env);
            const cmd = (await req.json().catch(() => null)) as Command | null;
            if (!cmd || typeof cmd !== 'object' || !('kind' in cmd)) throw new HttpError(400, '指令格式不对');
            await runCommand(cmd, env, ctx);
            statesCache = null;
            return json({ ok: true }, 200, h);
          }
          case 'GET /api/setup/devices':
            await checkToken(req, env);
            return json(await setupDevices(env), 200, h);
          case 'GET /api/relay': {
            // 中控屏的 WebSocket 不一定能带请求头，所以也接受 ?token=
            await checkToken(req, env, true);
            if (!env.RELAY) throw new HttpError(503, '服务器没有开启中转');
            if (req.headers.get('Upgrade')?.toLowerCase() !== 'websocket') throw new HttpError(426, '需要 WebSocket');
            const name = new URL(req.url).searchParams.get('name') ?? '';
            return relayStub(env.RELAY).fetch(new Request(`https://relay/connect?name=${encodeURIComponent(name)}`, req));
          }
          default:
            return json({ error: '找不到这个接口' }, 404, h);
        }
      } catch (e) {
        if (e instanceof HttpError) return json({ error: e.message }, e.status, h);
        if (e instanceof TuyaError) return json({ error: `涂鸦接口出错：${e.message}（${e.code}）`, tuyaCode: e.code }, 502, h);
        if (e instanceof RelayOfflineError) {
          return json({ error: '家里的中转设备不在线：请确认家里的中控屏开着「我的家」App、连着 Wi-Fi', relay: 'offline' }, 503, h);
        }
        if (e instanceof RelayTimeoutError) return json({ error: '家里的中转设备没有及时回应，请稍后再试', relay: 'timeout' }, 504, h);
        console.error(e);
        return json({ error: '服务器出错了' }, 500, h);
      }
    },
  };
}

/** 安装时用的网页：在浏览器里输入登录密码，列出涂鸦账号下的设备和红外遥控编号 */
const SETUP_PAGE = `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>设备编号</title>
<style>
body{font:16px/1.6 system-ui,sans-serif;background:#14161c;color:#eee;margin:0;padding:20px;max-width:900px}
input,button{font:inherit;padding:10px 14px;border-radius:10px;border:1px solid #444;background:#222;color:#eee}
button{background:#6cb6ff;color:#012;border:0;font-weight:600;cursor:pointer}
table{border-collapse:collapse;width:100%;margin:16px 0}td,th{border-bottom:1px solid #333;padding:6px 8px;text-align:left;vertical-align:top;font-size:14px}
code{background:#000;padding:1px 5px;border-radius:5px;user-select:all}pre{background:#000;padding:12px;border-radius:10px;overflow:auto;font-size:12px;max-height:50vh}
.muted{color:#999;font-size:14px}.err{color:#ff7b72}
</style></head><body>
<h2>涂鸦设备编号</h2>
<p class="muted">输入 App 的登录密码，列出涂鸦账号下的所有设备。把编号填进 shared/devices.json（或把下面「完整数据」复制给帮你配置的人，里面没有任何密钥）。</p>
<form id="f"><input id="pw" type="password" placeholder="登录密码" autofocus> <button>查看</button></form>
<p id="msg" class="muted"></p><div id="out"></div>
<script>
const $ = (id) => document.getElementById(id);
const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
$('f').onsubmit = async (e) => {
  e.preventDefault(); $('msg').className = 'muted'; $('msg').textContent = '读取中…'; $('out').innerHTML = '';
  try {
    const l = await fetch('/api/login', {method:'POST', headers:{'Content-Type':'application/json'}, body: JSON.stringify({password: $('pw').value})});
    const lj = await l.json(); if (!l.ok) throw new Error(lj.error || l.status);
    const r = await fetch('/api/setup/devices', {headers:{Authorization:'Bearer ' + lj.token}});
    const d = await r.json(); if (!r.ok) throw new Error(d.error || r.status);
    $('msg').textContent = '找到 ' + d.devices.length + ' 个设备';
    let h = '<table><tr><th>名字</th><th>类型</th><th>设备编号</th><th>在线</th><th>红外遥控 / 状态</th></tr>';
    for (const x of d.devices) {
      let extra = '';
      if (Array.isArray(x.remotes)) extra = x.remotes.map((m) => esc(m.remote_name || m.name) + '：<code>' + esc(m.remote_id || m.id) + '</code>').join('<br>');
      else if (x.remotes) extra = esc(x.remotes);
      else if (Array.isArray(x.status)) extra = x.status.map((s) => esc(s.code) + '=' + esc(JSON.stringify(s.value))).join('<br>');
      h += '<tr><td>' + esc(x.name) + '</td><td>' + esc(x.category) + '</td><td><code>' + esc(x.id) + '</code></td><td>' + (x.online ? '✅' : '❌') + '</td><td>' + extra + '</td></tr>';
    }
    h += '</table><p>完整数据 <button id="cp" type="button">复制</button></p><pre id="raw">' + esc(JSON.stringify(d, null, 2)) + '</pre>';
    $('out').innerHTML = h;
    $('cp').onclick = () => navigator.clipboard.writeText($('raw').textContent).then(() => ($('cp').textContent = '已复制'));
  } catch (err) { $('msg').className = 'err'; $('msg').textContent = '出错了：' + err.message; }
};
</script></body></html>`;
