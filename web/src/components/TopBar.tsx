import { useRef } from 'react';
import { clockWithSeconds } from '../format';
import { GearIcon, HomeIcon, MoonIcon } from './icons';

interface Props {
  kiosk: boolean;
  isMock: boolean;
  updatedAt: number | null;
  error: string | null;
  anyLightOn: boolean;
  onAway: () => void;
  onSettings: () => void;
}

export function TopBar({ kiosk, isMock, updatedAt, error, anyLightOn, onAway, onSettings }: Props) {
  return (
    <header className="topbar">
      <div className="topbar-title">
        <HomeIcon /> 家庭控制面板
      </div>
      <div className="topbar-right">
        <span className={`sync${error ? ' bad' : updatedAt ? ' good' : ''}`} title={error ?? undefined}>
          <i />
          {isMock && <b>模拟</b>}
          <span className="sync-text">{error ? '连接失败' : updatedAt ? `已同步 ${clockWithSeconds(updatedAt)}` : '连接中…'}</span>
        </span>
        <button className="topbar-btn away" onClick={onAway} disabled={!anyLightOn} aria-label="离家模式：全屋关灯">
          <MoonIcon />
          <span>离家模式</span>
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
      <button className="topbar-btn icon" onClick={onOpen} aria-label="设置">
        <GearIcon />
      </button>
    );
  }
  return (
    <button
      className="topbar-btn icon quiet"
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
