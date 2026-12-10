import type { AcFan, AcMode, TvKey } from '../../shared/types';

export const AC_MODES: { value: AcMode; label: string }[] = [
  { value: 'cool', label: '制冷' },
  { value: 'heat', label: '制热' },
  { value: 'dry', label: '除湿' },
  { value: 'fan', label: '送风' },
  { value: 'auto', label: '自动' },
];

export const AC_FANS: { value: AcFan; label: string }[] = [
  { value: 'auto', label: '自动' },
  { value: 'low', label: '低' },
  { value: 'mid', label: '中' },
  { value: 'high', label: '高' },
];

export const AC_TEMP_MIN = 16;
export const AC_TEMP_MAX = 30;

export const acModeLabel = (m: AcMode) => AC_MODES.find((x) => x.value === m)?.label ?? m;
export const acFanLabel = (f: AcFan) => AC_FANS.find((x) => x.value === f)?.label ?? f;

export const TV_KEY_LABEL: Record<TvKey, string> = {
  power: '电源',
  vol_up: '音量 +',
  vol_down: '音量 −',
  mute: '静音',
  ch_up: '频道 +',
  ch_down: '频道 −',
};

const pad = (n: number) => String(n).padStart(2, '0');

export function clock(ts: number) {
  const d = new Date(ts);
  return `${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

export function clockWithSeconds(ts: number) {
  const d = new Date(ts);
  return `${clock(ts)}:${pad(d.getSeconds())}`;
}

const WEEKDAYS = ['日', '一', '二', '三', '四', '五', '六'];
export function dateLabel(ts: number) {
  const d = new Date(ts);
  return `${d.getMonth() + 1}月${d.getDate()}日 星期${WEEKDAYS[d.getDay()]}`;
}

export function ago(ts: number, now: number) {
  const s = Math.max(0, Math.round((now - ts) / 1000));
  if (s < 60) return '刚刚';
  const m = Math.floor(s / 60);
  if (m < 60) return `${m} 分钟前`;
  const h = Math.floor(m / 60);
  if (h < 24) return `${h} 小时前`;
  const d = new Date(ts);
  return `${d.getMonth() + 1}月${d.getDate()}日 ${clock(ts)}`;
}

/** 按时间段问候 */
export function greeting(ts: number): { text: string; emoji: string } {
  const h = new Date(ts).getHours();
  if (h < 5) return { text: '夜深了', emoji: '🌙' };
  if (h < 9) return { text: '早上好', emoji: '🌅' };
  if (h < 12) return { text: '上午好', emoji: '☀️' };
  if (h < 14) return { text: '中午好', emoji: '🌤️' };
  if (h < 18) return { text: '下午好', emoji: '⛅' };
  if (h < 22) return { text: '晚上好', emoji: '🌆' };
  return { text: '夜深了', emoji: '🌙' };
}
