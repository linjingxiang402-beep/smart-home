/**
 * 家庭控制 API（Cloudflare Worker）
 *
 * 第一阶段：只有骨架。前端目前用 MockAdapter，不会调用这里。
 * 第二阶段要做：
 *   - 涂鸦 OpenAPI 的 HMAC-SHA256 签名、获取和缓存 access_token
 *   - POST /api/login      校验 APP_PASSWORD，签发长期 token（中控屏保持登录）
 *   - GET  /api/states     读取 devices.json 里所有设备的状态
 *   - POST /api/command    下发指令（开关、关灯、空调、电视、电脑开机）
 * 涂鸦密钥只存在这里（wrangler secret），绝不下发给前端。
 */
import type { Command } from '../../shared/types';
import home from '../../shared/devices.json';

export interface Env {
  TUYA_BASE_URL: string;
  ALLOWED_ORIGINS: string;
  TUYA_CLIENT_ID?: string;
  TUYA_CLIENT_SECRET?: string;
  APP_PASSWORD?: string;
}

function cors(req: Request, env: Env): Record<string, string> {
  const origin = req.headers.get('Origin') ?? '';
  const allowed = env.ALLOWED_ORIGINS.split(',').map((s) => s.trim());
  if (!allowed.includes(origin)) return {};
  return {
    'Access-Control-Allow-Origin': origin,
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  };
}

function json(data: unknown, status: number, headers: Record<string, string>) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', ...headers },
  });
}

const notYet = (h: Record<string, string>) => json({ error: '第二阶段实现' }, 501, h);

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const h = cors(req, env);
    if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: h });

    const { pathname } = new URL(req.url);
    switch (`${req.method} ${pathname}`) {
      case 'GET /api/health':
        return json(
          {
            ok: true,
            stage: 1,
            tuyaBaseUrl: env.TUYA_BASE_URL,
            tuyaConfigured: Boolean(env.TUYA_CLIENT_ID && env.TUYA_CLIENT_SECRET),
            passwordConfigured: Boolean(env.APP_PASSWORD),
            devices: home.devices.length,
          },
          200,
          h,
        );
      case 'POST /api/login':
      case 'GET /api/states':
        return notYet(h);
      case 'POST /api/command': {
        // 先校验格式，第二阶段再真正下发
        const cmd = (await req.json().catch(() => null)) as Command | null;
        if (!cmd || typeof cmd !== 'object' || !('kind' in cmd)) return json({ error: '指令格式不对' }, 400, h);
        return notYet(h);
      }
      default:
        return json({ error: '找不到这个接口' }, 404, h);
    }
  },
} satisfies ExportedHandler<Env>;
