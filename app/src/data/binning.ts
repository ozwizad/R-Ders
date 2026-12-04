// Görsel Gruplama (SPSS Visual Binning): sayısal değişkeni kesim noktalarıyla sıralı gruplara böler.
// Kesim noktası = grubun ÜST sınırı (dahil): gruplar (-∞, k1], (k1, k2], ..., (kn, ∞). R: cut(x, c(-Inf, k..., Inf), right = TRUE).
import type { Dataset } from '../engine/types.ts';
import { appendColumn, clean, cm, requireNumeric, rNumVec, rStrVec, type OpResult } from './columns.ts';
import { MAX_NAME, uniqueName, validateVarName } from './names.ts';
import { DataError } from './transforms.ts';
import { rString } from '../codegen/rstring.ts';
import { MAX_BINS } from './limits.ts';
export { MAX_BINS };

export type BinMethod = 'width' | 'percentile' | 'manual';

const fmt = (x: number) => (Number.isInteger(x) ? String(x) : String(Number(x.toPrecision(6))));

/** R quantile type 6 (SPSS tanımı; projede tüm yüzdelikler bu). */
export function quantile6(sorted: number[], p: number): number {
  const n = sorted.length;
  if (!n) return NaN;
  const h = (n + 1) * p;
  if (h <= 1) return sorted[0];
  if (h >= n) return sorted[n - 1];
  const lo = Math.floor(h);
  return sorted[lo - 1] + (h - lo) * (sorted[lo] - sorted[lo - 1]);
}

/** Yöntem + grup sayısından kesim noktaları (k grup = k-1 kesim noktası). */
export function suggestCutpoints(values: (number | null)[], method: Exclude<BinMethod, 'manual'>, bins: number): number[] {
  if (!Number.isInteger(bins) || bins < 2 || bins > MAX_BINS) throw new DataError(`Grup sayısı 2 ile ${MAX_BINS} arasında olmalı.`);
  const xs = values.filter((v): v is number => v !== null).sort((a, b) => a - b);
  if (xs.length < 2) throw new DataError('Kesim noktaları için en az iki geçerli değer gerekli.');
  const cuts: number[] = [];
  if (method === 'width') {
    const lo = xs[0], hi = xs[xs.length - 1];
    if (hi === lo) throw new DataError('Değişken sabit; eşit genişlikli gruplama yapılamaz.');
    for (let i = 1; i < bins; i++) cuts.push(Number((lo + ((hi - lo) * i) / bins).toPrecision(10)));
  } else {
    for (let i = 1; i < bins; i++) cuts.push(Number(quantile6(xs, i / bins).toPrecision(10)));
  }
  return [...new Set(cuts)];
}

/** Varsayılan grup etiketleri: ≤ k1 | > k1 ve ≤ k2 | ... | > kn */
export function defaultBinLabels(cuts: number[]): string[] {
  return Array.from({ length: cuts.length + 1 }, (_, i) =>
    i === 0 ? `≤ ${fmt(cuts[0])}` : i === cuts.length ? `> ${fmt(cuts[cuts.length - 1])}` : `> ${fmt(cuts[i - 1])} ve ≤ ${fmt(cuts[i])}`);
}

export interface BinSpec { source: string; target: string; cutpoints: number[]; labels?: string[] }

export function binVariable(ds: Dataset, spec: BinSpec): OpResult & { counts: number[] } {
  const j = requireNumeric(ds, spec.source, 'Görsel gruplama');
  const v = ds.variables[j];
  const cuts = spec.cutpoints;
  if (!cuts.length) throw new DataError('En az bir kesim noktası gerekli.');
  if (cuts.length > MAX_BINS - 1) throw new DataError(`En fazla ${MAX_BINS - 1} kesim noktası tanımlanabilir.`);
  if (cuts.some((c) => !Number.isFinite(c))) throw new DataError('Kesim noktaları sayı olmalı.');
  for (let i = 1; i < cuts.length; i++) if (!(cuts[i] > cuts[i - 1])) throw new DataError('Kesim noktaları kesinlikle artan olmalı (tekrar yok).');
  const labels = spec.labels && spec.labels.length === cuts.length + 1 ? spec.labels.map((l) => l.trim()) : defaultBinLabels(cuts);
  if (labels.some((l) => !l)) throw new DataError('Grup etiketleri boş olamaz.');
  if (new Set(labels).size !== labels.length) throw new DataError('Grup etiketleri birbirinden farklı olmalı.');
  const err = validateVarName([...spec.target].length > MAX_NAME ? '' : spec.target, ds.variables.map((x) => x.name));
  if (err) throw new DataError(`Yeni değişken adı: ${err}`);
  const counts = new Array<number>(cuts.length + 1).fill(0);
  const out = ds.rows.map((r) => {
    const x = clean(v, r[j]) as number | null;
    if (x === null) return null;
    let g = 0;
    while (g < cuts.length && x > cuts[g]) g++;
    counts[g]++;
    return g + 1;
  });
  const name = uniqueName(spec.target, ds.variables.map((x) => x.name));
  const dataset = appendColumn(ds, { name, label: `${v.label || v.name} (gruplanmış)`, measure: 'ordinal', decimals: 0, valueLabels: labels.map((l, i) => ({ value: i + 1, label: l })) }, out);
  const code = [
    `# Görsel gruplama: ${cm(v.name)} değişkeni ${cuts.length + 1} gruba bölünür (kesim noktası = grubun üst sınırı, dahil)`,
    `veri[[${rString(name)}]] <- cut(veri[[${rString(v.name)}]], breaks = c(-Inf, ${rNumVec(cuts).slice(2, -1)}, Inf), right = TRUE,`,
    `                         labels = ${rStrVec(labels)}, ordered_result = TRUE)`,
    `table(veri[[${rString(name)}]], useNA = "ifany")`,
  ].join('\n');
  return { dataset, code, counts, note: `${cuts.length + 1} grup oluşturuldu.` };
}
