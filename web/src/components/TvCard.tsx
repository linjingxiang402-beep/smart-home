import type { TvDevice, TvKey, TvState } from '../../../shared/types';
import { TV_KEY_LABEL, ago } from '../format';
import { PowerIcon, TvIcon } from './icons';

interface Props {
  device: TvDevice;
  state: TvState | undefined;
  now: number;
  onKey: (key: TvKey) => void;
}

export function TvCard({ device, state, now, onKey }: Props) {
  const offline = state ? !state.online : true;
  const k = (key: TvKey, label: string, cls = '') => (
    <button className={`remote-btn ${cls}`} disabled={offline} onClick={() => onKey(key)}>
      {label}
    </button>
  );

  return (
    <div className="card tv-card">
      <div className="card-head">
        <h3>
          <TvIcon /> {device.name}
        </h3>
        <button className="power-btn" disabled={offline} onClick={() => onKey('power')} aria-label="电视电源">
          <PowerIcon />
          <span>开/关</span>
        </button>
      </div>
      <div className="remote">
        <div className="remote-col">
          <span className="remote-label">音量</span>
          {k('vol_up', '＋')}
          {k('vol_down', '－')}
        </div>
        <div className="remote-col">
          <span className="remote-label">&nbsp;</span>
          {k('mute', '静音', 'remote-mute')}
        </div>
        <div className="remote-col">
          <span className="remote-label">频道</span>
          {k('ch_up', '＋')}
          {k('ch_down', '－')}
        </div>
      </div>
      <p className="last-cmd">
        上次指令：
        {state?.lastKey ? (
          <>
            <b>{TV_KEY_LABEL[state.lastKey]}</b>
            {state.lastAt && <span className="muted">（{ago(state.lastAt, now)}）</span>}
          </>
        ) : (
          <span className="muted">还没有操作过</span>
        )}
      </p>
      <p className="note">电视也是红外遥控，电源键是「开/关切换」，看不到电视现在是开着还是关着。</p>
    </div>
  );
}
