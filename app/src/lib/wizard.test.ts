import { describe, expect, it } from 'vitest';
import katalog from '../generated/katalog.json';
import { wizardStep, type WizardAnswers } from './wizard';

const rec = (a: WizardAnswers) => { const s = wizardStep(a); if (!('result' in s)) throw new Error('soru döndü: ' + s.question.text); return s.result; };
describe('Hangi testi seçmeliyim?', () => {
  it('ilk soru amaç', () => { expect('question' in wizardStep({})).toBe(true); });
  it('karşılaştırma ağacı', () => {
    expect(rec({ goal: 'compare', varType: 'scale', groups: 'two', design: 'independent', normal: 'yes' }).analysisId).toBe('ttest_ind');
    expect(rec({ goal: 'compare', varType: 'scale', groups: 'two', design: 'independent', normal: 'no' }).analysisId).toBe('np_two_independent');
    expect(rec({ goal: 'compare', varType: 'scale', groups: 'two', design: 'related', normal: 'yes' }).analysisId).toBe('ttest_paired');
    expect(rec({ goal: 'compare', varType: 'scale', groups: 'many', design: 'independent', normal: 'yes' }).analysisId).toBe('anova_oneway');
    expect(rec({ goal: 'compare', varType: 'scale', groups: 'many', design: 'independent', normal: 'no' }).analysisId).toBe('np_k_independent');
    expect(rec({ goal: 'compare', varType: 'scale', groups: 'many', design: 'related', normal: 'yes' }).analysisId).toBe('anova_rm');
    expect(rec({ goal: 'compare', varType: 'ordinal', groups: 'two', design: 'related' }).analysisId).toBe('np_two_related');
    expect(rec({ goal: 'compare', varType: 'ordinal', groups: 'many', design: 'independent' }).analysisId).toBe('np_k_independent');
    expect(rec({ goal: 'compare', varType: 'scale', groups: 'one', normal: undefined }).analysisId).toBe('ttest_one');
    expect(rec({ goal: 'compare', varType: 'categorical' }).analysisId).toBe('crosstabs');
  });
  it('bilinmiyor: parametrik öner + uyarı', () => {
    const r = rec({ goal: 'compare', varType: 'scale', groups: 'two', design: 'independent', normal: 'unknown' });
    expect(r.analysisId).toBe('ttest_ind'); expect(r.warning).toBeTruthy(); expect(r.alternatives[0].analysisId).toBe('np_two_independent');
  });
  it('normallik sorusu sayısal değilse sorulmaz', () => {
    const s = wizardStep({ goal: 'compare', varType: 'scale', groups: 'two', design: 'independent' });
    expect('question' in s && s.question.key).toBe('normal');
    expect('result' in wizardStep({ goal: 'compare', varType: 'ordinal', groups: 'two', design: 'independent' })).toBe(true);
  });
  it('diğer amaçlar', () => {
    expect(rec({ goal: 'describe', varType: 'scale' }).analysisId).toBe('descriptives');
    expect(rec({ goal: 'describe', varType: 'categorical' }).analysisId).toBe('frequencies');
    expect(rec({ goal: 'relate', relateType: 'scale' }).analysisId).toBe('correlation');
    expect(rec({ goal: 'relate', relateType: 'categorical' }).analysisId).toBe('crosstabs');
    expect(rec({ goal: 'predict', outcome: 'scale' }).analysisId).toBe('linreg');
    expect(rec({ goal: 'predict', outcome: 'binary' }).analysisId).toBe('logreg');
    expect(rec({ goal: 'scale' }).analysisId).toBe('reliability');
  });
  it('tüm öneriler katalogda var', () => {
    const ids = Object.keys((katalog as { analyses: object }).analyses);
    const gs = ['one', 'two', 'many'] as const, ds = ['independent', 'related'] as const, ns = ['yes', 'no', 'unknown'] as const, vs = ['scale', 'ordinal', 'categorical'] as const;
    for (const v of vs) for (const g of gs) for (const d of ds) for (const n of ns) {
      const r = rec({ goal: 'compare', varType: v, groups: g, design: d, normal: n });
      for (const id of [r.analysisId, ...r.alternatives.map((a) => a.analysisId)]) expect(ids).toContain(id);
    }
  });
});
