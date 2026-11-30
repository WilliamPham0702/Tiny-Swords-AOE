import { defineConfig } from 'vite';

// BASE_PATH dùng khi đăng lên GitHub Pages (ví dụ /Tiny-Swords-AOE/). Mặc định đường dẫn tương đối.
export default defineConfig({
  base: process.env.BASE_PATH ?? './',
  server: { host: true, port: 5173 },
  build: { assetsDir: 'build', chunkSizeWarningLimit: 2000 },
});
