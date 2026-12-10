/**
 * 运行环境判断：同一套代码跑在浏览器（PWA）、安卓 / iOS App（Capacitor）、Windows 安装包（Tauri）里。
 */
interface CapacitorGlobal {
  isNativePlatform?: () => boolean;
  getPlatform?: () => string;
}

const w = window as unknown as { Capacitor?: CapacitorGlobal; __TAURI_INTERNALS__?: unknown };

// iOS App 的网址是 capacitor://localhost，作为备用判断
const iosScheme = location.protocol === 'capacitor:';
export const isCapacitor = Boolean(w.Capacitor?.isNativePlatform?.()) || iosScheme;
export const nativePlatform: 'android' | 'ios' | 'web' = iosScheme
  ? 'ios'
  : isCapacitor
    ? (w.Capacitor?.getPlatform?.() as 'android' | 'ios')
    : 'web';
export const isAndroidApp = nativePlatform === 'android';
export const isIosApp = nativePlatform === 'ios';
export const isTauri = Boolean(w.__TAURI_INTERNALS__);
/** 是否是打包好的 App（不是浏览器里打开的网页） */
export const isPackagedApp = isCapacitor || isTauri;

export const platformLabel = isAndroidApp
  ? '安卓 App'
  : isIosApp
    ? 'iOS App'
    : isTauri
      ? 'Windows 应用'
      : window.matchMedia?.('(display-mode: standalone)').matches || window.matchMedia?.('(display-mode: fullscreen)').matches
        ? '已安装的网页应用'
        : '浏览器';
