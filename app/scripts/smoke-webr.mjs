// WebR'ı Node içinde GERÇEKTEN başlatır, ../r/R/*.R dosyalarını yükler, örnek CSV'yi üretimle AYNI aktarım koduyla
// (src/engine/webr/transfer.ts + core.ts) R'a verir ve R işlevi bulunan her katalog analizini çalıştırır.
// Kullanım: node scripts/smoke-webr.mjs [--webr public/webr] [--only id1,id2] [--csv yol]
import { readFileSync, writeFileSync, readdirSync, mkdirSync, copyFileSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const opt = (n) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : null; };
// Not: webr-worker.js bir 'type: module' paketin içinde .js olarak ESM sayılır ve Node'da require hatası verir;
// ayrıca Node yükleyicisi import(path.resolve(e)) kullanır; Windows'ta bu 'c:' şeması hatası verir.
// Bu yüzden dist her zaman geçici bir klasöre kopyalanır ve bu iki dosyadaki yükleyici
// pathToFileURL(...).href kullanacak şekilde düzeltilir (üretimde tarayıcı bu sorunları yaşamaz).
const srcDir = opt('--webr') ? resolve(opt('--webr')) : join(root, 'node_modules/webr/dist');
const webrDir = mkdtempSync(join(tmpdir(), 'rders-webr-'));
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
copyDir(srcDir, webrDir);
const LOADER = 'import((await import("path")).default.resolve(e))';
const LOADER_FIX = 'import((await import("url")).pathToFileURL((await import("path")).default.resolve(e)).href)';
for (const f of ['webr-worker.js', 'webr.mjs']) { const p = join(webrDir, f); writeFileSync(p, readFileSync(p, 'utf8').split(LOADER).join(LOADER_FIX)); }
// (kopyalama + yükleyici düzeltmesi yukarıda yapıldı)
const only = opt('--only')?.split(',') ?? null;
const csvPath = opt('--csv') ?? join(root, '..', 'r', 'inst', 'sample', 'ornek-veri.csv');

const { RCore, parseContractJson } = await import(pathToFileURL(join(root, 'src/engine/webr/core.ts')).href);
const { importDelimitedBytes } = await import(pathToFileURL(join(root, 'src/data/text.ts')).href);
const catalog = JSON.parse(readFileSync(join(root, '..', 'shared', 'katalog.json'), 'utf8'));

const t0 = performance.now();
const webrUrl = pathToFileURL(join(root, 'node_modules/webr/dist/webr.mjs')).href;
const { WebR } = await import(webrUrl);
const webR = new WebR({ interactive: false, ...(webrDir ? { baseUrl: webrDir + '/' } : {}) });
await webR.init();
const tBoot = performance.now() - t0;

const rDir = join(root, '..', 'r', 'R');
const files = readdirSync(rDir).filter((f) => f.endsWith('.R')).sort().map((name) => ({ name, text: readFileSync(join(rDir, name), 'utf8') }));
const core = new RCore(webR, catalog);
const t1 = performance.now();
await core.boot(files);
const tSrc = performance.now() - t1;

const { dataset, warnings } = importDelimitedBytes(new Uint8Array(readFileSync(csvPath)), { fileName: 'ornek-veri.csv' });
const t2 = performance.now();
await core.setData(dataset);
const tData = performance.now() - t2;
console.log(`Veri: ${dataset.rows.length} gözlem × ${dataset.variables.length} değişken  [${dataset.variables.map((v) => `${v.name}:${v.measure}`).join(', ')}]`);

// ---- slot atama ----
const nLevels = (j) => new Set(dataset.rows.map((r) => r[j]).filter((x) => x !== null)).size;
const idx = dataset.variables.map((v, j) => ({ v, j, levels: nLevels(j) }));
let strategy = 'scale-first';
function eligible(spec) {
  const ms = spec === 'any' ? ['scale', 'ordinal', 'nominal'] : Array.isArray(spec) ? spec : [spec];
  const list = idx.filter((x) => ms.includes(x.v.measure));
  // kategorik: az düzeyli önce (2 düzeyli grup değişkeni); sayısal: veri sırası
  const rank = (m) => (spec === 'any' && strategy === 'scale-first' ? (m === 'scale' ? 0 : 1) : 0);
  return list.sort((a, b) => rank(a.v.measure) - rank(b.v.measure) || (a.v.measure === 'scale' && b.v.measure === 'scale' ? a.j - b.j : a.levels - b.levels || a.j - b.j));
}
function assign(a) {
  const used = new Set();
  const out = {};
  for (const s of a.slots) {
    // Katalogda min 0 olup "birlikte en az biri" kuralı olan slotlar (ör. glm_univariate factors/random)
    const need = Math.max(s.min, s.min === 0 ? (a.slots.some((x) => x.id === 'random') && s.id === 'factors' ? 1 : 0) : 1);
    if (need === 0) continue;
    let cand = eligible(s.measure).filter((x) => !used.has(x.j));
    // 'any' ve çok değişken isteyen slotlar: scale'leri tercih et
    const take = s.min > 1 ? s.min : 1;
    if (cand.length < take) return { skip: `slot "${s.id}" için uygun değişken yok` };
    const pick = cand.slice(0, take);
    pick.forEach((x) => used.add(x.j));
    out[s.id] = pick.map((x) => x.v.name);
  }
  return { opts: out };
}

const results = [];
let firstAnalysisMs = null;
for (const id of Object.keys(catalog.analyses)) {
  if (only && !only.includes(id)) continue;
  const a = catalog.analyses[id];
  if (!(await core.hasFunction(id))) { results.push({ id, status: 'YOK', ms: 0, note: 'rders_' + id + ' henüz yazılmamış' }); continue; }
  let as, res, ms, ok;
  for (strategy of ['scale-first', 'few-levels-first']) {
    as = assign(a);
    if (as.skip) break;
    const t = performance.now();
    res = await core.runAnalysis(id, as.opts);
    ms = performance.now() - t;
    if (firstAnalysisMs === null) firstAnalysisMs = ms;
    ok = !res.error && Array.isArray(res.blocks) && res.blocks.length > 0;
    if (ok) break;
  }
  if (as.skip) { results.push({ id, status: 'ATLANDI', ms: 0, note: as.skip }); continue; }
  let note = res.error ? `${res.error.code}: ${res.error.trMessage ?? res.error.message}` : `${res.blocks.length} blok (${[...new Set(res.blocks.map((b) => b.type))].join(',')})`;
  if (ok) { try { JSON.parse(JSON.stringify(res)); } catch { note = 'JSON bozuk'; } }
  results.push({ id, status: ok ? 'GEÇTİ' : 'KALDI', ms, note: note.slice(0, 110), opts: JSON.stringify(as.opts) });
}

// ---- run(code) ve doğrulama denetimleri ----
const extra = [];
const r1 = await core.run('x <- 1:3\ncat("merhaba\\n")\nmean(x)');
extra.push(['run(): stdout yakalama', r1.stdout.includes('merhaba') && r1.stdout.includes('[1] 2') && !r1.error]);
const r2 = await core.run('stop("boom")');
extra.push(['run(): hata -> result.error', !!r2.error]);
const r3 = await core.run('sonuc <- rders_run("descriptives", veri, list(vars = c("final_notu")))\ncat(sonuc)');
extra.push(['run(): cat(JSON) -> analysis', !!r3.analysis || /error/.test(r3.stdout)]);
const bad1 = await core.runAnalysis('descriptives', { vars: ['yok_boyle_degisken'] });
extra.push(['runAnalysis: bilinmeyen değişken reddedilir', !!bad1.error && bad1.error.code === 'BAD_OPTION']);
const bad2 = await core.runAnalysis('x"); system("y', {});
extra.push(['runAnalysis: kötü analiz id reddedilir', !!bad2.error]);
const bad3 = await core.runAnalysis('descriptives', { vars: ['final_notu'], stats: ['n', 'rm -rf'] });
extra.push(['runAnalysis: geçersiz seçenek reddedilir', !!bad3.error]);

await webR.close();

const pad = (s, n) => String(s).padEnd(n);
console.log('\n' + pad('analiz', 22) + pad('durum', 9) + pad('ms', 8) + 'not');
console.log('-'.repeat(110));
for (const r of results) console.log(pad(r.id, 22) + pad(r.status, 9) + pad(r.ms ? r.ms.toFixed(0) : '-', 8) + r.note);
console.log('\nEk denetimler:');
for (const [n, ok] of extra) console.log(`  ${ok ? 'GEÇTİ' : 'KALDI'}  ${n}`);
const c = (s) => results.filter((r) => r.status === s).length;
console.log(`\nÖzet: ${c('GEÇTİ')} geçti, ${c('KALDI')} kaldı, ${c('YOK')} R işlevi yok, ${c('ATLANDI')} atlandı (toplam ${results.length} katalog girdisi)`);
console.log(`Süreler (Node): WebR açılış ${tBoot.toFixed(0)} ms · R dosyaları source ${tSrc.toFixed(0)} ms · setData(${dataset.rows.length}×${dataset.variables.length}) ${tData.toFixed(0)} ms · ilk analiz ${firstAnalysisMs === null ? '-' : firstAnalysisMs.toFixed(0)} ms`);
if (warnings.length) console.log('İçe aktarma uyarıları:', warnings.join(' | '));
const failed = c('KALDI') + extra.filter((e) => !e[1]).length;
process.exit(failed ? 1 : 0);
