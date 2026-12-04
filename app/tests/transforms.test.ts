import { describe, it, expect } from 'vitest';
import type { Dataset } from '../src/engine/types.ts';
import { compileExpression, ExprError } from '../src/data/expr.ts';
import {
  computeVariable, recodeVariable, filterCases, selectRandom, sortCases, applySaved,
  insertVariable, deleteVariable, updateVariable, insertCase, deleteCase, setCell, DataError,
} from '../src/data/transforms.ts';
import { validateVarName, makeVarName } from '../src/data/names.ts';
import { defaultVariable } from '../src/data/names.ts';

const ds: Dataset = {
  name: 't',
  variables: [
    defaultVariable('a', { measure: 'scale' }),
    defaultVariable('b', { measure: 'scale' }),
    defaultVariable('grup', { type: 'string', measure: 'nominal' }),
  ],
  rows: [[1, 10, 'x'], [2, 20, 'y'], [3, null, 'x'], [null, 40, 'y'], [5, 50, 'z']],
};
const ev = (src: string, row = ds.rows[0]) => compileExpression(src, ds.variables.map((v) => v.name)).evaluate(row);

describe('ifade dili', () => {
  it('öncelik ve işleçler', () => {
    expect(ev('1 + 2 * 3')).toBe(7);
    expect(ev('(1 + 2) * 3')).toBe(9);
    expect(ev('-2 ^ 2')).toBe(-4);
    expect(ev('2 ^ 3 ^ 2')).toBe(512);
    expect(ev('7 % 3')).toBe(1);
    expect(ev('-7 % 3')).toBe(2);
    expect(ev('a + b')).toBe(11);
    expect(ev('1 < 2 & 2 < 3')).toBe(1);
    expect(ev('!(1 == 1) | 1')).toBe(1);
    expect(ev('not 0 and 1')).toBe(1);
    expect(ev('grup == "x"')).toBe(1);
    expect(ev("grup != 'x'")).toBe(0);
  });
  it('işlevler', () => {
    expect(ev('abs(-3)')).toBe(3);
    expect(ev('sqrt(16)')).toBe(4);
    expect(ev('round(2.5)')).toBe(3);
    expect(ev('round(-2.5)')).toBe(-3);
    expect(ev('round(3.14159, 2)')).toBe(3.14);
    expect(ev('trunc(-2.7)')).toBe(-2);
    expect(ev('min(a, b, 0.5)')).toBe(0.5);
    expect(ev('max(a, b)')).toBe(10);
    expect(ev('mean(a, b)')).toBe(5.5);
    expect(ev('sum(a, b, 1)')).toBe(12);
    expect(ev('sd(1, 2, 3)')).toBe(1);
    expect(ev('ifelse(a > 0, "pozitif", "negatif")')).toBe('pozitif');
    expect(ev('ln(exp(2))')).toBeCloseTo(2);
    expect(ev('log10(1000)')).toBeCloseTo(3);
  });
  it('eksik değer yayılımı', () => {
    const r = ds.rows[2];
    expect(ev('a + b', r)).toBeNull();
    expect(ev('missing(b)', r)).toBe(1);
    expect(ev('mean(a, b)', r)).toBe(3);
    expect(ev('b > 5 & 0', r)).toBe(0);
    expect(ev('b > 5 | 1', r)).toBe(1);
    expect(ev('1 / 0')).toBeNull();
    expect(ev('sqrt(-1)')).toBeNull();
    expect(ev('ln(0)')).toBeNull();
  });
  it('Türkçe hata iletileri ve konum', () => {
    const err = (s: string) => { try { ev(s); } catch (e) { return e as ExprError; } throw new Error('hata beklendi'); };
    expect(err('a +').message).toMatch(/beklenmedik/);
    expect(err('foo + 1').message).toMatch(/Bilinmeyen değişken "foo".*konum 1/);
    expect(err('(1 + 2').message).toMatch(/parantez/);
    expect(err('1 $ 2').message).toMatch(/Beklenmeyen karakter/);
    expect(err('sqrt(1, 2)').message).toMatch(/bağımsız değişken/);
    expect(err('bar(1)').message).toMatch(/Bilinmeyen işlev/);
    expect(err('"abc').message).toMatch(/tırnağı/);
    expect(() => ev('grup + 1')).toThrow(/metin/);
    expect(() => ev('grup == 1')).toThrow(/karşılaştırılamaz/);
  });
  it('kod çalıştırma / eval yok: tehlikeli girdiler yalnızca hata verir', () => {
    for (const s of ['constructor', '__proto__', 'process.exit()', 'globalThis', 'a.constructor', 'Function("return 1")()', 'import("x")', '`x`', 'a;b']) {
      expect(() => ev(s)).toThrow(ExprError);
    }
    expect(() => ev('('.repeat(5000) + '1' + ')'.repeat(5000))).toThrow(ExprError);
    expect(() => ev('1+'.repeat(20000) + '1')).toThrow(ExprError);
  });
  it('yinelenen büyük/küçük harf ve Türkçe ad', () => {
    const d2 = compileExpression('ÖĞRENCİ * 2', ['öğrenci']);
    expect(d2.evaluate([4])).toBe(8);
  });
});

describe('dönüşümler', () => {
  it('computeVariable: yeni değişken, üzerine yazma, metin sonucu, hata', () => {
    const r = computeVariable(ds, 'toplam', 'a + b', 'Toplam');
    expect(r.variables.at(-1)!.name).toBe('toplam');
    expect(r.variables.at(-1)!.label).toBe('Toplam');
    expect(r.rows.map((x) => x.at(-1))).toEqual([11, 22, null, null, 55]);
    expect(ds.variables.length).toBe(3); // değişmez
    const o = computeVariable(ds, 'a', 'a * 2');
    expect(o.variables.length).toBe(3);
    expect(o.rows.map((x) => x[0])).toEqual([2, 4, 6, null, 10]);
    const s = computeVariable(ds, 'kat', 'ifelse(a > 2, "yüksek", "düşük")');
    expect(s.variables.at(-1)!.type).toBe('string');
    expect(() => computeVariable(ds, '1x', 'a')).toThrow(DataError);
    expect(() => computeVariable(ds, 'y', 'a +')).toThrow(/İfade hatası/);
  });
  it('recodeVariable', () => {
    const r = recodeVariable(ds, 'a', 'a_kod', [{ from: [1, 2], to: 1 }, { from: 3, to: 2 }, { from: 'missing', to: 99 }, { from: 'else', to: 'missing' }]);
    expect(r.rows.map((x) => x.at(-1))).toEqual([1, 1, 2, 99, null]);
    const same = recodeVariable(ds, 'grup', null, [{ from: 'x', to: 'A' }, { from: 'else', to: 'copy' }]);
    expect(same.rows.map((x) => x[2])).toEqual(['A', 'y', 'A', 'y', 'z']);
    const num = recodeVariable(ds, 'grup', 'g_num', [{ from: 'x', to: 1 }, { from: 'y', to: 2 }]);
    expect(num.rows.map((x) => x.at(-1))).toEqual([1, 2, 1, 2, null]);
    expect(() => recodeVariable(ds, 'a', 'k', [{ from: [3, 1], to: 1 }])).toThrow(DataError);
    expect(() => recodeVariable(ds, 'a', 'k', [{ from: 1, to: 'x' }, { from: 2, to: 5 }])).toThrow(/hem sayı hem metin/);
  });
  it('filterCases / selectRandom / sortCases', () => {
    const f = filterCases(ds, 'a > 1 & grup == "y"');
    expect(f.kept).toBe(1);
    expect(f.note).toMatch(/filter_\$/);
    expect(ds.rows.length).toBe(5);
    const s1 = selectRandom(ds, 40, 7);
    const s2 = selectRandom(ds, 40, 7);
    expect(s1.kept).toBe(2);
    expect(s1.dataset.rows).toEqual(s2.dataset.rows);
    expect(() => selectRandom(ds, 0)).toThrow(DataError);
    const so = sortCases(ds, [{ name: 'grup' }, { name: 'a', desc: true }]);
    expect(so.rows.map((r) => r[2])).toEqual(['x', 'x', 'y', 'y', 'z']);
    expect(so.rows[0][0]).toBe(3);
    expect(sortCases(ds, [{ name: 'a' }]).rows[0][0]).toBeNull();
  });
  it('applySaved: ekler, çakışmada ZRE_2, uzunluk denetimi', () => {
    const saved = { columns: [{ name: 'ZRE', label: 'z', values: [0, 1, null, 2, 3] }] };
    const a = applySaved(ds, saved);
    const b = applySaved(a, saved);
    expect(b.variables.map((v) => v.name).slice(3)).toEqual(['ZRE', 'ZRE_2']);
    expect(() => applySaved(ds, { columns: [{ name: 'Q', values: [1] }] })).toThrow(/uzunluğu/);
  });
  it('düzenleme yardımcıları değişmezdir ve doğrular', () => {
    const iv = insertVariable(ds, 1, { name: 'yeni' });
    expect(iv.variables[1].name).toBe('yeni');
    expect(iv.rows[0]).toEqual([1, null, 10, 'x']);
    expect(() => insertVariable(ds, 0, { name: 'a' })).toThrow(/zaten var/);
    expect(deleteVariable(ds, 0).variables.map((v) => v.name)).toEqual(['b', 'grup']);
    expect(insertCase(ds, 2).rows[2]).toEqual([null, null, null]);
    expect(deleteCase(ds, 0).rows.length).toBe(4);
    expect(setCell(ds, 0, 0, '3,5').rows[0][0]).toBe(3.5);
    expect(setCell(ds, 0, 0, '').rows[0][0]).toBeNull();
    expect(() => setCell(ds, 0, 0, 'abc')).toThrow(DataError);
    expect(ds.rows[0][0]).toBe(1);
    const t = updateVariable(ds, 0, { type: 'string' });
    expect(t.rows[0][0]).toBe('1');
    expect(() => updateVariable(ds, 0, { name: 'b' })).toThrow(DataError);
  });
});

describe('değişken adı', () => {
  it('kurallar', () => {
    expect(validateVarName('Yaş')).toBeNull();
    expect(validateVarName('ders_saati.1')).toBeNull();
    expect(validateVarName('')).toMatch(/boş/);
    expect(validateVarName('1a')).toMatch(/harfle/);
    expect(validateVarName('a b')).toMatch(/boşluk/);
    expect(validateVarName('a-b')).toMatch(/yalnızca/);
    expect(validateVarName('a.')).toMatch(/bitemez/);
    expect(validateVarName('AND')).toMatch(/ayrılmış/);
    expect(validateVarName('x'.repeat(65))).toMatch(/64/);
    expect(validateVarName('YAŞ', ['yaş'])).toMatch(/zaten/);
  });
  it('makeVarName her zaman geçerli ve benzersiz üretir', () => {
    for (const h of ['', '  ', '123', 'a b c', 'ğ!?', 'x'.repeat(100), 'and', '___', 'ÇÖĞ ÜŞİ']) {
      const n = makeVarName(h, ['x']);
      expect(validateVarName(n, ['x'])).toBeNull();
    }
  });
});
