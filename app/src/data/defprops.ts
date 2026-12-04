// Değişken Özelliklerini Tanımla (SPSS DEFINE VARIABLE PROPERTIES): veride geçen değerleri ve sayılarını tarar; etiket, ölçü, eksik değer düzenlenir.
import type { Dataset, Measure, ValueLabel } from '../engine/types.ts';
import { cm, collator, rNumVec, rStrVec, varIndex, type OpResult } from './columns.ts';
import { DataError, updateVariable } from './transforms.ts';
import { rString } from '../codegen/rstring.ts';
import { MAX_SCAN_VALUES, MAX_DEF_VARS, MAX_LABEL } from './limits.ts';
export { MAX_SCAN_VALUES, MAX_DEF_VARS, MAX_LABEL };


export interface ScannedValue { value: number | string; count: number; label: string; missing: boolean }
export interface ScanResult { name: string; values: ScannedValue[]; truncated: boolean; systemMissing: number; n: number }

/** Veride geçen değerler ve sayıları (en çok MAX_SCAN_VALUES farklı değer). Kullanıcı tanımlı eksik kodlar işaretlenir. */
export function scanValues(ds: Dataset, name: string): ScanResult {
  const j = varIndex(ds, name);
  const v = ds.variables[j];
  const map = new Map<string, { value: number | string; count: number }>();
  let sysMissing = 0;
  for (const r of ds.rows) {
    const x = r[j];
    if (x === null || x === undefined || (typeof x === 'string' && x.trim() === '')) { sysMissing++; continue; }
    const key = typeof x === 'number' ? `n${x}` : `s${x.trimEnd()}`;
    const e = map.get(key);
    if (e) e.count++; else if (map.size < MAX_SCAN_VALUES + 1) map.set(key, { value: typeof x === 'number' ? x : x.trimEnd(), count: 1 });
  }
  const all = [...map.values()].sort((a, b) => (typeof a.value === 'number' && typeof b.value === 'number' ? a.value - b.value : collator.compare(String(a.value), String(b.value))));
  const truncated = all.length > MAX_SCAN_VALUES;
  const values = all.slice(0, MAX_SCAN_VALUES).map((e) => ({
    value: e.value, count: e.count,
    label: v.valueLabels.find((l) => (typeof e.value === 'number' ? Number(l.value) === e.value : String(l.value).trimEnd() === e.value))?.label ?? '',
    missing: v.missing.some((m) => (typeof e.value === 'number' ? Number(m) === e.value : String(m).trimEnd() === e.value)),
  }));
  return { name, values, truncated, systemMissing: sysMissing, n: ds.rows.length };
}

export interface VarDef {
  name: string;
  label?: string;
  measure?: Measure;
  valueLabels: ValueLabel[];
  missing: (number | string)[];
}

/** Tüm tanımları TEK adımda uygular (tek geri al). */
export function applyDefinitions(ds: Dataset, defs: VarDef[]): OpResult {
  if (!defs.length) throw new DataError('Tanımlanacak değişken yok.');
  if (defs.length > MAX_DEF_VARS) throw new DataError(`En fazla ${MAX_DEF_VARS} değişken birlikte tanımlanabilir.`);
  let cur = ds;
  const code: string[] = ['# Değişken özellikleri: değer etiketleri, ölçü ve eksik değerler'];
  for (const d of defs) {
    const j = varIndex(cur, d.name);
    const v = cur.variables[j];
    if ((d.label ?? '').length > MAX_LABEL) throw new DataError('Değişken etiketi çok uzun.');
    const seen = new Set<string>();
    const vl: ValueLabel[] = [];
    for (const l of d.valueLabels) {
      const lab = l.label.trim();
      if (!lab) continue; // boş etiket = etiket yok
      if (lab.length > MAX_LABEL) throw new DataError('Değer etiketi çok uzun.');
      if (v.type === 'numeric' && (typeof l.value !== 'number' || !Number.isFinite(l.value))) throw new DataError(`"${d.name}" sayısal; etiketli değer sayı olmalı.`);
      const key = String(l.value);
      if (seen.has(key)) throw new DataError(`"${d.name}" için aynı değer iki kez etiketlenmiş: ${key}.`);
      seen.add(key);
      vl.push({ value: l.value, label: lab });
    }
    if (d.missing.length > 100) throw new DataError('En fazla 100 eksik değer tanımlanabilir.');
    for (const m of d.missing) if (v.type === 'numeric' ? typeof m !== 'number' || !Number.isFinite(m) : typeof m !== 'string') throw new DataError(`"${d.name}" için eksik değer türü uyumsuz.`);
    cur = updateVariable(cur, j, { label: d.label ?? v.label, measure: v.type === 'string' ? 'nominal' : d.measure ?? v.measure, valueLabels: vl, missing: d.missing.slice() });
    const col = `veri[[${rString(d.name)}]]`;
    if (d.missing.length) code.push(`${col}[${col} %in% ${v.type === 'numeric' ? rNumVec(d.missing as number[]) : rStrVec(d.missing as string[])}] <- NA   # eksik değerler: ${d.missing.map((m) => cm(String(m))).join(', ')}`);
    if (vl.length) code.push(`${col} <- factor(${col}, levels = ${v.type === 'numeric' ? rNumVec(vl.map((l) => l.value as number)) : rStrVec(vl.map((l) => String(l.value)))}, labels = ${rStrVec(vl.map((l) => l.label))})   # değer etiketleri`);
  }
  if (code.length === 1) code.push('# (kod gerektiren bir tanım yok: etiket/ölçü değişiklikleri yalnızca R-Ders\'te tutulur)');
  return { dataset: cur, code: code.join('\n'), note: `${defs.length} değişkenin özellikleri güncellendi.` };
}
