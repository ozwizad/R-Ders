/** "Güzel" eksen aralıkları (1-2-5 kuralı). */
export function niceNumber(range: number, round: boolean): number {
  if (!(range > 0) || !Number.isFinite(range)) return 1;
  const exp = Math.floor(Math.log10(range));
  const f = range / Math.pow(10, exp);
  let nf: number;
  if (round) nf = f < 1.5 ? 1 : f < 3 ? 2 : f < 7 ? 5 : 10;
  else nf = f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10;
  return nf * Math.pow(10, exp);
}

export interface NiceScale { min: number; max: number; step: number; ticks: number[] }

export function niceTicks(lo: number, hi: number, count = 5): NiceScale {
  if (!Number.isFinite(lo) || !Number.isFinite(hi)) return { min: 0, max: 1, step: 0.2, ticks: [0, 0.2, 0.4, 0.6, 0.8, 1] };
  if (lo === hi) { const d = Math.abs(lo) || 1; lo -= d / 2; hi += d / 2; }
  if (lo > hi) [lo, hi] = [hi, lo];
  const FALLBACK = { min: 0, max: 1, step: 0.2, ticks: [0, 0.2, 0.4, 0.6, 0.8, 1] };
  count = Number.isFinite(count) ? Math.min(20, Math.max(2, Math.floor(count))) : 5;
  if (!Number.isFinite(hi - lo) || Math.abs(lo) > 1e15 || Math.abs(hi) > 1e15) return FALLBACK;
  const range = niceNumber(hi - lo, false);
  const step = niceNumber(range / Math.max(1, count - 1), true);
  const min = Math.floor(lo / step + 1e-9) * step;
  const max = Math.ceil(hi / step - 1e-9) * step;
  const ticks: number[] = [];
  const decimals = Math.max(0, -Math.floor(Math.log10(step)) + 1);
  if (!Number.isFinite(step) || step <= 0 || !Number.isFinite(min) || !Number.isFinite(max) || (max - min) / step > 200) return FALLBACK;
  for (let i = 0; i <= 40 && min + i * step <= max + step * 1e-6; i++) ticks.push(Number((min + i * step).toFixed(Math.min(decimals, 10))));
  return { min, max, step, ticks };
}

/** Eksen etiketi: gereksiz ondalık yok, Türkçe okunur. */
export function tickLabel(v: number, step: number): string {
  const d = step >= 1 ? 0 : Math.min(6, Math.ceil(-Math.log10(step)));
  const s = v.toFixed(d);
  return s === '-0' ? '0' : s;
}
