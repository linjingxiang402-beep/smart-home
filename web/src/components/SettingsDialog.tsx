import type { FloorId } from '../../../shared/types';
import { home } from '../config';
import type { Settings } from '../hooks/useSettings';
import { enterFullscreen, fullscreenSupported } from '../hooks/useKiosk';
import { useInstallPrompt } from '../hooks/useInstallPrompt';
import { isIosApp, isPackagedApp, platformLabel } from '../platform';
import { Dialog } from './Dialog';

interface Props {
  settings: Settings;
  onChange: (patch: Partial<Settings>) => void;
  wakeLock: { supported: boolean; active: boolean };
  adapterLabel: string;
  isMock: boolean;
  onResetMock: () => void;
  onLogout: () => void;
  onClose: () => void;
}

export function SettingsDialog({ settings, onChange, wakeLock, adapterLabel, isMock, onResetMock, onLogout, onClose }: Props) {
  const kioskUrl = (floor: FloorId) => `${location.origin}/?kiosk=1&floor=${floor}`;
  const { canInstall, install } = useInstallPrompt();
  const isIosBrowser = /iPhone|iPad|iPod/.test(navigator.userAgent) && !isPackagedApp;

  return (
    <Dialog title="设置（仅对这台设备生效）" onClose={onClose}>
      <div className="setting">
        <label className="switch-row">
          <span>
            <b>中控屏模式</b>
            <small>大字大按钮、屏幕常亮、网页版点一下自动全屏；打开后设置按钮要长按或连点三下才能打开</small>
          </span>
          <input type="checkbox" className="toggle" checked={settings.kiosk} onChange={(e) => onChange({ kiosk: e.target.checked })} />
        </label>
      </div>

      <div className="setting">
        <b>问候语称呼</b>
        <small>显示在「下午好」后面，例如「爸妈」；可以不填</small>
        <input
          className="text-input"
          value={settings.name}
          maxLength={12}
          placeholder="不填就只显示问候语"
          onChange={(e) => onChange({ name: e.target.value })}
        />
      </div>

      <div className="setting">
        <b>本机所在楼层</b>
        <small>打开 App 时显示这一层；中控屏模式下 2 分钟没人操作会自动回到这一层</small>
        <div className="chip-row">
          {home.floors.map((f) => (
            <button
              key={f.id}
              className={`chip${settings.homeFloor === f.id ? ' active' : ''}`}
              onClick={() => onChange({ homeFloor: f.id })}
            >
              {f.name}
            </button>
          ))}
        </div>
      </div>

      <div className="setting">
        <b>屏幕常亮</b>
        <small>
          {isIosApp
            ? 'iOS App 请在系统「设置 → 显示与亮度 → 自动锁定」里选「永不」。'
            : !settings.kiosk
            ? '打开中控屏模式后生效。'
            : wakeLock.active
              ? '✅ 已开启。'
              : wakeLock.supported
                ? '⚠️ 未生效（需要 HTTPS 网址，且 App 在前台）。'
                : '⚠️ 这台设备的浏览器不支持。'}
          {' '}最稳妥的做法：在安卓「开发者选项」里打开「充电时保持唤醒」。
        </small>
      </div>

      {fullscreenSupported() && (
        <div className="setting">
          <button className="btn" onClick={enterFullscreen}>
            立即进入全屏
          </button>
        </div>
      )}

      {!isPackagedApp && (
        <div className="setting">
          <b>中控屏专用网址</b>
          <small>在旧手机上打开下面的网址，会自动进入中控屏模式并定位楼层：</small>
          {home.floors.slice(0, 2).map((f) => (
            <code key={f.id} className="url">
              {f.name}：{kioskUrl(f.id)}
            </code>
          ))}
        </div>
      )}

      <div className="setting">
        <b>安装</b>
        <small>
          现在运行在：{platformLabel}。
          {!isPackagedApp && !canInstall && platformLabel === '浏览器' &&
            (isIosBrowser
              ? ' 在 Safari 里点底部的「分享」按钮，再点「添加到主屏幕」。'
              : ' 浏览器菜单里一般有「安装应用」或「添加到主屏幕」。')}
        </small>
        {canInstall && (
          <button className="btn btn-primary" onClick={install}>
            安装到桌面
          </button>
        )}
      </div>

      <div className="setting">
        <b>数据来源</b>
        <small>{adapterLabel}</small>
        {isMock && (
          <button className="btn" onClick={onResetMock}>
            重置模拟数据
          </button>
        )}
      </div>

      <div className="setting">
        <button className="btn btn-danger-outline" onClick={onLogout}>
          退出登录
        </button>
      </div>
    </Dialog>
  );
}
