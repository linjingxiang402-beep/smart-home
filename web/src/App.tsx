import { useCallback, useEffect, useMemo, useState } from 'react';
import type { AcDevice, AcState, FloorId, PcDevice, PcState, StateMap, SwitchDevice, SwitchState, TvDevice, TvState } from '../../shared/types';
import { adapter } from './adapters';
import { MockAdapter } from './adapters/mock';
import { AcCard } from './components/AcCard';
import { ConfirmDialog } from './components/Dialog';
import { FloorTabs } from './components/FloorTabs';
import { Header } from './components/Header';
import { LightsSection } from './components/LightsSection';
import { LoginScreen } from './components/LoginScreen';
import { PcCard } from './components/PcCard';
import { SettingsDialog } from './components/SettingsDialog';
import { Toasts, type Toast } from './components/Toasts';
import { TvCard } from './components/TvCard';
import { devicesOn, floorName, home, switchesOn } from './config';
import { useDeviceStates } from './hooks/useDeviceStates';
import { useAutoFullscreen, useIdle, useNow, useWakeLock } from './hooks/useKiosk';
import { useSettings } from './hooks/useSettings';

const TOKEN_KEY = 'auth-token';
const POLL_MS = Number(import.meta.env.VITE_POLL_MS) || 5000;
const IDLE_MS = 2 * 60_000;

function loadToken() {
  return localStorage.getItem(TOKEN_KEY) ?? sessionStorage.getItem(TOKEN_KEY);
}

export default function App() {
  const [token, setToken] = useState<string | null>(() => {
    const t = loadToken();
    adapter.setToken(t);
    return t;
  });

  const login = async (password: string, remember: boolean) => {
    const t = await adapter.login(password);
    (remember ? localStorage : sessionStorage).setItem(TOKEN_KEY, t);
    adapter.setToken(t);
    setToken(t);
  };

  const logout = useCallback(() => {
    localStorage.removeItem(TOKEN_KEY);
    sessionStorage.removeItem(TOKEN_KEY);
    adapter.setToken(null);
    setToken(null);
  }, []);

  if (!token) return <LoginScreen isMock={adapter.isMock} onLogin={login} />;
  return <Home onLogout={logout} />;
}

function countLightsOn(states: StateMap, floor?: FloorId) {
  let n = 0;
  for (const p of switchesOn(floor)) {
    const s = states[p.id] as SwitchState | undefined;
    if (s) n += Object.values(s.gangs).filter(Boolean).length;
  }
  return n;
}

/** 把开关状态按条件改掉（用于先更新界面） */
function setSwitches(states: StateMap, match: (d: SwitchDevice, code: string) => boolean, on: boolean): StateMap {
  const next = { ...states };
  for (const d of switchesOn()) {
    const s = next[d.id] as SwitchState | undefined;
    if (!s) continue;
    const gangs = { ...s.gangs };
    for (const code of Object.keys(gangs)) if (match(d, code)) gangs[code] = on;
    next[d.id] = { ...s, gangs };
  }
  return next;
}

function Home({ onLogout }: { onLogout: () => void }) {
  const [settings, updateSettings] = useSettings();
  const [floor, setFloor] = useState<FloorId>(settings.homeFloor);
  const [showSettings, setShowSettings] = useState(false);
  const [confirmAway, setConfirmAway] = useState(false);
  const [toasts, setToasts] = useState<Toast[]>([]);
  const now = useNow(1000);

  const toast = useCallback((text: string, kind: Toast['kind'] = 'info') => {
    const id = Date.now() + Math.random();
    setToasts((t) => [...t, { id, text, kind }]);
    setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), kind === 'error' ? 6000 : 3000);
  }, []);

  const onError = useCallback((msg: string) => toast(msg, 'error'), [toast]);
  const { states, updatedAt, error, send } = useDeviceStates(adapter, POLL_MS, onError, onLogout);

  // 中控屏模式
  const wakeLock = useWakeLock(settings.kiosk);
  useAutoFullscreen(settings.kiosk);
  const backHome = useCallback(() => {
    setFloor(settings.homeFloor);
    setShowSettings(false);
  }, [settings.homeFloor]);
  useIdle(settings.kiosk, IDLE_MS, backHome);
  useEffect(() => {
    document.documentElement.classList.toggle('kiosk', settings.kiosk);
  }, [settings.kiosk]);

  const lightsOn = useMemo(
    () => Object.fromEntries(home.floors.map((f) => [f.id, countLightsOn(states, f.id)])),
    [states],
  );
  const anyLightOn = Object.values(lightsOn).some((n) => n > 0);

  const devices = devicesOn(floor);
  const panels = devices.filter((d): d is SwitchDevice => d.type === 'switch');
  const acs = devices.filter((d): d is AcDevice => d.type === 'ac');
  const tvs = devices.filter((d): d is TvDevice => d.type === 'tv');
  const pcs = devices.filter((d): d is PcDevice => d.type === 'pc');

  const toggleLight = (panel: SwitchDevice, code: string, on: boolean) =>
    send({ kind: 'switch', deviceId: panel.id, code, on }, (s) =>
      setSwitches(s, (d, c) => d.id === panel.id && c === code, on),
    );

  const floorOff = async () => {
    const f = floor;
    if (await send({ kind: 'lightsOff', floor: f }, (s) => setSwitches(s, (d) => d.floor === f, false)))
      toast(`${floorName(f)}的灯已全部关闭`);
  };

  const awayMode = async () => {
    setConfirmAway(false);
    if (await send({ kind: 'lightsOff' }, (s) => setSwitches(s, () => true, false))) toast('全屋的灯已全部关闭');
  };

  return (
    <div className="app">
      <Header
        now={now}
        kiosk={settings.kiosk}
        isMock={adapter.isMock}
        updatedAt={updatedAt}
        error={error}
        anyLightOn={anyLightOn}
        onAway={() => setConfirmAway(true)}
        onSettings={() => setShowSettings(true)}
      />
      <FloorTabs floors={home.floors} current={floor} homeFloor={settings.homeFloor} lightsOn={lightsOn} onChange={setFloor} />

      <main className="floor-page" key={floor}>
        <LightsSection panels={panels} states={states} onToggle={toggleLight} onAllOff={floorOff} />

        {acs.length > 0 && (
          <section className="section">
            <div className="section-head">
              <h2>空调</h2>
            </div>
            <div className="card-grid">
              {acs.map((d) => (
                <AcCard
                  key={d.id}
                  device={d}
                  state={states[d.id] as AcState | undefined}
                  now={now}
                  onSend={(setting) =>
                    send({ kind: 'ac', deviceId: d.id, setting }, (s) => ({
                      ...s,
                      [d.id]: { type: 'ac', online: true, last: setting, lastAt: Date.now() },
                    }))
                  }
                />
              ))}
            </div>
          </section>
        )}

        {(tvs.length > 0 || pcs.length > 0) && (
          <section className="section">
            <div className="section-head">
              <h2>电器</h2>
            </div>
            <div className="card-grid">
              {tvs.map((d) => (
                <TvCard
                  key={d.id}
                  device={d}
                  state={states[d.id] as TvState | undefined}
                  now={now}
                  onKey={(key) =>
                    send({ kind: 'tv', deviceId: d.id, key }, (s) => ({
                      ...s,
                      [d.id]: { type: 'tv', online: true, lastKey: key, lastAt: Date.now() },
                    }))
                  }
                />
              ))}
              {pcs.map((d) => (
                <PcCard
                  key={d.id}
                  device={d}
                  state={states[d.id] as PcState | undefined}
                  onPowerOn={async () => {
                    if (await send({ kind: 'pcPowerOn', deviceId: d.id }))
                      toast(`插座已断电，${d.offSeconds} 秒后自动通电开机`);
                  }}
                />
              ))}
            </div>
          </section>
        )}
      </main>

      {confirmAway && (
        <ConfirmDialog title="离家模式" confirmText="全部关灯" onConfirm={awayMode} onCancel={() => setConfirmAway(false)}>
          <p>关掉一楼到三楼所有的灯？</p>
          <p className="muted">现在一共有 {countLightsOn(states)} 路灯亮着。空调、电视、电脑不受影响。</p>
        </ConfirmDialog>
      )}

      {showSettings && (
        <SettingsDialog
          settings={settings}
          onChange={updateSettings}
          wakeLock={wakeLock}
          adapterLabel={adapter.label}
          isMock={adapter.isMock}
          onResetMock={() => {
            MockAdapter.reset();
            location.reload();
          }}
          onLogout={onLogout}
          onClose={() => setShowSettings(false)}
        />
      )}

      <Toasts toasts={toasts} />
    </div>
  );
}
