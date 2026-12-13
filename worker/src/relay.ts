/**
 * 家里中转：涂鸦中国数据中心不接受国外 IP（Cloudflare 在国外，会报 2007 cross-region）。
 * 所以 Worker 把「已经签好名」的请求交给家里的中控屏，由它从国内发给涂鸦，再把结果传回来。
 *
 *   Worker ──签好名的请求──▶ RelayDO（Durable Object）══WebSocket══▶ 家里的中控屏 App ──▶ 涂鸦云
 *
 * 中控屏只负责传话：涂鸦的 Access Secret 只在 Worker 里，中控屏拿不到。
 * 中控屏只会把请求发到 *.tuyacn.com，不能被拿来访问别的地址。
 *
 * 消息格式（WebSocket 文本）：
 *   Worker → 中控屏  {"t":"req","id":"…","method":"GET","url":"https://openapi.tuyacn.com/…","headers":{…},"body":"…"}
 *   中控屏 → Worker  {"t":"res","id":"…","status":200,"body":"…"}   或   {"t":"res","id":"…","error":"…"}
 *   心跳：中控屏每 25 秒发 "ping"，自动回 "pong"（不用唤醒 Durable Object）
 */
import type { FetchFn } from './tuya.ts';

export interface RelayRequest {
  method: string;
  url: string;
  headers: Record<string, string>;
  body?: string;
}

export interface RelayResponse {
  status: number;
  body: string;
}

/** 家里没有中转设备在线 */
export class RelayOfflineError extends Error {
  constructor() {
    super('relay offline');
    this.name = 'RelayOfflineError';
  }
}

/** 中转设备没有及时回应（或者转发时出错） */
export class RelayTimeoutError extends Error {
  constructor(message = 'relay timeout') {
    super(message);
    this.name = 'RelayTimeoutError';
  }
}

export interface RelaySocket {
  send(data: string): void;
}

interface Pending {
  resolve: (r: RelayResponse) => void;
  reject: (e: Error) => void;
  timer: ReturnType<typeof setTimeout>;
}

/** 转发的核心逻辑（不依赖 Cloudflare，方便测试） */
export class RelayHub {
  private readonly pending = new Map<string, Pending>();
  private seq = 0;
  private readonly sockets: () => RelaySocket[];
  private readonly timeoutMs: number;

  /** sockets：按优先顺序排好（最可靠的在前面） */
  constructor(sockets: () => RelaySocket[], timeoutMs = 10_000) {
    this.sockets = sockets;
    this.timeoutMs = timeoutMs;
  }

  get pendingCount(): number {
    return this.pending.size;
  }

  forward(req: RelayRequest): Promise<RelayResponse> {
    const candidates = this.sockets();
    if (candidates.length === 0) return Promise.reject(new RelayOfflineError());
    const id = `${Date.now().toString(36)}-${++this.seq}`;
    const msg = JSON.stringify({ t: 'req', id, ...req });
    return new Promise<RelayResponse>((resolve, reject) => {
      const timer = setTimeout(() => {
        this.pending.delete(id);
        reject(new RelayTimeoutError());
      }, this.timeoutMs);
      this.pending.set(id, { resolve, reject, timer });
      for (const ws of candidates) {
        try {
          ws.send(msg);
          return;
        } catch {
          // 这条连接已经断了，试下一台
        }
      }
      clearTimeout(timer);
      this.pending.delete(id);
      reject(new RelayOfflineError());
    });
  }

  /** 收到中控屏发来的消息 */
  onMessage(data: string): void {
    let m: { t?: string; id?: string; status?: number; body?: string; error?: string };
    try {
      m = JSON.parse(data);
    } catch {
      return;
    }
    if (m?.t !== 'res' || typeof m.id !== 'string') return;
    const p = this.pending.get(m.id);
    if (!p) return;
    this.pending.delete(m.id);
    clearTimeout(p.timer);
    if (typeof m.error === 'string') p.reject(new RelayTimeoutError(`中转设备转发失败：${m.error}`));
    else p.resolve({ status: typeof m.status === 'number' ? m.status : 502, body: typeof m.body === 'string' ? m.body : '' });
  }
}

/** 心跳超过这么久没来，就当这台中转设备已经掉线 */
const STALE_MS = 75_000;

interface RelayInfo {
  name: string;
  connectedAt: number;
}

/**
 * Durable Object：保持和家里中控屏的 WebSocket 连接。全家只用一个（名字固定为 home）。
 * 用 Hibernation API：没有请求时 Durable Object 可以休眠，连接不断。
 */
export class RelayDO implements DurableObject {
  private readonly state: DurableObjectState;
  private readonly hub: RelayHub;

  constructor(state: DurableObjectState, _env: unknown) {
    this.state = state;
    this.hub = new RelayHub(() => this.liveSockets());
    state.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'));
  }

  /** 在线的中转设备：最近有心跳的，最近连上的排前面 */
  private liveSockets(): WebSocket[] {
    const now = Date.now();
    return this.state
      .getWebSockets()
      .map((ws) => {
        const info = (ws.deserializeAttachment() ?? {}) as Partial<RelayInfo>;
        const beat = this.state.getWebSocketAutoResponseTimestamp(ws)?.getTime() ?? info.connectedAt ?? 0;
        return { ws, beat, connectedAt: info.connectedAt ?? 0 };
      })
      .filter((x) => now - x.beat < STALE_MS)
      .sort((a, b) => b.connectedAt - a.connectedAt)
      .map((x) => x.ws);
  }

  async fetch(req: Request): Promise<Response> {
    const url = new URL(req.url);
    switch (url.pathname) {
      case '/connect': {
        if (req.headers.get('Upgrade')?.toLowerCase() !== 'websocket') {
          return new Response('需要 WebSocket', { status: 426 });
        }
        const [client, server] = Object.values(new WebSocketPair());
        this.state.acceptWebSocket(server);
        server.serializeAttachment({ name: (url.searchParams.get('name') ?? '').slice(0, 40), connectedAt: Date.now() } satisfies RelayInfo);
        return new Response(null, { status: 101, webSocket: client });
      }
      case '/forward': {
        const r = (await req.json()) as RelayRequest;
        try {
          return Response.json(await this.hub.forward(r));
        } catch (e) {
          if (e instanceof RelayOfflineError) return Response.json({ error: 'offline' }, { status: 503 });
          return Response.json({ error: e instanceof Error ? e.message : 'timeout' }, { status: 504 });
        }
      }
      case '/status': {
        const live = new Set(this.liveSockets());
        return Response.json({
          relays: this.state.getWebSockets().map((ws) => {
            const info = (ws.deserializeAttachment() ?? {}) as Partial<RelayInfo>;
            return {
              name: info.name ?? '',
              connectedAt: info.connectedAt ?? null,
              lastPing: this.state.getWebSocketAutoResponseTimestamp(ws)?.getTime() ?? null,
              online: live.has(ws),
            };
          }),
        });
      }
      default:
        return new Response('not found', { status: 404 });
    }
  }

  webSocketMessage(_ws: WebSocket, message: string | ArrayBuffer): void {
    if (typeof message === 'string') this.hub.onMessage(message);
  }

  webSocketClose(ws: WebSocket, code: number): void {
    try {
      ws.close(code === 1005 || code === 1006 ? 1000 : code, 'bye');
    } catch {
      // 已经关了
    }
  }

  webSocketError(): void {
    // 断开的连接会在 getWebSockets() 里自动消失
  }
}

/** 全家只有一个中转 Durable Object */
export function relayStub(ns: DurableObjectNamespace): DurableObjectStub {
  return ns.get(ns.idFromName('home'));
}

/** 给 TuyaClient 用的 fetch：不直接连涂鸦，而是交给家里的中控屏去发 */
export function relayFetch(ns: DurableObjectNamespace): FetchFn {
  const doFetch: FetchFn = async (input, init) => {
    const url = typeof input === 'string' ? input : input instanceof URL ? input.toString() : input.url;
    const headers: Record<string, string> = {};
    new Headers(init?.headers).forEach((v, k) => {
      headers[k] = v;
    });
    const payload: RelayRequest = {
      method: init?.method ?? 'GET',
      url,
      headers,
      body: typeof init?.body === 'string' ? init.body : undefined,
    };
    const res = await relayStub(ns).fetch('https://relay/forward', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    });
    if (res.status === 503) throw new RelayOfflineError();
    if (!res.ok) {
      const j = (await res.json().catch(() => ({}))) as { error?: string };
      throw new RelayTimeoutError(j.error);
    }
    const r = (await res.json()) as RelayResponse;
    return new Response(r.body, { status: r.status, headers: { 'Content-Type': 'application/json' } });
  };
  return doFetch;
}
