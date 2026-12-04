// SPSS Dönüştür / Veri menüsü işlemleri. Hepsi SAF ve değişmezdir (girdi veri kümesi değiştirilmez).
// Hata durumunda Türkçe iletili DataError fırlatır.
import type { CellValue, Dataset, SavedColumn, Variable, Measure } from '../engine/types.ts';
import { checkCells } from './limits.ts';
import { compileExpression, ExprError, type Val } from './expr.ts';
import { defaultVariable, makeVarName, uniqueName, validateVarName } from './names.ts';
import { guessMeasure } from './text.ts';
import { dropRefs, renameRefs } from './refs.ts';

export class DataError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'DataError';
  }
}

const fold = (s: string) => s.toLocaleLowerCase('tr');
const indexOfVar = (ds: Dataset, name: string) => ds.variables.findIndex((v) => fold(v.name) === fold(name));

function compile(ds: Dataset, expression: string) {
  try {
    return compileExpression(expression, ds.variables.map((v) => v.name));
  } catch (e) {
    if (e instanceof ExprError) throw new DataError(`İfade hatası: ${e.message}`);
    throw e;
  }
}

function evalRows(ds: Dataset, fn: (row: readonly CellValue[]) => Val): Val[] {
  const out: Val[] = new Array(ds.rows.length);
  try {
    for (let i = 0; i < ds.rows.length; i++) out[i] = fn(ds.rows[i]);
  } catch (e) {
    if (e instanceof ExprError) throw new DataError(`İfade hatası: ${e.message}`);
    throw e;
  }
  return out;
}

function decimalsOfValues(vals: (number | null)[]): number {
  let d = 0;
  for (const v of vals) {
    if (v === null || Number.isInteger(v)) continue;
    const s = String(v);
    const m = /\.(\d+)$/.exec(s);
    d = Math.max(d, Math.min(m ? m[1].length : 2, 4));
    if (d >= 4) break;
  }
  return d;
}

/** Hesaplanan sütunu veri kümesine ekler (ya da aynı adlı değişkeni değiştirir). */
function putColumn(ds: Dataset, target: string, values: Val[], label: string, baseIn?: Partial<Variable>): Dataset {
  const base = Object.fromEntries(Object.entries(baseIn ?? {}).filter(([, v]) => v !== undefined)) as Partial<Variable>;
  const existing = indexOfVar(ds, target);
  const isStr = values.some((v) => typeof v === 'string');
  if (isStr && values.some((v) => typeof v === 'number')) throw new DataError('Sonuç hem sayı hem metin içeriyor; yalnızca biri olmalı.');
  let variable: Variable;
  if (isStr) {
    const w = values.reduce<number>((m, v) => (typeof v === 'string' ? Math.max(m, v.length) : m), 1);
    variable = defaultVariable(existing >= 0 ? ds.variables[existing].name : target, { type: 'string', measure: 'nominal', decimals: 0, width: w, label, ...base });
  } else {
    const nums = values as (number | null)[];
    variable = defaultVariable(existing >= 0 ? ds.variables[existing].name : target, { type: 'numeric', measure: guessMeasure(nums), decimals: decimalsOfValues(nums), width: 8, label, ...base });
  }
  if (existing >= 0) {
    const variables = ds.variables.slice();
    variables[existing] = { ...variable, role: ds.variables[existing].role };
    const rows = ds.rows.map((r, i) => { const c = r.slice(); c[existing] = values[i]; return c; });
    return { ...ds, variables, rows };
  }
  checkCells(ds.rows.length, ds.variables.length + 1);
  return { ...ds, variables: [...ds.variables, variable], rows: ds.rows.map((r, i) => [...r, values[i]]) };
}

/** SPSS COMPUTE. Hedef adı yoksa yeni değişken eklenir; varsa üzerine yazılır. */
export function computeVariable(ds: Dataset, target: string, expression: string, label = ''): Dataset {
  const t = target.trim();
  const ex = indexOfVar(ds, t);
  if (ex < 0) {
    const err = validateVarName(t, ds.variables.map((v) => v.name));
    if (err) throw new DataError(err);
  }
  const c = compile(ds, expression);
  const values = evalRows(ds, c.evaluate);
  return putColumn(ds, t, values, label || (ex >= 0 ? ds.variables[ex].label : ''));
}

export type RecodeFrom = number | string | [number, number] | 'missing' | 'else';
export type RecodeTo = number | string | 'copy' | 'missing';
export interface RecodeRule { from: RecodeFrom; to: RecodeTo }

/** SPSS RECODE (INTO ile ya da aynı değişkende). target = null: aynı değişkeni değiştirir. İlk eşleşen kural uygulanır. */
export function recodeVariable(ds: Dataset, source: string, target: string | null, rules: RecodeRule[]): Dataset {
  const si = indexOfVar(ds, source);
  if (si < 0) throw new DataError(`"${source}" adlı değişken bulunamadı.`);
  if (!Array.isArray(rules) || rules.length === 0) throw new DataError('En az bir yeniden kodlama kuralı gerekli.');
  if (rules.length > 10_000) throw new DataError('Çok fazla kural.');
  const sv = ds.variables[si];
  const srcIsStr = sv.type === 'string';
  for (const r of rules) {
    const f = r.from;
    if (Array.isArray(f)) {
      if (srcIsStr) throw new DataError('Metin değişkenlerde aralık kuralı kullanılamaz.');
      if (f.length !== 2 || !Number.isFinite(f[0]) || !Number.isFinite(f[1]) || f[0] > f[1]) throw new DataError('Aralık kuralı [alt, üst] biçiminde olmalı ve alt ≤ üst olmalı.');
    } else if (f !== 'missing' && f !== 'else') {
      if (srcIsStr && typeof f !== 'string') throw new DataError('Metin değişkende kural değerleri metin olmalı.');
      if (!srcIsStr && (typeof f !== 'number' || !Number.isFinite(f))) throw new DataError('Sayısal değişkende kural değerleri sayı olmalı.');
    }
    if (typeof r.to === 'number' && !Number.isFinite(r.to)) throw new DataError('Yeni değer geçerli bir sayı olmalı.');
  }
  const out: Val[] = new Array(ds.rows.length);
  const same = target === null || fold(target) === fold(sv.name);
  for (let i = 0; i < ds.rows.length; i++) {
    const raw = ds.rows[i][si];
    const x: number | string | null = raw === undefined ? null : raw;
    const isMissing = x === null || (typeof x === 'number' ? sv.missing.some((m) => Number(m) === x) : sv.missing.some((m) => String(m).trimEnd() === x.trimEnd()));
    let result: Val = same ? x : null;
    for (const r of rules) {
      const f = r.from;
      let hit = false;
      if (f === 'else') hit = true;
      else if (f === 'missing') hit = isMissing;
      else if (x === null) hit = false;
      else if (Array.isArray(f)) hit = typeof x === 'number' && x >= f[0] && x <= f[1];
      else if (typeof f === 'string') hit = typeof x === 'string' && x.trimEnd() === f.trimEnd();
      else hit = typeof x === 'number' && x === f;
      if (hit) {
        result = r.to === 'copy' ? x : r.to === 'missing' ? null : r.to;
        break;
      }
    }
    out[i] = result;
  }
  const strRes = out.some((v) => typeof v === 'string');
  const numRes = out.some((v) => typeof v === 'number');
  if (strRes && numRes) throw new DataError('Yeni değerler hem sayı hem metin içeriyor; yalnızca biri olmalı.');
  const name = same ? sv.name : target!.trim();
  if (!same && indexOfVar(ds, name) < 0) {
    const err = validateVarName(name, ds.variables.map((v) => v.name));
    if (err) throw new DataError(err);
  }
  return putColumn(ds, name, out, sv.label, same ? { measure: sv.measure === 'ordinal' ? 'ordinal' : undefined, missing: [], valueLabels: [] } : { label: sv.label });
}

export interface RowSelection { dataset: Dataset; kept: number; removed: number; note: string }

function selection(ds: Dataset, keep: boolean[], note: string): RowSelection {
  const rows = ds.rows.filter((_, i) => keep[i]);
  const kept = rows.length;
  return { dataset: { ...ds, rows }, kept, removed: ds.rows.length - kept, note: `${note} — ${kept} gözlem seçildi, ${ds.rows.length - kept} gözlem dışlandı.` };
}

/** SPSS SELECT IF / FILTER: ifadesi doğru (≠ 0, eksik değil) olan satırları tutan KOPYA döner. */
export function filterCases(ds: Dataset, expression: string): RowSelection {
  const c = compile(ds, expression);
  const vals = evalRows(ds, c.evaluate);
  return selection(ds, vals.map((v) => v !== null && v !== 0 && v !== ''), `filter_$: ${expression.trim()}`);
}

function mulberry32(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Rastgele örneklem (yaklaşık değil, TAM yüzde). Aynı tohum aynı örneklemi verir. */
export function selectRandom(ds: Dataset, pct: number, seed = 1): RowSelection {
  if (!Number.isFinite(pct) || pct <= 0 || pct > 100) throw new DataError('Yüzde 0 ile 100 arasında olmalıdır.');
  const n = ds.rows.length;
  const k = Math.min(n, Math.max(n > 0 ? 1 : 0, Math.round((n * pct) / 100)));
  const rnd = mulberry32(Number.isFinite(seed) ? Math.floor(seed) : 1);
  const idx = Array.from({ length: n }, (_, i) => i);
  for (let i = 0; i < k; i++) {
    const j = i + Math.floor(rnd() * (n - i));
    [idx[i], idx[j]] = [idx[j], idx[i]];
  }
  const keep = new Array<boolean>(n).fill(false);
  for (let i = 0; i < k; i++) keep[idx[i]] = true;
  return selection(ds, keep, `Rastgele örneklem %${pct} (tohum ${seed})`);
}

const collator = new Intl.Collator('tr');

/** SPSS SORT CASES. Eksik değerler artan sırada başa gelir. Kararlı sıralama. */
export function sortCases(ds: Dataset, keys: { name: string; desc?: boolean }[]): Dataset {
  if (!keys.length) return ds;
  const idx = keys.map((k) => {
    const i = indexOfVar(ds, k.name);
    if (i < 0) throw new DataError(`"${k.name}" adlı değişken bulunamadı.`);
    return { i, desc: !!k.desc };
  });
  const order = ds.rows.map((_, i) => i);
  order.sort((a, b) => {
    for (const { i, desc } of idx) {
      const x = ds.rows[a][i] ?? null;
      const y = ds.rows[b][i] ?? null;
      let c: number;
      if (x === null && y === null) c = 0;
      else if (x === null) c = -1;
      else if (y === null) c = 1;
      else if (typeof x === 'number' && typeof y === 'number') c = x - y;
      else c = collator.compare(String(x), String(y));
      if (c !== 0) return desc ? -c : c;
    }
    return a - b;
  });
  return { ...ds, rows: order.map((i) => ds.rows[i]) };
}

/** R'ın `saved` çıktısını (ör. z-puanları, artıklar) yeni değişkenler olarak ekler. Ad çakışmasında ZRE_2 gibi yeniden adlandırır. */
export function applySaved(ds: Dataset, saved: { columns: SavedColumn[] } | undefined | null): Dataset {
  if (!saved || !Array.isArray(saved.columns) || saved.columns.length === 0) return ds;
  let cur = ds;
  for (const col of saved.columns) {
    if (!col || typeof col.name !== 'string' || !Array.isArray(col.values)) throw new DataError('Kaydedilecek sütun biçimi geçersiz.');
    if (col.values.length !== ds.rows.length) throw new DataError(`"${col.name}" sütununun uzunluğu (${col.values.length}) gözlem sayısıyla (${ds.rows.length}) eşleşmiyor.`);
    const names = cur.variables.map((v) => v.name);
    const base = validateVarName(col.name) === null ? col.name : makeVarName(col.name, [], names.length + 1);
    const name = uniqueName(base, names);
    const vals = col.values.map((v) => (v === undefined ? null : v)) as CellValue[];
    const isStr = vals.some((v) => typeof v === 'string');
    const nums = isStr ? [] : (vals as (number | null)[]).map((v) => (typeof v === 'number' && Number.isFinite(v) ? v : null));
    const variable = isStr
      ? defaultVariable(name, { type: 'string', measure: 'nominal', decimals: 0, width: vals.reduce<number>((m, v) => (typeof v === 'string' ? Math.max(m, v.length) : m), 1), label: col.label ?? '' })
      : defaultVariable(name, { type: 'numeric', measure: (col.measure as Measure | undefined) ?? 'scale', decimals: 2, width: 8, label: col.label ?? '' });
    checkCells(cur.rows.length, cur.variables.length + 1);
    const colVals = isStr ? vals.map((v) => (typeof v === 'string' ? v : v === null ? null : String(v))) : nums;
    cur = { ...cur, variables: [...cur.variables, variable], rows: cur.rows.map((r, i) => [...r, colVals[i]]) };
  }
  return cur;
}

// ---------- Düzenleme yardımcıları (Veri / Değişken Görünümü) ----------

/** index'e (0..n) yeni değişken ekler. name verilmezse "degisken1.." üretilir. Mevcut satırlara eksik (null) eklenir. */
export function insertVariable(ds: Dataset, index: number, spec: Partial<Variable> = {}): Dataset {
  const at = Math.max(0, Math.min(ds.variables.length, Math.floor(index)));
  const names = ds.variables.map((v) => v.name);
  let name = spec.name;
  if (name === undefined) {
    let k = ds.variables.length + 1;
    while (names.some((n) => fold(n) === `degisken${k}`)) k++;
    name = `degisken${k}`;
  } else {
    const err = validateVarName(name, names);
    if (err) throw new DataError(err);
  }
  checkCells(ds.rows.length, ds.variables.length + 1);
  const v = defaultVariable(name, spec);
  v.name = name;
  const variables = [...ds.variables.slice(0, at), v, ...ds.variables.slice(at)];
  const rows = ds.rows.map((r) => [...r.slice(0, at), null, ...r.slice(at)] as CellValue[]);
  return { ...ds, variables, rows };
}

export function deleteVariable(ds: Dataset, index: number): Dataset {
  if (!Number.isInteger(index) || index < 0 || index >= ds.variables.length) throw new DataError('Geçersiz değişken sırası.');
  return dropRefs({ ...ds, variables: ds.variables.filter((_, i) => i !== index), rows: ds.rows.map((r) => r.filter((_, i) => i !== index)) }, ds.variables[index].name);
}

/** Değişken özelliklerini günceller (Değişken Görünümü). Ad değişirse doğrulanır; tür değişirse veri dönüştürülür. */
export function updateVariable(ds: Dataset, index: number, patch: Partial<Variable>): Dataset {
  if (!Number.isInteger(index) || index < 0 || index >= ds.variables.length) throw new DataError('Geçersiz değişken sırası.');
  const old = ds.variables[index];
  if (patch.name !== undefined && patch.name !== old.name) {
    const err = validateVarName(patch.name, ds.variables.filter((_, i) => i !== index).map((v) => v.name));
    if (err) throw new DataError(err);
  }
  const nv: Variable = { ...old, ...patch };
  let rows = ds.rows;
  if (patch.type && patch.type !== old.type) {
    rows = ds.rows.map((r) => {
      const c = r.slice();
      const x = c[index];
      if (x === null || x === undefined) c[index] = null;
      else if (patch.type === 'string') c[index] = String(x);
      else { const n = Number(String(x).replace(',', '.')); c[index] = Number.isFinite(n) && String(x).trim() !== '' ? n : null; }
      return c;
    });
    nv.valueLabels = [];
    nv.missing = [];
    if (patch.type === 'string') { nv.measure = 'nominal'; nv.decimals = 0; }
  }
  const variables = ds.variables.slice();
  variables[index] = nv;
  let out: Dataset = renameRefs({ ...ds, variables, rows }, old.name, nv.name);
  // ağırlık değişkeni artık metinse ağırlık kapanır (sayısal olmalı)
  if (out.weightVar === nv.name && nv.type !== 'numeric') { const { weightVar: _w, ...rest } = out; void _w; out = rest; }
  return out;
}

export function insertCase(ds: Dataset, index: number): Dataset {
  const at = Math.max(0, Math.min(ds.rows.length, Math.floor(index)));
  checkCells(ds.rows.length + 1, ds.variables.length);
  const empty: CellValue[] = ds.variables.map(() => null);
  return { ...ds, rows: [...ds.rows.slice(0, at), empty, ...ds.rows.slice(at)] };
}

export function deleteCase(ds: Dataset, index: number): Dataset {
  if (!Number.isInteger(index) || index < 0 || index >= ds.rows.length) throw new DataError('Geçersiz gözlem sırası.');
  return { ...ds, rows: ds.rows.filter((_, i) => i !== index) };
}

/** Hücre değerini ayarlar. Sayısal değişkende metin sayıya çevrilir (virgül/nokta); çevrilemezse hata. '' veya null -> eksik. */
export function setCell(ds: Dataset, row: number, col: number, value: CellValue | undefined): Dataset {
  if (!Number.isInteger(row) || row < 0 || row >= ds.rows.length) throw new DataError('Geçersiz gözlem sırası.');
  if (!Number.isInteger(col) || col < 0 || col >= ds.variables.length) throw new DataError('Geçersiz değişken sırası.');
  const v = ds.variables[col];
  let x: CellValue = value === undefined ? null : value;
  if (typeof x === 'string' && x.trim() === '') x = null;
  if (x !== null) {
    if (v.type === 'numeric') {
      const n = typeof x === 'number' ? x : Number(x.trim().replace(',', '.'));
      if (!Number.isFinite(n)) throw new DataError(`"${v.name}" sayısal bir değişken; "${String(x).slice(0, 30)}" bir sayı değil.`);
      x = n;
    } else x = String(x);
  }
  const rows = ds.rows.slice();
  const r = rows[row].slice();
  r[col] = x;
  rows[row] = r;
  return { ...ds, rows };
}
