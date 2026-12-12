// WebR'ı Node içinde başlatan Windows-güvenli yardımcı (smoke-webr.mjs ve run-lessons.mjs ortak kullanır).
// Not: webr-worker.js bir 'type: module' paketin içinde .js olarak ESM sayılır ve Node'da require hatası verir;
// ayrıca Node yükleyicisi import(path.resolve(e)) kullanır; Windows'ta bu 'c:' şeması hatası verir.
// Bu yüzden dist her zaman geçici bir klasöre kopyalanır ve bu iki dosyadaki yükleyici
// pathToFileURL(...).href kullanacak şekilde düzeltilir (üretimde tarayıcı bu sorunları yaşamaz).
import { readFileSync, writeFileSync, readdirSync, mkdirSync, copyFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

// fs.cpSync bu Windows makinesinde sessizce çöküyor (exit 127); elle özyinelemeli kopyalama yapılır.
function copyDir(src, dst) {
  mkdirSync(dst, { recursive: true });
  for (const entry of readdirSync(src, { withFileTypes: true })) {
    const s = join(src, entry.name);
    const d = join(dst, entry.name);
    if (entry.isDirectory()) copyDir(s, d);
    else copyFileSync(s, d);
  }
}

const LOADER = 'import((await import("path")).default.resolve(e))';
const LOADER_FIX = 'import((await import("url")).pathToFileURL((await import("path")).default.resolve(e)).href)';

// WebR'ı başlatır ve hazır (init edilmiş) örneği döndürür.
// root: app/ klasörü; webrDirOpt: isteğe bağlı WebR dist klasörü (varsayılan node_modules/webr/dist).
export async function startWebR(root, webrDirOpt = null) {
  const srcDir = webrDirOpt ? resolve(webrDirOpt) : join(root, 'node_modules/webr/dist');
  const webrDir = mkdtempSync(join(tmpdir(), 'rders-webr-'));
  // Geçici kopya (~50 MB) çıkışta silinir; fs.cpSync gibi çökme riskine karşı try/catch korunur.
  process.on('exit', () => { try { rmSync(webrDir, { recursive: true, force: true }); } catch {} });
  copyDir(srcDir, webrDir);
  for (const f of ['webr-worker.js', 'webr.mjs']) { const p = join(webrDir, f); writeFileSync(p, readFileSync(p, 'utf8').split(LOADER).join(LOADER_FIX)); }
  const { WebR } = await import(pathToFileURL(join(webrDir, 'webr.mjs')).href);
  const webR = new WebR({ interactive: false, baseUrl: webrDir + '/' });
  await webR.init();
  return webR;
}
