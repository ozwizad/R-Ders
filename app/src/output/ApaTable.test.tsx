import { describe, expect, it } from 'vitest';
import { renderToStaticMarkup } from 'react-dom/server';
import type { TableBlock } from '../engine/types';
import { buildTableModel } from '../lib/apa';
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
});
