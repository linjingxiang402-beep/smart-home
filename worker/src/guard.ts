/**
 * 防止猜密码：密码错太多次就暂时锁住登录。
 *
 * - 一小时内错 10 次 → 锁 30 分钟；再犯，锁的时间翻倍（1 小时、2 小时……最长 1 天）
 * - 密码对一次，全部清零
 * - 锁住时只是不能「新登录」，已经登录的手机、中控屏照常使用（token 不受影响）
 *
 * 计数是「全局」的（不按 IP），因为猜密码的人可以不停换 IP。
 * 放在一个 Durable Object 里：所有请求排队处理，几百个请求同时来也不会多放进来一次。
 */

export const GUARD = {
  limit: 10,
  windowMs: 60 * 60 * 1000,
  baseLockMs: 30 * 60 * 1000,
  maxLockMs: 24 * 60 * 60 * 1000,
};

export interface GuardData {
  /** 最近一小时内每次尝试的时间（成功会清空） */
  attempts: number[];
  lockedUntil: number;
  /** 连续被锁了几次（决定下次锁多久） */
  locks: number;
}

export type AttemptResult = { ok: true; left: number; lockMs?: number } | { ok: false; retryAfterMs: number };

/** 纯逻辑，方便测试；时间从外面传进来 */
export class LoginGuard {
  data: GuardData;

  constructor(data?: Partial<GuardData>) {
    this.data = { attempts: data?.attempts ?? [], lockedUntil: data?.lockedUntil ?? 0, locks: data?.locks ?? 0 };
  }

  /**
   * 要验证密码之前先登记一次「尝试」。先登记、后验证：同时涌进来的请求也会一个个排队计数。
   * left = 这次之后还能再试几次；用完了就立刻锁上（这次仍然会验证，对了就解锁）。
   */
  attempt(now: number): AttemptResult {
    const d = this.data;
    if (now < d.lockedUntil) return { ok: false, retryAfterMs: d.lockedUntil - now };
    d.attempts = d.attempts.filter((t) => now - t < GUARD.windowMs);
    d.attempts.push(now);
    const left = GUARD.limit - d.attempts.length;
    if (left > 0) return { ok: true, left };
    d.locks++;
    const lockMs = Math.min(GUARD.baseLockMs * 2 ** (d.locks - 1), GUARD.maxLockMs);
    d.lockedUntil = now + lockMs;
    d.attempts = [];
    return { ok: true, left: 0, lockMs };
  }

  /** 密码对了：清零 */
  success(): void {
    this.data = { attempts: [], lockedUntil: 0, locks: 0 };
  }
}

/** Durable Object 和测试共用的请求处理：POST /attempt、POST /success */
export function handleGuard(guard: LoginGuard, req: Request, now: number): Response {
  const path = new URL(req.url).pathname;
  if (path === '/attempt') {
    const r = guard.attempt(now);
    return Response.json(r, { status: r.ok ? 200 : 429 });
  }
  if (path === '/success') {
    guard.success();
    return Response.json({ ok: true });
  }
  return new Response('not found', { status: 404 });
}

export class LoginGuardDO implements DurableObject {
  private readonly state: DurableObjectState;
  private guard = new LoginGuard();

  constructor(state: DurableObjectState, _env: unknown) {
    this.state = state;
    state.blockConcurrencyWhile(async () => {
      this.guard = new LoginGuard((await state.storage.get<GuardData>('g')) ?? undefined);
    });
  }

  async fetch(req: Request): Promise<Response> {
    const res = handleGuard(this.guard, req, Date.now());
    // 不用 await：Cloudflare 会等写完再把回复发出去，期间别的请求照样排队
    this.state.storage.put('g', this.guard.data);
    return res;
  }
}

export const guardStub = (ns: DurableObjectNamespace) => ns.get(ns.idFromName('login'));
