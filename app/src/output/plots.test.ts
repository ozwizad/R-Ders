import { createElement } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { describe, expect, it } from 'vitest';
import type { PlotBlock } from '../engine/types';
import { PAL_LIGHT, PAL_SCREEN_DARK, PlotSvg, isWidePlot, plotSize } from './plots';
import { plotToSvgString } from './exportPlot';
import errorbar from './__fixtures__/errorbar.json';
import xy from './__fixtures__/xy.json';
import xyKm from './__fixtures__/xy_km.json';
import xyCat from './__fixtures__/xy_cat.json';
import acf from './__fixtures__/acf.json';
import dendrogram from './__fixtures__/dendrogram.json';
import scattermatrix from './__fixtures__/scattermatrix.json';

const FIX: Record<string, PlotBlock> = { errorbar, xy, xyKm, xyCat, acf, dendrogram, scattermatrix } as unknown as Record<string, PlotBlock>;
const render = (b: PlotBlock, pal = PAL_LIGHT) => renderToStaticMarkup(createElement(PlotSvg, { block: b, pal, number: 1 }));
const mk = (kind: string, data: unknown, extra: Partial<PlotBlock> = {}): PlotBlock => ({ type: 'plot', id: 't', title: 'Deneme <b>&', kind: kind as PlotBlock['kind'], data: data as PlotBlock['data'], ...extra });
const BAD = /NaN|undefined|Infinity|\[object/;
const marks = (svg: string) => (svg.match(/<(rect|circle|path|polyline|polygon)\b/g) ?? []).length;

describe('v0.3 grafik türleri: örnek bloklar', () => {
  for (const [name, b] of Object.entries(FIX)) {
    it(`${name}: çizilir, bozuk metin yok, açık ve koyu temada`, () => {
      for (const pal of [PAL_LIGHT, PAL_SCREEN_DARK]) {
        const svg = render(b, pal);
        expect(svg).toContain('<svg'); expect(svg).toContain('aria-label="Şekil 1. ');
        expect(svg).not.toMatch(BAD); expect(svg).not.toContain('Grafik çizilemedi'); expect(svg).not.toContain('Desteklenmeyen');
        expect(marks(svg)).toBeGreaterThan(3);
      }
    });
  }
  it('başlık kaçışlanır', () => { expect(render(FIX.acf).includes('<b>')).toBe(false); expect(render(mk('acf', { lags: [1], values: [0.2], bound: 0.1 }))).toContain('Deneme &lt;b&gt;&amp;'); });
  it('xy: basamak yolu, censor "+" işaretleri, hlines/vlines etiketleri', () => {
    const svg = render(FIX.xyKm);
    expect(svg).toContain('H'); expect(svg).toContain('1. yıl'); expect(svg).toContain('stroke-dasharray');
    expect((svg.match(/h8M/g) ?? []).length).toBe(2);
    const cc = render(FIX.xy); expect(cc).toContain('UCL'); expect(cc).toContain('LCL'); expect(cc).toContain('CL = 50,0');
  });
  it('xy: xCategories etiketleri eksende', () => { const svg = render(FIX.xyCat); expect(svg).toContain('Oca'); expect(svg).toContain('Ara'); });
  it('acf: sınır çizgileri ve sınır dışı çubuk', () => { const svg = render(FIX.acf); expect(svg).toContain('Güven sınırları'); expect(svg).toContain('sınır dışı'); expect(svg).toContain('Güven sınırı +0.219'); });
  it('errorbar: not ve legend', () => { const svg = render(FIX.errorbar); expect(svg).toContain('Hata çubukları: %95 GA'); expect(svg).toContain('Kadın'); expect(svg).toContain('Erkek'); });
  it('dendrogram: tüm yaprak etiketleri ve boyut', () => {
    const b = FIX.dendrogram; const svg = render(b); const labels = (b.data as { labels: string[] }).labels;
    for (const l of labels) expect(svg).toContain(l);
    expect(plotSize(b).w).toBeGreaterThanOrEqual(640); expect(isWidePlot(b)).toBe(true);
  });
  it('scattermatrix: köşegende değişken adı', () => { const svg = render(FIX.scattermatrix); for (const v of ['mpg', 'hp', 'wt', 'disp']) expect(svg).toContain(v); const sz = plotSize(FIX.scattermatrix); expect(sz.h).toBeGreaterThanOrEqual(sz.w); expect(sz.h - sz.w).toBeLessThan(60); });
});

describe('v0.3 grafik türleri: uç durumlar (çökmemeli)', () => {
  const empties: [string, unknown][] = [
    ['errorbar', { categories: [], series: [] }], ['xy', { series: [] }], ['acf', { lags: [], values: [] }],
    ['dendrogram', { labels: [], merge: [], height: [], order: [] }], ['scattermatrix', { vars: [], data: [] }],
    ['errorbar', {}], ['xy', {}], ['acf', {}], ['dendrogram', {}], ['scattermatrix', {}],
  ];
  it.each(empties)('boş veri: %s', (kind, data) => { const svg = render(mk(kind, data)); expect(svg).toContain('<svg'); expect(svg).not.toMatch(BAD); });

  it('NaN/null değerler (JSON null ve sayı olmayan)', () => {
    const cases: [string, unknown][] = [
      ['errorbar', { categories: ['a', 'b', 'c'], series: [{ name: 's', mean: [1, null, NaN], lower: [0, null, NaN], upper: [2, null, NaN] }] }],
      ['xy', { series: [{ name: 's', x: [1, 2, null, 4, NaN], y: [1, NaN, 3, null, 5], mode: 'linepoints', censor: { x: [NaN], y: [1] } }], hlines: [{ y: NaN, label: 'x' }] }],
      ['acf', { lags: [0, 1, 2, 3], values: [1, NaN, null, 0.3], bound: NaN }],
      ['scattermatrix', { vars: ['a', 'b'], data: [[1, 2, NaN, 4], [2, null, 3, 5]] }],
    ];
    for (const [k, d] of cases) { const svg = render(mk(k, d)); expect(svg).toContain('<svg'); expect(svg).not.toMatch(BAD); }
  });

  it('tek nokta / tek gözlem', () => {
    for (const [k, d] of [
      ['errorbar', { categories: ['a'], series: [{ name: 's', mean: [5], lower: [5], upper: [5] }] }],
      ['xy', { series: [{ name: 's', x: [3], y: [4], mode: 'linepoints' }] }],
      ['acf', { lags: [1], values: [0.4], bound: 0.2 }],
      ['dendrogram', { labels: ['a', 'b'], merge: [[-1, -2]], height: [1.5], order: [1, 2] }],
    ] as [string, unknown][]) { const svg = render(mk(k, d)); expect(svg).not.toMatch(BAD); expect(svg).not.toContain('Grafik çizilemedi'); }
  });

  it('çok uzun etiketler kısaltılır, tam metin <title> içinde kalır', () => {
    const long = 'Çok uzun bir kategori adı '.repeat(8);
    const eb = render(mk('errorbar', { categories: [long, long + '2', 'c', 'd'], series: [{ name: long, mean: [1, 2, 3, 4], lower: [0, 1, 2, 3], upper: [2, 3, 4, 5] }, { name: 's2', mean: [2, 3, 4, 5], lower: [1, 2, 3, 4], upper: [3, 4, 5, 6] }] }, { xLabel: long }));
    expect(eb.includes(`>${long}</text>`)).toBe(false); expect(eb).toContain('…');
    const dg = render(mk('dendrogram', { labels: [long, 'b', 'c'], merge: [[-2, -3], [-1, 1]], height: [1, 2], order: [1, 2, 3] }));
    expect(dg).toContain('…'); expect(dg).toContain(long);
    expect(plotSize(mk('dendrogram', { labels: [long, 'b', 'c'], merge: [[-2, -3], [-1, 1]], height: [1, 2], order: [1, 2, 3] })).h).toBeLessThan(600);
  });

  it('2000 nokta: hızlı ve sınırlı büyüklükte', () => {
    const n = 2000; const xs = Array.from({ length: n }, (_, i) => i + 1); const ys = xs.map((i) => Math.sin(i / 40) + (i % 7) / 10);
    const t0 = performance.now();
    const a = render(mk('xy', { series: [{ name: 's', x: xs, y: ys, mode: 'linepoints' }, { name: 'k', x: xs, y: ys.map((v) => v + 1), mode: 'step' }] }));
    const b = render(mk('acf', { lags: xs, values: ys.map((v) => v / 3), bound: 0.1 }));
    const c = render(mk('scattermatrix', { vars: ['a', 'b', 'c', 'd', 'e', 'f'], data: Array.from({ length: 6 }, (_, j) => ys.map((v, i) => v * (j + 1) + (i % 5))) }));
    const e = render(mk('errorbar', { categories: xs.map(String), series: [{ name: 's', mean: ys, lower: ys.map((v) => v - 1), upper: ys.map((v) => v + 1) }] }));
    expect(performance.now() - t0).toBeLessThan(8000);
    for (const s of [a, b, c, e]) { expect(s).not.toMatch(BAD); expect(s.length).toBeLessThan(2_500_000); }
    expect((c.match(/<circle/g) ?? []).length).toBeLessThanOrEqual(30 * 250 + 5);
  });

  it('dendrogram: 400 yaprak ~ genişlik üst sınırı, etiket seyreltme', () => {
    const n = 400; const merge: [number, number][] = []; const height: number[] = [];
    merge.push([-1, -2]); height.push(1);
    for (let i = 3; i <= n; i++) { merge.push([-i, i - 2]); height.push(i); }
    const d = { labels: Array.from({ length: n }, (_, i) => `g${i + 1}`), merge, height, order: Array.from({ length: n }, (_, i) => i + 1) };
    const b = mk('dendrogram', d); const { w } = plotSize(b);
    expect(w).toBe(3200);
    const svg = render(b); expect(svg).not.toMatch(BAD); expect((svg.match(/rotate\(-90\)/g) ?? []).length).toBeLessThanOrEqual(200);
  });

  it('dendrogram: geçersiz merge -> hata metni (çökmez)', () => {
    const svg = render(mk('dendrogram', { labels: ['a', 'b'], merge: [[-1, 5]], height: [1], order: [1, 2] }));
    expect(svg).toContain('Grafik çizilemedi');
  });
  it('dendrogram: 0 tabanlı order da kabul edilir', () => {
    const svg = render(mk('dendrogram', { labels: ['a', 'b', 'c'], merge: [[-2, -3], [-1, 1]], height: [1, 2], order: [0, 1, 2] }));
    expect(svg).not.toContain('Grafik çizilemedi');
  });
});

describe('dışa aktarma', () => {
  it('SVG metni boyutları doğal ölçüde yazar (dendrogram geniş, diğerleri 640x400)', async () => {
    const dg = await plotToSvgString(FIX.dendrogram, 2); const { w, h } = plotSize(FIX.dendrogram, { number: 2 });
    expect(dg).toContain(`width="${w}" height="${h}"`); expect(dg).not.toMatch(BAD);
    const eb = await plotToSvgString(FIX.errorbar, 3); expect(eb).toContain('width="720" height="450"');
    const sm = await plotToSvgString(FIX.scattermatrix); const s = plotSize(FIX.scattermatrix, {}); expect(sm).toContain(`width="${s.w}" height="${s.h}"`);
  });
  it('standart türlerde dışa aktarma boyutu 720x450', () => { expect(plotSize(mk('bar', { categories: [], series: [] }))).toEqual({ w: 720, h: 450 }); });
});

const noPoint = /\d,\d/;
describe('SPSS grafik görünümü', () => {
  const bar2 = mk('bar', { legendTitle: 'cinsiyet', categories: ['A', 'B', 'C'], series: [{ name: 'Kadın', values: [1.5, 2.5, 3], lower: [1, 2, 2.5], upper: [2, 3, 3.5] }, { name: 'Erkek', values: [2, 1, 4] }] }, { title: 'Çubuk deneme', xLabel: 'bölüm', yLabel: 'Ortalama: not' });
  it('tek başlık (SPSS: kalın ortalanmış) ve lejant başlığı = gruplama değişkeni, lejant çizim kutusunun dışında', () => {
    const svg = render(bar2);
    expect((svg.match(/Çubuk deneme/g) ?? []).length).toBe(3); // aria-label + <title> + tek görünür başlık
    expect(svg).toContain('font-weight="700"'); expect(svg).toContain('cinsiyet');
    const frame = /<rect x="([\d.]+)" y="[\d.]+" width="([\d.]+)"[^>]*stroke="#8A9199"/.exec(svg)!;
    const right = Number(frame[1]) + Number(frame[2]); const leg = /translate\(([\d.]+) [\d.]+\)"><text[^>]*font-weight="700"[^>]*><title>cinsiyet/.exec(svg)!;
    expect(Number(leg[1])).toBeGreaterThan(right);
    expect(svg).toContain('Hata çubukları: %95 GA');
  });
  it('APA stili: Şekil n + italik başlık SVG içinde; none: başlık yok', () => {
    const apa = renderToStaticMarkup(createElement(PlotSvg, { block: bar2, pal: PAL_LIGHT, number: 3, titleMode: 'apa' }));
    expect(apa).toContain('Şekil 3</text>'); expect(apa).toContain('font-style="italic"');
    const none = renderToStaticMarkup(createElement(PlotSvg, { block: bar2, pal: PAL_LIGHT, number: 3, titleMode: 'none' }));
    expect(none).not.toContain('font-weight="700"><title>'); expect((none.match(/>Çubuk deneme</g) ?? []).length).toBe(0);
  });
  it('duyarlı boyut: 360-760 arası kısıtlanır, en-boy oranı sabit', () => {
    const b = mk('bar', { categories: ['a'], series: [{ name: 's', values: [1] }] });
    expect(plotSize(b, { width: 100 })).toEqual({ w: 360, h: 225 }); expect(plotSize(b, { width: 5000 })).toEqual({ w: 760, h: 475 });
    const s = plotSize(b, { width: 500 }); expect(s.h / s.w).toBeCloseTo(0.625, 2);
    expect(renderToStaticMarkup(createElement(PlotSvg, { block: b, pal: PAL_LIGHT, width: 500 }))).toContain('viewBox="0 0 500 313"');
  });
  it('kutu grafiği: aykırı ○ + satır no, uç ✱ + satır no, çakışan etiketler birleşir, tek renk', () => {
    const d = { groups: [{ name: 'A', min: 1, q1: 2, median: 3, q3: 4, max: 5, outliers: [{ value: 9, row: 65, extreme: false }, { value: 9.05, row: 81, extreme: false }, { value: 20, row: 7, extreme: true }] }, { name: 'B', min: 1, q1: 2, median: 3, q3: 4, max: 5, outliers: [] }] };
    const svg = render(mk('box', d, { yLabel: 'y' }));
    expect(svg).toContain('65, 81'); expect(svg).toContain('>7</text>'); expect(svg).toContain('Uç değer: 20'); expect(svg).toContain('Aykırı değer: 9');
    expect((svg.match(/<circle/g) ?? []).length).toBe(2);
    expect((svg.match(/fill="#1F5FA8" fill-opacity="0.45"/g) ?? []).length).toBe(2);
  });
  it('histogram: boşluksuz çubuk ve sağda Ortalama/Std. Sapma/N kutusu', () => {
    const svg = render(mk('histogram', { breaks: [0, 10, 20, 30], counts: [3, 8, 2], normal: { x: [0, 15, 30], y: [1, 6, 1] }, mean: 59.8, sd: 10.857, n: 13 }));
    expect(svg).toContain('Ortalama = 59.80'); expect(svg).toContain('Std. Sapma = 10.86'); expect(svg).toContain('N = 13');
    const xs = [...svg.matchAll(/<rect x="([\d.]+)" y="[\d.]+" width="([\d.]+)"[^>]*fill-opacity="0.85"/g)].map((m) => [Number(m[1]), Number(m[2])]);
    expect(xs.length).toBe(3); expect(xs[0][0] + xs[0][1]).toBeCloseTo(xs[1][0], 3);
  });
  it('xy: GA bandı tek lejant girdisi, x ekseni veri sonunda biter, gözlenen düz/uyum ince/öngörü kesikli', () => {
    const x = Array.from({ length: 110 }, (_, i) => i + 1); const fx = [110, 111, 112, 113, 114, 115];
    const b = mk('xy', { series: [{ name: 'Gözlenen', x, y: x.map((v) => Math.sin(v / 9)), mode: 'line' }, { name: 'Uyum', x, y: x.map((v) => Math.sin(v / 9) + 0.1), mode: 'line', thin: true }, { name: 'Öngörü', x: fx, y: fx.map(() => 0.5), mode: 'line', dash: true }], bands: [{ name: '%95 GA', x: fx.slice(1), lower: [0, 0, 0, 0, 0], upper: [1, 1.1, 1.2, 1.3, 1.4] }] });
    const svg = render(b);
    expect((svg.match(/%95 GA/g) ?? []).length).toBeGreaterThanOrEqual(2); // lejant girdisi + <title>
    expect((svg.match(/>%95 GA<\/text>/g) ?? []).length).toBe(1);
    expect(svg).toContain('<polygon'); expect(svg).toContain('stroke-width="1.1"'); expect(svg).toContain('stroke-dasharray="7 4"');
    expect(svg).not.toContain('>150</text>'); expect(svg).not.toContain('>120</text>'); expect(svg).toMatch(/L607 /); // son nokta çizim kutusunun sağ kenarında
    expect(svg).not.toMatch(BAD);
  });
  it('acf: y ekseni -1…1 sabit', () => {
    const svg = render(mk('acf', { lags: [1, 2, 3], values: [0.2, -0.1, 0.05], bound: 0.3 }));
    expect(svg).toContain('>-1.0</text>'); expect(svg).toContain('>1.0</text>'); expect(svg).toContain('>0.5</text>');
  });
  it('tüm eksenlerde ondalık nokta (virgül yok)', () => {
    const svgs = [FIX.acf, FIX.errorbar, FIX.xy, FIX.xyKm,
      mk('scatter', { series: [{ name: 's', x: [0.1, 0.2, 0.35], y: [0.01, 0.02, 0.03] }], fit: null }),
      mk('histogram', { breaks: [0, 0.5, 1], counts: [1, 2], mean: 0.5, sd: 0.1, n: 3 }), mk('qq', { theoretical: [-1, 0, 1], sample: [-0.5, 0.1, 0.7], line: { x: [-1, 1], y: [-0.5, 0.7] } })].map((b) => render(b));
    for (const svg of svgs) { const texts = [...svg.matchAll(/<text[^>]*>([^<]*)<\/text>/g)].map((m) => m[1]).filter((t) => /^[-−+]?[\d.,]+$/.test(t)); expect(texts.filter((t) => noPoint.test(t))).toEqual([]); }
    expect(render(mk('scatter', { series: [{ name: 's', x: [0.1, 0.2, 0.35], y: [0.01, 0.02, 0.03] }], fit: null }))).toContain('>0.3</text>');
  });
  it('lejant: çok uzun grup adı kısaltılır, koyu temada render', () => {
    const svg = render(mk('line', { legendTitle: 'Çok uzun bir gruplama değişkeni adı burada', categories: ['a', 'b'], series: [{ name: 'x'.repeat(60), values: [1, 2] }, { name: 'y', values: [2, 1] }] }), PAL_SCREEN_DARK);
    expect(svg).toContain('…'); expect(svg).not.toMatch(BAD);
  });
  it('pasta grafiği: lejant sağda, başlık var', () => {
    const svg = render(mk('pie', { categories: ['a', 'b', 'c'], values: [3, 2, 1] }, { xLabel: 'grup' })); expect(svg).toContain('grup'); expect(svg).not.toMatch(BAD);
  });
});
