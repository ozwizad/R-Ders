import { createElement as h } from 'react';
import type { Block, OutputItem } from '../engine/types';
import { formatNumber, formatP, safeFileName } from '../lib/apa';
import { buildEditedModel } from '../lib/tableEdit';
import type { TableEdit } from '../engine/types';
import { downloadBlob } from '../lib/download';
import { ApaTable } from '../output/ApaTable';
import { PAL_LIGHT, PlotSvg } from '../output/plots';
import { getState } from '../state/store';
import type { OutputStyle } from '../lib/apa';

// Not: CSS'te ">" ve tırnak kullanılmaz (React statik çıktıda kaçışlar).
const CSS = `body{font-family:Segoe UI,system-ui,Arial,sans-serif;color:#22262B;background:#fff;margin:0;line-height:1.55}
main{max-width:860px;margin:0 auto;padding:24px}
h1.rt{font-size:1.5rem;margin:0 0 4px} .sub{color:#5A616A;font-size:.85rem;margin:0 0 24px}
section.item{margin:0 0 40px;padding-bottom:16px;border-bottom:1px solid #D6D1C4;break-after:page}
section.item h2{font-size:1.25rem;margin:0 0 12px} h3{font-size:1.05rem;margin:18px 0 6px}
.tbl-wrap{font-family:Segoe UI,system-ui,Arial,sans-serif;color:#22262B;margin:12px 0}
.tbl-box{display:inline-block;max-width:100%;vertical-align:top}.tbl-notes{width:0;min-width:max(100%,18rem)}
.tbl-scroll{overflow-x:auto;max-width:100%}
.apa-table{border-collapse:separate;border-spacing:0;font-size:.8125rem;font-variant-numeric:tabular-nums}
.apa-table th,.apa-table td{padding:3px 10px;font-weight:normal;vertical-align:baseline;white-space:nowrap}
.apa-table .num{text-align:right}.apa-table .txt{text-align:left}.apa-table td.grpcell{vertical-align:top}
.apa-table sup{font-size:.7em;line-height:0}.tbl-notes{font-size:.75rem;margin-top:4px;line-height:1.45}
.tbl-spss .tbl-cap{text-align:center;font-weight:700;font-size:.875rem;margin-bottom:5px}
.tbl-spss .apa-table{border-top:1px solid #AEB6C1;border-left:1px solid #AEB6C1}
.tbl-spss .apa-table th,.tbl-spss .apa-table td{border-right:1px solid #D5DAE1;border-bottom:1px solid #D5DAE1;background:#fff}
.tbl-spss .apa-table thead th{background:#EEF1F5;color:#2B3037;text-align:center;vertical-align:bottom}.tbl-spss .apa-table thead th.txt{text-align:left}
.tbl-spss .apa-table td.stub,.tbl-spss .apa-table td.grpcell{background:#EEF1F5;color:#2B3037}
.tbl-spss .apa-table th:last-child,.tbl-spss .apa-table td:last-child{border-right-color:#AEB6C1}.tbl-spss .apa-table .edge-b{border-bottom-color:#AEB6C1}
.tbl-apa .tbl-cap{margin-bottom:4px}.tbl-apa .apa-table{border-top:1px solid #000;border-bottom:1px solid #000;font-size:.9375rem}
.tbl-apa .apa-table thead tr:last-child th{border-bottom:1px solid #000}.tbl-apa .apa-table th.grp{text-align:center}.tbl-apa .apa-table th.grp.has-label{border-bottom:1px solid #000}
.apa-wrap{font-family:Segoe UI,system-ui,Arial,sans-serif;color:#000;margin:12px 0}
.box{border:1px solid #2B5A96;background:#E1E9F3;border-radius:6px;padding:8px 12px;margin:12px 0}
.box.soft{border-color:#D6D1C4;background:#F3F0E9}.tag{display:inline-block;background:#2B5A96;color:#fff;font-size:.7rem;font-weight:700;padding:1px 6px;border-radius:3px;margin-right:6px}
.fig{margin:12px 0}.cap b{display:block}.cap i{display:block}
pre{background:#F3F0E9;padding:8px;border-radius:4px;overflow:auto;font-size:.8rem}
ul.as{list-style:none;padding:0}ul.as li{padding:3px 0}.err{border:1px solid #A3302A;background:#F5E2DF;border-radius:6px;padding:8px 12px}
@media print{section.item{break-after:page}.apa-table{font-size:9pt}.tbl-spss .apa-table th,.tbl-spss .apa-table td{-webkit-print-color-adjust:exact;print-color-adjust:exact}}`;

function BlockView({ b, t, f, style, edit }: { b: Block; t: () => number; f: () => number; style: OutputStyle; edit?: TableEdit }) {
  switch (b.type) {
    case 'heading': return h('h3', null, b.text);
    case 'table': return h(ApaTable, { model: buildEditedModel(b, t(), edit), style });
    case 'plot': { const n = f(); return style === 'apa'
      ? h('div', { className: 'fig' }, h('div', { className: 'apa-wrap cap' }, h('b', null, `Şekil ${n}`), h('i', null, b.title)), h(PlotSvg, { block: b, pal: PAL_LIGHT, number: n, titleMode: 'none' }))
      : h('div', { className: 'fig' }, h(PlotSvg, { block: b, pal: PAL_LIGHT, number: n, titleMode: 'spss' })); }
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

export function Report({ items, date, style = 'spss' }: { items: OutputItem[]; date: string; style?: OutputStyle }) {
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
          : it.result.blocks.map((b, k) => h(BlockView, { key: k, b, t: nt, f: nf, style, edit: it.edits?.[String(k)] })),
        (it.callCode || it.result.code) ? h('details', null, h('summary', null, 'Bu çıktıyı üreten kod'), it.callCode ? h('pre', null, it.callCode) : null, it.result.code ? h('pre', null, it.result.code) : null) : null,
      )))));
}

export async function renderReport(items: OutputItem[], style: OutputStyle = getState().outputStyle): Promise<string> {
  const { renderToStaticMarkup } = await import('react-dom/server');
  return `<!doctype html>\n${renderToStaticMarkup(h(Report, { items, date: new Date().toLocaleString('tr-TR'), style }))}`;
}

export async function exportHtml(items: OutputItem[], name: string) {
  await downloadBlob(new Blob([await renderReport(items)], { type: 'text/html;charset=utf-8' }), `${safeFileName(name, 'cikti')}.html`);
}
