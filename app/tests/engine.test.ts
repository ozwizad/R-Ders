import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import type { Catalog, Dataset } from '../src/engine/types.ts';
import { prepareTransfer, cleanOpts } from '../src/engine/webr/transfer.ts';
import { validateRun } from '../src/engine/webr/validate.ts';
import { parseContractJson } from '../src/engine/webr/core.ts';
import { defaultVariable } from '../src/data/names.ts';

const catalog = JSON.parse(readFileSync(new URL('../../shared/katalog.json', import.meta.url), 'utf8')) as Catalog;

describe('veri aktarımı (prepareTransfer)', () => {
  const ds: Dataset = {
    name: 't',
    variables: [
      defaultVariable('puan', { measure: 'scale', missing: [99] }),
      defaultVariable('cins', { measure: 'nominal', valueLabels: [{ value: 1, label: 'Erkek' }, { value: 2, label: 'Kadın' }] }),
      defaultVariable('mem', { measure: 'ordinal', missing: [9] }),
      defaultVariable('sehir', { type: 'string', measure: 'nominal', missing: ['yok'] }),
    ],
    rows: [[10, 2, 3, 'B'], [99, 1, 9, 'A'], [null, 2, 1, 'yok'], [5.5, null, 2, 'a"); system("x']],
  };
  it('ölçeğe göre tür, eksik kodlar NA, düzeyler değere göre sıralı', () => {
    const p = prepareTransfer(ds);
    expect(p.nrow).toBe(4);
    const [puan, cins, mem, sehir] = p.columns;
    expect(puan).toMatchObject({ kind: 'numeric', values: [10, null, null, 5.5] });
    expect(cins).toMatchObject({ kind: 'factor', levels: ['Erkek', 'Kadın'], values: [2, 1, 2, null] });
    expect(mem).toMatchObject({ kind: 'ordered', levels: ['1', '2', '3'], values: [3, null, 1, 2] });
    expect(sehir.kind).toBe('factor');
    expect(sehir.levels).toEqual(['A', 'B', 'a"); system("x'].sort((a, b) => a.localeCompare(b, 'tr')));
    expect(sehir.values[2]).toBeNull();
  });
  it('yinelenen etiketler benzersizleştirilir', () => {
    const d: Dataset = { name: 'x', variables: [defaultVariable('a', { measure: 'nominal', valueLabels: [{ value: 1, label: 'Aynı' }, { value: 2, label: 'Aynı' }] })], rows: [[1], [2]] };
    const lv = prepareTransfer(d).columns[0].levels;
    expect(new Set(lv).size).toBe(2);
  });
  it('NaN/Infinity eksik olur', () => {
    const d: Dataset = { name: 'x', variables: [defaultVariable('a')], rows: [[NaN], [Infinity], [1]] };
    expect(prepareTransfer(d).columns[0].values).toEqual([null, null, 1]);
  });
});

describe('runAnalysis doğrulaması', () => {
  const ds: Dataset = { name: 't', variables: [defaultVariable('a'), defaultVariable('b'), defaultVariable('g', { type: 'string', measure: 'nominal' })], rows: [] };
  it('geçerli çağrı: varsayılanlar doldurulur', () => {
    const v = validateRun(catalog, ds, 'descriptives', { vars: ['a', 'b'] });
    expect(v.ok).toBe(true);
    if (v.ok) { expect(v.opts.vars).toEqual(['a', 'b']); expect(v.opts.stats).toEqual(['n', 'mean', 'sd', 'min', 'max']); }
  });
  const bad: [string, string, any][] = [
    ['bilinmeyen analiz', 'nope', {}],
    ['kod enjeksiyonu id', 'x"); system("y', {}],
    ['prototype id', '__proto__', {}],
    ['constructor id', 'constructor', {}],
    ['değişken yok', 'descriptives', { vars: ['zzz'] }],
    ['slot boş (min 1)', 'descriptives', { vars: [] }],
    ['slot fazla', 'explore', { dv: ['a'], factor: ['g', 'a'] }],
    ['slot tür', 'descriptives', { vars: [1] }],
    ['bilinmeyen seçenek', 'descriptives', { vars: ['a'], evil: 1 }],
    ['enum dışı', 'frequencies', { vars: ['a'], chart: 'hack' }],
    ['multi dışı', 'descriptives', { vars: ['a'], stats: ['sd', 'x'] }],
    ['sayı aralığı', 'explore', { dv: ['a'], conf: 5 }],
    ['sayı NaN', 'explore', { dv: ['a'], conf: NaN }],
    ['bool türü', 'descriptives', { vars: ['a'], save_z: 'evet' }],
    ['opts dizi', 'descriptives', [] ],
  ];
  for (const [n, id, o] of bad) it(`reddeder: ${n}`, () => expect(validateRun(catalog, ds, id, o).ok).toBe(false));
  it('cleanOpts boş dizi ve NaN atar', () => {
    expect(cleanOpts({ a: [], b: NaN, c: 1, d: ['x'], e: true, f: undefined })).toEqual({ c: 1, d: ['x'], e: true });
  });
});

describe('sözleşme JSON', () => {
  it('geçerli, hata ve geçersiz', () => {
    expect(parseContractJson('{"analysis":"x","title":"t","blocks":[]}')?.analysis).toBe('x');
    expect(parseContractJson('{"error":{"code":"ALL_NA","message":"m"}}')?.error?.code).toBe('ALL_NA');
    expect(parseContractJson('merhaba')).toBeNull();
    expect(parseContractJson('{"a":1}')).toBeNull();
    expect(parseContractJson('[1]')).toBeNull();
  });
});
