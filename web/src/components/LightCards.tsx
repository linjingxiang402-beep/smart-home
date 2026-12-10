import type { SwitchDevice } from '../../../shared/types';
import { CardHead } from './CardHead';
import { BulbIcon, BulbsIcon } from './icons';

/** 大号「关 | 开」开关：一个滑块在两边之间滑动（代替亮度滑块） */
function OnOff({ on, disabled, offText = '关', onText = '开', onChange }: {
  /** null = 部分开着，两边都不高亮 */
  on: boolean | null;
  disabled?: boolean;
  offText?: string;
  onText?: string;
  onChange: (on: boolean) => void;
}) {
  return (
    <div className={`onoff${on === true ? ' is-on' : on === false ? ' is-off' : ' is-mixed'}`} role="group">
      <span className="onoff-thumb" aria-hidden="true" />
      <button className="onoff-off" disabled={disabled} aria-pressed={on === false} onClick={() => onChange(false)}>
        {offText}
      </button>
      <button className="onoff-on" disabled={disabled} aria-pressed={on === true} onClick={() => onChange(true)}>
        <BulbIcon /> {onText}
      </button>
    </div>
  );
}

interface LightProps {
  name: string;
  on: boolean;
  /** 状态还没读到或设备离线 */
  status: 'ok' | 'loading' | 'offline';
  /** 占满整行 */
  wide?: boolean;
  onChange: (on: boolean) => void;
}

export function LightCard({ name, on, status, wide, onChange }: LightProps) {
  const disabled = status !== 'ok';
  return (
    <div className={`glass card light-card${on ? ' on' : ''}${disabled ? ' dim' : ''}${wide ? ' span-all' : ''}`}>
      <CardHead
        icon={BulbIcon}
        color="var(--warm)"
        active={on}
        title={name}
        sub={status === 'loading' ? '读取中…' : status === 'offline' ? '离线' : on ? '开着' : '关着'}
        onClick={disabled ? undefined : () => onChange(!on)}
      />
      <OnOff on={on} disabled={disabled} onChange={onChange} />
    </div>
  );
}

export interface RoomGang {
  panel: SwitchDevice;
  code: string;
  on: boolean;
}

/** 一个房间有多路灯时，放一张「全部」卡片 */
export function RoomAllCard({ gangs, onChange }: { gangs: RoomGang[]; onChange: (on: boolean) => void }) {
  const onCount = gangs.filter((g) => g.on).length;
  const anyOn = onCount > 0;
  return (
    <div className={`glass card light-card${anyOn ? ' on' : ''}`}>
      <CardHead
        icon={BulbsIcon}
        color="var(--warm)"
        active={anyOn}
        title="全部"
        sub={anyOn ? `${onCount}/${gangs.length} 路开着` : '全部关着'}
      />
      <OnOff on={onCount === gangs.length ? true : onCount === 0 ? false : null} offText="全关" onText="全开" onChange={onChange} />
    </div>
  );
}
