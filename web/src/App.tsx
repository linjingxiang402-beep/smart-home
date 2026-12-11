import { useCallback, useEffect, useMemo, useState, type ReactNode } from 'react';
import type { AcState, FloorId, PcState, StateMap, SwitchDevice, SwitchState, TvState } from '../../shared/types';
import { adapter } from './adapters';
import { MockAdapter } from './adapters/mock';
import { AcCard } from './components/AcCard';
import { ConfirmDialog } from './components/Dialog';
import { FloorPager } from './components/FloorPager';
import { FloorTabs } from './components/FloorTabs';
import { GroupHeader } from './components/GroupHeader';
import { Hero } from './components/Hero';
import { AcIcon, BoltIcon, BulbIcon, LayersIcon, roomIcon } from './components/icons';
import { LightCard, RoomAllCard, type RoomGang } from './components/LightCards';
import { LoginScreen } from './components/LoginScreen';
import { PcCard } from './components/PcCard';
import { SettingsDialog } from './components/SettingsDialog';
import { Toasts, type Toast } from './components/Toasts';
import { TopBar } from './components/TopBar';
import { TvCard } from './components/TvCard';
import { floorName, home, roomsOn, switchesOn, type RoomGroup } from './config';
import { useDeviceStates } from './hooks/useDeviceStates';
import { useAutoFullscreen, useIdle, useNow, useWakeLock } from './hooks/useKiosk';
import { useOnline } from './hooks/useOnline';
import { useSettings } from './hooks/useSettings';

const TOKEN_KEY = 'auth-token';
const POLL_MS = Number(import.meta.env.VITE_POLL_MS) || 5000;
const IDLE_MS = 2 * 60_000;
const floorOrder = home.floors.map((f) => f.id);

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
  const online = useOnline();

  const toast = useCallback((text: string, kind: Toast['kind'] = 'info') => {
    const id = Date.now() + Math.random();
    const life = kind === 'error' ? 6000 : 3000;
    setToasts((t) => [...t, { id, text, kind }]);
    setTimeout(() => setToasts((t) => t.map((x) => (x.id === id ? { ...x, leaving: true } : x))), life - 300);
    setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), life);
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
  const totalOn = Object.values(lightsOn).reduce((a, b) => a + b, 0);
  const acOn = home.devices.filter((d) => d.type === 'ac' && (states[d.id] as AcState | undefined)?.last?.power).length;

  const setGangs = (items: { deviceId: string; code: string; on: boolean }[]) =>
    send({ kind: 'switches', items }, (s) =>
      setSwitches(s, (d, c) => items.some((i) => i.deviceId === d.id && i.code === c), items[0]?.on ?? false),
    );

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

  const summary = [
    totalOn ? `${totalOn} 路灯亮着` : '全屋灯都关着',
    acOn ? `${acOn} 台空调上次是开着的` : null,
  ]
    .filter(Boolean)
    .join(' · ');

  const renderRoom = (g: RoomGroup) => {
    const gangs: RoomGang[] = [];
    let pcPower: number | null = null;
    let acLast: string | null = null;
    for (const d of g.devices) {
      if (d.type === 'switch') {
        const s = states[d.id] as SwitchState | undefined;
        for (const gang of d.gangs) gangs.push({ panel: d, code: gang.code, on: s?.gangs[gang.code] ?? false });
      } else if (d.type === 'pc') {
        pcPower = (states[d.id] as PcState | undefined)?.powerW ?? null;
      } else if (d.type === 'ac') {
        const last = (states[d.id] as AcState | undefined)?.last;
        acLast = last ? (last.power ? `${last.temp}℃` : '关') : '未操作';
      }
    }
    const onCount = gangs.filter((x) => x.on).length;
    // 灯卡片两张一排；总数是单数时，最后一张占满整行
    const lightCards = gangs.length + (gangs.length > 1 ? 1 : 0);
    const last = gangs[gangs.length - 1];
    const wide = (panel: SwitchDevice, code: string) =>
      lightCards % 2 === 1 && last.panel.id === panel.id && last.code === code;
    const info = (
      <>
        {gangs.length > 0 && (
          <span className={onCount ? 'lit' : ''}>
            <BulbIcon /> {onCount}/{gangs.length}
          </span>
        )}
        {acLast !== null && (
          <span>
            <AcIcon /> 上次 {acLast}
          </span>
        )}
        {pcPower !== null && (
          <span>
            <BoltIcon /> {pcPower} W
          </span>
        )}
      </>
    );

    return (
      <div className="room" key={g.room}>
        <GroupHeader icon={roomIcon(g.room)} title={g.room} info={info} />
        <div className="room-grid">
          {gangs.length > 1 && (
            <RoomAllCard gangs={gangs} onChange={(on) => setGangs(gangs.map((x) => ({ deviceId: x.panel.id, code: x.code, on })))} />
          )}
          {g.devices.map((d) => {
            switch (d.type) {
              case 'switch': {
                const s = states[d.id] as SwitchState | undefined;
                return d.gangs.map((gang) => (
                  <LightCard
                    key={`${d.id}:${gang.code}`}
                    wide={wide(d, gang.code)}
                    name={gang.name}
                    on={s?.gangs[gang.code] ?? false}
                    status={!s ? 'loading' : s.online ? 'ok' : 'offline'}
                    onChange={(on) => toggleLight(d, gang.code, on)}
                  />
                ));
              }
              case 'ac':
                return (
                  <div className="span-all" key={d.id}>
                    <AcCard
                      device={d}
                      state={states[d.id] as AcState | undefined}
                      now={nowTick}
                      onSend={(setting) =>
                        send({ kind: 'ac', deviceId: d.id, setting }, (s) => ({
                          ...s,
                          [d.id]: { type: 'ac', online: true, last: setting, lastAt: Date.now() },
                        }))
                      }
                    />
                  </div>
                );
              case 'tv':
                return (
                  <div className="span-all" key={d.id}>
                    <TvCard
                      device={d}
                      state={states[d.id] as TvState | undefined}
                      now={nowTick}
                      onKey={(key) =>
                        send({ kind: 'tv', deviceId: d.id, key }, (s) => ({
                          ...s,
                          [d.id]: { type: 'tv', online: true, lastKey: key, lastAt: Date.now() },
                        }))
                      }
                    />
                  </div>
                );
              case 'pc':
                return (
                  <div className="span-all" key={d.id}>
                    <PcCard
                      device={d}
                      state={states[d.id] as PcState | undefined}
                      onPowerOn={async () => {
                        if (await send({ kind: 'pcPowerOn', deviceId: d.id }))
                          toast(`插座已断电，${d.offSeconds} 秒后自动通电开机`);
                      }}
                    />
                  </div>
                );
            }
          })}
        </div>
      </div>
    );
  };

  // 三层楼的页面一直都在（翻页更顺），只在状态变化时重新生成；
  // 「x 分钟前」不需要每秒更新，按 15 秒取整，避免每秒把三层楼都重画一遍
  const nowTick = Math.floor(now / 15000) * 15000;
  const pages = useMemo(
    () =>
      Object.fromEntries(floorOrder.map((f) => [f, <div className="rooms">{roomsOn(f).map(renderRoom)}</div>])) as Record<
        FloorId,
        ReactNode
      >,
    // renderRoom 里用到的 send / toast 是稳定的，只有状态和时间会变
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [states, nowTick],
  );

  return (
    <>
      <div className="wallpaper" aria-hidden="true" />
      <TopBar
        kiosk={settings.kiosk}
        isMock={adapter.isMock}
        updatedAt={updatedAt}
        error={online ? error : '网络已断开'}
        anyLightOn={totalOn > 0}
        onAway={() => setConfirmAway(true)}
        onSettings={() => setShowSettings(true)}
        onHint={(text) => toast(text)}
      />
      {!online && (
        <div className="offline-banner" role="alert">
          网络已断开：现在显示的是断网前的状态，操作也发不出去。联网后会自动恢复。
        </div>
      )}
      <div className="app">
        <Hero now={now} name={settings.name} summary={summary} />
        <FloorTabs floors={home.floors} current={floor} homeFloor={settings.homeFloor} lightsOn={lightsOn} onChange={setFloor} />

        <div className="glass floor-bar">
          <span className="group-title">
            <LayersIcon /> {floorName(floor)}
          </span>
          <button className="btn" onClick={floorOff} disabled={!lightsOn[floor]}>
            关掉本层所有灯
          </button>
        </div>

        <FloorPager
          order={floorOrder}
          current={floor}
          onChange={setFloor}
          render={(f) => pages[f]}
        />
      </div>

      {confirmAway && (
        <ConfirmDialog title="离家模式" confirmText="全部关灯" onConfirm={awayMode} onCancel={() => setConfirmAway(false)}>
          <p>关掉一楼到三楼所有的灯？</p>
          <p className="muted">现在一共有 {totalOn} 路灯亮着。空调、电视、电脑不受影响。</p>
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
    </>
  );
}
