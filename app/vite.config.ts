/// <reference types="vitest/config" />
import { defineConfig, type Plugin } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

import { isoHeaders, prodHeaders, webrCspPlugin } from './vite.headers.ts';

/** dev: CSP meta etiketini çıkar (HMR satır içi betik); build: dokunma. SW: BUILD_ID damgala. */
function securityPlugin(): Plugin {
  let outDir = 'dist';
  return {
    name: 'rders-security',
    configResolved(c) { outDir = join(c.root, c.build.outDir); },
    transformIndexHtml: {
      order: 'post',
      handler(html, ctx) {
        return ctx.server ? html.replace(/<meta http-equiv="Content-Security-Policy"[^>]*>/, '') : html;
      },
    },
    closeBundle() {
      const sw = join(outDir, 'sw.js');
      if (!existsSync(sw)) return;
      const h = createHash('sha256');
      const rDir = join(outDir, 'r', 'R');
      if (existsSync(rDir)) for (const f of readdirSync(rDir).sort()) h.update(f).update(readFileSync(join(rDir, f)));
      // D3: WebR çalışma zamanının TÜM dosyalarının içeriği (R.wasm/R.js aynı boyutla değişse bile önbellek yenilenir)
      const webrDir = join(outDir, 'webr');
      const walk = (d: string, rel = ''): void => {
        for (const e of readdirSync(d, { withFileTypes: true }).sort((a, b) => a.name.localeCompare(b.name))) {
          if (e.isDirectory()) walk(join(d, e.name), rel + e.name + '/');
          else h.update(rel + e.name).update(readFileSync(join(d, e.name)));
        }
      };
      if (existsSync(webrDir)) walk(webrDir);
      const id = h.digest('hex').slice(0, 12);
      writeFileSync(sw, readFileSync(sw, 'utf8').replace('__BUILD_ID__', id));
    },
  };
}

export default defineConfig({
  plugins: [react(), tailwindcss(), securityPlugin(), webrCspPlugin()],
  resolve: { alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) } },
  worker: { format: 'es' },
  clearScreen: false,
  server: { port: 5173, strictPort: true, headers: isoHeaders },
  preview: { headers: prodHeaders },
  build: {
    target: 'es2022',
    chunkSizeWarningLimit: 600,
    rollupOptions: {
      output: {
        manualChunks(id) {
          if (id.includes('@codemirror') || id.includes('/codemirror/') || id.includes('@lezer')) return 'codemirror';
        },
      },
    },
  },
  test: { include: ['tests/**/*.test.ts', 'src/**/*.test.ts'], environment: 'node', testTimeout: 60000 },
});
