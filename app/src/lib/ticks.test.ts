import { describe, expect, it } from 'vitest';
import { niceTicks, tickLabel } from './ticks';

describe('niceTicks', () => {
  it('0-97 aralığı', () => {
    const t = niceTicks(0, 97, 6);
    expect(t.min).toBe(0); expect(t.max).toBe(100); expect(t.step).toBe(20);
    expect(t.ticks).toEqual([0, 20, 40, 60, 80, 100]);
  });
  it('küçük ondalıklar', () => {
    const t = niceTicks(0.012, 0.047, 5);
    expect(t.ticks[0]).toBeLessThanOrEqual(0.012); expect(t.ticks.at(-1)).toBeGreaterThanOrEqual(0.047);
    expect(t.ticks.every((v) => Math.abs(v * 1000 - Math.round(v * 1000)) < 1e-6)).toBe(true);
  });
  it('negatif ve eşit değerler', () => {
    const t = niceTicks(-3.2, 4.1, 5);
    expect(t.min).toBeLessThanOrEqual(-3.2); expect(t.max).toBeGreaterThanOrEqual(4.1); expect(t.ticks).toContain(0);
    const e = niceTicks(5, 5);
    expect(e.min).toBeLessThan(5); expect(e.max).toBeGreaterThan(5);
    expect(niceTicks(NaN, 1).ticks.length).toBeGreaterThan(1);
  });
  it('etiket', () => { expect(tickLabel(20, 20)).toBe('20'); expect(tickLabel(0.25, 0.05)).toBe('0.25'); expect(tickLabel(-0, 1)).toBe('0'); });
});

describe('niceTicks sınırları (denetim O2)', () => {
  it('aşırı/sonsuz aralıklarda sınırlı kalır', async () => {
    const { niceTicks } = await import('./ticks');
    for (const [a, b] of [[0, 1e308], [-1e308, 1e308], [0, Infinity], [NaN, 1], [1, 1 + 1e-300], [0, 1e-300], [5, 5]] as const) {
      const t = niceTicks(a, b, 1e9);
      expect(t.ticks.length).toBeLessThanOrEqual(41);
      expect(t.ticks.every(Number.isFinite)).toBe(true);
    }
  });
});
