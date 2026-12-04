import { readFileSync } from 'node:fs';
import { importSavBytes } from '/home/claude/rders/app/src/data/sav.ts';
for (const f of process.argv.slice(2)) {
  try {
    const r = importSavBytes(new Uint8Array(readFileSync(f)), { fileName: f });
    const d = r.dataset;
    console.log('OK ', f.split('/').slice(-2).join('/'), d.variables.map(v => `${v.name}[${v.measure}${v.valueLabels.length ? ',' + v.valueLabels.length + 'lbl' : ''}]`).join(' '), 'rows=' + d.rows.length, r.warnings.join('|'));
  } catch (e) { console.log('ERR', f, String(e)); }
}
