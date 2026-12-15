/**
 * Worker 测试：用一个假的涂鸦服务器，检查签名、登录、读状态、下发指令。
 * 运行：npm test（Node 22 以上，直接跑 TypeScript）
 */
import assert from 'node:assert/strict';
import { beforeEach, describe, it } from 'node:test';
import type { HomeConfig } from '../../shared/types.ts';
import { createApp, type Env } from '../src/app.ts';
import { handleGuard, LoginGuard } from '../src/guard.ts';
import { RelayHub } from '../src/relay.ts';
import { buildUrl, hmacHex, resetTokenCache, sha256Hex } from '../src/tuya.ts';

const CLIENT_ID = 'test-client';
const SECRET = 'test-secret';
const PASSWORD = '家里的密码';

const home: HomeConfig = {
  floors: [
    { id: 'f1', name: '一楼' },
    { id: 'f2', name: '二楼' },
  ],
  devices: [
    { id: 'hall', type: 'switch', name: '大厅开关', floor: 'f1', room: '大厅', tuyaDeviceId: 'sw1', gangs: [{ code: 'switch_1', name: '灯带 1' }, { code: 'switch_2', name: '灯带 2' }] },
    { id: 'room', type: 'switch', name: '房间开关', floor: 'f2', room: '房间', tuyaDeviceId: 'sw2', gangs: [{ code: 'switch_1', name: '房间灯' }] },
    { id: 'empty', type: 'switch', name: '还没装', floor: 'f2', room: '书房', tuyaDeviceId: '', gangs: [{ code: 'switch_1', name: '书房灯' }] },
    { id: 'ac1', type: 'ac', name: '空调', floor: 'f2', room: '房间', infraredId: 'ir1', remoteId: 'acRemote' },
    { id: 'tv', type: 'tv', name: '电视', floor: 'f1', room: '客厅', infraredId: 'ir2', remoteId: 'tvRemote' },
    { id: 'pc', type: 'pc', name: '电脑', floor: 'f2', room: '书房', tuyaDeviceId: 'plug', switchCode: 'switch_1', offSeconds: 10 },
  ],
};

interface Call {
  method: string;
  url: string;
  body: unknown;
}

/** 假的涂鸦服务器：检查签名，记录请求，按路径返回数据 */
function fakeTuya(clock: { t: number }, opts: { batch?: boolean; countdown?: boolean } = {}) {
  const calls: Call[] = [];
  const dps: Record<string, Record<string, unknown>> = {
    sw1: { switch_1: true, switch_2: false },
    sw2: { switch_1: false },
    plug: { switch_1: true, cur_power: 853 },
  };
  let tokens = 0;

  const fetchFn = async (input: RequestInfo | URL, init?: RequestInit): Promise<Response> => {
    const full = new URL(String(input));
    const url = full.pathname + full.search;
    const h = new Headers(init?.headers as HeadersInit);
    const method = init?.method ?? 'GET';
    const body = typeof init?.body === 'string' ? init.body : '';
    const ok = (result: unknown) => new Response(JSON.stringify({ success: true, result, t: clock.t }));
    const fail = (code: number, msg: string) => new Response(JSON.stringify({ success: false, code, msg }));

    // 检查签名
    assert.equal(h.get('client_id'), CLIENT_ID);
    assert.equal(h.get('sign_method'), 'HMAC-SHA256');
    const token = h.get('access_token') ?? '';
    const stringToSign = [method, await sha256Hex(body), '', url].join('\n');
    const expected = (await hmacHex(SECRET, CLIENT_ID + token + h.get('t') + stringToSign)).toUpperCase();
    assert.equal(h.get('sign'), expected, `签名不对：${method} ${url}`);

    calls.push({ method, url, body: body ? JSON.parse(body) : undefined });
    const path = full.pathname;
    const q = full.searchParams;

    if (path === '/v1.0/token') {
      tokens++;
      return ok({ access_token: `tok${tokens}`, expire_time: 7200, refresh_token: 'r', uid: 'u1' });
    }
    if (path === '/v1.0/iot-01/associated-users/devices') {
      return ok({
        devices: [
          { id: 'sw1', name: '大厅开关', category: 'kg', online: true, local_key: 'should-not-leak' },
          { id: 'ir1', name: '万能遥控', category: 'wnykq', online: true },
        ],
      });
    }
    if (path === '/v2.0/infrareds/ir1/remotes') return ok([{ remote_id: 'acRemote', remote_name: '空调', category_id: 5 }]);
    if (path === '/v1.0/iot-03/devices' && opts.batch !== false) {
      const ids = q.get('device_ids')!.split(',');
      return ok({ devices: ids.map((id) => ({ id, online: id !== 'ir2' })) });
    }
    if (path === '/v1.0/iot-03/devices/status' && opts.batch !== false) {
      const ids = q.get('device_ids')!.split(',');
      return ok(ids.map((id) => ({ id, status: Object.entries(dps[id] ?? {}).map(([code, value]) => ({ code, value })) })));
    }
    if (path.startsWith('/v1.0/iot-03/devices')) return fail(1106, 'permission deny');
    let m = path.match(/^\/v1\.0\/devices\/(\w+)$/);
    if (m) return ok({ online: true, status: Object.entries(dps[m[1]] ?? {}).map(([code, value]) => ({ code, value })) });
    m = path.match(/^\/v1\.0\/devices\/(\w+)\/commands$/);
    if (m) {
      const cmds = (JSON.parse(body) as { commands: { code: string; value: unknown }[] }).commands;
      if (opts.countdown === false && cmds.some((c) => c.code.startsWith('countdown'))) return fail(2008, 'command or value not support');
      for (const c of cmds) (dps[m[1]] ??= {})[c.code] = c.value;
      return ok(true);
    }
    if (/^\/v2\.0\/infrareds\/ir1\/air-conditioners\/acRemote\/scenes\/command$/.test(path)) return ok(true);
    if (path === '/v2.0/infrareds/ir2/remotes/tvRemote/keys') {
      return ok({
        category_id: 2,
        remote_index: 7,
        key_list: [
          { key: 'Power', key_id: 1, key_name: '电源' },
          { key: 'Volume+', key_id: 50, key_name: '音量+' },
          { key: 'Volume-', key_id: 51, key_name: '音量-' },
          { key: 'Mute', key_id: 106, key_name: '静音' },
          { key: 'Channel+', key_id: 43, key_name: '频道+' },
          { key: 'Channel-', key_id: 44, key_name: '频道-' },
        ],
      });
    }
    if (path === '/v2.0/infrareds/ir2/remotes/tvRemote/raw/command') return ok(true);
    return fail(1108, `fake: no route ${method} ${url}`);
  };
  return { fetchFn, calls, dps, tokenCount: () => tokens };
}

function makeKv() {
  const m = new Map<string, string>();
  return {
    async get(k: string, type?: string) {
      const v = m.get(k);
      return v === undefined ? null : type === 'json' ? JSON.parse(v) : v;
    },
    async put(k: string, v: string) {
      m.set(k, v);
    },
  } as unknown as KVNamespace;
}

function setup(opts: Parameters<typeof fakeTuya>[1] = {}) {
  const clock = { t: 1_800_000_000_000 };
  const tuya = fakeTuya(clock, opts);
  const slept: number[] = [];
  const app = createApp(home, {
    fetch: tuya.fetchFn as typeof fetch,
    now: () => clock.t,
    sleep: async (ms) => {
      slept.push(ms);
    },
  });
  const env: Env = {
    TUYA_BASE_URL: 'https://openapi.tuyacn.com',
    ALLOWED_ORIGINS: '',
    TUYA_CLIENT_ID: CLIENT_ID,
    TUYA_CLIENT_SECRET: SECRET,
    APP_PASSWORD: PASSWORD,
    STATE: makeKv(),
  };
  const call = async (method: string, path: string, body?: unknown, token?: string) => {
    const res = await app.fetch(
      new Request(`https://api.example${path}`, {
        method,
        headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
        body: body === undefined ? undefined : JSON.stringify(body),
      }),
      env,
    );
    return { status: res.status, data: (await res.json()) as any };
  };
  const login = async () => (await call('POST', '/api/login', { password: PASSWORD })).data.token as string;
  return { clock, tuya, app, env, call, login, slept };
}

beforeEach(() => resetTokenCache());

describe('签名', () => {
  it('参数按名字排序', () => {
    assert.equal(buildUrl('/a', { z: 1, b: 'x', m: undefined }), '/a?b=x&z=1');
    assert.equal(buildUrl('/a'), '/a');
  });
});

describe('登录', () => {
  it('密码对了发 token，错了 401，token 能用', async () => {
    const { call, login, slept } = setup();
    const bad = await call('POST', '/api/login', { password: '不对' });
    assert.equal(bad.status, 401);
    assert.equal(bad.data.error, '密码不对');
    assert.equal(slept.length, 1, '密码错了要等一下再回');
    const token = await login();
    assert.match(token, /^\d+\.[0-9a-f]{64}$/);
    assert.equal((await call('GET', '/api/session', undefined, token)).status, 200);
    assert.equal((await call('GET', '/api/session', undefined, token + 'x')).status, 401);
    assert.equal((await call('GET', '/api/states')).status, 401);
  });

  it('改了密码，以前的 token 失效', async () => {
    const s = setup();
    const token = await s.login();
    s.env.APP_PASSWORD = '新密码';
    assert.equal((await s.call('GET', '/api/session', undefined, token)).status, 401);
  });

  it('密码错太多次暂时锁住登录；锁住时密码对了也不行，已经登录的设备照常能用', async () => {
    const s = setup();
    const token = await s.login();
    const msgs: string[] = [];
    for (let i = 0; i < 10; i++) msgs.push((await s.call('POST', '/api/login', { password: '猜' + i })).data.error);
    assert.equal(msgs[0], '密码不对');
    assert.match(msgs[7], /再错 2 次会暂时锁住登录/);
    assert.match(msgs[9], /登录已暂时锁住，请 30 分钟后再试/);
    const locked = await s.call('POST', '/api/login', { password: PASSWORD });
    assert.equal(locked.status, 429);
    assert.match(locked.data.error, /暂时不能登录.*已经登录的设备照常能用/);
    assert.equal((await s.call('GET', '/api/session', undefined, token)).status, 200);
    // 30 分钟后能登录，登录成功后计数清零
    s.clock.t += 31 * 60 * 1000;
    assert.equal((await s.call('POST', '/api/login', { password: PASSWORD })).status, 200);
    assert.equal((await s.call('POST', '/api/login', { password: '又错' })).data.error, '密码不对');
  });

  it('绑定了 GUARD 时用 Durable Object 计数（几台设备共用一个计数）', async () => {
    const s = setup();
    const guard = new LoginGuard();
    let hits = 0;
    s.env.GUARD = {
      idFromName: (n: string) => n,
      get: () => ({
        fetch: async (url: string, init?: RequestInit) => {
          hits++;
          return handleGuard(guard, new Request(url, init), s.clock.t);
        },
      }),
    } as unknown as DurableObjectNamespace;
    for (let i = 0; i < 10; i++) await s.call('POST', '/api/login', { password: 'x' });
    assert.equal((await s.call('POST', '/api/login', { password: PASSWORD })).status, 429);
    assert.equal(hits, 11);
  });

  it('没设置密码时提示', async () => {
    const s = setup();
    s.env.APP_PASSWORD = undefined;
    const r = await s.call('POST', '/api/login', { password: 'x' });
    assert.equal(r.status, 503);
    assert.match(r.data.error, /APP_PASSWORD/);
  });

  it('health 不用登录，也不调用涂鸦', async () => {
    const s = setup();
    const r = await s.call('GET', '/api/health');
    assert.equal(r.status, 200);
    assert.equal(r.data.tuyaConfigured, true);
    assert.equal(r.data.devicesWithId, 5);
    assert.equal(s.tuya.calls.length, 0);
  });
});

describe('读状态', () => {
  it('开关、插座功率、红外在线状态；没填编号的显示离线', async () => {
    const s = setup();
    const token = await s.login();
    const r = await s.call('GET', '/api/states', undefined, token);
    assert.equal(r.status, 200);
    const st = r.data.states;
    assert.deepEqual(st.hall, { type: 'switch', online: true, gangs: { switch_1: true, switch_2: false } });
    assert.deepEqual(st.empty, { type: 'switch', online: false, gangs: { switch_1: false } });
    assert.deepEqual(st.pc, { type: 'pc', online: true, plugOn: true, powerW: 85, cycling: false });
    assert.equal(st.ac1.online, true);
    assert.equal(st.tv.online, false);
    assert.equal(st.ac1.last, null);
  });

  it('几秒内重复读，只问涂鸦一次；token 也只取一次', async () => {
    const s = setup();
    const token = await s.login();
    await s.call('GET', '/api/states', undefined, token);
    const n = s.tuya.calls.length;
    await s.call('GET', '/api/states', undefined, token);
    assert.equal(s.tuya.calls.length, n);
    s.clock.t += 5000;
    await s.call('GET', '/api/states', undefined, token);
    assert.ok(s.tuya.calls.length > n);
    assert.equal(s.tuya.tokenCount(), 1);
  });

  it('批量接口没权限时，改成一个一个查', async () => {
    const s = setup({ batch: false });
    const token = await s.login();
    const r = await s.call('GET', '/api/states', undefined, token);
    assert.equal(r.status, 200);
    assert.equal(r.data.states.hall.gangs.switch_1, true);
    assert.ok(s.tuya.calls.some((c) => c.url === '/v1.0/devices/sw1'));
  });
});

describe('指令', () => {
  it('开关一路灯（新接口没权限时用旧接口）', async () => {
    const s = setup();
    const token = await s.login();
    const r = await s.call('POST', '/api/command', { kind: 'switch', deviceId: 'hall', code: 'switch_2', on: true }, token);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(s.tuya.dps.sw1.switch_2, true);
    const last = s.tuya.calls.at(-1)!;
    assert.equal(last.url, '/v1.0/devices/sw1/commands');
    assert.deepEqual(last.body, { commands: [{ code: 'switch_2', value: true }] });
  });

  it('同一个面板的几路合成一条指令', async () => {
    const s = setup();
    const token = await s.login();
    await s.call('POST', '/api/command', {
      kind: 'switches',
      items: [
        { deviceId: 'hall', code: 'switch_1', on: false },
        { deviceId: 'hall', code: 'switch_2', on: false },
      ],
    }, token);
    const sent = s.tuya.calls.filter((c) => c.url === '/v1.0/devices/sw1/commands');
    assert.equal(sent.length, 1);
    assert.equal((sent[0].body as any).commands.length, 2);
  });

  it('关掉一层的灯，不碰别的楼层和没填编号的开关', async () => {
    const s = setup();
    const token = await s.login();
    s.tuya.dps.sw2.switch_1 = true;
    const r = await s.call('POST', '/api/command', { kind: 'lightsOff', floor: 'f1' }, token);
    assert.equal(r.status, 200);
    assert.deepEqual(s.tuya.dps.sw1, { switch_1: false, switch_2: false });
    assert.equal(s.tuya.dps.sw2.switch_1, true);
  });

  it('空调：发场景指令，记住最后一次设置', async () => {
    const s = setup();
    const token = await s.login();
    const setting = { power: true, mode: 'heat', temp: 27, fan: 'high' };
    const r = await s.call('POST', '/api/command', { kind: 'ac', deviceId: 'ac1', setting }, token);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.deepEqual(s.tuya.calls.at(-1)!.body, { power: 1, mode: 1, temp: 27, wind: 3 });
    const st = (await s.call('GET', '/api/states', undefined, token)).data.states;
    assert.deepEqual(st.ac1.last, setting);
    assert.equal(st.ac1.lastAt, s.clock.t);
  });

  it('空调设置不对时拒绝', async () => {
    const s = setup();
    const token = await s.login();
    const r = await s.call('POST', '/api/command', { kind: 'ac', deviceId: 'ac1', setting: { power: true, mode: 'cool', temp: 40, fan: 'auto' } }, token);
    assert.equal(r.status, 400);
  });

  it('电视：按名字找到按键，发 key_id', async () => {
    const s = setup();
    const token = await s.login();
    for (const [key, id] of [['vol_up', 50], ['ch_down', 44], ['power', 1]] as const) {
      const r = await s.call('POST', '/api/command', { kind: 'tv', deviceId: 'tv', key }, token);
      assert.equal(r.status, 200, JSON.stringify(r.data));
      assert.deepEqual(s.tuya.calls.at(-1)!.body, { category_id: 2, key_id: id, key: (s.tuya.calls.at(-1)!.body as any).key });
    }
    // 按键表只取一次
    assert.equal(s.tuya.calls.filter((c) => c.url.endsWith('/keys')).length, 1);
  });

  it('电脑开机：用插座倒计时断电再通电，期间显示「重启中」', async () => {
    const s = setup();
    const token = await s.login();
    const r = await s.call('POST', '/api/command', { kind: 'pcPowerOn', deviceId: 'pc' }, token);
    assert.equal(r.status, 200);
    assert.deepEqual(s.tuya.calls.at(-1)!.body, {
      commands: [
        { code: 'switch_1', value: false },
        { code: 'countdown_1', value: 10 },
      ],
    });
    const st = (await s.call('GET', '/api/states', undefined, token)).data.states;
    assert.equal(st.pc.cycling, true);
    s.clock.t += 14_000;
    const later = (await s.call('GET', '/api/states', undefined, token)).data.states;
    assert.equal(later.pc.cycling, false);
  });

  it('电脑开机：插座不支持倒计时，就先断电、等几秒再通电', async () => {
    const s = setup({ countdown: false });
    const token = await s.login();
    const r = await s.call('POST', '/api/command', { kind: 'pcPowerOn', deviceId: 'pc' }, token);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.deepEqual(s.slept, [10_000]);
    assert.equal(s.tuya.dps.plug.switch_1, true);
  });

  it('没填编号、找不到设备、格式不对', async () => {
    const s = setup();
    const token = await s.login();
    const a = await s.call('POST', '/api/command', { kind: 'switch', deviceId: 'empty', code: 'switch_1', on: true }, token);
    assert.equal(a.status, 409);
    assert.match(a.data.error, /还没填/);
    assert.equal((await s.call('POST', '/api/command', { kind: 'switch', deviceId: 'nope', code: 'switch_1', on: true }, token)).status, 400);
    assert.equal((await s.call('POST', '/api/command', { kind: 'switch', deviceId: 'hall', code: 'switch_9', on: true }, token)).status, 400);
    assert.equal((await s.call('POST', '/api/command', { foo: 1 }, token)).status, 400);
  });

  it('没设置涂鸦密钥时提示', async () => {
    const s = setup();
    const token = await s.login();
    s.env.TUYA_CLIENT_SECRET = undefined;
    // 换了密钥 token 也会失效，所以重新登录
    const t2 = (await s.call('POST', '/api/login', { password: PASSWORD })).data.token;
    const r = await s.call('GET', '/api/states', undefined, t2);
    assert.equal(r.status, 503);
    assert.ok(token);
  });
});

describe('安装助手', () => {
  it('网页不用登录就能打开', async () => {
    const s = setup();
    const res = await s.app.fetch(new Request('https://api.example/setup'), s.env);
    assert.equal(res.status, 200);
    assert.match(res.headers.get('Content-Type')!, /text\/html/);
    assert.match(await res.text(), /涂鸦设备编号/);
  });

  it('列出设备编号、红外遥控和开关状态，不带 local_key', async () => {
    const s = setup();
    assert.equal((await s.call('GET', '/api/setup/devices')).status, 401);
    const token = await s.login();
    const r = await s.call('GET', '/api/setup/devices', undefined, token);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    const [sw, ir] = r.data.devices;
    assert.equal(sw.id, 'sw1');
    assert.deepEqual(sw.status, [{ code: 'switch_1', value: true }, { code: 'switch_2', value: false }]);
    assert.deepEqual(ir.remotes, [{ remote_id: 'acRemote', remote_name: '空调', category_id: 5 }]);
    assert.ok(!JSON.stringify(r.data).includes('should-not-leak'));
  });
});

/** 假的 Durable Object：家里的中控屏收到请求后，真的去问（假的）涂鸦 */
function fakeRelayNamespace(tuyaFetch: (url: string, init: RequestInit) => Promise<Response>, online = true) {
  const connects: Request[] = [];
  let hub!: RelayHub;
  const homeScreen = {
    send(data: string) {
      const m = JSON.parse(data);
      tuyaFetch(m.url, { method: m.method, headers: m.headers, body: m.body })
        .then(async (r) => hub.onMessage(JSON.stringify({ t: 'res', id: m.id, status: r.status, body: await r.text() })))
        .catch((e) => hub.onMessage(JSON.stringify({ t: 'res', id: m.id, error: String(e) })));
    },
  };
  hub = new RelayHub(() => (online ? [homeScreen] : []));
  const stub = {
    async fetch(input: string | Request, init?: RequestInit) {
      const req = typeof input === 'string' ? new Request(input, init) : input;
      const path = new URL(req.url).pathname;
      if (path === '/forward') {
        try {
          return Response.json(await hub.forward(await req.json()));
        } catch (e) {
          return Response.json({ error: String(e) }, { status: (e as Error).name === 'RelayOfflineError' ? 503 : 504 });
        }
      }
      if (path === '/status') return Response.json({ relays: online ? [{ online: true, name: '一楼' }] : [] });
      if (path === '/connect') {
        connects.push(req);
        return Response.json({ connected: true });
      }
      return new Response('not found', { status: 404 });
    },
  };
  const ns = { idFromName: (n: string) => n, get: () => stub } as unknown as DurableObjectNamespace;
  return { ns, connects };
}

describe('家里中转', () => {
  function relaySetup(online = true) {
    const s = setup();
    const relay = fakeRelayNamespace(s.tuya.fetchFn as any, online);
    s.env.TUYA_VIA_RELAY = 'true';
    s.env.RELAY = relay.ns;
    return { ...s, relay };
  }

  it('开了中转后，涂鸦请求都经过家里的中控屏（签名照样对）', async () => {
    const s = relaySetup();
    const token = await s.login();
    const r = await s.call('GET', '/api/states', undefined, token);
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.states.hall.gangs.switch_1, true);
    const c = await s.call('POST', '/api/command', { kind: 'switch', deviceId: 'hall', code: 'switch_2', on: true }, token);
    assert.equal(c.status, 200, JSON.stringify(c.data));
    assert.equal(s.tuya.dps.sw1.switch_2, true);
  });

  it('中控屏不在线时，提示检查家里的中控屏', async () => {
    const s = relaySetup(false);
    const token = await s.login();
    const r = await s.call('GET', '/api/states', undefined, token);
    assert.equal(r.status, 503);
    assert.match(r.data.error, /中转设备不在线/);
    assert.equal(r.data.relay, 'offline');
  });

  it('health 显示中转在线数量', async () => {
    const s = relaySetup();
    const r = await s.call('GET', '/api/health');
    assert.deepEqual(r.data.relay, { enabled: true, online: 1 });
    const plain = setup();
    assert.deepEqual((await plain.call('GET', '/api/health')).data.relay, { enabled: false });
  });

  it('中控屏连上来要登录（可以用 ?token=）', async () => {
    const s = relaySetup();
    const token = await s.login();
    const ws = (q: string) =>
      s.app.fetch(new Request(`https://api.example/api/relay${q}`, { headers: { Upgrade: 'websocket' } }), s.env);
    assert.equal((await ws('?name=x')).status, 401);
    assert.equal((await ws(`?token=${token}x&name=x`)).status, 401);
    const ok = await ws(`?token=${token}&name=${encodeURIComponent('一楼中控屏')}`);
    assert.equal(ok.status, 200);
    assert.equal(s.relay.connects.length, 1);
    assert.equal(new URL(s.relay.connects[0].url).searchParams.get('name'), '一楼中控屏');
    const notWs = await s.app.fetch(new Request(`https://api.example/api/relay?token=${token}`), s.env);
    assert.equal(notWs.status, 426);
  });
});
