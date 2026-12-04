// SPSS değişken adı kuralları (Türkçe harfler serbest).
import type { Variable } from '../engine/types.ts';
import { trimEndDotUnderscore } from './strutil.ts';

export const MAX_NAME = 64;
const RESERVED = new Set(['ALL', 'AND', 'BY', 'EQ', 'GE', 'GT', 'LE', 'LT', 'NE', 'NOT', 'OR', 'TO', 'WITH']);
const NAME_RE = /^\p{L}[\p{L}\p{N}._]*$/u;

const fold = (s: string) => s.toLocaleLowerCase('tr');

/** Büyük/küçük harf duyarsız ad kümesi: kontrol ve ekleme O(1). Döngülerde artımlı kullanın (O6). */
export class NameSet {
  private readonly s = new Set<string>();
  /** uniqueName için: taban ad -> denenecek sonraki sonek (aynı adlı çok sütunda O(n²) olmasın). */
  readonly hint = new Map<string, number>();
  constructor(init: Iterable<string> = []) { for (const n of init) this.s.add(fold(n)); }
  has(name: string): boolean { return this.s.has(fold(name)); }
  add(name: string): this { this.s.add(fold(name)); return this; }
}
export type ExistingNames = readonly string[] | NameSet;
const asSet = (e: ExistingNames): NameSet => (e instanceof NameSet ? e : new NameSet(e));

/** Ad geçerliyse null, değilse Türkçe hata iletisi. `existing`: mevcut ad listesi (büyük/küçük harf duyarsız). */
export function validateVarName(name: string, existing: ExistingNames = []): string | null {
  if (typeof name !== 'string' || name.length === 0) return 'Değişken adı boş olamaz.';
  if ([...name].length > MAX_NAME) return `Değişken adı en fazla ${MAX_NAME} karakter olabilir.`;
  if (/\s/u.test(name)) return 'Değişken adında boşluk olamaz (alt çizgi _ kullanın).';
  if (!/^\p{L}/u.test(name)) return 'Değişken adı bir harfle başlamalıdır.';
  if (!NAME_RE.test(name)) return 'Değişken adı yalnızca harf, rakam, nokta (.) ve alt çizgi (_) içerebilir.';
  if (/[._]$/.test(name)) return 'Değişken adı nokta (.) veya alt çizgi (_) ile bitemez.';
  if (RESERVED.has(name.toUpperCase())) return `"${name}" SPSS'te ayrılmış bir sözcüktür; başka bir ad seçin.`;
  if (asSet(existing).has(name)) return `"${name}" adlı bir değişken zaten var.`;
  return null;
}

/** Herhangi bir başlıktan geçerli ve benzersiz ad üretir. */
export function makeVarName(header: string, existing: ExistingNames = [], fallbackIndex = 1): string {
  // ReDoS/bellek: başlık en fazla 1000 karakter işlenir (yalnızca ilk 64'ü kalır zaten).
  let s = String(header ?? '').slice(0, 1000).normalize('NFC').trim();
  s = s.replace(/[\s\-/\\]+/gu, '_').replace(/[^\p{L}\p{N}._]/gu, '');
  s = s.replace(/^[^\p{L}]+/u, (m) => (m.length && /\p{N}/u.test(m) ? 'v' + m.replace(/[^\p{N}]/gu, '') : ''));
  s = trimEndDotUnderscore(s.replace(/_{2,}/g, '_'));
  if (!s || !/^\p{L}/u.test(s)) s = `degisken${fallbackIndex}`;
  s = trimEndDotUnderscore([...s].slice(0, MAX_NAME).join(''));
  if (RESERVED.has(s.toUpperCase())) s += '_1';
  return uniqueName(s, existing);
}

/** `base` mevcutsa base_2, base_3 ... ekler (≤ 64 karakter). */
export function uniqueName(base: string, existing: ExistingNames): string {
  const low = asSet(existing);
  if (!low.has(base)) return base;
  const hk = fold(base);
  for (let k = low.hint.get(hk) ?? 2; ; k++) {
    const suffix = `_${k}`;
    const cand = [...base].slice(0, MAX_NAME - suffix.length).join('') + suffix;
    if (!low.has(cand)) { low.hint.set(hk, k + 1); return cand; }
  }
}

export function defaultVariable(name: string, over: Partial<Variable> = {}): Variable {
  return { name, type: 'numeric', label: '', valueLabels: [], missing: [], measure: 'scale', decimals: 2, width: 8, role: 'input', ...over };
}
