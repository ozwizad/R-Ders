import { describe, expect, it } from 'vitest';
import type { Dataset } from '../engine/types';
import { clearRange, fillDown, findMatches, findVariable, normRange, parseCaseNumber, parseNumberTr, parseTsv, pasteGrid, rangeToTsv, replaceAll, replaceCell, stepMatch, toTsv } from './grid';
import { MAX_CELLS, ImportError } from './limits';
import { defaultVariable } from './names';

const mk = (): Dataset => ({
  name: 'd',
  variables: [defaultVariable('a'), defaultVariable('ad', { type: 'string', measure: 'nominal', decimals: 0 }), defaultVariable('b')],
  rows: [[1, 'Ayşe', 2.5], [2, 'Ali', null], [3, 'İpek', 4], [4, 'ali', 5]],
});

describe('parseTsv', () => {
  it('düz sekmeli metin, Excel sonu \\r\\n', () => {
    expect(parseTsv('a\tb\r\nc\td\r\n')).toEqual([['a', 'b'], ['c', 'd']]);
    expect(parseTsv('a\tb\nc\td')).toEqual([['a', 'b'], ['c', 'd']]);
    expect(parseTsv('a\tb\rc\td\r')).toEqual([['a', 'b'], ['c', 'd']]);
  });
  it('tırnaklı hücreler: sekme, satır sonu ve "" kaçışı', () => {
    expect(parseTsv('"a\tb"\t"x\ny"\r\n"say ""merhaba"""\tz\r\n')).toEqual([['a\tb', 'x\ny'], ['say "merhaba"', 'z']]);
    expect(parseTsv('"a\r\nb"\tc')).toEqual([['a\r\nb', 'c']]);
  });
  it('boş hücreler, sondaki sekme, boş metin', () => {
    expect(parseTsv('a\t\tb\n\tc\n')).toEqual([['a', '', 'b'], ['', 'c']]);
    expect(parseTsv('a\t')).toEqual([['a', '']]);
    expect(parseTsv('')).toEqual([]);
    expect(parseTsv('\n')).toEqual([['']]);
    expect(parseTsv('x\n\ny')).toEqual([['x'], [''], ['y']]);
  });
  it('Unicode, BOM ve kapanmamış / bozuk tırnak dayanıklılığı', () => {
    expect(parseTsv('﻿çğış\t😀\tİ\n')).toEqual([['çğış', '😀', 'İ']]);
    expect(parseTsv('"açık\tkalmış')).toEqual([['açık\tkalmış']]);
    expect(parseTsv('"a"b\tc')).toEqual([['ab', 'c']]);
    expect(parseTsv('a"b\tc')).toEqual([['a"b', 'c']]);
  });
  it('rastgele metin asla hata fırlatmaz; toTsv ile gidiş-dönüş', () => {
    let seed = 7; const rnd = () => (seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff;
    const alpha = ['a', 'ş', '"', '\t', '\n', '\r', ' ', '1', ','];
    for (let k = 0; k < 300; k++) { let t = ''; for (let i = 0, n = Math.floor(rnd() * 40); i < n; i++) t += alpha[Math.floor(rnd() * alpha.length)]; expect(() => parseTsv(t)).not.toThrow(); }
    const rows = [['a\tb', 'x"y', 'z\nw'], ['', '1,5', 'ç']];
    expect(parseTsv(toTsv(rows))).toEqual(rows);
  });
  it('çok büyük metin reddedilir', () => { expect(() => parseTsv('x'.repeat(21 * 1048576))).toThrow(ImportError); });
});

describe('parseNumberTr', () => {
  it('virgül ve nokta ondalık, binlik ayırıcılar', () => {
    expect(parseNumberTr('3,5')).toBe(3.5); expect(parseNumberTr('3.5')).toBe(3.5); expect(parseNumberTr(' -2,25 ')).toBe(-2.25);
    expect(parseNumberTr('1.234,5')).toBe(1234.5); expect(parseNumberTr('1,234.5')).toBe(1234.5); expect(parseNumberTr('1e3')).toBe(1000);
    expect(parseNumberTr('1 234')).toBe(1234);
  });
  it('boş/eksik göstergeleri null, sayı olmayanlar undefined', () => {
    for (const t of ['', ' ', '.', 'NA', '#N/A']) expect(parseNumberTr(t)).toBeNull();
    for (const t of ['abc', '0x10', 'Infinity', '1,2,3', '3,5 kg', '--1', '12a']) expect(parseNumberTr(t)).toBeUndefined();
  });
});

describe('pasteGrid', () => {
  it('seçili hücreden başlar; sayısal değişkende "3,5" -> 3.5; metin korunur', () => {
    const r = pasteGrid(mk(), 1, 1, [['Veli', '3,5'], ['Zeynep', '7']]);
    expect(r.dataset.rows[1]).toEqual([2, 'Veli', 3.5]);
    expect(r.dataset.rows[2]).toEqual([3, 'Zeynep', 7]);
    expect(r.written).toBe(4); expect(r.addedRows).toBe(0); expect(r.addedVars).toBe(0);
    expect(mk().rows[1][1]).toBe('Ali'); // özgün değişmedi
  });
  it('gerekirse gözlem ve değişken ekler (SPSS gibi); yeni değişken türü çıkarılır', () => {
    const r = pasteGrid(mk(), 3, 2, [['1,5', 'x', '10'], ['2', 'y', '20'], ['3', 'z', '30']]);
    expect(r.addedRows).toBe(2); expect(r.addedVars).toBe(2);
    expect(r.dataset.rows.length).toBe(6); expect(r.dataset.variables.length).toBe(5);
    expect(r.dataset.variables[3].type).toBe('string'); expect(r.dataset.variables[4].type).toBe('numeric');
    expect(r.dataset.variables[4].decimals).toBe(0); expect(r.dataset.variables[3].name).toMatch(/^degisken\d+$/);
    expect(r.dataset.rows[5]).toEqual([null, null, 3, 'z', 30]);
    expect(r.dataset.rows.every((x) => x.length === 5)).toBe(true);
    expect(new Set(r.dataset.variables.map((v) => v.name)).size).toBe(5);
  });
  it('sayı olmayan hücreler sayısal değişkende atlanır ve bildirilir', () => {
    const r = pasteGrid(mk(), 0, 2, [['abc'], ['9'], ['x1']]);
    expect(r.skippedCount).toBe(2); expect(r.dataset.rows[0][2]).toBe(2.5); expect(r.dataset.rows[1][2]).toBe(9); expect(r.dataset.rows[2][2]).toBe(4);
    expect(r.skipped[0]).toEqual({ row: 0, col: 2, text: 'abc' });
  });
  it('tamamen boş sayısal sütuna metin yapıştırılırsa sütun metne çevrilir', () => {
    const ds: Dataset = { name: 'n', variables: [defaultVariable('v1'), defaultVariable('v2')], rows: [[null, null], [null, null]] };
    const r = pasteGrid(ds, 0, 0, [['elma', '1'], ['armut', '2']]);
    expect(r.dataset.variables[0].type).toBe('string'); expect(r.dataset.rows[1][0]).toBe('armut'); expect(r.converted).toEqual(['v1']);
    expect(r.dataset.variables[1].type).toBe('numeric');
  });
  it('tek hücre kopyası seçili aralığı doldurur', () => {
    const r = pasteGrid(mk(), 0, 0, [['7']], { fillRange: { r1: 1, c1: 0, r2: 2, c2: 0 } });
    expect(r.dataset.rows.map((x) => x[0])).toEqual([1, 7, 7, 4]);
  });
  it('metin hücreler olduğu gibi (HTML/formül yorumlanmaz, boşluk korunur)', () => {
    const r = pasteGrid(mk(), 0, 1, [[' <b>=1+1</b> ']]);
    expect(r.dataset.rows[0][1]).toBe(' <b>=1+1</b> ');
  });
  it('hücre sınırı aşılırsa Türkçe hata', () => {
    expect(() => pasteGrid(mk(), 0, 0, [['1']], { })).not.toThrow();
    const big = Array.from({ length: 1 }, () => Array.from({ length: 10 }, () => '1'));
    expect(() => pasteGrid({ ...mk(), rows: Array.from({ length: MAX_CELLS / 5 }, () => [1, 'a', 1]) }, 0, 0, big)).toThrow(/çok büyük/);
  });
  it('kopyala -> yapıştır gidiş-dönüş (ondalık virgülle de)', () => {
    const ds = mk();
    for (const comma of [false, true]) {
      const tsv = rangeToTsv(ds, { r1: 0, c1: 0, r2: 3, c2: 2 }, comma);
      expect(tsv.split('\n')[0]).toBe(comma ? '1\tAyşe\t2,5' : '1\tAyşe\t2.5');
      const back = pasteGrid({ ...ds, rows: ds.rows.map((r) => r.map(() => null)) }, 0, 0, parseTsv(tsv));
      expect(back.dataset.rows).toEqual(ds.rows);
    }
  });
  it('kopyalama: metin hücrede formül öneki tek tırnakla korunur, sekme/satır sonu tırnaklanır', () => {
    const ds: Dataset = { ...mk(), rows: [[1, '=HYPERLINK("x")', 1], [2, 'a\tb', 2]] };
    const t = rangeToTsv(ds, { r1: 0, c1: 1, r2: 1, c2: 1 });
    expect(t).toBe('"\'=HYPERLINK(""x"")"\n"a\tb"');
  });
});

describe('seçim, temizle, doldur', () => {
  it('normRange', () => { expect(normRange({ row: 3, col: 1 }, { row: 1, col: 2 })).toEqual({ r1: 1, c1: 1, r2: 3, c2: 2 }); });
  it('clearRange yalnızca dikdörtgeni boşaltır', () => {
    const r = clearRange(mk(), { r1: 0, c1: 0, r2: 1, c2: 1 });
    expect(r.count).toBe(4); expect(r.dataset.rows[0]).toEqual([null, null, 2.5]); expect(r.dataset.rows[2]).toEqual([3, 'İpek', 4]);
  });
  it('fillDown: ilk satırı aşağı kopyalar; tek satırda üstteki hücreyi', () => {
    const r = fillDown(mk(), { r1: 0, c1: 0, r2: 3, c2: 1 });
    expect(r.dataset.rows.map((x) => x.slice(0, 2))).toEqual([[1, 'Ayşe'], [1, 'Ayşe'], [1, 'Ayşe'], [1, 'Ayşe']]);
    const s = fillDown(mk(), { r1: 2, c1: 2, r2: 2, c2: 2 });
    expect(s.dataset.rows[2][2]).toBeNull();                 // üstteki hücre eksik (null)
    expect(fillDown(mk(), { r1: 0, c1: 0, r2: 0, c2: 0 }).count).toBe(0);
  });
});

describe('Bul / Değiştir', () => {
  const o = (q: string, extra = {}) => ({ query: q, matchCase: false, wholeCell: false, scope: 'all' as const, ...extra });
  it('büyük/küçük harf (Türkçe İ/ı), tam eşleşme, kapsam', () => {
    const ds = mk();
    expect(findMatches(ds, o('ali')).map((m) => [m.row, m.col])).toEqual([[1, 1], [3, 1]]);
    expect(findMatches(ds, o('ali', { matchCase: true }))).toEqual([{ row: 3, col: 1 }]);
    expect(findMatches(ds, o('İPEK')).length).toBe(1);
    expect(findMatches(ds, o('ayş', { wholeCell: true })).length).toBe(0);
    expect(findMatches(ds, o('Ali', { wholeCell: true, scope: 'var', col: 0 })).length).toBe(0);
    expect(findMatches(ds, o('4', { scope: 'var', col: 2 }))).toEqual([{ row: 2, col: 2 }]);
    expect(findMatches(ds, o('2,5')).map((m) => [m.row, m.col])).toEqual([[0, 2]]); // virgül = nokta
    expect(findMatches(ds, o(''))).toEqual([]);
  });
  it('sonraki / önceki (sarmalamalı)', () => {
    const m = findMatches(mk(), o('ali'));
    expect(stepMatch(m, null, 1)).toBe(0); expect(stepMatch(m, { row: 1, col: 1 }, 1)).toBe(1); expect(stepMatch(m, { row: 3, col: 1 }, 1)).toBe(0);
    expect(stepMatch(m, { row: 1, col: 1 }, -1)).toBe(1); expect(stepMatch(m, { row: 3, col: 1 }, -1)).toBe(0); expect(stepMatch([], null, 1)).toBe(-1);
  });
  it('tümünü değiştir: metin içinde, tam eşleşme, sayısal değişkende sayı kuralı', () => {
    const ds = mk();
    const r = replaceAll(ds, o('ali'), 'Can');
    expect(r.replaced).toBe(2); expect(r.dataset.rows[1][1]).toBe('Can'); expect(r.dataset.rows[3][1]).toBe('Can'); expect(ds.rows[1][1]).toBe('Ali');
    const p = replaceAll(ds, o('A', { matchCase: true, scope: 'var', col: 1 }), 'E');
    expect(p.dataset.rows.map((x) => x[1])).toEqual(['Eyşe', 'Eli', 'İpek', 'ali']);
    const n = replaceAll(ds, o('2', { scope: 'var', col: 0, wholeCell: true }), '20');
    expect(n.dataset.rows[1][0]).toBe(20); expect(n.replaced).toBe(1);
    const bad = replaceAll(ds, o('2', { scope: 'var', col: 0, wholeCell: true }), 'iki');
    expect(bad.replaced).toBe(0); expect(bad.skipped).toBe(1);
    const dec = replaceAll(ds, o('2,5', { scope: 'var', col: 2, wholeCell: true }), '9,5');
    expect(dec.dataset.rows[0][2]).toBe(9.5);
  });
  it('tek hücre değiştirme', () => {
    expect(replaceCell(mk(), 1, 1, o('li'), 'LI').dataset.rows[1][1]).toBe('ALI');
    expect(replaceCell(mk(), 0, 1, o('li'), 'LI').replaced).toBe(0);
  });
});

describe('gezinme', () => {
  it('gözlem numarası', () => {
    expect(parseCaseNumber('3', 4)).toEqual({ row: 2 });
    expect('error' in parseCaseNumber('0', 4)).toBe(true); expect('error' in parseCaseNumber('5', 4)).toBe(true); expect('error' in parseCaseNumber('a', 4)).toBe(true);
  });
  it('değişken bulma', () => { const ds = mk(); expect(findVariable(ds, 'AD')).toBe(1); expect(findVariable(ds, 'b')).toBe(2); expect(findVariable(ds, 'yok')).toBe(-1); });
});
