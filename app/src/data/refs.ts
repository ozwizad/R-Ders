// Ağırlık / bölme ayarlarının değişken adlarına bağlı kalması: değişken silinince ya da yeniden adlandırılınca ayarlar tutarlı kalır.
// Bağımlılığı yoktur (transforms.ts ve prep.ts bunu içe aktarır).
import type { Dataset } from '../engine/types.ts';

const fold = (s: string) => s.toLocaleLowerCase('tr');

/** Değişken silindi: ağırlık değişkeniyse ağırlık kapanır; bölme listesinden çıkar (boşalırsa bölme kapanır). */
export function dropRefs(ds: Dataset, removed: string): Dataset {
  let out = ds;
  if (out.weightVar !== undefined && fold(out.weightVar) === fold(removed)) { const { weightVar: _w, ...rest } = out; void _w; out = rest; }
  if (out.splitBy) {
    const vars = out.splitBy.vars.filter((v) => fold(v) !== fold(removed));
    if (vars.length !== out.splitBy.vars.length) {
      if (vars.length) out = { ...out, splitBy: { ...out.splitBy, vars } };
      else { const { splitBy: _s, ...rest } = out; void _s; out = rest; }
    }
  }
  return out;
}

/** Değişken yeniden adlandırıldı. */
export function renameRefs(ds: Dataset, from: string, to: string): Dataset {
  if (from === to) return ds;
  let out = ds;
  if (out.weightVar !== undefined && out.weightVar === from) out = { ...out, weightVar: to };
  if (out.splitBy && out.splitBy.vars.includes(from)) out = { ...out, splitBy: { ...out.splitBy, vars: out.splitBy.vars.map((v) => (v === from ? to : v)) } };
  return out;
}

import { MAX_SPLIT_VARS } from './limits.ts';
export { MAX_SPLIT_VARS };

/** Motorun her rders_run çağrısına eklediği seçenekler. Geçersiz/eksik başvurular sessizce atlanır (savunma). */
export function dataPrepOpts(ds: Dataset | null): Record<string, string | string[]> {
  const out: Record<string, string | string[]> = {};
  if (!ds) return out;
  const w = ds.weightVar !== undefined ? ds.variables.find((v) => v.name === ds.weightVar) : undefined;
  if (w && w.type === 'numeric') out['.weight'] = w.name;
  if (ds.splitBy && ds.splitBy.vars.length && ds.splitBy.vars.length <= MAX_SPLIT_VARS && ds.splitBy.vars.every((n) => ds.variables.find((v) => v.name === n))) {
    out['.split'] = ds.splitBy.vars.slice();
    out['.split_mode'] = ds.splitBy.mode;
  }
  return out;
}

