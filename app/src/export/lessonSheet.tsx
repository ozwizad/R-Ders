// Ders paketinden yazdırılabilir çıktı: "Öğrenci föyü" (cevapsız) ve "Çözüm anahtarı".
// Tüm metin React ile düz metin olarak kaçışlanır (HTML enjeksiyonu yok); betik yok.
import { createElement as h, type ReactNode } from 'react';
import type { Catalog, Dataset, LessonItem, LessonPack, Variable } from '../engine/types';
import katalog from '../generated/katalog.json';

export type SheetMode = 'foy' | 'cozum';
export const SHEET_MAX_ROWS = 50;
const catalog = katalog as unknown as Catalog;

const CSS = `body{font-family:Segoe UI,system-ui,Arial,sans-serif;color:#000;background:#fff;margin:0;line-height:1.5;font-size:11pt}
main{max-width:800px;margin:0 auto;padding:20px}
h1{font-size:1.5rem;margin:0 0 2px} h2{font-size:1.2rem;margin:0 0 6px} h3{font-size:1rem;margin:14px 0 4px}
.sub{color:#333;margin:0 0 4px;font-size:.9rem} .who{margin:14px 0 18px;font-size:.95rem}
section.q{margin:0 0 26px;padding-top:10px;border-top:2px solid #000;break-before:page}
section.q.first{break-before:auto}
p{margin:0 0 6px;white-space:pre-line} .sec{font-size:.8rem;color:#444;margin:0}
.box{border:1px solid #666;padding:6px 10px;margin:8px 0}
.key{border:2px solid #000}
table{border-collapse:collapse;font-size:.85rem;margin:6px 0} th,td{border:1px solid #777;padding:2px 8px;text-align:left;vertical-align:top}
td.n{text-align:right;font-variant-numeric:tabular-nums}
ol{margin:4px 0 8px;padding-left:22px} li{margin:0 0 4px;white-space:pre-line}
pre{background:#f2f2f2;border:1px solid #bbb;padding:6px;font-size:.78rem;white-space:pre-wrap;word-break:break-word;margin:4px 0}
.small{font-size:.8rem;color:#444}
@media print{main{padding:0} tr,th,td{break-inside:avoid}}`;

const tr1 = (n: number) => n.toLocaleString('tr-TR', { maximumFractionDigits: 6 });
const cellText = (v: unknown): string => (v === null || v === undefined ? '' : typeof v === 'number' ? tr1(v) : String(v));

/** Veri kümesi özeti (>50 satırlık veri için): değişken başına N, eksik ve kısa özet. */
export function summarizeDataset(ds: Dataset): { name: string; label: string; measure: string; valid: number; missing: number; summary: string }[] {
  return ds.variables.map((v: Variable, j) => {
    const vals = ds.rows.map((r) => r[j]);
    const miss = (x: unknown) => x === null || x === undefined || x === '' || v.missing.includes(x as number | string);
    const ok = vals.filter((x) => !miss(x));
    let summary = '';
    const nums = ok.filter((x): x is number => typeof x === 'number');
    const cats = new Map<string, number>();
    for (const x of ok) cats.set(String(x), (cats.get(String(x)) ?? 0) + 1);
    if (v.type === 'numeric' && v.measure === 'scale' && nums.length === ok.length && nums.length > 0) {
      const m = nums.reduce((a, b) => a + b, 0) / nums.length;
      const sd = nums.length > 1 ? Math.sqrt(nums.reduce((a, b) => a + (b - m) ** 2, 0) / (nums.length - 1)) : 0;
      summary = `Ort. = ${tr1(Math.round(m * 1e4) / 1e4)}; SS = ${tr1(Math.round(sd * 1e4) / 1e4)}; en küçük = ${tr1(Math.min(...nums))}; en büyük = ${tr1(Math.max(...nums))}`;
    } else if (cats.size <= 10) {
      const lab = new Map(v.valueLabels.map((l) => [String(l.value), l.label]));
      summary = [...cats.entries()].map(([k, n]) => `${lab.get(k) ?? k}: ${n}`).join('; ');
    } else summary = `${cats.size} farklı değer`;
    return { name: v.name, label: v.label, measure: v.measure === 'scale' ? 'Sürekli' : v.measure === 'ordinal' ? 'Sıralı' : 'Sınıflayıcı', valid: ok.length, missing: vals.length - ok.length, summary };
  });
}

function DataBlock({ ds, title }: { ds: Dataset; title: string }): ReactNode {
  const big = ds.rows.length > SHEET_MAX_ROWS;
  const legend = ds.variables.filter((v) => v.valueLabels.length).map((v) => `${v.name}: ${v.valueLabels.slice(0, 12).map((l) => `${l.value} = ${l.label}`).join(', ')}`);
  return h('div', null,
    h('h3', null, `Veri: ${title} (${ds.rows.length} gözlem, ${ds.variables.length} değişken)`),
    big
      ? h('div', null,
        h('p', { className: 'small' }, `Veri ${SHEET_MAX_ROWS} satırı aştığı için tam tablo yerine özet verilmiştir; tam veri ders paketinin içindedir.`),
        h('table', null, h('thead', null, h('tr', null, ['Değişken', 'Açıklama', 'Ölçek', 'Geçerli N', 'Eksik', 'Özet'].map((t) => h('th', { key: t }, t)))),
          h('tbody', null, summarizeDataset(ds).map((r) => h('tr', { key: r.name }, h('td', null, r.name), h('td', null, r.label), h('td', null, r.measure), h('td', { className: 'n' }, String(r.valid)), h('td', { className: 'n' }, String(r.missing)), h('td', null, r.summary))))))
      : h('table', null,
        h('thead', null, h('tr', null, h('th', null, '#'), ds.variables.map((v) => h('th', { key: v.name }, v.name)))),
        h('tbody', null, ds.rows.map((r, i) => h('tr', { key: i }, h('td', { className: 'n' }, String(i + 1)), r.map((c, j) => h('td', { key: j, className: typeof c === 'number' ? 'n' : undefined }, cellText(c))))))),
    legend.length ? h('p', { className: 'small' }, `Değer etiketleri — ${legend.join(' · ')}`) : null);
}

function optSummary(opts: Record<string, unknown>): string {
  return Object.entries(opts).filter(([, v]) => Array.isArray(v) && v.length).map(([k, v]) => `${k}: ${(v as string[]).join(', ')}`).join(' · ');
}

function Item({ it, i, pack, mode, shown }: { it: LessonItem; i: number; pack: LessonPack; mode: SheetMode; shown: Set<string> }): ReactNode {
  const sol = mode === 'cozum';
  const ds = it.dataset ? pack.datasets[it.dataset] : undefined;
  let dataNode: ReactNode = null;
  if (ds && it.dataset) {
    if (shown.has(it.dataset)) dataNode = h('p', { className: 'small' }, `Veri: ${ds.sourceFile ?? ds.name} (${ds.rows.length} gözlem) — tablo ilk kullanıldığı soruda verilmiştir.`);
    else { shown.add(it.dataset); dataNode = h(DataBlock, { ds, title: ds.sourceFile ?? ds.name }); }
  }
  const paras = it.text.split(/\n{2,}/).filter((p) => p.trim());
  return h('section', { className: `q${i === 0 ? ' first' : ''}` },
    it.section ? h('p', { className: 'sec' }, it.section) : null,
    h('h2', null, it.title),
    paras.map((p, k) => h('p', { key: k }, p)),
    it.hypotheses || it.alpha !== undefined ? h('div', { className: 'box' },
      it.hypotheses ? h('p', null, `H0: ${it.hypotheses.h0}`) : null,
      it.hypotheses ? h('p', null, `H1: ${it.hypotheses.h1}`) : null,
      it.alpha !== undefined ? h('p', null, `α = ${String(it.alpha).replace('.', ',')}`) : null) : null,
    dataNode,
    it.steps.length ? h('div', null, h('h3', null, 'Adımlar'), h('ol', null, it.steps.map((s, k) => h('li', { key: k }, s.text,
      s.action ? h('span', { className: 'small' }, `\n[${catalog.analyses[s.action.analysis]?.title ?? s.action.analysis}${optSummary(s.action.opts) ? ' — ' + optSummary(s.action.opts) : ''}]`) : null)))) : null,
    !sol && (it.expected?.length || it.check?.length) ? h('div', { className: 'box' }, h('h3', null, 'Cevaplarınız'),
      h('table', null, h('tbody', null, [...(it.expected ?? []).map((e) => e.label), ...(it.check ?? []).map((c) => c.label)].map((l, k) => h('tr', { key: k }, h('td', null, l), h('td', { style: { width: '8rem' } }, ' '))))),
    ) : null,
    sol ? h('div', { className: 'box key' }, h('h3', { style: { marginTop: 0 } }, 'Çözüm anahtarı'),
      it.expected?.length ? h('table', null, h('thead', null, h('tr', null, h('th', null, 'Değer'), h('th', null, 'Beklenen'))), h('tbody', null, it.expected.map((e, k) => h('tr', { key: k }, h('td', null, e.label), h('td', { className: 'n' }, e.value))))) : null,
      it.check?.length ? h('table', null, h('thead', null, h('tr', null, h('th', null, 'Otomatik kontrol'), h('th', null, 'Konum'), h('th', null, 'Değer (± tol.)'))), h('tbody', null, it.check.map((c, k) => h('tr', { key: k }, h('td', null, c.label), h('td', null, [catalog.analyses[c.analysis]?.title ?? c.analysis, c.table, c.row, c.column].filter(Boolean).join(' › ')), h('td', { className: 'n' }, `${tr1(c.value)} ± ${tr1(c.tol ?? 0.01)}`))))) : null,
      it.answer ? h('div', null, h('h3', null, 'Yorum'), it.answer.split(/\n{2,}/).filter((p) => p.trim()).map((p, k) => h('p', { key: k }, p))) : null,
      it.notes?.length ? h('div', null, h('h3', null, 'Notlar'), it.notes.map((n, k) => h('p', { key: k }, `Dikkat: ${n}`))) : null,
      it.rCode?.length ? h('div', null, h('h3', null, 'Hocanın R kodu'), it.rCode.map((c, k) => h('div', { key: k }, h('p', { className: 'small' }, c.title), h('pre', null, c.code)))) : null,
    ) : null);
}

export function LessonSheet({ pack, mode, date }: { pack: LessonPack; mode: SheetMode; date: string }) {
  const shown = new Set<string>();
  return h('html', { lang: 'tr' },
    h('head', null, h('meta', { charSet: 'utf-8' }), h('meta', { name: 'viewport', content: 'width=device-width, initial-scale=1' }),
      h('title', null, `${pack.title} — ${mode === 'foy' ? 'Öğrenci föyü' : 'Çözüm anahtarı'}`), h('style', null, CSS)),
    h('body', null, h('main', null,
      h('h1', null, pack.title),
      pack.course ? h('p', { className: 'sub' }, pack.course) : null,
      h('p', { className: 'sub' }, `${mode === 'foy' ? 'Öğrenci föyü' : 'Çözüm anahtarı (yalnızca öğretmen için)'}${pack.author ? ` · Hazırlayan: ${pack.author}` : ''} · ${date}`),
      pack.description ? h('p', null, pack.description) : null,
      mode === 'foy' ? h('p', { className: 'who' }, 'Ad Soyad: ______________________________   No: ______________   Tarih: ____________') : null,
      pack.items.map((it, i) => h(Item, { key: it.id, it, i, pack, mode, shown })))));
}

export async function renderLessonSheet(pack: LessonPack, mode: SheetMode): Promise<string> {
  const { renderToStaticMarkup } = await import('react-dom/server');
  return `<!doctype html>\n${renderToStaticMarkup(h(LessonSheet, { pack, mode, date: new Date().toLocaleDateString('tr-TR') }))}`;
}

/** Gizli iframe (srcdoc; CSP'de blob: çerçevesi yok) üzerinden yazdırma iletişim kutusunu açar. */
export function printHtml(html: string): void {
  const f = document.createElement('iframe');
  f.setAttribute('aria-hidden', 'true');
  f.setAttribute('data-lesson-print', '1');
  f.setAttribute('sandbox', 'allow-modals allow-same-origin');
  f.style.cssText = 'position:fixed;right:0;bottom:0;width:0;height:0;border:0';
  f.onload = () => { try { f.contentWindow?.focus(); f.contentWindow?.print(); } catch { /* kullanıcı engelledi */ } setTimeout(() => f.remove(), 120_000); };
  f.srcdoc = html;
  document.body.appendChild(f);
}
