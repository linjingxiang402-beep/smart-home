import { useCallback, useState } from 'react';
import type { FloorId } from '../../../shared/types';
import { home } from '../config';
import { isAndroidApp } from '../platform';

/** 本机设置，存在这台手机的浏览器里（每部中控屏各自独立） */
export interface Settings {
  /** 中控屏模式：大字大按钮、常亮、全屏 */
  kiosk: boolean;
  /** 本机默认楼层：打开 App 和闲置后回到这一层 */
  homeFloor: FloorId;
  /** 问候语里的称呼，例如「爸妈」，可以留空 */
  name: string;
}

const KEY = 'settings-v1';
const isFloor = (v: unknown): v is FloorId => home.floors.some((f) => f.id === v);

function load(): Settings {
  // 安卓 App 主要用来当墙上中控屏，默认打开中控屏模式
  const s: Settings = { kiosk: isAndroidApp, homeFloor: home.floors[0].id, name: '' };
  try {
    Object.assign(s, JSON.parse(localStorage.getItem(KEY) ?? '{}'));
  } catch {
    /* 忽略损坏的设置 */
  }
  if (!isFloor(s.homeFloor)) s.homeFloor = home.floors[0].id;
  if (typeof s.name !== 'string') s.name = '';

  // 网址参数可以直接设定，例如 /?kiosk=1&floor=f2 —— 方便给中控屏做书签
  const params = new URLSearchParams(location.search);
  if (params.has('kiosk')) s.kiosk = params.get('kiosk') !== '0';
  const floor = params.get('floor');
  if (isFloor(floor)) s.homeFloor = floor;
  if (params.has('kiosk') || floor) {
    localStorage.setItem(KEY, JSON.stringify(s));
    history.replaceState(null, '', location.pathname);
  }
  return s;
}

export function useSettings() {
  const [settings, setSettings] = useState<Settings>(load);
  const update = useCallback((patch: Partial<Settings>) => {
    setSettings((prev) => {
      const next = { ...prev, ...patch };
      localStorage.setItem(KEY, JSON.stringify(next));
      return next;
    });
  }, []);
  return [settings, update] as const;
}
