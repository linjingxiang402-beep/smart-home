import type { TvDevice, TvKey, TvState } from '../../../shared/types';
import { TV_KEY_LABEL, ago } from '../format';
import { CardHead } from './CardHead';
import { InfoIcon, MuteIcon, PowerIcon, TvIcon } from './icons';

interface Props {
  device: TvDevice;
  state: TvState | undefined;
  now: number;
  onKey: (key: TvKey) => void;
}

export function TvCard({ device, state, now, onKey }: Props) {
  const offline = state ? !state.online : true;
  const sub = state?.lastKey
    ? `上次指令：${TV_KEY_LABEL[state.lastKey]}${state.lastAt ? ` · ${ago(state.lastAt, now)}` : ''}`
    : '上次指令：还没有操作过';

  const stepper = (label: string, down: TvKey, up: TvKey) => (
    <div className="temp-row">
      <button className="step-btn" disabled={offline} onClick={() => onKey(down)} aria-label={`${label}减`}>
        −
      </button>
      <div className="temp-bar plain">
        <span className="temp-text">{label}</span>
      </div>
      <button className="step-btn" disabled={offline} onClick={() => onKey(up)} aria-label={`${label}加`}>
        +
      </button>
    </div>
  );

  return (
    <div className="glass card tv-card">
      <CardHead icon={TvIcon} color="var(--cool)" title={device.name} sub={sub} />
      <div className="mode-row two">
        <button className="mode-btn" disabled={offline} onClick={() => onKey('power')}>
          <PowerIcon />
          <span>开 / 关</span>
        </button>
        <button className="mode-btn" disabled={offline} onClick={() => onKey('mute')}>
          <MuteIcon />
          <span>静音</span>
        </button>
      </div>
      {stepper('音量', 'vol_down', 'vol_up')}
      {stepper('频道', 'ch_down', 'ch_up')}
      <p className="note">
        <InfoIcon /> 电视也是红外遥控，电源键是「开 / 关切换」，看不到电视现在开着还是关着。
      </p>
    </div>
  );
}
