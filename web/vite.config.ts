import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [react()],
  server: {
    // 允许读取上一级的 /shared（设备清单和共用类型）
    fs: { allow: ['..'] },
  },
  build: {
    // 中控屏是旧安卓手机，语法降到 Chrome 80 / iOS 14 也能跑
    target: ['es2019', 'chrome80', 'safari14'],
    cssTarget: ['chrome80', 'safari14'],
  },
});
