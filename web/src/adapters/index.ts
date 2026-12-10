import type { DeviceAdapter } from './types';
import { MockAdapter } from './mock';

function create(): DeviceAdapter {
  const kind = import.meta.env.VITE_ADAPTER ?? 'mock';
  switch (kind) {
    case 'mock':
      return new MockAdapter();
    // case 'tuya': return new TuyaAdapter(import.meta.env.VITE_API_BASE)  —— 第二、三阶段加
    default:
      console.warn(`未知的适配器 ${kind}，改用模拟数据`);
      return new MockAdapter();
  }
}

export const adapter: DeviceAdapter = create();
export * from './types';
