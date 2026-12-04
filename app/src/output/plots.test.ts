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
  it('acf: sınır çizgileri ve sınır dışı çubuk', () => { const svg = render(FIX.acf); expect(svg).toContain('+0,219'); expect(svg).toContain('−0,219'); expect(svg).toContain('sınır dışı'); });
  it('errorbar: not ve legend', () => { const svg = render(FIX.errorbar); expect(svg).toContain('Ortalama ve %95 GA'); expect(svg).toContain('Kadın'); expect(svg).toContain('Erkek'); });
  it('dendrogram: tüm yaprak etiketleri ve boyut', () => {
    const b = FIX.dendrogram; const svg = render(b); const labels = (b.data as { labels: string[] }).labels;
    for (const l of labels) expect(svg).toContain(l);
    expect(plotSize(b).w).toBeGreaterThanOrEqual(640); expect(isWidePlot(b)).toBe(true);
  });
  it('scattermatrix: köşegende değişken adı', () => { const svg = render(FIX.scattermatrix); for (const v of ['mpg', 'hp', 'wt', 'disp']) expect(svg).toContain(v); expect(plotSize(FIX.scattermatrix).w).toBe(plotSize(FIX.scattermatrix).h); });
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
    const dg = await plotToSvgString(FIX.dendrogram, 2); const { w, h } = plotSize(FIX.dendrogram);
    expect(dg).toContain(`width="${w}" height="${h}"`); expect(dg).not.toMatch(BAD);
    const eb = await plotToSvgString(FIX.errorbar, 3); expect(eb).toContain('width="640" height="400"');
    const sm = await plotToSvgString(FIX.scattermatrix); const s = plotSize(FIX.scattermatrix); expect(sm).toContain(`width="${s.w}" height="${s.h}"`);
  });
  it('mevcut türler değişmedi: boyut 640x400', () => { expect(plotSize(mk('bar', { categories: [], series: [] }))).toEqual({ w: 640, h: 400 }); });
});
