import { describe, expect, it } from 'vitest';
import type { Block } from '../engine/types';
import katalog from '../../../shared/katalog.json';
import { P_CARD_ANALYSES, summarizeP } from './resultSummary';

const apa = (text: string): Block[] => [{ type: 'text', style: 'apa', text }];
describe('p özeti', () => {
  it('p = .093 → reddedilemez', () => { const s = summarizeP(apa('Wilcoxon işaretli sıralar testi, Z = 1.680, p = .093.'))!; expect(s.pText).toBe('p = .093'); expect(s.reject).toBe(false); });
  it('p < .001 → reddedilir', () => { const s = summarizeP(apa('t(98) = 3.65, p < .001, d = 0.73.'))!; expect(s.pText).toBe('p < .001'); expect(s.reject).toBe(true); });
  it('α özelleştirilebilir', () => { expect(summarizeP(apa('F(2, 27) = 3.9, p = .032.'), 0.01)!.reject).toBe(false); expect(summarizeP(apa('F(2, 27) = 3.9, p = .032.'), 0.05)!.reject).toBe(true); });
  it('birden çok p varsa özet yok', () => { expect(summarizeP(apa('A etkisi p = .01; B etkisi p = .30.'))).toBeNull(); });
  it('apa metni yoksa özet yok', () => { expect(summarizeP([{ type: 'text', style: 'note', text: 'p = .01' }])).toBeNull(); expect(summarizeP([])).toBeNull(); });
  it('p içermeyen cümle: özet yok', () => { expect(summarizeP(apa('M = 3.2, SS = 1.1.'))).toBeNull(); });
  it('kart listesindeki her analiz katalogda var; normallik/uygunluk testleri listede yok', () => {
    const ids = Object.keys((katalog as { analyses: Record<string, unknown> }).analyses);
    for (const id of P_CARD_ANALYSES) expect(ids, id).toContain(id);
    for (const id of ['explore', 'factor', 'ts_arima', 'ts_acf', 'descriptives', 'frequencies']) expect(P_CARD_ANALYSES.has(id), id).toBe(false);
  });
});
