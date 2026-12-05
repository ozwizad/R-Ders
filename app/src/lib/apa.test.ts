import { describe, expect, it } from 'vitest';
import type { TableBlock } from '../engine/types';
import { buildTableModel, formatCell, formatNumber, formatP, modelToCsv, modelToText, noLead, safeFileName } from './apa';

describe('sayı biçimleri', () => {
  it('p değeri APA kuralıyla', () => {
    expect(formatP(0.0004)).toBe('< .001');
    expect(formatP(0.001)).toBe('.001');
    expect(formatP(0.0501)).toBe('.050');
    expect(formatP(0.5)).toBe('.500');
    expect(formatP(null)).toBe('');
    expect(formatP(NaN)).toBe('');
  });
  it('baştaki sıfır yalnızca sınırlı istatistiklerde atılır', () => {
    expect(formatNumber(0.456, 2, true)).toBe('.46');
    expect(formatNumber(-0.456, 2, true)).toBe('-.46');
    expect(formatNumber(0.456, 2, false)).toBe('0.46');
    expect(formatNumber(1.456, 2, true)).toBe('1.46');
    expect(formatNumber(-0.001, 2)).toBe('0.00');
    expect(noLead('0.5')).toBe('.5');
  });
  it('hücre türleri', () => {
    expect(formatCell([1.234, 5.678], { key: 'a', label: 'GA', type: 'ci', digits: 1 }).text).toBe('[1.2, 5.7]');
    expect(formatCell({ v: 0.45, flag: '**' }, { key: 'a', label: 'r', type: 'number', bounded: true })).toEqual({ text: '.45', sup: '**' });
    expect(formatCell(12.34, { key: 'a', label: '%', type: 'percent', digits: 1 }).text).toBe('12.3%');
    expect(formatCell(3.7, { key: 'a', label: 'n', type: 'integer' }).text).toBe('4');
    expect(formatCell(null, { key: 'a', label: 'x', type: 'number' }).text).toBe('');
    expect(formatCell('Kadın', { key: 'a', label: 'x', type: 'text' }).text).toBe('Kadın');
  });
});

const table: TableBlock = {
  type: 'table', id: 't', title: 'Başlık', columns: [{ key: 'g', label: 'Grup', type: 'text' }, { key: 't', label: 't', type: 'number', digits: 2 }, { key: 'p', label: 'p', type: 'pvalue' }],
  columnGroups: [{ label: '', span: 1 }, { label: 'Test', span: 2 }],
  rows: [{ g: 'A', t: 2.5, p: 0.01, _group: 'X' }, { g: 'B', t: 1, p: 0.0001, _group: 'X', _indent: 1 }, { g: 'C', t: 0.1, p: 0.9, _group: 'Y', _bold: true }],
  note: 'Not. deneme',
};
describe('tablo modeli', () => {
  const m = buildTableModel(table, 3);
  it('grup sütunu ve birleştirme', () => {
    expect(m.hasGroupCol).toBe(true);
    expect(m.headers).toHaveLength(4);
    expect(m.headerGroups![0]).toEqual({ label: '', span: 1 });
    expect(m.rows[0].cells[0]).toMatchObject({ text: 'X', rowSpan: 2 });
    expect(m.rows[1].cells[0].skip).toBe(true);
    expect(m.rows[2].cells[0]).toMatchObject({ text: 'Y', rowSpan: 1 });
    expect(m.rows[1].cells[1].indent).toBe(1);
    expect(m.rows[2].cells[1].bold).toBe(true);
  });
  it('italik semboller', () => {
    expect(m.headers.find((h) => h.label === 't')!.italic).toBe(true);
    expect(m.headers.find((h) => h.label === 'Grup')!.italic).toBe(false);
  });
  it('csv ve metin', () => {
    expect(modelToCsv(m).split('\r\n')[1]).toBe(',Grup,t,p');
    expect(modelToText(m)).toContain('Tablo 3\nBaşlık');
    expect(modelToText(m)).toContain('< .001');
  });
});

describe('_digits ve hazır metin', () => {
  it('satır digits sütunu ezer; metin olduğu gibi', () => {
    const t: TableBlock = { type: 'table', id: 'd', title: 'D', columns: [{ key: 'a', label: 'a', type: 'text' }, { key: 'v', label: 'v', type: 'number', digits: 2 }],
      rows: [{ a: 'N', v: 12, _digits: 0 }, { a: 'M', v: 3.14159 }, { a: 'Y', v: '12 (40.0%)' }, { a: 'Z', v: '007' }] };
    const m = buildTableModel(t);
    expect(m.rows[0].cells[1].text).toBe('12');
    expect(m.rows[1].cells[1].text).toBe('3.14');
    expect(m.rows[2].cells[1]).toMatchObject({ text: '12 (40.0%)', align: 'right' });
    expect(m.rows[3].cells[1].text).toBe('007');
  });
});

describe('dosya adı', () => {
  it('güvenli', () => {
    expect(safeFileName('../../etc/passwd')).toBe('etc_passwd');
    expect(safeFileName('Öğrenci Notları: 2026?.csv')).toBe('Öğrenci_Notları__2026_.csv');
    expect(safeFileName('   ')).toBe('dosya');
    expect(safeFileName('a\u0000b')).toBe('a_b');
  });
});

describe('savunmacı biçimleme (denetim O1)', () => {
  it('digits 0–10 aralığına kısılır', () => {
    expect(formatNumber(1.23456, 500)).toBe('1.2345600000');
    expect(formatNumber(1.5, -3)).toBe('2');
    expect(formatNumber(1.5, NaN)).toBe('1.50');
  });
  it('columnGroups span ≥1 ve sütun sayısını aşmaz', () => {
    const t = { type: 'table', id: 'x', title: 'T', columns: [{ key: 'a', label: 'a', type: 'text' }, { key: 'b', label: 'b', type: 'number' }, { key: 'c', label: 'c', type: 'number' }],
      rows: [{ a: 'x', b: 1, c: 2 }], columnGroups: [{ label: 'g', span: 0 }, { label: 'h', span: 99 }, { label: 'i', span: 5 }] } as unknown as TableBlock;
    const m = buildTableModel(t);
    expect(m.headerGroups!.reduce((s, g) => s + g.span, 0)).toBe(3);
    expect(m.headerGroups!.every((g) => g.span >= 1)).toBe(true);
  });
});

import { dropRedundantGroupColumns } from './apa';
describe('dropRedundantGroupColumns', () => {
  it('grup adını tekrar eden metin sütununu çıkarır ve columnGroups açıklığını daraltır', () => {
    const t = {
      type: 'table' as const, id: 'x', title: 'X',
      columnGroups: [{ label: '', span: 2 }, { label: 'Test', span: 1 }],
      columns: [{ key: 'label', label: '', type: 'text' as const }, { key: 'kind', label: '', type: 'text' as const }, { key: 'est', label: 'd', type: 'number' as const }],
      rows: [{ label: 'final_notu', kind: 'Cohen d', est: 0.1, _group: 'final_notu' }, { label: '', kind: 'Hedges', est: 0.1, _group: 'final_notu' }],
    };
    const r = dropRedundantGroupColumns(t);
    expect(r.columns.map((c) => c.key)).toEqual(['kind', 'est']);
    expect(r.columnGroups).toEqual([{ label: '', span: 1 }, { label: 'Test', span: 1 }]);
  });
  it('farklı değer taşıyan metin sütununu korur', () => {
    const t = { type: 'table' as const, id: 'y', title: 'Y', columns: [{ key: 'v', label: '', type: 'text' as const }], rows: [{ v: 'a', _group: 'g' }] };
    expect(dropRedundantGroupColumns(t).columns.length).toBe(1);
  });
});

describe('serbestlik derecesi', () => {
  it('tam sayı sd ondalıksız, Welch sd ondalıklı', () => {
    const col = { key: 'df', label: 'sd', type: 'number' as const, digits: 3 };
    expect(formatCell(98, col).text).toBe('98');
    expect(formatCell(97.982, col).text).toBe('97.982');
  });
});

import { hasTinyP, isLongTable, stubColumnCount, visibleRowCount, wordTableLayout, asOutputStyle } from './apa';

describe('çıktı stili, uzun/geniş tablo', () => {
  it('stil değeri güvenli çözülür (varsayılan SPSS)', () => {
    expect(asOutputStyle(undefined)).toBe('spss');
    expect(asOutputStyle('apa')).toBe('apa');
    expect(asOutputStyle('x')).toBe('spss');
  });
  it('>30 satırda ilk 20 gösterilir, açılınca tamamı', () => {
    expect(isLongTable(30)).toBe(false);
    expect(isLongTable(31)).toBe(true);
    expect(visibleRowCount(99, false)).toBe(20);
    expect(visibleRowCount(99, true)).toBe(99);
    expect(visibleRowCount(30, false)).toBe(30);
  });
  it('stub sütunları: baştaki metin sütunları (en çok 2), sayısal ilk sütunda 0', () => {
    const m = buildTableModel(table, 1);
    expect(m.stubCols).toBe(2);
    const num: TableBlock = { type: 'table', id: 'n', title: 'x', columns: [{ key: 'a', label: 'a', type: 'number' }, { key: 'b', label: 'b', type: 'number' }], rows: [{ a: 1, b: 2 }] };
    expect(buildTableModel(num).stubCols).toBe(0);
    const one: TableBlock = { type: 'table', id: 'n', title: 'x', columns: [{ key: 'a', label: 'a', type: 'text' }, { key: 'b', label: 'b', type: 'number' }], rows: [{ a: 'k', b: 2 }] };
    expect(buildTableModel(one).stubCols).toBe(1);
    expect(stubColumnCount([{ label: '', italic: false, align: 'left' }], false)).toBe(0);
  });
  it('"< .001" ipucu için küçük p tespiti', () => {
    expect(hasTinyP(table)).toBe(true);
    expect(hasTinyP({ ...table, rows: [{ g: 'A', t: 1, p: 0.2 }] })).toBe(false);
  });
  it('Word: dar tablo dikeyde, geniş tablo 9 pt ya da yatay bölümde', () => {
    const mk = (n: number, w: number): TableBlock => ({ type: 'table', id: 'w', title: 'w',
      columns: Array.from({ length: n }, (_, i) => ({ key: `c${i}`, label: i ? `Sütun ${i}` : 'Ad', type: i ? 'number' : 'text' } as const)),
      rows: [Object.fromEntries(Array.from({ length: n }, (_, i) => [`c${i}`, i ? 12.34 : 'x'.repeat(w)]))] });
    expect(wordTableLayout(buildTableModel(mk(4, 8)), [12, 10, 9])).toMatchObject({ fontPt: 12, landscape: false });
    const mid = wordTableLayout(buildTableModel(mk(8, 10)), [12, 10, 9]);
    expect(mid.fontPt).toBeLessThan(12);
    const wide = wordTableLayout(buildTableModel(mk(30, 12)), [10, 9]);
    expect(wide).toMatchObject({ fontPt: 9, landscape: true });
    expect(wide.widthPt).toBeLessThanOrEqual(698.5);
  });
});
