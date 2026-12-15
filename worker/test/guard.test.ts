/** 防猜密码的计数逻辑 */
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { GUARD, handleGuard, LoginGuard } from '../src/guard.ts';

const MIN = 60 * 1000;

describe('防猜密码', () => {
  it('一小时内试 10 次就锁 30 分钟，锁住期间直接拒绝', () => {
    const g = new LoginGuard();
    let t = 0;
    for (let i = 1; i < GUARD.limit; i++) {
      const r = g.attempt((t += 1000));
      assert.deepEqual(r, { ok: true, left: GUARD.limit - i });
    }
    const last = g.attempt((t += 1000));
    assert.deepEqual(last, { ok: true, left: 0, lockMs: 30 * MIN });
    const denied = g.attempt((t += 1000));
    assert.equal(denied.ok, false);
    assert.ok(!denied.ok && denied.retryAfterMs > 29 * MIN);
    // 30 分钟后可以再试
    assert.equal(g.attempt(t + 30 * MIN).ok, true);
  });

  it('再犯锁得更久：30 分钟、1 小时、2 小时……最长 1 天', () => {
    const g = new LoginGuard();
    let t = 0;
    const locks: number[] = [];
    for (let round = 0; round < 8; round++) {
      let r;
      for (let i = 0; i < GUARD.limit; i++) r = g.attempt((t += 1));
      assert.ok(r?.ok && r.lockMs);
      locks.push(r.lockMs / MIN);
      t = g.data.lockedUntil;
    }
    assert.deepEqual(locks, [30, 60, 120, 240, 480, 960, 1440, 1440]);
  });

  it('超过一小时的旧记录不算', () => {
    const g = new LoginGuard();
    for (let i = 0; i < GUARD.limit - 1; i++) g.attempt(i);
    const r = g.attempt(61 * MIN);
    assert.deepEqual(r, { ok: true, left: GUARD.limit - 1 });
  });

  it('密码对一次就全部清零（包括锁）', () => {
    const g = new LoginGuard();
    for (let i = 0; i < GUARD.limit; i++) g.attempt(i);
    assert.ok(g.data.lockedUntil > 0);
    g.success();
    assert.deepEqual(g.attempt(100), { ok: true, left: GUARD.limit - 1 });
  });

  it('请求接口：/attempt 锁住时回 429', async () => {
    const g = new LoginGuard({ lockedUntil: 5000 });
    const r = handleGuard(g, new Request('https://guard/attempt', { method: 'POST' }), 1000);
    assert.equal(r.status, 429);
    assert.deepEqual(await r.json(), { ok: false, retryAfterMs: 4000 });
    assert.equal(handleGuard(g, new Request('https://guard/success', { method: 'POST' }), 1000).status, 200);
    assert.equal(handleGuard(g, new Request('https://guard/attempt', { method: 'POST' }), 1000).status, 200);
  });
});
