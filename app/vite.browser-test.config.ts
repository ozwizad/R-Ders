// Gerçek tarayıcı testi için: yalnızca motor + veri katmanını içeren küçük sayfa (üretim CSP/COOP/COEP başlıklarıyla).
import { defineConfig } from 'vite';
import { fileURLToPath } from 'node:url';
import { prodHeaders, webrCspPlugin } from './vite.headers.ts';

export default defineConfig({
  plugins: [webrCspPlugin()],
  root: fileURLToPath(new URL('./tests/browser', import.meta.url)),
  publicDir: fileURLToPath(new URL('./public', import.meta.url)),
  worker: { format: 'es' },
  build: { outDir: '/tmp/rders-browser-dist', emptyOutDir: true, target: 'es2022' },
  preview: { port: 4173, strictPort: true, headers: prodHeaders },
  server: { fs: { allow: ['.'] } },
});
