import { describe, expect, it } from 'vitest';
import type { Dataset } from '../src/engine/types.ts';
import { datasetToCsv, neutralizeFormula } from '../src/data/exporters.ts';
import { csvSafe } from '../src/lib/apa.ts';

const v = (name: string, type: 'string' | 'numeric') => ({ name, type, label: '', valueLabels: [], missing: [], measure: type === 'string' ? 'nominal' : 'scale', decimals: 2, width: 8, role: 'input' } as Dataset['variables'][number]);

describe('CSV formül enjeksiyonu', () => {
  it('metin hücreler: = + - @ sekme CR ile başlayanlara tek tırnak konur', () => {
    for (const s of ['=1+1', '+SUM(A1)', '-2+3', '@A1', '\tX', '\rX']) expect(neutralizeFormula(s)).toBe(`'${s}`);
    for (const s of ['Ali', 'a=b', '', "'=x"]) expect(neutralizeFormula(s)).toBe(s);
  });
  it('veri CSV: metin hücre tırnaklanır, sayısal negatif dokunulmaz', () => {
    const ds: Dataset = { name: 'x', variables: [v('t', 'string'), v('n', 'numeric')], rows: [['=HYPERLINK("http://k")', -5], ['-cmd', -0.25], ['Ali', 3]] };
    const out = datasetToCsv(ds);
    expect(out).toContain(`"'=HYPERLINK(""http://k"")",-5`);
    expect(out).toContain("'-cmd,-0.25");
    expect(out).toContain('Ali,3');
  });
  it('değer etiketleri de korunur', () => {
    const ds: Dataset = { name: 'x', variables: [{ ...v('g', 'numeric'), valueLabels: [{ value: 1, label: '=EVET' }] }], rows: [[1]] };
    expect(datasetToCsv(ds, { labels: true })).toContain("'=EVET");
  });
  it('tablo CSV: biçimlenmiş negatif sayılar korunur, formül benzeri metin etkisizleştirilir', () => {
    expect(csvSafe('-0.45')).toBe('-0.45');
    expect(csvSafe('-.45')).toBe('-.45');
    expect(csvSafe('=A1')).toBe("'=A1");
    expect(csvSafe('-cmd|x')).toBe("'-cmd|x");
    expect(csvSafe('−0.4')).toBe('−0.4');
    expect(csvSafe('-1e-5')).toBe('-1e-5');
    expect(csvSafe('+3.')).toBe('+3.');
    for (const bad of ["-1+cmd|' /C calc'!A0", '+1+HYPERLINK("http://k")', '-1;=1', '-', '+', '-.', '=1', '@x', '\tx', '\rx', '-1 2']) expect(csvSafe(bad)).toBe(`'${bad}`);
  });
});
