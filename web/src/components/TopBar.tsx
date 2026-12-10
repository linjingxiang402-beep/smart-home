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
  onHint: (text: string) => void;
}

export function TopBar({ kiosk, isMock, updatedAt, error, anyLightOn, onAway, onSettings, onHint }: Props) {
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
        <SettingsButton kiosk={kiosk} onOpen={onSettings} onHint={onHint} />
      </div>
    </header>
  );
}

/**
 * 中控屏模式下，设置按钮要「长按 1.2 秒」或「连点三下」才打开，防止老人误触。
 * 轻点一下会提示怎么打开。
 */
function SettingsButton({ kiosk, onOpen, onHint }: { kiosk: boolean; onOpen: () => void; onHint: (text: string) => void }) {
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const opened = useRef(false);
  const taps = useRef<number[]>([]);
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
      className="topbar-btn icon quiet hold"
      aria-label="设置（长按或连点三下）"
      onPointerDown={() => {
        cancel();
        opened.current = false;
        timer.current = setTimeout(() => {
          opened.current = true;
          taps.current = [];
          onOpen();
        }, 1200);
      }}
      onPointerUp={cancel}
      onPointerCancel={cancel}
      onClick={() => {
        if (opened.current) return;
        const now = Date.now();
        taps.current = [...taps.current.filter((t) => now - t < 1500), now];
        if (taps.current.length >= 3) {
          taps.current = [];
          onOpen();
        } else if (taps.current.length === 1) {
          onHint('中控屏模式：长按或连点三下打开设置');
        }
      }}
      onContextMenu={(e) => e.preventDefault()}
    >
      <GearIcon />
    </button>
  );
}
