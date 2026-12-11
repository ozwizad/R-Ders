import { describe, expect, it } from 'vitest';
import katalog from '../../../shared/katalog.json';
import type { Catalog } from '../engine/types';
import { buildEntries, searchAnalyses } from './search';

const entries = buildEntries(katalog as unknown as Catalog);
describe('analiz arama', () => {
  it('tüm analizler dizinlenir', () => { expect(entries.length).toBe(Object.keys((katalog as unknown as Catalog).analyses).length); });
  it('"anova" ANOVA analizlerini bulur', () => { const r = searchAnalyses(entries, 'anova'); expect(r.length).toBeGreaterThan(1); expect(r[0].title.toLowerCase()).toContain('anova'); });
  it('Türkçe harfler duyarsız: "iliskili" ≈ "ilişkili"', () => { expect(searchAnalyses(entries, 'iliskili').length).toBe(searchAnalyses(entries, 'ilişkili').length); });
  it('"wilcoxon" en az bir sonuç verir', () => { expect(searchAnalyses(entries, 'wilcoxon').length).toBeGreaterThan(0); });
  it('boş sorgu sonuç vermez; olmayan sözcük sonuç vermez', () => { expect(searchAnalyses(entries, '  ')).toEqual([]); expect(searchAnalyses(entries, 'zzzqqq')).toEqual([]); });
  it('sonuç sayısı sınırlıdır', () => { expect(searchAnalyses(entries, 'test', 5).length).toBeLessThanOrEqual(5); });
});
