// Metin kodlaması çözme + ayraçlı metin (CSV/TSV/TXT) ayrıştırıcı.
import type { CellValue, Dataset, Variable } from '../engine/types.ts';
import { checkCells, ImportError, MAX_CELLS } from './limits.ts';
import { defaultVariable, makeVarName, NameSet } from './names.ts';

export interface DecodeResult { text: string; encoding: string }

/** BOM'a bakar; UTF-8 geçersizse Windows-1254 (Türkçe) varsayar. */
export function decodeText(bytes: Uint8Array): DecodeResult {
  if (bytes.length >= 3 && bytes[0] === 0xef && bytes[1] === 0xbb && bytes[2] === 0xbf) {
    return { text: new TextDecoder('utf-8').decode(bytes.subarray(3)), encoding: 'UTF-8' };
  }
  if (bytes.length >= 2 && bytes[0] === 0xff && bytes[1] === 0xfe) return { text: new TextDecoder('utf-16le').decode(bytes.subarray(2)), encoding: 'UTF-16LE' };
  if (bytes.length >= 2 && bytes[0] === 0xfe && bytes[1] === 0xff) return { text: new TextDecoder('utf-16be').decode(bytes.subarray(2)), encoding: 'UTF-16BE' };
  try {
    return { text: new TextDecoder('utf-8', { fatal: true }).decode(bytes), encoding: 'UTF-8' };
  } catch {
    try {
      return { text: new TextDecoder('windows-1254').decode(bytes), encoding: 'windows-1254' };
    } catch {
      return { text: new TextDecoder('latin1').decode(bytes), encoding: 'latin1' };
    }
  }
}

const DELIMS = [';', ',', '\t', '|'] as const;

/** Tırnakları dikkate alarak ilk satırlardaki ayraç sayılarına göre ayraç tahmini. */
export function sniffDelimiter(text: string): string {
  const sample = text.slice(0, 64 * 1024);
  const counts: Record<string, number[]> = { ';': [], ',': [], '\t': [], '|': [] };
  let cur: Record<string, number> = { ';': 0, ',': 0, '\t': 0, '|': 0 };
  let inQ = false;
  let lines = 0;
  for (let i = 0; i < sample.length && lines < 30; i++) {
    const ch = sample[i];
    if (ch === '"') inQ = !inQ;
    else if (!inQ) {
      if (ch === '\n' || ch === '\r') {
        if (ch === '\r' && sample[i + 1] === '\n') i++;
        for (const d of DELIMS) counts[d].push(cur[d]);
        cur = { ';': 0, ',': 0, '\t': 0, '|': 0 };
        lines++;
      } else if (ch in cur) cur[ch]++;
    }
  }
  let best = ',';
  let bestScore = 0;
  for (const d of DELIMS) {
    const arr = counts[d].filter((_, i) => counts[d][i] !== undefined);
    if (!arr.length) continue;
    const nonzero = arr.filter((c) => c > 0);
    if (!nonzero.length) continue;
    const freq = new Map<number, number>();
    for (const c of nonzero) freq.set(c, (freq.get(c) ?? 0) + 1);
    const [mode, modeN] = [...freq.entries()].sort((a, b) => b[1] - a[1] || b[0] - a[0])[0];
    const score = modeN * 1000 + mode; // tutarlılık önce, sonra sayı
    if (score > bestScore) { bestScore = score; best = d; }
  }
  return best;
}

export interface ParseOptions { delimiter?: string; maxCells?: number }

/** RFC 4180 benzeri ayrıştırıcı: tırnaklı alanlar, "" kaçışı, alan içinde satır sonu. */
export function parseDelimited(text: string, delimiter: string, opts: { maxCells?: number } = {}): { rows: string[][]; warnings: string[] } {
  const maxCells = opts.maxCells ?? MAX_CELLS;
  const rows: string[][] = [];
  const warnings: string[] = [];
  let row: string[] = [];
  let field = '';
  let inQ = false;
  let quotedField = false;
  let cells = 0;
  let width = 0;
  const n = text.length;
  const pushField = () => {
    row.push(field);
    field = '';
    quotedField = false;
  };
  const pushRow = () => {
    pushField();
    if (!(row.length === 1 && row[0] === '' && !quotedField)) {
      rows.push(row);
      width = Math.max(width, row.length);
      cells += row.length;
      if (cells > maxCells * 2) throw new ImportError(`Veri çok büyük. En fazla ${maxCells.toLocaleString('tr-TR')} hücre desteklenir.`);
    }
    row = [];
  };
  for (let i = 0; i < n; i++) {
    const ch = text[i];
    if (inQ) {
      if (ch === '"') {
        if (text[i + 1] === '"') { field += '"'; i++; } else inQ = false;
      } else field += ch;
    } else if (ch === '"' && field === '') {
      inQ = true;
      quotedField = true;
    } else if (ch === delimiter) pushField();
    else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && text[i + 1] === '\n') i++;
      pushRow();
    } else field += ch;
  }
  if (inQ) warnings.push('Dosyanın sonunda kapanmamış bir tırnak işareti var; son alan olduğu gibi alındı.');
  if (field !== '' || row.length) pushRow();
  return { rows, warnings };
}

// ---------- Tür çıkarımı ----------
const NA_TOKENS = new Set(['', 'na', 'n/a', '#n/a', 'nan', 'null', '.', '-']);
const RE_DOT = /^[+-]?(\d+(\.\d*)?|\.\d+)([eE][+-]?\d+)?$/;
const RE_DOT_THOU = /^[+-]?\d{1,3}(,\d{3})+(\.\d+)?$/;
const RE_COM = /^[+-]?\d+(,\d*)?$|^[+-]?,\d+$/;
const RE_COM_THOU = /^[+-]?\d{1,3}(\.\d{3})+(,\d+)?$/;

type NumStyle = 'dot' | 'comma';

function parseNumber(tok: string, style: NumStyle): number | null {
  let t = tok;
  if (style === 'dot') {
    if (RE_DOT_THOU.test(t)) t = t.replace(/,/g, '');
    else if (!RE_DOT.test(t)) return null;
  } else {
    if (RE_COM_THOU.test(t)) t = t.replace(/\./g, '').replace(',', '.');
    else if (RE_COM.test(t)) t = t.replace(',', '.');
    else return null;
  }
  if (/^[+-]?0\d/.test(t) && !/^[+-]?0[.,]/.test(t) && t.length > 1 && !/[eE.,]/.test(t)) return null; // baştaki sıfır: kod/posta kodu -> metin
  const x = Number(t);
  return Number.isFinite(x) ? x : null;
}

const isNA = (s: string) => NA_TOKENS.has(s.trim().toLowerCase());

function decimalsOf(tok: string): number {
  const m = tok.match(/[.,](\d+)(?:[eE].*)?$/);
  return m ? Math.min(m[1].length, 8) : 0;
}

export function guessMeasure(values: (number | null)[]): 'nominal' | 'scale' {
  const set = new Set<number>();
  for (const v of values) {
    if (v === null) continue;
    if (!Number.isInteger(v)) return 'scale';
    set.add(v);
    if (set.size > 8) return 'scale';
  }
  return set.size > 0 ? 'nominal' : 'scale';
}

export interface InferInput { headers: string[]; cols: string[][]; name: string; sourceFile?: string; defaultComma?: boolean }

/** Metin sütunlarından Dataset kurar (tür + ölçek tahmini). */
export function inferDataset({ headers, cols, name, sourceFile, defaultComma }: InferInput): Dataset {
  const nrow = cols.length ? cols[0].length : 0;
  const variables: Variable[] = [];
  const outCols: CellValue[][] = [];
  const names = new NameSet();
  for (let j = 0; j < cols.length; j++) {
    const nm = makeVarName(headers[j] ?? '', names, j + 1);
    names.add(nm);
    const raw = cols[j];
    // sayısal mı?
    let numeric = false;
    let nums: (number | null)[] = [];
    let decimals = 0;
    const styles: NumStyle[] = defaultComma ? ['comma', 'dot'] : ['dot', 'comma'];
    let anyValue = false;
    for (const s of raw) if (!isNA(s)) { anyValue = true; break; }
    if (anyValue) {
      for (const style of styles) {
        const out: (number | null)[] = new Array(raw.length);
        let ok = true;
        let dec = 0;
        for (let i = 0; i < raw.length; i++) {
          const t = raw[i].trim();
          if (isNA(t)) { out[i] = null; continue; }
          const x = parseNumber(t, style);
          if (x === null) { ok = false; break; }
          out[i] = x;
          const d = decimalsOf(t);
          if (d > dec) dec = d;
        }
        if (ok) { numeric = true; nums = out; decimals = dec; break; }
      }
    }
    if (numeric) {
      variables.push(defaultVariable(nm, { type: 'numeric', measure: guessMeasure(nums), decimals, width: 8 }));
      outCols.push(nums);
    } else {
      const vals: (string | null)[] = raw.map((s) => (s.trim() === '' ? null : s.trim()));
      let w = 1;
      for (const v of vals) if (v !== null && v.length > w) w = v.length;
      variables.push(defaultVariable(nm, { type: 'string', measure: 'nominal', decimals: 0, width: Math.min(w, 32767) }));
      outCols.push(vals);
    }
  }
  const rows: CellValue[][] = new Array(nrow);
  for (let i = 0; i < nrow; i++) {
    const r: CellValue[] = new Array(outCols.length);
    for (let j = 0; j < outCols.length; j++) r[j] = outCols[j][i];
    rows[i] = r;
  }
  return { name, sourceFile, variables, rows };
}

export interface TextImportOptions { delimiter?: string; header?: boolean; fileName?: string }

export function importDelimitedBytes(bytes: Uint8Array, opts: TextImportOptions = {}): { dataset: Dataset; warnings: string[] } {
  const { text, encoding } = decodeText(bytes);
  const warnings: string[] = [];
  // İkili dosya (exe, zip, bozuk .xlsx/.sav vb.) metin sanılıp "0 gözlem" diye açılmasın (QA 2026-12-10)
  if (!encoding.startsWith('UTF-16') && text.slice(0, 8192).includes('\u0000')) throw new ImportError('Bu dosya metin (.csv/.txt) dosyası gibi görünmüyor (ikili içerik). Excel için .xlsx, SPSS için .sav uzantısını kullanın.');
  if (encoding === 'windows-1254') warnings.push('Dosya UTF-8 değil; Türkçe karakterler için Windows-1254 kodlaması varsayıldı.');
  const delimiter = opts.delimiter ?? sniffDelimiter(text);
  const parsed = parseDelimited(text, delimiter);
  warnings.push(...parsed.warnings);
  const rows = parsed.rows;
  if (rows.length === 0) throw new ImportError('Dosya boş görünüyor; veri satırı bulunamadı.');
  const header = opts.header !== false;
  const width = rows.reduce((m, r) => Math.max(m, r.length), 0);
  const dataRows = header ? rows.slice(1) : rows;
  checkCells(dataRows.length, width);
  let ragged = 0;
  const cols: string[][] = Array.from({ length: width }, () => new Array<string>(dataRows.length));
  for (let i = 0; i < dataRows.length; i++) {
    const r = dataRows[i];
    if (r.length !== width) ragged++;
    for (let j = 0; j < width; j++) cols[j][i] = r[j] ?? '';
  }
  if (ragged) warnings.push(`${ragged} satırın alan sayısı başlıktan farklıydı; eksik alanlar boş bırakıldı.`);
  const headers = header ? Array.from({ length: width }, (_, j) => rows[0][j] ?? '') : Array.from({ length: width }, (_, j) => `degisken${j + 1}`);
  if (header && rows[0].length < width) warnings.push('Başlık satırında bazı sütunların adı yok; otomatik ad verildi.');
  const base = (opts.fileName ?? 'veri').replace(/\.[^.]+$/, '');
  const dataset = inferDataset({ headers, cols, name: base, sourceFile: opts.fileName, defaultComma: delimiter === ';' });
  if (dataset.variables.length === 0) throw new ImportError('Dosyada sütun bulunamadı.');
  const sep = delimiter === '\t' ? 'sekme' : delimiter;
  warnings.push(`Ayraç: ${sep === ';' || sep === ',' || sep === '|' ? `"${sep}"` : sep}`);
  return { dataset, warnings };
}
