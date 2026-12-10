import type { TableModel } from './apa';
import { modelToText, splitNote } from './apa';

/** Güvenli metin kaçışı (DOM kullanılamayan yerler için). */
export function escapeHtml(s: string): string {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}

const FONT = "font-family:'Times New Roman',Times,serif;font-size:12pt;";
const RULE = '1px solid #000';

function el(doc: Document, tag: string, style?: string, text?: string): HTMLElement {
  const e = doc.createElement(tag);
  if (style) e.setAttribute('style', style);
  if (text !== undefined) e.appendChild(doc.createTextNode(text)); // metin düğümü: otomatik kaçışlı
  return e;
}

/** APA tablo modelini Word'e yapıştırılabilir HTML öğesine çevirir (yalnızca DOM API'leri; innerHTML yok). */
export function tableToElement(m: TableModel, doc: Document = document): HTMLElement {
  const wrap = el(doc, 'div', FONT);
  if (m.number !== undefined) wrap.appendChild(el(doc, 'p', `${FONT}margin:0;font-weight:bold;`, `Tablo ${m.number}`));
  wrap.appendChild(el(doc, 'p', `${FONT}margin:0 0 6pt 0;font-style:italic;`, m.title));
  const table = el(doc, 'table', `${FONT}border-collapse:collapse;border-top:${RULE};border-bottom:${RULE};`);
  const thead = doc.createElement('thead');
  for (const groups of [m.headerGroups2, m.headerGroups]) {
    if (!groups) continue;
    const tr = doc.createElement('tr');
    for (const g of groups) {
      const th = el(doc, 'th', `${FONT}padding:2pt 6pt;text-align:center;font-weight:normal;${g.label ? `border-bottom:${RULE};` : ''}`, g.label);
      th.setAttribute('colspan', String(g.span));
      tr.appendChild(th);
    }
    thead.appendChild(tr);
  }
  const hr = doc.createElement('tr');
  for (const h of m.headers) {
    hr.appendChild(el(doc, 'th', `${FONT}padding:2pt 6pt;text-align:${h.align};font-weight:normal;font-style:${h.italic ? 'italic' : 'normal'};border-bottom:${RULE};`, h.label));
  }
  thead.appendChild(hr);
  table.appendChild(thead);
  const tbody = doc.createElement('tbody');
  for (const r of m.rows) {
    const tr = doc.createElement('tr');
    for (const c of r.cells) {
      if (c.skip) continue;
      const td = el(doc, 'td', `${FONT}padding:2pt 6pt;text-align:${c.align};${c.bold ? 'font-weight:bold;' : ''}${c.indent ? `padding-left:${6 + c.indent * 12}pt;` : ''}${c.rowSpan ? 'vertical-align:top;' : ''}`, c.text);
      if (c.sup) { const s = el(doc, 'sup', undefined, c.sup); td.appendChild(s); }
      if (c.rowSpan && c.rowSpan > 1) td.setAttribute('rowspan', String(c.rowSpan));
      tr.appendChild(td);
    }
    tbody.appendChild(tr);
  }
  table.appendChild(tbody);
  wrap.appendChild(table);
  for (const f of m.footnotes) wrap.appendChild(el(doc, 'p', `${FONT}margin:0;font-size:10pt;`, f));
  if (m.note) {
    const { lead, rest } = splitNote(m.note);
    const p = el(doc, 'p', `${FONT}margin:0;font-size:10pt;`);
    if (lead) p.appendChild(el(doc, 'i', undefined, lead));
    p.appendChild(doc.createTextNode(rest));
    wrap.appendChild(p);
  }
  return wrap;
}

export function tableToHtml(m: TableModel, doc: Document = document): string {
  return tableToElement(m, doc).outerHTML;
}

/** Panoya hem text/html hem text/plain yazar; Word'e yapıştırınca APA tablosu görünür. */
export async function copyTableToClipboard(m: TableModel): Promise<void> {
  const html = tableToHtml(m);
  const text = modelToText(m);
  if (typeof ClipboardItem !== 'undefined' && navigator.clipboard?.write) {
    await navigator.clipboard.write([new ClipboardItem({
      'text/html': new Blob([html], { type: 'text/html' }),
      'text/plain': new Blob([text], { type: 'text/plain' }),
    })]);
  } else {
    await navigator.clipboard.writeText(text);
  }
}

export async function copyText(text: string): Promise<void> {
  await navigator.clipboard.writeText(text);
}
