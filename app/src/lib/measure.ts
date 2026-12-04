import type { CatalogSlot, Measure, Variable } from '../engine/types';

export const MEASURE_LABEL: Record<Measure, string> = { scale: 'Ölçek', ordinal: 'Sıralı', nominal: 'Nominal' };
export const MEASURE_R: Record<Measure, string> = { scale: 'numeric', ordinal: 'ordered factor', nominal: 'factor' };

export function slotMeasures(s: CatalogSlot): Measure[] | 'any' {
  if (s.measure === 'any') return 'any';
  return Array.isArray(s.measure) ? s.measure : [s.measure];
}

/** SPSS gibi: uyuşmazlık engellenmez, uyarılır. null = uygun. */
export function measureWarning(v: Variable, s: CatalogSlot): string | null {
  const m = slotMeasures(s);
  if (m === 'any') return null;
  if (m.includes(v.measure) && !(v.type === 'string' && m.includes('scale') && !m.includes('nominal'))) return null;
  const want = m.map((x) => MEASURE_LABEL[x]).join(' / ');
  return `"${v.name}" ${MEASURE_LABEL[v.measure].toLowerCase()} ölçekli; bu kutu ${want} bekliyor. Yine de kullanabilirsiniz.`;
}
