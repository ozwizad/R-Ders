// Derleme öncesi eşitleme (npm run sync; predev/prebuild/pretest'te otomatik):
//   ../r/R/*.R            -> public/r/R/ + public/r/manifest.json   (K20: yalnızca base R, paket yok)
//   ../shared/katalog.json -> src/generated/katalog.json
//   ../r/inst/sample/*.csv -> public/ornek-veri.csv
//   node_modules/webr/dist -> public/webr/  (YALNIZCA çalışma için gerekli dosyalar; bkz. docs/BOYUT.md)
//                             + public/webr/assets.json (indirme ilerlemesi için dosya listesi)
import { copyFileSync, mkdirSync, readdirSync, writeFileSync, existsSync, rmSync, statSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const rDir = join(root, '..', 'r');
const pub = join(root, 'public');

// ---- R dosyaları ----
if (existsSync(join(rDir, 'R'))) {
  const out = join(pub, 'r', 'R');
  rmSync(out, { recursive: true, force: true });
  mkdirSync(out, { recursive: true });
  const files = readdirSync(join(rDir, 'R')).filter((f) => /^[A-Za-z0-9_.-]+\.R$/.test(f)).sort();
  for (const f of files) copyFileSync(join(rDir, 'R', f), join(out, f));
  writeFileSync(join(pub, 'r', 'manifest.json'), JSON.stringify({ files }, null, 2));
  console.log(`[sync] ${files.length} R dosyası -> public/r/R`);
} else console.warn('[sync] ../r/R bulunamadı, atlandı');

// ---- katalog + örnek veri ----
const katalog = join(root, '..', 'shared', 'katalog.json');
if (existsSync(katalog)) {
  mkdirSync(join(root, 'src', 'generated'), { recursive: true });
  copyFileSync(katalog, join(root, 'src', 'generated', 'katalog.json'));
  console.log('[sync] katalog.json -> src/generated');
}
const sample = join(rDir, 'inst', 'sample', 'ornek-veri.csv');
if (existsSync(sample)) copyFileSync(sample, join(pub, 'ornek-veri.csv'));
const sampleMeta = join(rDir, 'inst', 'sample', 'ornek-veri.meta.json');
if (existsSync(sampleMeta)) copyFileSync(sampleMeta, join(pub, 'ornek-veri.meta.json'));

// ---- WebR çalışma zamanı (asgari küme) ----
// Tarayıcıda ve Node'da denendi: R.js, R.wasm, libRblas.so, libRlapack.so, webr-worker.js yeterli.
// vfs/ (yardım, doc, çeviri, proj, gdal, yazı tipi, ssl sertifikası) K20 ile (paket yok, grafik yok, ağ yok) gereksiz.
const REQUIRED = ['R.js', 'R.wasm', 'libRblas.so', 'libRlapack.so', 'webr-worker.js'];
const webr = join(root, 'node_modules', 'webr', 'dist');
const wOut = join(pub, 'webr');
if (existsSync(webr)) {
  rmSync(wOut, { recursive: true, force: true });
  mkdirSync(wOut, { recursive: true });
  const files = [];
  // Tarayıcıda R, bu küçük dosyayı yoklar (yoksa SPA yedeği HTML döner ve konsolda gürültü olur)
  const EXTRA = ['vfs/usr/lib/R/library/translations/DESCRIPTION'];
  for (const f of [...REQUIRED, ...EXTRA]) {
    mkdirSync(dirname(join(wOut, f)), { recursive: true });
    copyFileSync(join(webr, f), join(wOut, f));
    files.push({ path: f, size: statSync(join(webr, f)).size });
  }
  const ver = JSON.parse(readFileSync(join(root, 'node_modules', 'webr', 'package.json'), 'utf8')).version;
  writeFileSync(join(wOut, 'assets.json'), JSON.stringify({ version: ver, files }, null, 2));
  const total = files.reduce((a, f) => a + f.size, 0);
  console.log(`[sync] WebR ${ver}: ${files.length} dosya, ${(total / 1048576).toFixed(1)} MB -> public/webr`);
} else console.warn('[sync] node_modules/webr bulunamadı (npm install çalıştırın)');
