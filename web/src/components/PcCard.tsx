import { useState } from 'react';
import type { PcDevice, PcState } from '../../../shared/types';
import { ConfirmDialog, Dialog } from './Dialog';
import { CardHead } from './CardHead';
import { BoltIcon, InfoIcon, PcIcon, PowerIcon } from './icons';

interface Props {
  device: PcDevice;
  state: PcState | undefined;
  onPowerOn: () => void;
}

/** 根据插座功率推测电脑是否在运行（插座支持计量时才有） */
function guess(state: PcState | undefined): { text: string; running: boolean | null } {
  if (!state) return { text: '读取中…', running: null };
  if (!state.online) return { text: '插座离线', running: null };
  if (state.cycling) return { text: '正在断电，马上自动通电开机…', running: null };
  if (!state.plugOn) return { text: '插座断电中', running: false };
  if (state.powerW === null) return { text: '插座通电（无法判断电脑是否开着）', running: null };
  if (state.powerW >= 30) return { text: '电脑应该开着', running: true };
  return { text: '电脑应该关着（待机功率）', running: false };
}

export function PcCard({ device, state, onPowerOn }: Props) {
  const [confirm, setConfirm] = useState(false);
  const [shutdownHelp, setShutdownHelp] = useState(false);
  const g = guess(state);
  const busy = !state || !state.online || state.cycling;
  const plug = !state ? '读取中…' : !state.online ? '插座离线' : state.cycling ? '插座重启中' : state.plugOn ? '插座通电' : '插座断电';

  return (
    <div className={`glass card pc-card${g.running ? ' on' : ''}`}>
      <CardHead
        icon={PcIcon}
        color="var(--ok)"
        active={!!g.running}
        title={device.name}
        sub={g.text}
        right={<span className={`pill${state?.plugOn ? ' pill-on' : ''}`}>{plug}</span>}
      />
      <div className="power-readout">
        <BoltIcon />
        <span className="power-label">插座功率</span>
        <span className="power-value">
          {state?.powerW ?? '—'}
          <small> W</small>
        </span>
      </div>
      <div className="btn-row">
        <button className="btn btn-primary btn-lg" disabled={busy} onClick={() => setConfirm(true)}>
          <PowerIcon /> 开机
        </button>
        <button className="btn btn-lg" onClick={() => setShutdownHelp(true)}>
          怎么关机
        </button>
      </div>
      <p className="note">
        <InfoIcon /> 开机原理：插座先断电 {device.offSeconds} 秒再通电，电脑在 BIOS 里设置了「来电自动开机」。
      </p>

      {confirm && (
        <ConfirmDialog
          title="确定要给电脑开机吗？"
          confirmText="确认开机"
          danger={g.running !== false}
          delaySeconds={g.running ? 5 : 2}
          onCancel={() => setConfirm(false)}
          onConfirm={() => {
            setConfirm(false);
            onPowerOn();
          }}
        >
          <p>
            插座会<b>断电 {device.offSeconds} 秒</b>再重新通电，电脑会自动开机。
          </p>
          {g.running ? (
            <p className="warn">⚠️ 电脑现在好像是开着的！继续操作会直接断电，没保存的文件会丢失，还可能损坏系统。</p>
          ) : g.running === null ? (
            <p className="warn">⚠️ 无法确定电脑现在是否开着。如果开着，断电会丢失没保存的文件。</p>
          ) : (
            <p>电脑现在应该是关着的，可以放心开机。</p>
          )}
        </ConfirmDialog>
      )}

      {shutdownHelp && (
        <Dialog title="怎么关电脑" onClose={() => setShutdownHelp(false)}>
          <p>请用远程桌面连上电脑，在电脑里点「开始 → 电源 → 关机」。</p>
          <p>不要用这个 App 直接给插座断电，那样相当于拔电源，可能丢失文件、损坏系统。</p>
          <p className="muted">关机后插座会保持通电，下次开机时 App 会先断电再通电。</p>
        </Dialog>
      )}
    </div>
  );
}
