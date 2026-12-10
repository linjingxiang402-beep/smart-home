import { useEffect, useState } from 'react';
import { isAndroidApp } from '../platform';

/**
 * 屏幕常亮。
 * - 安卓 App：原生代码一直保持常亮（见 android/.../MainActivity.java），这里直接报告「已开启」
 * - 网页版：用 Wake Lock API，需要 HTTPS，安卓 Chrome 84+ 支持
 */
export function useWakeLock(enabled: boolean) {
  const supported = isAndroidApp || (typeof navigator !== 'undefined' && 'wakeLock' in navigator);
  const [active, setActive] = useState(false);

  useEffect(() => {
    if (isAndroidApp) return setActive(true);
    if (!enabled || !supported) return;
    let lock: WakeLockSentinel | null = null;
    let cancelled = false;
    const request = async () => {
      if (document.visibilityState !== 'visible') return;
      try {
        lock = await navigator.wakeLock.request('screen');
        if (cancelled) return void lock.release();
        setActive(true);
        lock.addEventListener('release', () => setActive(false));
      } catch {
        setActive(false);
      }
    };
    void request();
    // 切到后台时系统会自动释放，回到前台重新申请
    const onVisible = () => void request();
    document.addEventListener('visibilitychange', onVisible);
    return () => {
      cancelled = true;
      document.removeEventListener('visibilitychange', onVisible);
      void lock?.release();
      setActive(false);
    };
  }, [enabled, supported]);

  return { supported, active };
}

export const fullscreenSupported = () =>
  typeof document !== 'undefined' && typeof document.documentElement.requestFullscreen === 'function';

export function enterFullscreen() {
  if (fullscreenSupported() && !document.fullscreenElement) {
    document.documentElement.requestFullscreen().catch(() => {});
  }
}

/** 中控屏模式下，第一次触摸屏幕时自动进入全屏（浏览器要求必须由用户操作触发） */
export function useAutoFullscreen(enabled: boolean) {
  useEffect(() => {
    if (!enabled || !fullscreenSupported()) return;
    const onTouch = () => enterFullscreen();
    window.addEventListener('pointerdown', onTouch);
    return () => window.removeEventListener('pointerdown', onTouch);
  }, [enabled]);
}

/** 一段时间没人碰屏幕就调用 onIdle（中控屏回到本层） */
export function useIdle(enabled: boolean, ms: number, onIdle: () => void) {
  useEffect(() => {
    if (!enabled) return;
    let timer = setTimeout(onIdle, ms);
    const reset = () => {
      clearTimeout(timer);
      timer = setTimeout(onIdle, ms);
    };
    window.addEventListener('pointerdown', reset);
    return () => {
      clearTimeout(timer);
      window.removeEventListener('pointerdown', reset);
    };
  }, [enabled, ms, onIdle]);
}

/** 每隔一段时间更新的当前时间（时钟、「几分钟前」用） */
export function useNow(intervalMs = 10_000) {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), intervalMs);
    return () => clearInterval(t);
  }, [intervalMs]);
  return now;
}
