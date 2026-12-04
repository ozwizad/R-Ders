// runAnalysis girdi doğrulaması (R çağrılmadan ÖNCE, JS'te). Saf fonksiyon: Node ve tarayıcıda çalışır.
import type { AnalysisOptions, Catalog, Dataset } from '../types.ts';

export type ValidatedOpts = Record<string, string | number | boolean | string[]>;
export type Validation = { ok: true; opts: ValidatedOpts } | { ok: false; message: string };

const ID_RE = /^[a-z][a-z0-9_]{0,40}$/;
const MAX_TEXT = 500;

export function validateRun(catalog: Catalog, ds: Dataset | null, id: string, opts: AnalysisOptions): Validation {
  if (typeof id !== 'string' || !ID_RE.test(id) || !Object.prototype.hasOwnProperty.call(catalog.analyses, id)) {
    return { ok: false, message: `Bilinmeyen analiz: "${String(id).slice(0, 40)}".` };
  }
  if (opts === null || typeof opts !== 'object' || Array.isArray(opts)) return { ok: false, message: 'Seçenekler geçersiz.' };
  const a = catalog.analyses[id];
  const known = new Set<string>([...a.slots.map((s) => s.id), ...a.options.map((o) => o.id)]);
  const out: [string, string | number | boolean | string[]][] = [];
  const names = ds ? new Set(ds.variables.map((v) => v.name)) : null;

  for (const k of Object.keys(opts)) {
    if (!known.has(k)) return { ok: false, message: `"${a.title}" için tanınmayan seçenek: "${k.slice(0, 40)}".` };
  }

  for (const s of a.slots) {
    const raw = (opts as Record<string, unknown>)[s.id];
    const list = raw === undefined || raw === null ? [] : Array.isArray(raw) ? raw : [raw];
    if (!list.every((x) => typeof x === 'string')) return { ok: false, message: `"${s.label}" yalnızca değişken adları içermelidir.` };
    const vars = list as string[];
    if (new Set(vars).size !== vars.length && !s.paired) return { ok: false, message: `"${s.label}" kutusunda aynı değişken birden fazla kez var.` };
    if (vars.length < s.min) return { ok: false, message: `"${s.label}" için en az ${s.min} değişken seçin.` };
    if (vars.length > s.max) return { ok: false, message: `"${s.label}" için en fazla ${s.max} değişken seçilebilir.` };
    if (names) for (const v of vars) if (!names.has(v)) return { ok: false, message: `"${v.slice(0, 64)}" adlı değişken veri kümesinde yok.` };
    if (vars.length) out.push([s.id, vars]);
  }

  for (const o of a.options) {
    let v = (opts as Record<string, unknown>)[o.id];
    if (v === undefined || v === null) v = o.default; // katalog varsayılanı
    switch (o.type) {
      case 'bool':
        if (typeof v !== 'boolean') return { ok: false, message: `"${o.label}" açık/kapalı olmalıdır.` };
        out.push([o.id, v]);
        break;
      case 'number': {
        if (typeof v !== 'number' || !Number.isFinite(v)) return { ok: false, message: `"${o.label}" geçerli bir sayı olmalıdır.` };
        if (o.min !== undefined && v < o.min) return { ok: false, message: `"${o.label}" en az ${o.min} olmalıdır.` };
        if (o.max !== undefined && v > o.max) return { ok: false, message: `"${o.label}" en fazla ${o.max} olmalıdır.` };
        out.push([o.id, v]);
        break;
      }
      case 'enum': {
        const ch = (o.choices ?? []).map((c) => c[0]);
        if (typeof v !== 'string' || !ch.includes(v)) return { ok: false, message: `"${o.label}" için geçersiz seçim.` };
        out.push([o.id, v]);
        break;
      }
      case 'multi': {
        const ch = (o.choices ?? []).map((c) => c[0]);
        const arr = Array.isArray(v) ? v : typeof v === 'string' ? [v] : null;
        if (!arr || !arr.every((x) => typeof x === 'string' && ch.includes(x))) return { ok: false, message: `"${o.label}" için geçersiz seçim.` };
        if (arr.length) out.push([o.id, arr as string[]]);
        break;
      }
      case 'text': {
        if (typeof v !== 'string') return { ok: false, message: `"${o.label}" metin olmalıdır.` };
        if (v.length > MAX_TEXT) return { ok: false, message: `"${o.label}" çok uzun.` };
        if (v !== '') out.push([o.id, v]);
        break;
      }
    }
  }
  return { ok: true, opts: Object.fromEntries(out) };
}
