import type { StateMap, SwitchDevice, SwitchState } from '../../../shared/types';
import { BulbIcon } from './icons';

interface Props {
  panels: SwitchDevice[];
  states: StateMap;
  onToggle: (panel: SwitchDevice, code: string, on: boolean) => void;
  onAllOff: () => void;
}

export function LightsSection({ panels, states, onToggle, onAllOff }: Props) {
  if (panels.length === 0) return null;
  let onCount = 0;
  for (const p of panels) {
    const s = states[p.id] as SwitchState | undefined;
    if (s) onCount += Object.values(s.gangs).filter(Boolean).length;
  }

  return (
    <section className="section">
      <div className="section-head">
        <h2>
          <BulbIcon /> 灯光
          <span className="section-sub">{onCount > 0 ? `${onCount} 路亮着` : '全部关着'}</span>
        </h2>
        <button className="btn btn-wide" onClick={onAllOff} disabled={onCount === 0}>
          关掉本层所有灯
        </button>
      </div>
      <div className="tile-grid">
        {panels.flatMap((p) => {
          const s = states[p.id] as SwitchState | undefined;
          const offline = s ? !s.online : false;
          return p.gangs.map((g) => {
            const on = s?.gangs[g.code] ?? false;
            const unknown = !s;
            return (
              <button
                key={`${p.id}:${g.code}`}
                className={`tile light-tile${on ? ' on' : ''}${offline || unknown ? ' dim' : ''}`}
                disabled={offline || unknown}
                aria-pressed={on}
                onClick={() => onToggle(p, g.code, !on)}
              >
                <BulbIcon className="tile-icon" />
                <span className="tile-name">{g.name}</span>
                <span className="tile-state">{unknown ? '读取中…' : offline ? '离线' : on ? '开着' : '关着'}</span>
                {p.gangs.length > 1 && <span className="tile-panel">{p.name}</span>}
              </button>
            );
          });
        })}
      </div>
    </section>
  );
}
