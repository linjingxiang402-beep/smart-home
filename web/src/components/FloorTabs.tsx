import type { CSSProperties } from 'react';
import type { FloorConfig, FloorId } from '../../../shared/types';

interface Props {
  floors: FloorConfig[];
  current: FloorId;
  homeFloor: FloorId;
  lightsOn: Record<string, number>;
  onChange: (id: FloorId) => void;
}

export function FloorTabs({ floors, current, homeFloor, lightsOn, onChange }: Props) {
  return (
    <nav
      className="glass floor-tabs"
      role="tablist"
      style={{ '--n': floors.length, '--i': Math.max(0, floors.findIndex((f) => f.id === current)) } as CSSProperties}
    >
      <span className="floor-thumb" aria-hidden="true" />
      {floors.map((f) => (
        <button
          key={f.id}
          role="tab"
          aria-selected={f.id === current}
          className={`floor-tab${f.id === current ? ' active' : ''}`}
          onClick={() => onChange(f.id)}
        >
          <span className="floor-name">
            {f.name}
            {f.id === homeFloor && <span className="here">本层</span>}
          </span>
          <span className="floor-sub">{lightsOn[f.id] ? `${lightsOn[f.id]} 路灯亮着` : '灯全关'}</span>
        </button>
      ))}
    </nav>
  );
}
