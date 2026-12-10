// Veri Görünümü işlemleri: pano (TSV) ayrıştırma/üretme, dikdörtgen seçim, doldurma, temizleme, Bul/Değiştir, gezinme.
// Hepsi saf işlevdir (Dataset -> Dataset); arayüz (DataGrid, state/actions) yalnızca bunları çağırır ve TEK geri al adımı olarak uygular.
import type { CellValue, Dataset, Variable } from '../engine/types';
import { csvSafe } from '../lib/apa';
import { checkCells, ImportError, MAX_FIND_RESULTS, MAX_PASTE_BYTES } from './limits';
import { defaultVariable, NameSet } from './names';

// ---------------------------------------------------------------- seçim
export interface CellRange { r1: number; c1: number; r2: number; c2: number }

/** İki köşeden normalleştirilmiş (r1<=r2, c1<=c2) aralık. */
export function normRange(a: { row: number; col: number }, b: { row: number; col: number }): CellRange {
  return { r1: Math.min(a.row, b.row), c1: Math.min(a.col, b.col), r2: Math.max(a.row, b.row), c2: Math.max(a.col, b.col) };
}
export const rangeSize = (r: CellRange) => (r.r2 - r.r1 + 1) * (r.c2 - r.c1 + 1);
export const inRange = (r: CellRange, row: number, col: number) => row >= r.r1 && row <= r.r2 && col >= r.c1 && col <= r.c2;
export function clampRange(ds: Dataset, r: CellRange): CellRange {
  const mr = ds.rows.length - 1, mc = ds.variables.length - 1;
  return { r1: Math.max(0, Math.min(mr, r.r1)), r2: Math.max(0, Math.min(mr, r.r2)), c1: Math.max(0, Math.min(mc, r.c1)), c2: Math.max(0, Math.min(mc, r.c2)) };
}

// ---------------------------------------------------------------- TSV ayrıştırma / üretme
/**
 * Sekmeyle ayrılmış metni (Excel, Google E-Tablolar, LibreOffice panosu) hücre tablosuna çevirir.
 * Tırnaklı hücreler (içinde sekme, satır sonu ve "" kaçışlı tırnak olabilir), \r\n, \n ve \r satır sonları desteklenir.
 * Sondaki tek boş satır (Excel her zaman ekler) yok sayılır. Dizeler hiçbir zaman yorumlanmaz (formül/HTML çalıştırılmaz).
 */
export function parseTsv(text: string): string[][] {
  if (text.length > MAX_PASTE_BYTES) throw new ImportError(`Yapıştırılan metin çok büyük (${(text.length / 1048576).toFixed(0)} MB). En fazla ${MAX_PASTE_BYTES / 1048576} MB yapıştırılabilir.`);
  if (text.charCodeAt(0) === 0xfeff) text = text.slice(1);
  const rows: string[][] = [];
  let row: string[] = [];
  let i = 0;
  const n = text.length;
  if (n === 0) return rows;
  let endedWithNewline = false;
  while (i < n) {
    endedWithNewline = false;
    let field = '';
    if (text[i] === '"') {
      // tırnaklı hücre
      i++;
      for (;;) {
        const q = text.indexOf('"', i);
        if (q < 0) { field += text.slice(i); i = n; break; }              // kapanmamış tırnak: sona kadar al
        field += text.slice(i, q);
        if (text[q + 1] === '"') { field += '"'; i = q + 2; continue; }   // "" -> "
        i = q + 1; break;
      }
      // kapanıştan sonra hücre sonuna kadar kalan (bozuk) karakterler olduğu gibi eklenir
      while (i < n && text[i] !== '\t' && text[i] !== '\n' && text[i] !== '\r') { field += text[i]; i++; }
    } else {
      let j = i;
      while (j < n && text[j] !== '\t' && text[j] !== '\n' && text[j] !== '\r') j++;
      field = text.slice(i, j); i = j;
    }
    row.push(field);
    if (i >= n) break;
    const ch = text[i];
    if (ch === '\t') { i++; if (i >= n) { row.push(''); } continue; }
    // satır sonu
    if (ch === '\r' && text[i + 1] === '\n') i += 2; else i++;
    rows.push(row); row = []; endedWithNewline = true;
  }
  if (!endedWithNewline) rows.push(row);
  return rows;
}

/** Hücre tablosunu TSV'ye çevirir; sekme, satır sonu ya da tırnak içeren hücreler tırnaklanır. */
export function toTsv(rows: string[][]): string {
  const q = (s: string) => (/[\t\n\r"]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s);
  return rows.map((r) => r.map(q).join('\t')).join('\n');
}

/** Seçili aralığı TSV olarak verir. Sayılar `decimalComma` ise ondalık virgülle yazılır (Türkçe Excel). Metin hücrelerde formül önekleri (=,+,-,@) tek tırnakla korunur (CSV dışa aktarma ile aynı kural). */
export function rangeToTsv(ds: Dataset, r: CellRange, decimalComma = false): string {
  const out: string[][] = [];
  for (let i = r.r1; i <= r.r2; i++) {
    const row: string[] = [];
    for (let j = r.c1; j <= r.c2; j++) {
      const x = ds.rows[i]?.[j];
      const v = ds.variables[j];
      if (x === null || x === undefined) row.push('');
      else if (typeof x === 'number') { const s = String(x); row.push(decimalComma ? s.replace('.', ',') : s); }
      else row.push(v?.type === 'string' ? csvSafe(x) : x);
    }
    out.push(row);
  }
  return toTsv(out);
}

// ---------------------------------------------------------------- sayı ayrıştırma (Türkçe ondalık virgül)
const NUM_PLAIN = /^[-+]?(\d+([.,]\d*)?|[.,]\d+)([eE][-+]?\d+)?$/;
const NUM_TR_THOUSANDS = /^[-+]?\d{1,3}(\.\d{3})+,\d+$/;    // 1.234,5
const NUM_EN_THOUSANDS = /^[-+]?\d{1,3}(,\d{3})+\.\d+$/;    // 1,234.5
const MISSING_TOKENS = new Set(['', '.', 'na', 'n/a', '#n/a', 'nan']);

/** Metni sayıya çevirir; "3,5" -> 3.5. Sayı değilse undefined, boş/eksik göstergesi ise null. (0x10, Infinity gibi şeyler sayı sayılmaz.) */
export function parseNumberTr(raw: string): number | null | undefined {
  const t = raw.replace(/[  \s]/g, '');
  if (MISSING_TOKENS.has(t.toLowerCase())) return null;
  let s = t;
  if (NUM_TR_THOUSANDS.test(t)) s = t.replace(/\./g, '').replace(',', '.');
  else if (NUM_EN_THOUSANDS.test(t)) s = t.replace(/,/g, '');
  else if (NUM_PLAIN.test(t)) s = t.replace(',', '.');
  else return undefined;
  const n = Number(s);
  return Number.isFinite(n) ? n : undefined;
}

/** Değişkenin türüne göre ham metni hücre değerine çevirir. numeric için geçersizse undefined. */
export function cellFromText(v: Variable, raw: string): CellValue | undefined {
  if (v.type === 'string') return raw === '' ? null : raw;
  return parseNumberTr(raw);
}

// ---------------------------------------------------------------- yapıştırma
export interface PasteOptions {
  /** 1x1 yapıştırma, birden çok hücreli bu aralığı doldurur (Excel gibi). */
  fillRange?: CellRange;
}
export interface PasteResult {
  dataset: Dataset;
  /** Yazılan hücre sayısı */
  written: number;
  /** Sayı olmadığı için atlanan hücreler (en çok 50 örnek) */
  skipped: { row: number; col: number; text: string }[];
  skippedCount: number;
  addedRows: number;
  addedVars: number;
  /** Ek: sayısal boş değişkeni metne çevrilen sütunlar */
  converted: string[];
  note: string;
}

const fmtN = (n: number) => n.toLocaleString('tr-TR');

/** Yapıştırma boyutu (satır x sütun) hücre sayısı; büyük yapıştırmada onay için. */
export function gridCells(grid: string[][]): number {
  let w = 0;
  for (const r of grid) if (r.length > w) w = r.length;
  return grid.length * w;
}

/** (row0, col0) hücresinden başlayarak ızgarayı yazar; gerekirse gözlem/değişken ekler (SPSS gibi). Tek geri al adımıdır. */
export function pasteGrid(ds: Dataset, row0: number, col0: number, grid0: string[][], opts: PasteOptions = {}): PasteResult {
  let grid = grid0;
  let r0 = row0, c0 = col0;
  if (grid.length === 1 && grid[0].length === 1 && opts.fillRange && rangeSize(opts.fillRange) > 1) {
    const fr = clampRange(ds, opts.fillRange);
    const val = grid[0][0];
    grid = Array.from({ length: fr.r2 - fr.r1 + 1 }, () => Array.from({ length: fr.c2 - fr.c1 + 1 }, () => val));
    r0 = fr.r1; c0 = fr.c1;
  }
  const w = grid.reduce((m, r) => Math.max(m, r.length), 0);
  if (!grid.length || w === 0) return { dataset: ds, written: 0, skipped: [], skippedCount: 0, addedRows: 0, addedVars: 0, converted: [], note: 'Yapıştırılacak veri yok.' };
  if (r0 < 0 || c0 < 0) throw new ImportError('Geçersiz yapıştırma konumu.');
  const needRows = Math.max(ds.rows.length, r0 + grid.length);
  const needVars = Math.max(ds.variables.length, c0 + w);
  checkCells(needRows, needVars);
  // 1) yeni değişkenler (türü yapıştırılan sütundan çıkarılır)
  let variables = ds.variables.slice();
  const names = new NameSet(variables.map((v) => v.name));
  let nextK = 1;
  const addedVars = needVars - variables.length;
  for (let c = variables.length; c < needVars; c++) {
    const j = c - c0;
    let numeric = true, ints = true, maxFrac = 0, any = false;
    for (const row of grid) {
      const raw = row[j]; if (raw === undefined) continue;
      const p = parseNumberTr(raw);
      if (p === null) continue;
      any = true;
      if (p === undefined) { numeric = false; break; }
      if (!Number.isInteger(p)) { ints = false; const fr = /[.,](\d+)/.exec(raw.trim()); if (fr) maxFrac = Math.max(maxFrac, Math.min(6, fr[1].length)); }
    }
    while (names.has(`degisken${nextK}`) || variables.some((v) => v.name === `degisken${nextK}`)) nextK++;
    const name = `degisken${nextK++}`; names.add(name);
    variables.push(numeric
      ? defaultVariable(name, { type: 'numeric', measure: 'scale', decimals: any && ints ? 0 : any ? Math.max(1, maxFrac) : 2, width: 8 })
      : defaultVariable(name, { type: 'string', measure: 'nominal', decimals: 0, width: 16 }));
  }
  // 2) satırlar
  const rows = ds.rows.slice();
  const pad = (r: CellValue[]) => (r.length >= needVars ? r : [...r, ...Array.from({ length: needVars - r.length }, () => null)]);
  const addedRows = needRows - rows.length;
  for (let i = rows.length; i < needRows; i++) rows.push(Array.from({ length: needVars }, () => null));
  const touched = new Set<number>();
  // sayısal ve tamamen boş değişkene metin yapıştırılıyorsa değişken metne çevrilir
  const converted: string[] = [];
  for (let j = 0; j < w; j++) {
    const c = c0 + j;
    if (c >= ds.variables.length) continue;
    const v = variables[c];
    if (v.type !== 'numeric') continue;
    let hasText = false, empty = true;
    for (const row of grid) { const raw = row[j]; if (raw !== undefined && parseNumberTr(raw) === undefined) { hasText = true; break; } }
    if (!hasText) continue;
    for (let i = 0; i < ds.rows.length && empty; i++) if (ds.rows[i][c] !== null && ds.rows[i][c] !== undefined) empty = false;
    if (empty) { variables[c] = { ...v, type: 'string', measure: 'nominal', decimals: 0, width: Math.max(v.width, 16) }; converted.push(v.name); }
  }
  // 3) hücreleri yaz
  let written = 0, skippedCount = 0;
  const skipped: PasteResult['skipped'] = [];
  for (let i = 0; i < grid.length; i++) {
    const ri = r0 + i;
    let row: CellValue[] | null = null;
    for (let j = 0; j < grid[i].length; j++) {
      const c = c0 + j;
      const v = variables[c];
      const val = cellFromText(v, grid[i][j]);
      if (val === undefined) { skippedCount++; if (skipped.length < 50) skipped.push({ row: ri, col: c, text: grid[i][j].slice(0, 30) }); continue; }
      if (!row) { if (!touched.has(ri)) { rows[ri] = pad(rows[ri].slice()); touched.add(ri); } row = rows[ri]; }
      row[c] = val; written++;
    }
  }
  // eksik uzunluktaki eski satırları da genişlet (yeni değişken eklendiyse)
  if (addedVars > 0) for (let i = 0; i < rows.length; i++) if (!touched.has(i) && rows[i].length < needVars) rows[i] = pad(rows[i].slice());
  const parts = [`${fmtN(written)} hücre yapıştırıldı`];
  if (addedRows) parts.push(`${fmtN(addedRows)} gözlem eklendi`);
  if (addedVars) parts.push(`${addedVars} değişken eklendi`);
  if (converted.length) parts.push(`${converted.join(', ')} metin değişkenine çevrildi`);
  if (skippedCount) parts.push(`${fmtN(skippedCount)} hücre sayı olmadığı için atlandı`);
  return { dataset: { ...ds, variables, rows }, written, skipped, skippedCount, addedRows, addedVars, converted, note: parts.join('; ') + '.' };
}

// ---------------------------------------------------------------- temizle / aşağı doldur
/** Seçimi temizler (eksik yapar). */
export function clearRange(ds: Dataset, range: CellRange): { dataset: Dataset; count: number } {
  const r = clampRange(ds, range);
  const rows = ds.rows.slice();
  let count = 0;
  for (let i = r.r1; i <= r.r2; i++) {
    const row = rows[i].slice();
    for (let j = r.c1; j <= r.c2; j++) { if (row[j] !== null && row[j] !== undefined) count++; row[j] = null; }
    rows[i] = row;
  }
  return { dataset: count ? { ...ds, rows } : ds, count };
}

/** Ctrl+D: her sütunda aralığın ilk hücresini aşağı kopyalar; tek satırlık seçimde üstteki hücreyi alır (Excel gibi). */
export function fillDown(ds: Dataset, range: CellRange): { dataset: Dataset; count: number } {
  const r = clampRange(ds, range);
  let src = r.r1, from = r.r1 + 1;
  if (r.r1 === r.r2) { if (r.r1 === 0) return { dataset: ds, count: 0 }; src = r.r1 - 1; from = r.r1; }
  const rows = ds.rows.slice();
  let count = 0;
  for (let i = from; i <= r.r2; i++) {
    const row = rows[i].slice();
    for (let j = r.c1; j <= r.c2; j++) { row[j] = ds.rows[src][j] ?? null; count++; }
    rows[i] = row;
  }
  return { dataset: { ...ds, rows }, count };
}

// ---------------------------------------------------------------- Bul / Değiştir
export interface FindOptions {
  query: string;
  matchCase: boolean;
  /** Hücrenin TAMAMI eşleşmeli */
  wholeCell: boolean;
  /** 'var': yalnızca `col` değişkeninde, 'all': tüm değişkenlerde */
  scope: 'var' | 'all';
  col?: number;
}
export interface FoundCell { row: number; col: number }

const fold = (s: string, matchCase: boolean) => (matchCase ? s : s.toLocaleLowerCase('tr'));
function cellText(x: CellValue): string | null { return x === null || x === undefined ? null : String(x); }
/** Sayısal hücrelerde "3,5" araması 3.5 ile eşleşsin. */
function normQuery(v: Variable | undefined, q: string): string { return v?.type === 'numeric' && /^[-+]?[\d.,]+$/.test(q.trim()) ? q.trim().replace(',', '.') : q; }

function matchesText(text: string, q: string, o: FindOptions): boolean {
  const t = fold(text, o.matchCase), f = fold(q, o.matchCase);
  return o.wholeCell ? t === f : t.includes(f);
}

/** Satır sırasıyla (sonra sütun) tüm eşleşmeler; en çok MAX_FIND_RESULTS. */
export function findMatches(ds: Dataset, o: FindOptions): FoundCell[] {
  const out: FoundCell[] = [];
  if (!o.query) return out;
  const cols = o.scope === 'var' && o.col !== undefined ? [o.col] : ds.variables.map((_, i) => i);
  for (let i = 0; i < ds.rows.length; i++) {
    for (const j of cols) {
      const t = cellText(ds.rows[i][j]);
      if (t === null) continue;
      if (matchesText(t, normQuery(ds.variables[j], o.query), o)) { out.push({ row: i, col: j }); if (out.length >= MAX_FIND_RESULTS) return out; }
    }
  }
  return out;
}

/** matches (satır sırasıyla) içinde `from` konumundan sonraki/önceki eşleşme; sona gelince başa döner. */
export function stepMatch(matches: FoundCell[], from: { row: number; col: number } | null, dir: 1 | -1): number {
  if (!matches.length) return -1;
  if (!from) return dir === 1 ? 0 : matches.length - 1;
  const key = (m: FoundCell) => m.row * 1_000_000 + m.col;
  const k = key(from);
  if (dir === 1) { const i = matches.findIndex((m) => key(m) > k); return i < 0 ? 0 : i; }
  for (let i = matches.length - 1; i >= 0; i--) if (key(matches[i]) < k) return i;
  return matches.length - 1;
}

function replaceInText(text: string, q: string, rep: string, o: FindOptions): string {
  if (o.wholeCell) return rep;
  const t = fold(text, o.matchCase), f = fold(q, o.matchCase);
  if (t.length !== text.length) {  // büyük/küçük harf katlaması uzunluğu değiştirdi: güvenli yol
    return text.replace(new RegExp(q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), o.matchCase ? 'g' : 'gi'), () => rep);
  }
  let out = '', i = 0;
  for (;;) {
    const k = t.indexOf(f, i);
    if (k < 0) { out += text.slice(i); break; }
    out += text.slice(i, k) + rep; i = k + f.length;
  }
  return out;
}

export interface ReplaceResult { dataset: Dataset; replaced: number; skipped: number }

/** Tek hücrede değiştirir (eşleşmiyorsa değişmez). Sayısal değişkende sonuç sayı değilse atlanır. */
export function replaceCell(ds: Dataset, row: number, col: number, o: FindOptions, rep: string): ReplaceResult {
  return replaceCells(ds, [{ row, col }], o, rep);
}

function replaceCells(ds: Dataset, cells: FoundCell[], o: FindOptions, rep: string): ReplaceResult {
  const rows = ds.rows.slice();
  const copied = new Set<number>();
  let replaced = 0, skipped = 0;
  for (const { row, col } of cells) {
    const v = ds.variables[col];
    const t = cellText(ds.rows[row]?.[col]);
    if (t === null || !v) continue;
    const q = normQuery(v, o.query);
    if (!matchesText(t, q, o)) continue;
    const nt = replaceInText(t, q, rep, o);
    const val = cellFromText(v, nt);
    if (val === undefined) { skipped++; continue; }
    if (val === (ds.rows[row][col] ?? null)) continue;
    if (!copied.has(row)) { rows[row] = rows[row].slice(); copied.add(row); }
    rows[row][col] = val; replaced++;
  }
  return { dataset: replaced ? { ...ds, rows } : ds, replaced, skipped };
}

/** Tümünü değiştir (kapsam: değişken ya da tüm değişkenler). */
export function replaceAll(ds: Dataset, o: FindOptions, rep: string): ReplaceResult {
  return replaceCells(ds, findMatches(ds, o), o, rep);
}

// ---------------------------------------------------------------- gezinme
/** "Gözleme Git": 1 tabanlı satır numarası; geçersizse Türkçe hata iletisi. */
export function parseCaseNumber(text: string, n: number): { row: number } | { error: string } {
  const t = text.trim();
  if (!/^\d{1,9}$/.test(t)) return { error: 'Geçerli bir gözlem numarası (tam sayı) yazın.' };
  const k = Number(t);
  if (k < 1 || k > n) return { error: `Gözlem numarası 1 ile ${fmtN(n)} arasında olmalı.` };
  return { row: k - 1 };
}
/** "Değişkene Git": ad (büyük/küçük harf önemsiz, Türkçe) ya da etiket; tam eşleşme önce, sonra ad başı, sonra içerir. */
export function findVariable(ds: Dataset, text: string): number {
  const t = text.trim().toLocaleLowerCase('tr');
  if (!t) return -1;
  const name = (i: number) => ds.variables[i].name.toLocaleLowerCase('tr');
  const idx = ds.variables.map((_, i) => i);
  return idx.find((i) => name(i) === t) ?? idx.find((i) => name(i).startsWith(t)) ?? idx.find((i) => name(i).includes(t)) ??
    idx.find((i) => ds.variables[i].label.toLocaleLowerCase('tr').includes(t)) ?? -1;
}
