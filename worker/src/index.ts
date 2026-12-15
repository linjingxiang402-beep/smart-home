/**
 * 家庭控制 API（Cloudflare Worker）入口。逻辑都在 app.ts，涂鸦签名在 tuya.ts。
 * 涂鸦密钥只存在 Cloudflare 的 Secrets 里，绝不下发给 App。
 */
import type { HomeConfig } from '../../shared/types.ts';
import home from '../../shared/devices.json';
import { createApp, type Env } from './app.ts';

// 家里中转用的 Durable Object（见 relay.ts）
export { RelayDO } from './relay.ts';
// 防猜密码用的 Durable Object（见 guard.ts）
export { LoginGuardDO } from './guard.ts';

const app = createApp(home as HomeConfig);

export default {
  fetch: (req, env, ctx) => app.fetch(req, env, ctx),
} satisfies ExportedHandler<Env>;
