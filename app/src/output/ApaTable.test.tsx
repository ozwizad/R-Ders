import { describe, expect, it } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import type { TableBlock } from '../engine/types';
import { buildTableModel } from '../lib/apa';
import { buildEditedModel } from '../lib/tableEdit';
import { ApaTable } from './ApaTable';

const long: TableBlock = { type: 'table', id: 'l', title: 'Uzun', columns: [{ key: 'a', label: 'Ad', type: 'text' }, { key: 'b', label: 'Değer', type: 'number' }],
  rows: Array.from({ length: 45 }, (_, i) => ({ a: `s${i}`, b: i })), footnotes: ['a. Dipnot.'], note: 'Not. Bir not.' };

describe('ApaTable', () => {
  it('SPSS: numarasız ortalı başlık, kapalı uzun tabloda ek satırlar gizli sınıfta ama toplam satır özniteliği tam', () => {
    const h = renderToStaticMarkup(<ApaTable model={buildTableModel(long, 3)} style="spss" interactive />);
    expect(h).toContain('tbl-spss');
    expect(h).not.toContain('Tablo 3');
    expect(h).toContain('data-total-rows="45"');
    expect(h).toContain('Tümünü göster (45 satır)');
    expect((h.match(/row-extra/g) ?? []).length).toBe(25);
    expect(h).toContain('a. Dipnot.');
    expect(h).not.toContain('<i>Not.</i>');
  });
  it('dışa aktarma modunda (interactive=false) düğme ve gizli satır yok', () => {
    const h = renderToStaticMarkup(<ApaTable model={buildTableModel(long, 3)} style="spss" />);
    expect(h).not.toContain('Tümünü göster');
    expect(h).not.toContain('row-extra');
  });
  it('APA: Tablo n + italik başlık + italik Not.', () => {
    const h = renderToStaticMarkup(<ApaTable model={buildTableModel(long, 3)} style="apa" />);
    expect(h).toContain('tbl-apa');
    expect(h).toContain('Tablo 3');
    expect(h).toContain('<i>Not.</i>');
  });
  it('p ipucu yalnızca SPSS stilinde', () => {
    expect(renderToStaticMarkup(<ApaTable model={buildTableModel(long, 1)} style="spss" pTip />)).toContain('.000');
    expect(renderToStaticMarkup(<ApaTable model={buildTableModel(long, 1)} style="apa" pTip />)).not.toContain('.000');
  });
  it('columnGroups2: iki üst başlık satırı çizilir (üstteki önce)', () => {
    const t: TableBlock = { type: 'table', id: 'g2', title: 'İç içe', columnGroups2: [{ label: 'ÜST', span: 2 }], columnGroups: [{ label: 'alt1', span: 1 }, { label: 'alt2', span: 1 }],
      columns: [{ key: 'a', label: 'N', type: 'integer' }, { key: 'b', label: 'N', type: 'integer' }], rows: [{ a: 1, b: 2 }] };
    const h = renderToStaticMarkup(<ApaTable model={buildTableModel(t, 1)} style="spss" />);
    expect(h.indexOf('ÜST')).toBeGreaterThan(-1);
    expect(h.indexOf('ÜST')).toBeLessThan(h.indexOf('alt1'));
    expect((h.match(/scope="colgroup"/g) ?? []).length).toBe(3);
  });
  it('elle düzenlenmiş hücre ekranda işaretlenir (yalnızca etkileşimli), dışa aktarmada işaret yok', () => {
    const m = buildEditedModel(long, 1, { cells: { '0,1': '99' }, title: 'Yeni' });
    const on = renderToStaticMarkup(<ApaTable model={m} style="spss" interactive />);
    expect(on).toContain('data-edited="true"'); expect(on).toContain('tbl-mark'); expect(on).toContain('Yeni');
    const off = renderToStaticMarkup(<ApaTable model={m} style="spss" />);
    expect(off).not.toContain('tbl-mark'); expect(off).toContain('99');
  });
  it('düzenleme kipinde hücreler seçilebilir (yer değiştirmişken hücre düzenleme kapalı)', () => {
    const noop = { sel: null, onSelect: () => undefined, onCommit: () => undefined };
    const h = renderToStaticMarkup(<ApaTable model={buildTableModel(long, 1)} style="spss" interactive editor={noop} />);
    expect(h).toContain('data-editing="true"');
  });
});
