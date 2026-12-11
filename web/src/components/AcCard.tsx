import { useEffect, useRef, useState, type ComponentType, type CSSProperties, type SVGProps } from 'react';
import type { AcDevice, AcMode, AcSetting, AcState } from '../../../shared/types';
import { AC_FANS, AC_TEMP_MAX, AC_TEMP_MIN, acFanLabel, acModeLabel, ago } from '../format';
import { CardHead } from './CardHead';
import { AcIcon, AutoIcon, DropIcon, FanIcon, FlameIcon, InfoIcon, PowerIcon, SnowIcon } from './icons';

const DEFAULT: AcSetting = { power: false, mode: 'cool', temp: 26, fan: 'auto' };

const MODES: { value: AcMode; label: string; icon: ComponentType<SVGProps<SVGSVGElement>>; color: string }[] = [
  { value: 'cool', label: '制冷', icon: SnowIcon, color: 'var(--cool)' },
  { value: 'heat', label: '制热', icon: FlameIcon, color: 'var(--heat)' },
  { value: 'dry', label: '除湿', icon: DropIcon, color: 'var(--dry)' },
  { value: 'fan', label: '送风', icon: FanIcon, color: 'var(--fan)' },
  { value: 'auto', label: '自动', icon: AutoIcon, color: 'var(--auto)' },
];
export const modeColor = (m: AcMode) => MODES.find((x) => x.value === m)?.color ?? 'var(--cool)';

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
export function AcCard({ state, now, onSend }: Props) {
  const last = state?.last ?? null;
  const current = last ?? DEFAULT;

  // 温度连续点 +/− 时先只改界面，停手 0.7 秒后再发一次指令
  const [draftTemp, setDraftTemp] = useState<number | null>(null);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  useEffect(() => () => void (timer.current && clearTimeout(timer.current)), []);

  const temp = draftTemp ?? current.temp;
  const on = current.power;
  const offline = state ? !state.online : true;
  const color = modeColor(current.mode);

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

  const sub = last ? (
    <>
      上次设置：{last.power ? `${acModeLabel(last.mode)} · ${last.temp}℃ · ${acFanLabel(last.fan)}风` : '关闭'}
      {state?.lastAt ? ` · ${ago(state.lastAt, now)}` : ''}
    </>
  ) : (
    '上次设置：还没有操作过'
  );

  const pct = ((temp - AC_TEMP_MIN) / (AC_TEMP_MAX - AC_TEMP_MIN)) * 100;

  return (
    <div className={`glass card ac-card${on ? ' on' : ''}`} style={{ '--accent': color } as CSSProperties}>
      <CardHead icon={AcIcon} color={color} active={on} title="空调" sub={sub} />

      <div className="mode-row">
        <button
          className={`mode-btn power${on ? ' active' : ''}`}
          disabled={offline}
          onClick={() => send({ power: !on })}
          aria-label={on ? '关闭空调' : '打开空调'}
        >
          <PowerIcon />
          <span>{on ? '关闭' : '打开'}</span>
        </button>
        {MODES.map((m) => (
          <button
            key={m.value}
            className={`mode-btn${on && current.mode === m.value ? ' active' : ''}`}
            style={{ '--accent': m.color } as CSSProperties}
            disabled={offline}
            // 关着的时候点模式 = 用这个模式开机
            onClick={() => send({ power: true, mode: m.value })}
          >
            <m.icon />
            <span>{m.label}</span>
          </button>
        ))}
      </div>

      <div className={`temp-row${on ? '' : ' off'}`}>
        <button className="step-btn" disabled={!on || offline || temp <= AC_TEMP_MIN} onClick={() => bumpTemp(-1)} aria-label="降低温度">
          −
        </button>
        <div className="temp-bar">
          <div className="temp-fill" style={{ '--p': on ? Math.max(pct, 8) / 100 : 0 } as CSSProperties} />
          <span className="temp-text">{temp} ℃</span>
        </div>
        <button className="step-btn" disabled={!on || offline || temp >= AC_TEMP_MAX} onClick={() => bumpTemp(1)} aria-label="升高温度">
          +
        </button>
      </div>

      <div className={`fan-row${on ? '' : ' off'}`}>
        <span className="fan-label">
          <FanIcon /> 风速
        </span>
        <div
          className="seg"
          style={{ '--n': AC_FANS.length, '--i': Math.max(0, AC_FANS.findIndex((f) => f.value === current.fan)) } as CSSProperties}
        >
          <span className="seg-thumb" aria-hidden="true" />
          {AC_FANS.map((f) => (
            <button
              key={f.value}
              className={current.fan === f.value ? 'active' : ''}
              disabled={!on || offline}
              onClick={() => send({ fan: f.value })}
            >
              {f.label}
            </button>
          ))}
        </div>
      </div>

      <p className="note">
        <InfoIcon /> 红外遥控只能发指令，看不到空调实际状态；用过墙上面板或遥控器后，这里不会变。
      </p>
    </div>
  );
}
