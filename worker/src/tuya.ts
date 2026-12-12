/**
 * 涂鸦云开放平台（OpenAPI）客户端：签名、获取和缓存 access_token、发请求。
 *
 * 签名算法（和涂鸦官方 SDK tuya-connector 一致）：
 *   stringToSign = METHOD \n sha256(body) \n (空的签名头) \n path?按名字排序的参数
 *   取 token：sign = HMAC-SHA256(client_id + t + stringToSign, secret)
 *   其它请求：sign = HMAC-SHA256(client_id + access_token + t + stringToSign, secret)
 *   结果转成大写十六进制。
 */

export type FetchFn = typeof fetch;

export interface TuyaCreds {
  baseUrl: string;
  clientId: string;
  secret: string;
}

/** 涂鸦接口返回了错误（success = false） */
export class TuyaError extends Error {
  readonly code: number | string;
  readonly path: string;
  constructor(code: number | string, message: string, path: string) {
    super(message);
    this.code = code;
    this.path = path;
  }
}

interface TokenResult {
  access_token: string;
  expire_time: number;
  refresh_token: string;
  uid: string;
}

interface TuyaResponse<T> {
  success: boolean;
  result: T;
  code?: number | string;
  msg?: string;
  t?: number;
}

/** token 缓存在 Worker 进程里，同一个进程处理的请求共用（不用每次都重新取） */
const tokenCache = new Map<string, { token: string; uid: string; expiresAt: number }>();
/** 正在取的 token：几个请求同时要 token 时只去取一次 */
const tokenInflight = new Map<string, Promise<{ token: string; uid: string }>>();

const enc = new TextEncoder();

function hex(buf: ArrayBuffer): string {
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

export async function sha256Hex(s: string): Promise<string> {
  return hex(await crypto.subtle.digest('SHA-256', enc.encode(s)));
}

export async function hmacHex(key: string, msg: string): Promise<string> {
  const k = await crypto.subtle.importKey('raw', enc.encode(key), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return hex(await crypto.subtle.sign('HMAC', k, enc.encode(msg)));
}

/** path + 按名字排序的参数（签名和真正请求用同一个字符串） */
export function buildUrl(path: string, query?: Record<string, string | number | undefined>): string {
  const entries = Object.entries(query ?? {}).filter(([, v]) => v !== undefined && v !== '');
  if (entries.length === 0) return path;
  entries.sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
  return `${path}?${entries.map(([k, v]) => `${k}=${v}`).join('&')}`;
}

export class TuyaClient {
  private readonly creds: TuyaCreds;
  private readonly fetchFn: FetchFn;
  private readonly now: () => number;

  constructor(creds: TuyaCreds, fetchFn: FetchFn = fetch, now: () => number = Date.now) {
    this.creds = creds;
    this.fetchFn = fetchFn;
    this.now = now;
  }

  private async sign(method: string, url: string, body: string, accessToken: string) {
    const t = String(this.now());
    const stringToSign = [method, await sha256Hex(body), '', url].join('\n');
    const sign = (await hmacHex(this.creds.secret, this.creds.clientId + accessToken + t + stringToSign)).toUpperCase();
    return { t, sign };
  }

  private async token(force = false): Promise<{ token: string; uid: string }> {
    const cached = tokenCache.get(this.creds.clientId);
    if (!force && cached && cached.expiresAt > this.now()) return cached;
    const key = this.creds.clientId;
    const pending = tokenInflight.get(key);
    if (pending) return pending;
    const p = this.fetchToken().finally(() => tokenInflight.delete(key));
    tokenInflight.set(key, p);
    return p;
  }

  private async fetchToken(): Promise<{ token: string; uid: string }> {
    const url = '/v1.0/token?grant_type=1';
    const { t, sign } = await this.sign('GET', url, '', '');
    // fetch 不能当成别的对象的方法来调用（Workers 会报 Illegal invocation），先取出来
    const doFetch = this.fetchFn;
    const res = await doFetch(this.creds.baseUrl + url, {
      method: 'GET',
      headers: { client_id: this.creds.clientId, sign, t, sign_method: 'HMAC-SHA256' },
    });
    const data = (await res.json()) as TuyaResponse<TokenResult>;
    if (!data.success) {
      throw new TuyaError(data.code ?? res.status, `取涂鸦 token 失败：${data.msg ?? res.statusText}`, url);
    }
    const entry = {
      token: data.result.access_token,
      uid: data.result.uid,
      // 提前 2 分钟过期，避免用到一半失效
      expiresAt: this.now() + Math.max(60, data.result.expire_time - 120) * 1000,
    };
    tokenCache.set(this.creds.clientId, entry);
    return entry;
  }

  /** 项目（开发者账号）的 uid */
  async uid(): Promise<string> {
    return (await this.token()).uid;
  }

  async request<T>(
    method: 'GET' | 'POST' | 'PUT' | 'DELETE',
    path: string,
    opts: { query?: Record<string, string | number | undefined>; body?: unknown } = {},
    retried = false,
  ): Promise<T> {
    const url = buildUrl(path, opts.query);
    const body = opts.body === undefined ? '' : JSON.stringify(opts.body);
    const { token } = await this.token();
    const { t, sign } = await this.sign(method, url, body, token);
    const headers: Record<string, string> = {
      client_id: this.creds.clientId,
      access_token: token,
      sign,
      t,
      sign_method: 'HMAC-SHA256',
    };
    if (body) headers['Content-Type'] = 'application/json';
    const doFetch = this.fetchFn;
    const res = await doFetch(this.creds.baseUrl + url, { method, headers, body: body || undefined });
    let data: TuyaResponse<T>;
    try {
      data = (await res.json()) as TuyaResponse<T>;
    } catch {
      throw new TuyaError(res.status, `涂鸦接口返回了看不懂的内容（HTTP ${res.status}）`, path);
    }
    if (!data.success) {
      // 1010 = token 失效：重新取一次再试
      if (!retried && (data.code === 1010 || data.code === '1010')) {
        await this.token(true);
        return this.request<T>(method, path, opts, true);
      }
      throw new TuyaError(data.code ?? res.status, data.msg ?? `HTTP ${res.status}`, path);
    }
    return data.result;
  }
}

/** 测试用：清空 token 缓存 */
export function resetTokenCache() {
  tokenCache.clear();
  tokenInflight.clear();
}
