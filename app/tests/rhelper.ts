// Testler için: üretilen R kodunu gerçek Rscript ile çalıştırıp JS sonucuyla karşılaştırma yardımcıları. Rscript yoksa testler atlanır.
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { CellValue, Dataset } from '../src/engine/types.ts';

export const HAS_R = (() => { try { return spawnSync('Rscript', ['--version']).status === 0; } catch { return false; } })();

const q = (s: string) => `"${s.replace(/"/g, '""')}"`;
export function toCsv(ds: Dataset): string {
  const head = ds.variables.map((v) => q(v.name)).join(',');
  const rows = ds.rows.map((r) => r.map((x) => (x === null || x === undefined ? 'NA' : typeof x === 'number' ? String(x) : q(x))).join(','));
  return [head, ...rows].join('\n') + '\n';
}

/** ds'yi `veri` data.frame'i olarak R'a okutur, kodu çalıştırır, `veri`yi CSV olarak geri alır. */
export function runR(ds: Dataset, code: string): { names: string[]; rows: CellValue[][] } {
  const dir = mkdtempSync(join(tmpdir(), 'rders-'));
  try {
    writeFileSync(join(dir, 'in.csv'), toCsv(ds), 'utf8');
    const script = `veri <- read.csv(${JSON.stringify(join(dir, 'in.csv'))}, stringsAsFactors = FALSE, na.strings = "NA", encoding = "UTF-8", check.names = FALSE)\n${code}\nwrite.csv(veri, ${JSON.stringify(join(dir, 'out.csv'))}, row.names = FALSE, na = "NA", fileEncoding = "UTF-8")\n`;
    writeFileSync(join(dir, 's.R'), script, 'utf8');
    const r = spawnSync('Rscript', [join(dir, 's.R')], { encoding: 'utf8', env: { ...process.env, LC_ALL: process.platform === 'win32' ? 'English_United States.utf8' : 'C.UTF-8' } });
    if (r.status !== 0) throw new Error(`Rscript hata: ${r.stderr}\n--- kod ---\n${code}`);
    return parseCsv(readFileSync(join(dir, 'out.csv'), 'utf8').replace(/\r\n/g, '\n'));
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

function parseCsv(t: string): { names: string[]; rows: CellValue[][] } {
  const rows: string[][] = []; let cur: string[] = []; let f = ''; let inq = false; let wasQ = false;
  const pushF = () => { cur.push(wasQ ? f : f === 'NA' ? '\u0000NA' : f); f = ''; wasQ = false; };
  for (let i = 0; i < t.length; i++) {
    const c = t[i];
    if (inq) { if (c === '"') { if (t[i + 1] === '"') { f += '"'; i++; } else inq = false; } else f += c; }
    else if (c === '"') { inq = true; wasQ = true; }
    else if (c === ',') pushF();
    else if (c === '\n') { pushF(); rows.push(cur); cur = []; }
    else if (c !== '\r') f += c;
  }
  const names = rows[0].map((x) => x.replace('\u0000NA', 'NA'));
  const body = rows.slice(1).map((r) => r.map((x): CellValue => (x === '\u0000NA' ? null : x !== '' && Number.isFinite(Number(x)) ? Number(x) : x)));
  return { names, rows: body };
}

export function close(a: CellValue, b: CellValue, tol = 1e-9): boolean {
  if (a === null || b === null) return a === b;
  if (typeof a === 'number' && typeof b === 'number') return Math.abs(a - b) <= tol * Math.max(1, Math.abs(a), Math.abs(b));
  return String(a) === String(b);
}
export function sameTable(got: { rows: CellValue[][] }, exp: CellValue[][]): string | null {
  if (got.rows.length !== exp.length) return `satır sayısı ${got.rows.length} ≠ ${exp.length}`;
  for (let i = 0; i < exp.length; i++) {
    if (got.rows[i].length !== exp[i].length) return `satır ${i}: sütun sayısı ${got.rows[i].length} ≠ ${exp[i].length}`;
    for (let j = 0; j < exp[i].length; j++) if (!close(got.rows[i][j], exp[i][j])) return `[${i}][${j}]: R=${String(got.rows[i][j])} JS=${String(exp[i][j])}`;
  }
  return null;
}
