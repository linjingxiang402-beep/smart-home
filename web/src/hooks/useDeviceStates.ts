import { useCallback, useEffect, useRef, useState } from 'react';
import type { Command, StateMap } from '../../../shared/types';
import { AuthError, type DeviceAdapter } from '../adapters';

export interface DeviceStates {
  states: StateMap;
  /** 最近一次成功刷新的时间 */
  updatedAt: number | null;
  /** 最近一次刷新失败的原因 */
  error: string | null;
  refresh: () => Promise<void>;
  /** 下发指令；optimistic 用来先改界面，失败后以刷新结果为准 */
  send: (cmd: Command, optimistic?: (s: StateMap) => StateMap) => Promise<boolean>;
}

/**
 * 轮询设备状态。页面切到后台时暂停，回到前台立刻刷新。
 * 有指令正在发送时，丢弃这期间的轮询结果，避免界面「跳回去」。
 */
export function useDeviceStates(
  adapter: DeviceAdapter,
  intervalMs: number,
  onError: (msg: string) => void,
  onAuthLost: () => void,
): DeviceStates {
  const [states, setStates] = useState<StateMap>({});
  const [updatedAt, setUpdatedAt] = useState<number | null>(null);
  const [error, setError] = useState<string | null>(null);
  const pending = useRef(0);
  const cbs = useRef({ onError, onAuthLost });
  cbs.current = { onError, onAuthLost };

  const refresh = useCallback(async () => {
    const startedWith = pending.current;
    try {
      const next = await adapter.getStates();
      if (pending.current === 0 && startedWith === 0) {
        // 状态没变就保留原来的对象，界面不用重新渲染（动画中途不会因为轮询卡一下）
        setStates((prev) => (JSON.stringify(prev) === JSON.stringify(next) ? prev : next));
        setUpdatedAt(Date.now());
        setError(null);
      }
    } catch (e) {
      if (e instanceof AuthError) return cbs.current.onAuthLost();
      setError(e instanceof Error ? e.message : '连接失败');
    }
  }, [adapter]);

  const send = useCallback(
    async (cmd: Command, optimistic?: (s: StateMap) => StateMap) => {
      pending.current++;
      if (optimistic) setStates((s) => optimistic(s));
      let ok = true;
      try {
        await adapter.send(cmd);
      } catch (e) {
        ok = false;
        if (e instanceof AuthError) cbs.current.onAuthLost();
        else cbs.current.onError(`操作失败：${e instanceof Error ? e.message : '未知错误'}`);
      } finally {
        pending.current--;
      }
      await refresh();
      return ok;
    },
    [adapter, refresh],
  );

  useEffect(() => {
    void refresh();
    const timer = setInterval(() => {
      if (document.visibilityState === 'visible') void refresh();
    }, intervalMs);
    const onVisible = () => {
      if (document.visibilityState === 'visible') void refresh();
    };
    document.addEventListener('visibilitychange', onVisible);
    return () => {
      clearInterval(timer);
      document.removeEventListener('visibilitychange', onVisible);
    };
  }, [refresh, intervalMs]);

  return { states, updatedAt, error, refresh, send };
}
