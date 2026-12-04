// @vitest-environment jsdom
import { describe, expect, it } from 'vitest';
import type { TableBlock } from '../engine/types';
import { buildTableModel } from './apa';
import { escapeHtml, tableToElement, tableToHtml } from './clipboard';

const evil: TableBlock = {
  type: 'table', id: 'x', title: '<img src=x onerror=alert(1)> & "başlık"',
  columns: [{ key: 'a', label: '<b>A</b>', type: 'text' }, { key: 'v', label: 't', type: 'number' }],
  rows: [{ a: '<script>alert(1)</script>', v: { v: 0.5, flag: '"><svg onload=1>' } as never }],
  footnotes: ['a. <i>x</i>'], note: 'Not. <u>z</u> & y',
};
describe('panoya HTML (Word)', () => {
  const html = tableToHtml(buildTableModel(evil, 1), document);
  it('hiçbir etiket enjekte edilmez', () => {
    const d = new DOMParser().parseFromString(html, 'text/html');
    expect(d.querySelector('script')).toBeNull();
    expect(d.querySelector('img')).toBeNull();
    expect(d.querySelector('svg')).toBeNull();
    expect(d.querySelector('u')).toBeNull();
    expect(d.querySelectorAll('[onerror],[onload]').length).toBe(0);
    expect(html).toContain('&lt;script&gt;');
  });
  it('APA yapısı: yalnızca yatay çizgiler, Times New Roman', () => {
    const d = new DOMParser().parseFromString(html, 'text/html');
    expect(d.querySelector('table')!.getAttribute('style')).toContain('border-top:1px solid #000');
    expect(d.querySelector('table')!.getAttribute('style')).not.toContain('border-left');
    expect(html).toContain('Times New Roman');
    expect(d.body.textContent).toContain('Tablo 1');
  });
  it('rowspan ve üst başlık', () => {
    const t: TableBlock = { type: 'table', id: 'g', title: 'G', columnGroups: [{ label: 'Üst', span: 2 }], columns: [{ key: 'a', label: 'a', type: 'text' }, { key: 'b', label: 'b', type: 'number' }], rows: [{ a: '1', _group: 'G' }, { a: '2', _group: 'G' }] };
    const el = tableToElement(buildTableModel(t), document);
    expect(el.querySelector('td[rowspan="2"]')).not.toBeNull();
    expect(el.querySelector('th[colspan="2"]')?.textContent).toBe('Üst');
  });
  it('escapeHtml', () => { expect(escapeHtml(`<a href="x">'&'</a>`)).toBe('&lt;a href=&quot;x&quot;&gt;&#39;&amp;&#39;&lt;/a&gt;'); });
});
