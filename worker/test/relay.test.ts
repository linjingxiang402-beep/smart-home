/** 家里中转的核心逻辑：转发、回应、掉线、超时 */
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { RelayHub, RelayOfflineError, RelayTimeoutError } from '../src/relay.ts';

function fakeSocket(onSend: (msg: any) => void, broken = false) {
  return {
    sent: [] as any[],
    send(data: string) {
      if (broken) throw new Error('closed');
      const m = JSON.parse(data);
      this.sent.push(m);
      onSend(m);
    },
  };
}

describe('RelayHub', () => {
  it('把请求发给中控屏，收到回应后返回', async () => {
    let hub!: RelayHub;
    const ws = fakeSocket((m) => queueMicrotask(() => hub.onMessage(JSON.stringify({ t: 'res', id: m.id, status: 200, body: '{"ok":1}' }))));
    hub = new RelayHub(() => [ws]);
    const r = await hub.forward({ method: 'GET', url: 'https://openapi.tuyacn.com/v1.0/token', headers: { t: '1' } });
    assert.deepEqual(r, { status: 200, body: '{"ok":1}' });
    assert.equal(ws.sent[0].t, 'req');
    assert.equal(ws.sent[0].url, 'https://openapi.tuyacn.com/v1.0/token');
    assert.equal(hub.pendingCount, 0);
  });

  it('同时转发好几个请求，各回各的', async () => {
    let hub!: RelayHub;
    const ws = fakeSocket((m) => setTimeout(() => hub.onMessage(JSON.stringify({ t: 'res', id: m.id, status: 200, body: m.url })), m.url.endsWith('a') ? 20 : 1));
    hub = new RelayHub(() => [ws]);
    const [a, b] = await Promise.all([
      hub.forward({ method: 'GET', url: 'https://x/a', headers: {} }),
      hub.forward({ method: 'GET', url: 'https://x/b', headers: {} }),
    ]);
    assert.equal(a.body, 'https://x/a');
    assert.equal(b.body, 'https://x/b');
  });

  it('没有中控屏在线时报 offline', async () => {
    const hub = new RelayHub(() => []);
    await assert.rejects(hub.forward({ method: 'GET', url: 'https://x', headers: {} }), RelayOfflineError);
  });

  it('第一台断了，自动换第二台', async () => {
    let hub!: RelayHub;
    const dead = fakeSocket(() => {}, true);
    const ok = fakeSocket((m) => queueMicrotask(() => hub.onMessage(JSON.stringify({ t: 'res', id: m.id, status: 201, body: '' }))));
    hub = new RelayHub(() => [dead, ok]);
    assert.equal((await hub.forward({ method: 'GET', url: 'https://x', headers: {} })).status, 201);
    const allDead = new RelayHub(() => [dead]);
    await assert.rejects(allDead.forward({ method: 'GET', url: 'https://x', headers: {} }), RelayOfflineError);
  });

  it('中控屏转发失败或不回应', async () => {
    let hub!: RelayHub;
    const failing = fakeSocket((m) => queueMicrotask(() => hub.onMessage(JSON.stringify({ t: 'res', id: m.id, error: '网络不通' }))));
    hub = new RelayHub(() => [failing]);
    await assert.rejects(hub.forward({ method: 'GET', url: 'https://x', headers: {} }), (e: Error) => e instanceof RelayTimeoutError && /网络不通/.test(e.message));

    const silent = new RelayHub(() => [fakeSocket(() => {})], 30);
    await assert.rejects(silent.forward({ method: 'GET', url: 'https://x', headers: {} }), RelayTimeoutError);
    assert.equal(silent.pendingCount, 0);
  });

  it('不认识的消息直接忽略', () => {
    const hub = new RelayHub(() => []);
    hub.onMessage('pong');
    hub.onMessage('{"t":"res","id":"nope"}');
    hub.onMessage('{"t":"hello"}');
  });
});
