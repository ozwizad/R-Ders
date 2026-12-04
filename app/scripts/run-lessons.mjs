// Ders paketlerindeki tüm action'ları gerçek WebR'da çalıştırır ve özet basar.
// Kullanım: node scripts/run-lessons.mjs paket1.rders [paket2...] [--json out.json]
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const ji = args.indexOf('--json'); const jsonOut = ji >= 0 ? args.splice(ji, 2)[1] : null;
const { RCore } = await import(pathToFileURL(join(root, 'src/engine/webr/core.ts')).href);
const catalog = JSON.parse(readFileSync(join(root, '..', 'shared', 'katalog.json'), 'utf8'));
const { WebR } = await import(pathToFileURL(join(root, 'node_modules/webr/dist/webr.mjs')).href);
const webR = new WebR({ interactive: false }); await webR.init();
const rDir = join(root, '..', 'r', 'R');
const core = new RCore(webR, catalog);
await core.boot(readdirSync(rDir).filter((f) => f.endsWith('.R')).sort().map((name) => ({ name, text: readFileSync(join(rDir, name), 'utf8') })));
const fmt = (c) => Array.isArray(c) ? `[${c.map(fmt).join(',')}]` : c && typeof c === 'object' ? fmt(c.v) + (c.flag ?? '') : typeof c === 'number' ? (Math.abs(c) >= 1000 ? c.toFixed(2) : +c.toPrecision(6)) : c === null ? '·' : String(c);
const all = []; let errors = 0;
for (const f of args) {
  const pack = JSON.parse(readFileSync(f, 'utf8'));
  console.log(`\n######## ${pack.title}`);
  for (const it of pack.items) {
    const acts = it.steps.filter((s) => s.action);
    if (!acts.length) continue;
    await core.setData(pack.datasets[it.dataset]);
    for (const s of acts) {
      const res = await core.runAnalysis(s.action.analysis, s.action.opts);
      all.push({ pack: f, item: it.id, analysis: s.action.analysis, res });
      console.log(`\n== ${it.id} · ${s.action.analysis}${res.error ? '  !! HATA: ' + res.error.message : ''}`);
      if (res.error) { errors++; continue; }
      for (const w of res.warnings ?? []) console.log('   uyarı:', w.message);
      for (const b of res.blocks) {
        if (b.type !== 'table') continue;
        console.log(`  [${b.title}]  ${b.columns.map((c) => c.label).join(' | ')}`);
        for (const r of b.rows.slice(0, 12)) console.log('    ' + (r._group ? r._group + ' / ' : '') + b.columns.map((c) => fmt(r[c.key])).join(' | '));
      }
    }
  }
}
if (jsonOut) writeFileSync(jsonOut, JSON.stringify(all));
console.log(`\nHATA SAYISI: ${errors}`);
process.exit(0);
