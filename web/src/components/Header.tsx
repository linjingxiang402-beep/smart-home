import { useRef } from 'react';
import { clock, clockWithSeconds, dateLabel } from '../format';
import { GearIcon, MoonIcon } from './icons';

interface Props {
  now: number;
  kiosk: boolean;
  isMock: boolean;
  updatedAt: number | null;
  error: string | null;
  anyLightOn: boolean;
  onAway: () => void;
  onSettings: () => void;
}

export function Header({ now, kiosk, isMock, updatedAt, error, anyLightOn, onAway, onSettings }: Props) {
  return (
    <header className="header">
      <div className="brand">
        <div className="clock">{clock(now)}</div>
        <div className="date">{dateLabel(now)}</div>
      </div>
      <div className="status">
        {isMock && <span className="badge badge-mock">模拟模式</span>}
        {error ? (
          <span className="status-error">连接失败：{error}</span>
        ) : updatedAt ? (
          <span className="muted">更新于 {clockWithSeconds(updatedAt)}</span>
        ) : (
          <span className="muted">连接中…</span>
        )}
      </div>
      <div className="header-actions">
        <button className="btn btn-away" onClick={onAway} disabled={!anyLightOn}>
          <MoonIcon /> 离家模式
          <small>全屋关灯</small>
        </button>
        <SettingsButton kiosk={kiosk} onOpen={onSettings} />
      </div>
    </header>
  );
}

/** 中控屏模式下要长按 1.5 秒才打开设置，防止老人误触 */
function SettingsButton({ kiosk, onOpen }: { kiosk: boolean; onOpen: () => void }) {
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const cancel = () => {
    if (timer.current) clearTimeout(timer.current);
    timer.current = null;
  };
  if (!kiosk) {
    return (
      <button className="icon-btn" onClick={onOpen} aria-label="设置">
        <GearIcon />
      </button>
    );
  }
  return (
    <button
      className="icon-btn icon-btn-quiet"
      aria-label="设置（长按）"
      title="长按打开设置"
      onPointerDown={() => {
        cancel();
        timer.current = setTimeout(onOpen, 1500);
      }}
      onPointerUp={cancel}
      onPointerLeave={cancel}
      onPointerCancel={cancel}
      onContextMenu={(e) => e.preventDefault()}
    >
      <GearIcon />
    </button>
  );
}
