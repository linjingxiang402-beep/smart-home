import { useEffect, useRef, useState } from 'react';
import type { AcDevice, AcSetting, AcState } from '../../../shared/types';
import { AC_FANS, AC_MODES, AC_TEMP_MAX, AC_TEMP_MIN, acFanLabel, acModeLabel, ago } from '../format';
import { PowerIcon, SnowIcon } from './icons';

const DEFAULT: AcSetting = { power: false, mode: 'cool', temp: 26, fan: 'auto' };

interface Props {
  device: AcDevice;
  state: AcState | undefined;
  now: number;
  onSend: (setting: AcSetting) => void;
}

/**
 * 空调用红外控制：只能发指令，读不到空调真实状态。
 * 每次都把电源、模式、温度、风速一起发出去，界面显示的是「上次设置」。
 */
export function AcCard({ device, state, now, onSend }: Props) {
  const last = state?.last ?? null;
  const current = last ?? DEFAULT;

  // 温度连续点 +/− 时先只改界面，停手 0.7 秒后再发一次指令
  const [draftTemp, setDraftTemp] = useState<number | null>(null);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  useEffect(() => () => void (timer.current && clearTimeout(timer.current)), []);

  const temp = draftTemp ?? current.temp;
  const on = current.power;
  const offline = state ? !state.online : true;

  const send = (patch: Partial<AcSetting>) => onSend({ ...current, temp, ...patch });

  const bumpTemp = (delta: number) => {
    const next = Math.min(AC_TEMP_MAX, Math.max(AC_TEMP_MIN, temp + delta));
    if (next === temp) return;
    setDraftTemp(next);
    if (timer.current) clearTimeout(timer.current);
    timer.current = setTimeout(() => {
      onSend({ ...current, temp: next });
      setDraftTemp(null);
    }, 700);
  };

  return (
    <div className={`card ac-card${on ? ' on' : ''}`}>
      <div className="card-head">
        <h3>
          <SnowIcon /> {device.room}
        </h3>
        <button
          className={`power-btn${on ? ' on' : ''}`}
          disabled={offline}
          onClick={() => send({ power: !on })}
          aria-label={on ? '关空调' : '开空调'}
        >
          <PowerIcon />
          <span>{on ? '关闭' : '打开'}</span>
        </button>
      </div>

      <p className="last-cmd">
        上次设置：
        {last ? (
          <>
            <b>{last.power ? `开 · ${acModeLabel(last.mode)} · ${last.temp}℃ · ${acFanLabel(last.fan)}风` : '关'}</b>
            {state?.lastAt && <span className="muted">（{ago(state.lastAt, now)}）</span>}
          </>
        ) : (
          <span className="muted">还没有操作过</span>
        )}
      </p>

      <div className={`ac-controls${on ? '' : ' disabled'}`}>
        <div className="temp-row">
          <button className="round-btn" disabled={!on || offline || temp <= AC_TEMP_MIN} onClick={() => bumpTemp(-1)} aria-label="降低温度">
            −
          </button>
          <div className="temp-value">
            {temp}
            <small>℃</small>
          </div>
          <button className="round-btn" disabled={!on || offline || temp >= AC_TEMP_MAX} onClick={() => bumpTemp(1)} aria-label="升高温度">
            +
          </button>
        </div>
        <div className="chip-row" role="group" aria-label="模式">
          {AC_MODES.map((m) => (
            <button
              key={m.value}
              className={`chip${current.mode === m.value ? ' active' : ''}`}
              disabled={!on || offline}
              onClick={() => send({ mode: m.value })}
            >
              {m.label}
            </button>
          ))}
        </div>
        <div className="chip-row" role="group" aria-label="风速">
          <span className="chip-label">风速</span>
          {AC_FANS.map((f) => (
            <button
              key={f.value}
              className={`chip${current.fan === f.value ? ' active' : ''}`}
              disabled={!on || offline}
              onClick={() => send({ fan: f.value })}
            >
              {f.label}
            </button>
          ))}
        </div>
      </div>

      <p className="note">红外遥控只能发指令，看不到空调实际状态。如果有人用了墙上的面板或遥控器，这里不会变。</p>
    </div>
  );
}
