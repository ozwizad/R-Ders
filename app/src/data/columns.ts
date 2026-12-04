// Veri işlemleri için ortak yardımcılar: değer temizleme, sütun ekleme, R kodu parçaları.
import type { CellValue, Dataset, Measure, Variable } from '../engine/types.ts';
import { checkCells } from './limits.ts';
import { defaultVariable } from './names.ts';
import { DataError } from './transforms.ts';
import { commentText, rNumber, rString } from '../codegen/rstring.ts';

export const fold = (s: string) => s.toLocaleLowerCase('tr');
export const collator = new Intl.Collator('tr');

/** Bir işlemin sonucu: yeni veri kümesi + editörde gösterilecek R kodu (veri çerçevesi `veri`). */
export interface OpResult { dataset: Dataset; code: string; note?: string }

export function varIndex(ds: Dataset, name: string): number {
  const i = ds.variables.findIndex((v) => v.name === name);
  if (i < 0) throw new DataError(`"${String(name).slice(0, 64)}" adlı değişken bulunamadı.`);
  return i;
}

export function isUserMissing(v: Variable, x: CellValue | undefined): boolean {
  if (x === null || x === undefined) return true;
  if (typeof x === 'string' && x.trim() === '') return true;
  return v.missing.some((m) => (typeof x === 'number' ? Number(m) === x && String(m).trim() !== '' : String(m).trimEnd() === String(x).trimEnd()));
}

/** Eksik (sistem ya da kullanıcı tanımlı) ise null, değilse değer. */
export function clean(v: Variable, x: CellValue | undefined): number | string | null {
  return isUserMissing(v, x) ? null : (x as number | string);
}

export function requireNumeric(ds: Dataset, name: string, what = 'Bu işlem'): number {
  const i = varIndex(ds, name);
  if (ds.variables[i].type !== 'numeric') throw new DataError(`${what} için "${name}" sayısal olmalı (metin değişken seçilemez).`);
  return i;
}

export function decimalsOf(vals: (number | null)[], cap = 4): number {
  let d = 0;
  for (const v of vals) {
    if (v === null || Number.isInteger(v)) continue;
    const m = /\.(\d+)$/.exec(String(v));
    d = Math.max(d, Math.min(m ? m[1].length : 2, cap));
    if (d >= cap) break;
  }
  return d;
}

/** Adı doğrulanmış sütunu veri kümesinin sonuna ekler. */
export function appendColumn(ds: Dataset, spec: Partial<Variable> & { name: string }, values: CellValue[]): Dataset {
  if (values.length !== ds.rows.length) throw new DataError('Sütun uzunluğu gözlem sayısıyla eşleşmiyor.');
  checkCells(ds.rows.length, ds.variables.length + 1);
  const v = defaultVariable(spec.name, spec);
  return { ...ds, variables: [...ds.variables, v], rows: ds.rows.map((r, i) => [...r, values[i]]) };
}

export function pickColumns(ds: Dataset, names: string[]): { variables: Variable[]; idx: number[] } {
  const idx = names.map((n) => varIndex(ds, n));
  return { variables: idx.map((i) => ds.variables[i]), idx };
}

/** R vektörü: c("a", "b") */
export const rStrVec = (xs: readonly string[]) => `c(${xs.map(rString).join(', ')})`;
export const rNumVec = (xs: readonly number[]) => `c(${xs.map(rNumber).join(', ')})`;
/** Yorum satırına güvenli metin */
export const cm = commentText;
export function measureOr(m: Measure | undefined, d: Measure): Measure { return m ?? d; }
