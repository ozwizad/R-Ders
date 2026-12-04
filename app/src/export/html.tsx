import { createElement as h } from 'react';
import type { Block, OutputItem } from '../engine/types';
import { buildTableModel, formatNumber, formatP, safeFileName } from '../lib/apa';
import { downloadBlob } from '../lib/download';
import { ApaTable } from '../output/ApaTable';
import { PAL_LIGHT, PlotSvg } from '../output/plots';

// Not: CSS'te ">" ve tırnak kullanılmaz (React statik çıktıda kaçışlar).
const CSS = `body{font-family:Segoe UI,system-ui,Arial,sans-serif;color:#22262B;background:#fff;margin:0;line-height:1.55}
main{max-width:860px;margin:0 auto;padding:24px}
h1.rt{font-size:1.5rem;margin:0 0 4px} .sub{color:#5A616A;font-size:.85rem;margin:0 0 24px}
section.item{margin:0 0 40px;padding-bottom:16px;border-bottom:1px solid #D6D1C4;break-after:page}
section.item h2{font-size:1.25rem;margin:0 0 12px} h3{font-size:1.05rem;margin:18px 0 6px}
.apa-wrap{font-family:Times New Roman,Times,serif;color:#000;margin:12px 0}
.apa-table{border-collapse:collapse;border-top:1px solid #000;border-bottom:1px solid #000;font-size:1rem;font-variant-numeric:tabular-nums}
.apa-table th,.apa-table td{padding:2px 10px;font-weight:normal;vertical-align:baseline;white-space:nowrap}
.apa-table thead tr:last-child th{border-bottom:1px solid #000}
.apa-table th.grp{text-align:center}.apa-table th.grp.has-label{border-bottom:1px solid #000}
.apa-table .num{text-align:right}.apa-table .txt{text-align:left}.apa-table td.grpcell{vertical-align:top}
.box{border:1px solid #2B5A96;background:#E1E9F3;border-radius:6px;padding:8px 12px;margin:12px 0}
.box.soft{border-color:#D6D1C4;background:#F3F0E9}.tag{display:inline-block;background:#2B5A96;color:#fff;font-size:.7rem;font-weight:700;padding:1px 6px;border-radius:3px;margin-right:6px}
.fig{margin:12px 0}.cap b{display:block}.cap i{display:block}
pre{background:#F3F0E9;padding:8px;border-radius:4px;overflow:auto;font-size:.8rem}
ul.as{list-style:none;padding:0}ul.as li{padding:3px 0}.err{border:1px solid #A3302A;background:#F5E2DF;border-radius:6px;padding:8px 12px}
@media print{section.item{break-after:page}}`;

function BlockView({ b, t, f }: { b: Block; t: () => number; f: () => number }) {
  switch (b.type) {
    case 'heading': return h('h3', null, b.text);
    case 'table': return h(ApaTable, { model: buildTableModel(b, t()) });
    case 'plot': { const n = f(); return h('div', { className: 'fig' }, h('div', { className: 'apa-wrap cap' }, h('b', null, `Şekil ${n}`), h('i', null, b.title)), h(PlotSvg, { block: b, pal: PAL_LIGHT, number: n })); }
    case 'text':
      if (b.style === 'apa') return h('div', { className: 'box' }, h('span', { className: 'tag' }, 'APA'), h('span', { style: { fontFamily: 'Times New Roman,serif' } }, b.text));
      if (b.style === 'interpretation') return h('div', { className: 'box soft' }, h('b', null, 'Yorum: '), b.text);
      if (b.style === 'console') return h('pre', null, b.text);
      return h('p', { style: { fontStyle: 'italic', color: '#5A616A' } }, b.text);
    case 'assumptions':
      return h('div', { className: 'box soft' }, h('b', null, 'Varsayım kontrolleri'), h('ul', { className: 'as' }, b.items.map((a, i) =>
        h('li', { key: i }, `${a.passed ? '✓' : '⚠'} `, h('b', null, a.name), a.p != null ? ` (p ${formatP(a.p).startsWith('<') ? formatP(a.p) : '= ' + formatP(a.p)}${a.statistic != null ? `, istatistik = ${formatNumber(a.statistic, 3)}` : ''})` : '', ` — ${a.message}`))));
    default: return null;
  }
}

export function Report({ items, date }: { items: OutputItem[]; date: string }) {
  let t = 0, f = 0;
  const nt = () => ++t, nf = () => ++f;
  return h('html', { lang: 'tr' },
    h('head', null, h('meta', { charSet: 'utf-8' }), h('meta', { name: 'viewport', content: 'width=device-width, initial-scale=1' }), h('title', null, 'R-Ders çıktısı'), h('style', null, CSS)),
    h('body', null, h('main', null,
      h('h1', { className: 'rt' }, 'R-Ders çıktısı'), h('p', { className: 'sub' }, `Oluşturulma: ${date}`),
      items.map((it, i) => h('section', { className: 'item', key: it.id },
        h('h2', null, `${i + 1}. ${it.title}`),
        it.result.warnings?.map((w, k) => h('p', { key: `w${k}`, style: { color: '#8A5300' } }, `⚠ ${w.message}`)),
        it.result.error ? h('div', { className: 'err' }, it.result.error.trMessage || it.result.error.message, it.result.error.fix ? h('div', null, 'Nasıl düzeltilir: ', h('code', null, it.result.error.fix)) : null)
          : it.result.blocks.map((b, k) => h(BlockView, { key: k, b, t: nt, f: nf })),
        (it.callCode || it.result.code) ? h('details', null, h('summary', null, 'Bu çıktıyı üreten kod'), it.callCode ? h('pre', null, it.callCode) : null, it.result.code ? h('pre', null, it.result.code) : null) : null,
      )))));
}

export async function renderReport(items: OutputItem[]): Promise<string> {
  const { renderToStaticMarkup } = await import('react-dom/server');
  return `<!doctype html>\n${renderToStaticMarkup(h(Report, { items, date: new Date().toLocaleString('tr-TR') }))}`;
}

export async function exportHtml(items: OutputItem[], name: string) {
  downloadBlob(new Blob([await renderReport(items)], { type: 'text/html;charset=utf-8' }), `${safeFileName(name, 'cikti')}.html`);
}
