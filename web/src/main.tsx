import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import App from './App';
import { isPackagedApp } from './platform';
import './hooks/useInstallPrompt';
import './styles.css';

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <App />
  </StrictMode>,
);

// 网页版（PWA）注册 Service Worker，让手机和电脑可以「安装到桌面」并在断网时打开界面。
// 打包好的 App 自带文件，不需要。
if (import.meta.env.PROD && !isPackagedApp && 'serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('/sw.js').catch(() => {});
  });
}
