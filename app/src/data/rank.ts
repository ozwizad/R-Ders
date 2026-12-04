// Olguları Sırala (SPSS RANK): sıra sayılarını yeni değişken `R<ad>` olarak ekler. R'daki rank() ile aynı.
import type { Dataset } from '../engine/types.ts';
import { appendColumn, clean, cm, decimalsOf, rStrVec, requireNumeric, varIndex, type OpResult } from './columns.ts';
import { MAX_NAME, uniqueName, validateVarName } from './names.ts';
import { DataError } from './transforms.ts';
import { rString } from '../codegen/rstring.ts';
import { MAX_RANK_VARS } from './limits.ts';
export { MAX_RANK_VARS };

export type TieMethod = 'mean' | 'low' | 'high' | 'dense';
export interface RankSpec {
  vars: string[];
  /** gruplara göre (by) değişkenleri; boşsa tüm veri tek grup */
  by?: string[];
  ties?: TieMethod;
  order?: 'asc' | 'desc';
  /** yeni değişken ön eki (varsayılan "R") */
  prefix?: string;
}

const TIE_TR: Record<TieMethod, string> = { mean: 'ortalama', low: 'en küçük', high: 'en büyük', dense: 'sıralı (dense)' };
const R_TIES: Record<TieMethod, string> = { mean: 'average', low: 'min', high: 'max', dense: '' };

/** Tek grup için sıra sayıları (eksikler null). */
export function rankValues(x: (number | null)[], ties: TieMethod, order: 'asc' | 'desc'): (number | null)[] {
  const idx: number[] = [];
  x.forEach((v, i) => { if (v !== null) idx.push(i); });
  const sign = order === 'desc' ? -1 : 1;
  idx.sort((a, b) => sign * (x[a]! - x[b]!) || a - b);
  const out: (number | null)[] = new Array(x.length).fill(null);
  let dense = 0;
  for (let s = 0; s < idx.length; ) {
    let e = s;
    while (e + 1 < idx.length && x[idx[e + 1]] === x[idx[s]]) e++;
    dense++;
    const r = ties === 'mean' ? (s + e + 2) / 2 : ties === 'low' ? s + 1 : ties === 'high' ? e + 1 : dense;
    for (let k = s; k <= e; k++) out[idx[k]] = r;
    s = e + 1;
  }
  return out;
}

export function rankCases(ds: Dataset, spec: RankSpec): OpResult {
  const vars = spec.vars ?? [];
  if (!vars.length) throw new DataError('Sıralanacak en az bir değişken seçin.');
  if (vars.length > MAX_RANK_VARS) throw new DataError(`En fazla ${MAX_RANK_VARS} değişken sıralanabilir.`);
  if (new Set(vars).size !== vars.length) throw new DataError('Aynı değişken birden fazla kez seçilmiş.');
  const by = spec.by ?? [];
  if (by.length > 5) throw new DataError('En fazla 5 "gruplara göre" değişkeni seçilebilir.');
  if (by.some((b) => vars.includes(b))) throw new DataError('Bir değişken hem sıralanan hem de "gruplara göre" olamaz.');
  const ties = spec.ties ?? 'mean';
  const order = spec.order ?? 'asc';
  const prefix = spec.prefix ?? 'R';
  const byIdx = by.map((b) => varIndex(ds, b));
  const keys: (string | null)[] = ds.rows.map((r) => {
    if (!byIdx.length) return '';
    const parts: string[] = [];
    for (const j of byIdx) {
      const c = clean(ds.variables[j], r[j]);
      if (c === null) return null; // eksik grup değeri: sıra sayısı eksik
      parts.push(typeof c === 'number' ? `n${c}` : `s${c.trimEnd()}`);
    }
    return JSON.stringify(parts);
  });
  const groups = new Map<string, number[]>();
  keys.forEach((k, i) => { if (k !== null) { const g = groups.get(k); if (g) g.push(i); else groups.set(k, [i]); } });

  let cur = ds;
  const code: string[] = [
    `# Olguları sırala: ${vars.map(cm).join(', ')} — bağ yöntemi: ${TIE_TR[ties]}; ${order === 'asc' ? 'artan' : 'azalan'}${by.length ? `; gruplara göre: ${by.map(cm).join(', ')}` : ''}`,
  ];
  if (ties === 'dense') code.push('sirala_dense <- function(z, azalan = FALSE) { r <- match(z, sort(unique(z), decreasing = azalan)); r[is.na(z)] <- NA; as.numeric(r) }');
  const names = cur.variables.map((v) => v.name);
  for (const name of vars) {
    const i = requireNumeric(ds, name, 'Sıralama');
    const v = ds.variables[i];
    const vals = ds.rows.map((r) => clean(v, r[i]) as number | null);
    const out: (number | null)[] = new Array(ds.rows.length).fill(null);
    for (const idxs of groups.values()) {
      const rk = rankValues(idxs.map((k) => vals[k]), ties, order);
      idxs.forEach((k, t) => { out[k] = rk[t]; });
    }
    const wanted = `${prefix}${name}`;
    const err = validateVarName(wanted.length > MAX_NAME ? wanted.slice(0, MAX_NAME) : wanted);
    if (err && !/zaten var/.test(err)) throw new DataError(`Yeni değişken adı geçersiz (${wanted.slice(0, 40)}): ${err}`);
    const nm = uniqueName([...wanted].slice(0, MAX_NAME).join(''), names);
    names.push(nm);
    cur = appendColumn(cur, { name: nm, label: `${v.label || v.name} — sıra sayısı`, measure: 'scale', decimals: ties === 'mean' ? decimalsOf(out, 1) : 0 }, out);
    const col = `veri[[${rString(name)}]]`;
    const fn = ties === 'dense'
      ? `function(z) sirala_dense(z, ${order === 'desc' ? 'TRUE' : 'FALSE'})`
      : `function(z) rank(${order === 'desc' ? '-z' : 'z'}, ties.method = ${rString(R_TIES[ties])}, na.last = "keep")`;
    if (by.length) {
      code.push(`veri[[${rString(nm)}]] <- ave(${col}, ${by.map((b) => `veri[[${rString(b)}]]`).join(', ')}, FUN = ${fn})`);
      code.push(`veri[[${rString(nm)}]][!complete.cases(veri[${rStrVec(by)}])] <- NA   # eksik grup değeri: sıra sayısı eksik`);
    } else code.push(`veri[[${rString(nm)}]] <- (${fn})(${col})`);
  }
  return { dataset: cur, code: code.join('\n'), note: `${vars.length} sıra değişkeni eklendi.` };
}
