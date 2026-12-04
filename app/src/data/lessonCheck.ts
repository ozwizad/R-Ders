// Alıştırma modu: öğrencinin son çıktısındaki tablo hücresi ile hocanın kontrol değerinin karşılaştırılması.
// Saf işlevler (arayüzden bağımsız, vitest ile test edilir). Hiçbir şey çalıştırılmaz.
import type { Cell, LessonCheck, LessonItem, OutputItem, TableBlock, TableRow } from '../engine/types.ts';

export const DEFAULT_TOL = 0.01;
const EPS = 1e-9;

export type CheckState = 'pending' | 'nocell' | 'ok' | 'wrong';
export interface CheckResult { state: CheckState; actual?: number }

/** Türkçe harf/büyük-küçük duyarsız karşılaştırma. */
export const fold = (s: string): string => s.toLocaleLowerCase('tr').replace(/ç/g, 'c').replace(/ğ/g, 'g').replace(/ı/g, 'i').replace(/ö/g, 'o').replace(/ş/g, 's').replace(/ü/g, 'u').trim();

const NUM_RE = /^[-+]?(\d+\.?\d*|\.\d+)(e[-+]?\d+)?$/i;

/** "0,034", "0.034", " 12 " -> sayı; geçersizse null. Binlik ayracı ve birim kabul edilmez. */
export function parseNumber(s: string): number | null {
  const t = s.trim().replace(/\s+/g, '').replace(',', '.');
  if (!t || !NUM_RE.test(t)) return null;
  const n = Number(t);
  return Number.isFinite(n) ? n : null;
}

export function withinTol(actual: number, expected: number, tol = DEFAULT_TOL): boolean {
  return Number.isFinite(actual) && Math.abs(actual - expected) <= Math.max(0, tol) + EPS;
}

/** Öğrencinin elle yazdığı cevap: boş = null (henüz denenmedi), sayı değilse 'invalid'. */
export function checkAnswer(answer: string, expected: number, tol = DEFAULT_TOL): 'empty' | 'invalid' | 'ok' | 'wrong' {
  if (!answer.trim()) return 'empty';
  const n = parseNumber(answer);
  if (n === null) return 'invalid';
  return withinTol(n, expected, tol) ? 'ok' : 'wrong';
}

/** "Kontrol" tablosundaki metin değer sayıysa (ör. "18,67") ondalık sayısından türetilmiş tolerans ile döner. */
export function expectedNumber(value: string): { value: number; tol: number } | null {
  const t = value.trim().replace(',', '.');
  const n = parseNumber(t);
  if (n === null) return null;
  const dec = /\.(\d+)/.exec(t)?.[1].replace(/e.*$/i, '').length ?? 0;
  return { value: n, tol: dec === 0 ? 1e-6 : 0.5 * 10 ** -dec };
}

export function cellNumber(c: Cell | boolean | undefined): number | null {
  if (typeof c === 'number') return Number.isFinite(c) ? c : null;
  if (typeof c === 'string') return parseNumber(c);
  if (c && typeof c === 'object' && !Array.isArray(c) && 'v' in c) return typeof c.v === 'number' && Number.isFinite(c.v) ? c.v : null;
  return null;
}

/** Bir satırı tanımlayan metinler: _group ve metin hücreleri. */
export function rowLabels(t: TableBlock, r: TableRow): string[] {
  const out: string[] = [];
  if (typeof r._group === 'string' && r._group) out.push(r._group);
  for (const c of t.columns) {
    const v = r[c.key];
    if (c.type === 'text' && typeof v === 'string' && v) out.push(v);
  }
  return out;
}

function findRow(t: TableBlock, name: string | undefined): TableRow | undefined {
  if (!t.rows.length) return undefined;
  if (name === undefined || !name.trim()) return t.rows[0];
  const f = fold(name);
  return t.rows.find((r) => rowLabels(t, r).some((l) => fold(l) === f)) ?? t.rows.find((r) => rowLabels(t, r).some((l) => fold(l).includes(f)));
}

function tableMatches(t: TableBlock, name: string | undefined): boolean {
  if (name === undefined || !name.trim()) return true;
  const f = fold(name);
  return fold(t.id) === f || fold(t.title).includes(f);
}

/** Bu kontrol için eşleşen son (gizli olmayan, hatasız) çıktı. */
export function latestOutputFor(outputs: OutputItem[], analysis: string): OutputItem | undefined {
  for (let i = outputs.length - 1; i >= 0; i--) {
    const o = outputs[i];
    if (o.analysisId === analysis && !o.hidden && !o.result.error) return o;
  }
  return undefined;
}

/** Çıktıdaki hücre değeri; çıktı yoksa 'pending', hücre okunamazsa 'nocell'. */
export function readCheckCell(check: LessonCheck, outputs: OutputItem[]): { state: 'pending' | 'nocell' } | { state: 'found'; actual: number } {
  const out = latestOutputFor(outputs, check.analysis);
  if (!out) return { state: 'pending' };
  const f = fold(check.column);
  for (const b of out.result.blocks) {
    if (b.type !== 'table' || !tableMatches(b, check.table)) continue;
    const col = b.columns.find((c) => c.key === check.column) ?? b.columns.find((c) => fold(c.label) === f);
    if (!col) continue;
    const row = findRow(b, check.row);
    if (!row) continue;
    const n = cellNumber(row[col.key] as Cell | undefined);
    if (n !== null) return { state: 'found', actual: n };
  }
  return { state: 'nocell' };
}

export function evaluateCheck(check: LessonCheck, outputs: OutputItem[]): CheckResult {
  const r = readCheckCell(check, outputs);
  if (r.state !== 'found') return { state: r.state };
  return { state: withinTol(r.actual, check.value, check.tol) ? 'ok' : 'wrong', actual: r.actual };
}

/** Bir soruyu "yapıldı" sayan analizler: adım düğmeleri + kontroller. */
export function itemAnalyses(item: LessonItem): Set<string> {
  const s = new Set<string>();
  for (const st of item.steps) if (st.action) s.add(st.action.analysis);
  for (const c of item.check ?? []) s.add(c.analysis);
  return s;
}

/** Hoca düzenleyicisi: hücreden kontrol üretir. Tolerans = gösterilen basamağın yarısı (öğrenci yuvarlanmış değeri okur). */
export function checkFromCell(analysis: string, t: TableBlock, ri: number, colKey: string): LessonCheck | null {
  const row = t.rows[ri];
  const col = t.columns.find((c) => c.key === colKey);
  if (!row || !col) return null;
  const value = cellNumber(row[colKey] as Cell | undefined);
  if (value === null) return null;
  // Satırı tekil tanımlayan ilk metin (yoksa ilk metin; yoksa satır belirtilmez = ilk satır)
  const labels = rowLabels(t, row);
  const unique = labels.find((l) => t.rows.filter((r2) => rowLabels(t, r2).some((x) => fold(x) === fold(l))).length === 1);
  const rowName = unique ?? labels[0];
  const digits = col.type === 'integer' ? 0 : Math.min(6, Math.max(0, col.digits ?? (col.type === 'pvalue' ? 3 : 2)));
  const tol = digits === 0 ? 0 : 0.5 * 10 ** -digits;
  const ck: LessonCheck = {
    analysis, column: col.label || col.key, value: Number(value.toPrecision(10)), tol: Number(tol.toPrecision(6)),
    label: [rowName, col.label || col.key].filter(Boolean).join(' · ').slice(0, 300),
  };
  if (t.title) ck.table = t.id;
  if (rowName && t.rows.length > 1) ck.row = rowName;
  return ck;
}
