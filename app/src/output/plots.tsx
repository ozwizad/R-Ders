import { useEffect, useRef, useState } from 'react';
import type { ReactElement } from 'react';
import type { ACFData, BarData, BoxData, DendrogramData, ErrorBarData, HistogramData, LineData, PieData, PlotBlock, QQData, ScatterData, ScatterMatrixData, ScreeData, XYData } from '../engine/types';
import { ErrorBoundary } from '../components/ErrorBoundary';
import { niceTicks, tickLabel } from '../lib/ticks';
import { DARK, LIGHT } from '../lib/tokens';

/**
 * SPSS Output Viewer görünümlü grafikler (docs/cikti-gorunumu.md, bölüm 3).
 * Çizim iki aşamalıdır: her tür önce "plan" üretir (eksen etiketleri, lejant, dipnot -> kenar boşlukları),
 * sonra kenar boşlukları bilinince çizer. Böylece lejant çizim kutusunun dışında, eksen başlıkları eksene yakın olur.
 */
export interface Pal { fg: string; muted: string; grid: string; bg: string; series: string[]; plot?: string; frame?: string }
/** SPSS'in varsayılan şablonuna yakın, renk körü dostu sıra: mavi, turuncu, yeşil, mor, kırmızı, gri-kahve (+2). */
export const SERIES_LIGHT = ['#1F5FA8', '#D2690A', '#2E8B57', '#7B52A8', '#C9302C', '#8A7360', '#4F4F4F', '#9C8A00'];
export const SERIES_DARK = ['#6FA8E8', '#F0A04B', '#5BC48A', '#B793E0', '#F07C76', '#C2A68E', '#B8B8B8', '#D6C84A'];
export const PAL_LIGHT: Pal = { fg: '#22262B', muted: '#4F565E', grid: '#E3E6EA', bg: '#FFFFFF', plot: '#FFFFFF', frame: '#8A9199', series: SERIES_LIGHT };
export const PAL_SCREEN_LIGHT: Pal = { fg: LIGHT.fg, muted: LIGHT.muted, grid: '#E3E6EA', bg: LIGHT.panel, plot: '#FFFFFF', frame: '#8A9199', series: SERIES_LIGHT };
export const PAL_SCREEN_DARK: Pal = { fg: DARK.fg, muted: DARK.muted, grid: '#383D42', bg: DARK.panel, plot: '#212428', frame: '#6B7279', series: SERIES_DARK };

/** Dışa aktarma boyutu (sabit); ekranda genişlik çıktı panelinden gelir (MIN_W..MAX_W). */
export const W = 720;
export const H = 450;
export const MIN_W = 360;
export const MAX_W = 760;
const ASPECT = H / W;
const FONT = "'Segoe UI', system-ui, -apple-system, Arial, sans-serif";

export type TitleMode = 'spss' | 'apa' | 'none';

const lin = (d0: number, d1: number, r0: number, r1: number) => (v: number) => (d1 === d0 ? (r0 + r1) / 2 : r0 + ((v - d0) / (d1 - d0)) * (r1 - r0));
/** Sayı metni: her zaman ondalık NOKTA (tüm uygulamada tek kural). */
const fmt = (n: number, d = 3) => (Number.isFinite(n) ? String(Math.round(n * 10 ** d) / 10 ** d) : '');
const trunc = (s: string, n: number) => (s.length > n ? `${s.slice(0, Math.max(1, n - 1))}…` : s);
const finite = (a: (number | null | undefined)[]) => a.filter((x): x is number => typeof x === 'number' && Number.isFinite(x));
const nf = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v);
const arr = <T,>(a: T[] | null | undefined): T[] => (Array.isArray(a) ? a : []);
const stepFor = (n: number, max: number) => Math.max(1, Math.ceil(n / max));
const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v));
const col = (pal: Pal, i: number) => pal.series[((i % pal.series.length) + pal.series.length) % pal.series.length];

/** Veri aralığında biten "güzel" tikler (ekseni gereksiz uzatmaz). */
function exactTicks(lo: number, hi: number, count: number) {
  const s = niceTicks(lo, hi, count);
  if (!(hi > lo)) return s;
  const eps = (hi - lo) * 1e-9;
  const ticks = s.ticks.filter((t) => t >= lo - eps && t <= hi + eps);
  return ticks.length >= 2 ? { min: lo, max: hi, step: s.step, ticks } : s;
}

// ------------------------------------------------------------------ yerleşim
interface LegendEntry { label: string; color: string; kind: 'box' | 'line' | 'dash' | 'marker' | 'band' | 'conf'; shape?: number; thin?: boolean }
interface LegendSpec { title?: string; entries: LegendEntry[] }
interface Spec {
  yTicks?: string[]; yLabel?: string; xLabel?: string; xCats?: string[];
  legend?: LegendSpec; stats?: string[]; foot?: string; bare?: boolean; noFrame?: boolean; fixedPlotH?: number;
}
interface Lay {
  w: number; h: number; left: number; right: number; top: number; bottom: number;
  tickW: number; yTitleX: number; xTitleY: number; rot: boolean; side: number; sideX: number; titleH: number; foot?: string; xLabel?: string; yLabel?: string;
  legend?: LegendSpec; stats?: string[];
}
const legendWidth = (lg: LegendSpec, w: number) => {
  const longest = Math.max(lg.title ? lg.title.length * 7 : 0, ...lg.entries.map((e) => e.label.length * 6.3 + 28));
  return clamp(Math.ceil(longest) + 6, 84, Math.max(96, Math.floor(w * 0.3)));
};
const statsWidth = (s: string[]) => Math.ceil(Math.max(...s.map((t) => t.length)) * 6.6) + 20;

function makeLayout(w: number, h: number, titleH: number, spec: Spec): Lay {
  const tickW = spec.yTicks?.length ? Math.max(12, ...spec.yTicks.map((s) => s.length * 6.7)) : 0;
  const side = spec.legend ? legendWidth(spec.legend, w) : spec.stats ? statsWidth(spec.stats) : 0;
  const left = spec.bare ? 14 : 8 + (spec.yLabel ? 18 : 0) + tickW + 10;
  const right = w - 14 - (side ? side + 14 : 0);
  const top = titleH + 12;
  const cats = spec.xCats ?? [];
  const slot = (right - left) / Math.max(1, cats.length);
  const rot = cats.length > 3 && cats.some((c) => c.length * 6.4 > slot * 0.95);
  const rotExtra = rot ? Math.min(46, Math.max(...cats.map((c) => Math.min(c.length, 14))) * 3.4 + 6) : 0;
  const xAxisH = spec.bare ? 8 : 24 + rotExtra + (spec.xLabel ? 22 : 0);
  const footH = spec.foot ? 22 : 0;
  let bottom = spec.fixedPlotH ? top + spec.fixedPlotH : h - footH - xAxisH - 4;
  bottom = Math.max(bottom, top + 80);
  return {
    w, h, left, right, top, bottom, tickW, yTitleX: left - 8 - tickW - 9, xTitleY: bottom + 24 + rotExtra + 11, rot, side, sideX: right + 14, titleH,
    foot: spec.foot, xLabel: spec.xLabel, yLabel: spec.yLabel, legend: spec.legend, stats: spec.stats,
  };
}

interface Plan { spec: Spec; draw: (L: Lay) => ReactElement }
interface Ctx { w: number; h: number; yc: number; xc: number }

// ------------------------------------------------------------------ ortak parçalar
function Frame({ L, pal }: { L: Lay; pal: Pal }) {
  return <rect x={L.left} y={L.top} width={L.right - L.left} height={L.bottom - L.top} fill={pal.plot ?? pal.bg} stroke={pal.frame ?? pal.muted} strokeWidth={1} />;
}
/** Yalnız yatay ızgara + y tik etiketleri + eksen başlığı. */
function YAxis({ pal, L, ticks, step, y, label }: { pal: Pal; L: Lay; ticks: number[]; step: number; y: (v: number) => number; label?: string }) {
  return (
    <g>
      {ticks.map((t) => (
        <g key={t}>
          <line x1={L.left} x2={L.right} y1={y(t)} y2={y(t)} stroke={pal.grid} strokeWidth={1} />
          <line x1={L.left - 4} x2={L.left} y1={y(t)} y2={y(t)} stroke={pal.frame ?? pal.muted} />
          <text x={L.left - 8} y={y(t)} fontSize={12} fill={pal.muted} textAnchor="end" dominantBaseline="middle">{tickLabel(t, step)}</text>
        </g>
      ))}
      {label && <text transform={`translate(${L.yTitleX} ${(L.top + L.bottom) / 2}) rotate(-90)`} fontSize={13} fill={pal.fg} textAnchor="middle">{trunc(label, Math.max(12, Math.floor((L.bottom - L.top) / 7)))}</text>}
    </g>
  );
}
const yLabels = (ticks: number[], step: number) => ticks.map((t) => tickLabel(t, step));
function XTitle({ pal, L }: { pal: Pal; L: Lay }) {
  return L.xLabel ? <text x={(L.left + L.right) / 2} y={L.xTitleY} fontSize={13} fill={pal.fg} textAnchor="middle">{trunc(L.xLabel, Math.max(12, Math.floor((L.right - L.left) / 7)))}</text> : null;
}
function XAxisNum({ pal, L, ticks, step, x }: { pal: Pal; L: Lay; ticks: number[]; step: number; x: (v: number) => number }) {
  return (
    <g>
      {ticks.map((t) => (
        <g key={t}><line x1={x(t)} x2={x(t)} y1={L.bottom} y2={L.bottom + 4} stroke={pal.frame ?? pal.muted} />
          <text x={x(t)} y={L.bottom + 18} fontSize={12} fill={pal.muted} textAnchor="middle">{tickLabel(t, step)}</text></g>
      ))}
      <XTitle pal={pal} L={L} />
    </g>
  );
}
function XAxisCat({ pal, L, cats, x, bw }: { pal: Pal; L: Lay; cats: string[]; x: (i: number) => number; bw: number }) {
  const st = L.rot ? 1 : stepFor(cats.length, Math.max(2, Math.floor((L.right - L.left) / 42)));
  return (
    <g>
      {cats.map((c, i) => (i % st === 0 ? (
        <text key={i} x={x(i)} y={L.bottom + 18} fontSize={12} fill={pal.muted} textAnchor={L.rot ? 'end' : 'middle'}
          transform={L.rot ? `rotate(-30 ${x(i)} ${L.bottom + 18})` : undefined}><title>{c}</title>{trunc(c, L.rot ? 14 : Math.max(5, Math.floor(bw * st / 6.4)))}</text>
      ) : null))}
      <XTitle pal={pal} L={L} />
    </g>
  );
}
function Marker({ shape, x, y, r, fill, opacity = 1, children }: { shape: number; x: number; y: number; r: number; fill: string; opacity?: number; children?: ReactElement }) {
  const s = ((shape % 4) + 4) % 4;
  if (s === 0) return <circle cx={x} cy={y} r={r} fill={fill} fillOpacity={opacity}>{children}</circle>;
  if (s === 1) return <rect x={x - r * 0.9} y={y - r * 0.9} width={r * 1.8} height={r * 1.8} fill={fill} fillOpacity={opacity}>{children}</rect>;
  if (s === 2) return <polygon points={`${x},${y - r * 1.15} ${x + r * 1.1},${y + r * 0.85} ${x - r * 1.1},${y + r * 0.85}`} fill={fill} fillOpacity={opacity}>{children}</polygon>;
  return <polygon points={`${x},${y - r * 1.2} ${x + r * 1.1},${y} ${x},${y + r * 1.2} ${x - r * 1.1},${y}`} fill={fill} fillOpacity={opacity}>{children}</polygon>;
}
/** Çizim kutusunun sağında, dışında lejant (başlık = gruplama değişkeni adı). */
function Legend({ pal, L }: { pal: Pal; L: Lay }) {
  const lg = L.legend; if (!lg) return null;
  const chars = Math.max(4, Math.floor((L.side - 28) / 6.3));
  const y0 = L.top + 4;
  return (
    <g transform={`translate(${L.sideX} ${y0})`}>
      {lg.title && <text x={0} y={10} fontSize={12} fontWeight={700} fill={pal.fg}><title>{lg.title}</title>{trunc(lg.title, Math.max(5, Math.floor(L.side / 7)))}</text>}
      {lg.entries.map((e, i) => {
        const yy = (lg.title ? 30 : 10) + i * 19;
        return (
          <g key={i} transform={`translate(0 ${yy})`}>
            {e.kind === 'box' && <rect x={0} y={-8} width={12} height={12} fill={e.color} />}
            {e.kind === 'band' && <rect x={0} y={-7} width={18} height={11} fill={e.color} fillOpacity={0.25} stroke={e.color} strokeOpacity={0.5} />}
            {(e.kind === 'line' || e.kind === 'marker') && <line x1={0} x2={18} y1={-2} y2={-2} stroke={e.color} strokeWidth={e.thin ? 1.2 : 2} />}
            {e.kind === 'marker' && <Marker shape={e.shape ?? 0} x={9} y={-2} r={3.6} fill={e.color} />}
            {(e.kind === 'dash' || e.kind === 'conf') && <line x1={0} x2={18} y1={-2} y2={-2} stroke={e.color} strokeWidth={e.kind === 'conf' ? 1.4 : 2} strokeDasharray="5 3" />}
            <text x={25} y={0} fontSize={12} fill={pal.fg}><title>{e.label}</title>{trunc(e.label, chars)}</text>
          </g>
        );
      })}
    </g>
  );
}
function StatsBox({ pal, L }: { pal: Pal; L: Lay }) {
  if (!L.stats?.length) return null;
  return (
    <g transform={`translate(${L.sideX} ${L.top + 4})`}>
      <rect width={L.side} height={L.stats.length * 18 + 10} fill={pal.plot ?? pal.bg} stroke={pal.frame ?? pal.muted} />
      {L.stats.map((t, i) => <text key={i} x={9} y={19 + i * 18} fontSize={12} fill={pal.fg}>{t}</text>)}
    </g>
  );
}
const seriesLegend = (names: string[], pal: Pal, title: string | undefined, kind: LegendEntry['kind'], dashOf?: (i: number) => boolean): LegendSpec => ({
  title: title || undefined,
  entries: names.map((n, i) => ({ label: n, color: col(pal, i), kind: dashOf?.(i) ? 'dash' : kind, shape: i })),
});
const legendTitleOf = (d: unknown): string | undefined => { const t = (d as { legendTitle?: unknown } | null)?.legendTitle; return typeof t === 'string' && t ? t : undefined; };

// ------------------------------------------------------------------ türler
function planHistogram(d: HistogramData, p: PlotBlock, pal: Pal, c: Ctx): Plan {
  const br = arr(d.breaks); const lo = br[0], hi = br[br.length - 1];
  const xs = niceTicks(lo, hi, c.xc);
  const ymax = Math.max(1, ...arr(d.counts), ...(d.normal ? finite(d.normal.y) : []));
  const ys = niceTicks(0, ymax, c.yc);
  const stats = [nf(d.mean) ? `Ortalama = ${d.mean.toFixed(2)}` : '', nf(d.sd) ? `Std. Sapma = ${d.sd.toFixed(2)}` : '', nf(d.n) ? `N = ${d.n}` : ''].filter(Boolean);
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: p.yLabel ?? 'Frekans', xLabel: p.xLabel, stats: stats.length ? stats : undefined },
    draw: (L) => {
      const x = lin(xs.min, xs.max, L.left, L.right); const y = lin(ys.min, ys.max, L.bottom, L.top);
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel ?? 'Frekans'} />
          {arr(d.counts).map((cn, i) => (
            <rect key={i} x={x(br[i])} y={y(cn)} width={Math.max(0, x(br[i + 1]) - x(br[i]))} height={Math.max(0, y(0) - y(cn))} fill={col(pal, 0)} fillOpacity={0.85} stroke={pal.fg} strokeOpacity={0.55} strokeWidth={0.8}><title>{`${fmt(br[i])}–${fmt(br[i + 1])}: ${cn}`}</title></rect>
          ))}
          {d.normal && <polyline fill="none" stroke={pal.fg} strokeWidth={1.8} points={arr(d.normal.x).map((v, i) => `${x(v)},${y(d.normal!.y[i])}`).join(' ')} />}
          <XAxisNum pal={pal} L={L} ticks={xs.ticks} step={xs.step} x={x} />
        </>
      );
    },
  };
}

function planBars(d: BarData, p: PlotBlock, pal: Pal, c: Ctx): Plan {
  const series = arr(d.series); const cats = arr(d.categories).map(String);
  const all = series.flatMap((s) => [...finite(s.values), ...finite(s.upper ?? []), ...finite(s.lower ?? [])]);
  const ys = niceTicks(Math.min(0, ...all), Math.max(0, ...all, 1), c.yc);
  const hasEb = series.some((s) => finite(s.upper ?? []).length > 0);
  const k = Math.max(1, series.length);
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: p.yLabel, xLabel: p.xLabel, xCats: cats, legend: series.length > 1 ? seriesLegend(series.map((s) => String(s.name)), pal, legendTitleOf(d), 'box') : undefined, foot: hasEb ? 'Hata çubukları: %95 GA' : undefined },
    draw: (L) => {
      const y = lin(ys.min, ys.max, L.bottom, L.top); const n = cats.length; const bw = (L.right - L.left) / Math.max(1, n);
      const cx = (i: number) => L.left + bw * (i + 0.5); const gw = bw * 0.72; const w1 = gw / k;
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
          {series.map((s, si) => arr(s.values).map((v, i) => (!nf(v) ? null : (
            <g key={`${si}-${i}`}>
              <rect x={cx(i) - gw / 2 + si * w1 + (k > 1 ? 0.5 : 0)} y={Math.min(y(v), y(0))} width={Math.max(1, w1 - (k > 1 ? 1 : 0))} height={Math.abs(y(0) - y(v))} fill={col(pal, si)}><title>{`${cats[i]}${k > 1 ? ` / ${s.name}` : ''}: ${fmt(v)}`}</title></rect>
              {nf(s.lower?.[i]) && nf(s.upper?.[i]) && (() => {
                const xm = cx(i) - gw / 2 + si * w1 + w1 / 2; const cap = Math.min(5, w1 / 3);
                return <g stroke={pal.fg} strokeWidth={1.3}><line x1={xm} x2={xm} y1={y(s.lower![i]!)} y2={y(s.upper![i]!)} /><line x1={xm - cap} x2={xm + cap} y1={y(s.upper![i]!)} y2={y(s.upper![i]!)} /><line x1={xm - cap} x2={xm + cap} y1={y(s.lower![i]!)} y2={y(s.lower![i]!)} /></g>;
              })()}
            </g>
          ))))}
          <line x1={L.left} x2={L.right} y1={y(0)} y2={y(0)} stroke={pal.fg} strokeWidth={1} />
          <XAxisCat pal={pal} L={L} cats={cats} x={cx} bw={bw} />
        </>
      );
    },
  };
}

function planPie(d: PieData, p: PlotBlock, pal: Pal): Plan {
  const cats = arr(d.categories).map(String); const vals = arr(d.values);
  const total = vals.reduce((a, b) => a + (b > 0 ? b : 0), 0) || 1;
  return {
    spec: { bare: true, noFrame: true, legend: { title: p.xLabel || undefined, entries: cats.slice(0, 14).map((cn, i) => ({ label: cn, color: col(pal, i), kind: 'box' as const })) } },
    draw: (L) => {
      const cx = (L.left + L.right) / 2; const cy = (L.top + L.bottom) / 2; const r = Math.max(30, Math.min(L.right - L.left, L.bottom - L.top) / 2 - 8);
      let a0 = -Math.PI / 2;
      const slices = vals.map((v, i) => {
        const frac = Math.max(0, v) / total; const a1 = a0 + frac * 2 * Math.PI; const large = a1 - a0 > Math.PI ? 1 : 0;
        const pt = (a: number) => `${cx + r * Math.cos(a)},${cy + r * Math.sin(a)}`;
        const path = frac >= 0.9999 ? `M ${cx - r} ${cy} A ${r} ${r} 0 1 1 ${cx + r} ${cy} A ${r} ${r} 0 1 1 ${cx - r} ${cy} Z` : `M ${cx},${cy} L ${pt(a0)} A ${r} ${r} 0 ${large} 1 ${pt(a1)} Z`;
        const mid = (a0 + a1) / 2; const lab = { x: cx + r * 0.62 * Math.cos(mid), y: cy + r * 0.62 * Math.sin(mid) };
        a0 = a1; return { path, frac, lab, i };
      });
      return (
        <>
          {slices.map((s) => (
            <g key={s.i}><path d={s.path} fill={col(pal, s.i)} stroke={pal.bg} strokeWidth={2}><title>{`${cats[s.i]}: ${fmt(vals[s.i])} (%${fmt(s.frac * 100, 1)})`}</title></path>
              {s.frac > 0.04 && <text x={s.lab.x} y={s.lab.y} fontSize={12} fontWeight={600} textAnchor="middle" dominantBaseline="middle" fill="#fff" stroke="#00000088" strokeWidth={0.5} paintOrder="stroke">{`%${fmt(s.frac * 100, 1)}`}</text>}</g>
          ))}
        </>
      );
    },
  };
}

/** Çakışan satır numarası etiketlerini birleştirir ("65, 81"). */
function clusterLabels(items: { y: number; row: number }[], gap = 11) {
  const s = [...items].sort((a, b) => a.y - b.y); const out: { y: number; text: string }[] = []; let cur: typeof s = [];
  const flush = () => { if (!cur.length) return; const rows = cur.map((o) => o.row).sort((a, b) => a - b).map(String); out.push({ y: cur.reduce((a, o) => a + o.y, 0) / cur.length, text: rows.length > 4 ? `${rows.slice(0, 3).join(', ')} +${rows.length - 3}` : rows.join(', ') }); cur = []; };
  for (const it of s) { if (cur.length && it.y - cur[cur.length - 1].y >= gap) flush(); cur.push(it); }
  flush(); return out;
}
function planBox(d: BoxData, p: PlotBlock, pal: Pal, c: Ctx): Plan {
  const groups = arr(d.groups);
  const vals = groups.flatMap((g) => [g.min, g.max, ...arr(g.outliers).map((o) => o.value)]);
  const ys = niceTicks(Math.min(...finite(vals)), Math.max(...finite(vals)), c.yc);
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: p.yLabel, xLabel: p.xLabel, xCats: groups.map((g) => String(g.name)) },
    draw: (L) => {
      const y = lin(ys.min, ys.max, L.bottom, L.top); const n = groups.length; const bw = (L.right - L.left) / Math.max(1, n);
      const cx = (i: number) => L.left + bw * (i + 0.5); const w = Math.min(70, bw * 0.5);
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
          {groups.map((g, i) => (
            <g key={i} stroke={pal.fg} strokeWidth={1.2}>
              <line x1={cx(i)} x2={cx(i)} y1={y(g.max)} y2={y(g.q3)} /><line x1={cx(i)} x2={cx(i)} y1={y(g.q1)} y2={y(g.min)} />
              <line x1={cx(i) - w / 4} x2={cx(i) + w / 4} y1={y(g.max)} y2={y(g.max)} /><line x1={cx(i) - w / 4} x2={cx(i) + w / 4} y1={y(g.min)} y2={y(g.min)} />
              <rect x={cx(i) - w / 2} y={y(g.q3)} width={w} height={Math.max(1, y(g.q1) - y(g.q3))} fill={col(pal, 0)} fillOpacity={0.45}>
                <title>{`${g.name}: min ${fmt(g.min)}, Q1 ${fmt(g.q1)}, medyan ${fmt(g.median)}, Q3 ${fmt(g.q3)}, maks ${fmt(g.max)}`}</title></rect>
              <line x1={cx(i) - w / 2} x2={cx(i) + w / 2} y1={y(g.median)} y2={y(g.median)} strokeWidth={3} />
              {arr(g.outliers).map((o, k) => {
                const yy = y(o.value);
                return o.extreme
                  ? <path key={k} d={`M${cx(i) - 4} ${yy}h8M${cx(i) - 2.8} ${yy - 2.8}l5.6 5.6M${cx(i) - 2.8} ${yy + 2.8}l5.6 -5.6`} fill="none" strokeWidth={1.3}><title>{`Uç değer: ${fmt(o.value)} (satır ${o.row})`}</title></path>
                  : <circle key={k} cx={cx(i)} cy={yy} r={3.4} fill="none"><title>{`Aykırı değer: ${fmt(o.value)} (satır ${o.row})`}</title></circle>;
              })}
              {clusterLabels(arr(g.outliers).map((o) => ({ y: y(o.value), row: o.row }))).map((t, k) => (
                <text key={`l${k}`} x={cx(i) + 9} y={t.y} dominantBaseline="middle" fontSize={10.5} fill={pal.muted} stroke="none">{t.text}</text>
              ))}
            </g>
          ))}
          <XAxisCat pal={pal} L={L} cats={groups.map((g) => String(g.name))} x={cx} bw={bw} />
        </>
      );
    },
  };
}

function planScatter(d: ScatterData, p: PlotBlock, pal: Pal, c: Ctx): Plan {
  const series = arr(d.series);
  const xv = finite([...series.flatMap((s) => arr(s.x)), ...arr(d.fit?.x)]); const yv = finite([...series.flatMap((s) => arr(s.y)), ...arr(d.fit?.y)]);
  const xs = niceTicks(Math.min(...xv), Math.max(...xv), c.xc); const ys = niceTicks(Math.min(...yv), Math.max(...yv), c.yc);
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: p.yLabel, xLabel: p.xLabel, legend: series.length > 1 ? seriesLegend(series.map((s) => String(s.name)), pal, legendTitleOf(d), 'marker') : undefined },
    draw: (L) => {
      const x = lin(xs.min, xs.max, L.left, L.right); const y = lin(ys.min, ys.max, L.bottom, L.top);
      const one = series.length < 2;
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
          {series.map((s, si) => arr(s.x).map((v, i) => (nf(v) && nf(s.y?.[i]) ? <Marker key={`${si}-${i}`} shape={one ? 0 : si} x={x(v)} y={y(s.y[i])} r={3.6} fill={col(pal, si)} opacity={0.6} /> : null)))}
          {d.fit && <polyline fill="none" stroke={pal.fg} strokeWidth={1.8} strokeDasharray="7 4" points={arr(d.fit.x).map((v, i) => `${x(v)},${y(d.fit!.y[i])}`).join(' ')} />}
          <XAxisNum pal={pal} L={L} ticks={xs.ticks} step={xs.step} x={x} />
          {d.fit?.label && <text x={L.left + 10} y={L.top + 16} fontSize={12} fill={pal.fg} fontStyle="italic">{trunc(d.fit.label, Math.floor((L.right - L.left) / 6.5))}</text>}
        </>
      );
    },
  };
}

function planLine(d: LineData, p: PlotBlock, pal: Pal, c: Ctx): Plan {
  const series = arr(d.series); const cats = arr(d.categories).map(String);
  const all = finite(series.flatMap((s) => arr(s.values)));
  const ys = niceTicks(Math.min(...all), Math.max(...all), c.yc);
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: p.yLabel, xLabel: p.xLabel, xCats: cats, legend: series.length > 1 ? seriesLegend(series.map((s) => String(s.name)), pal, legendTitleOf(d), 'marker', (i) => i % 2 === 1 && false) : undefined },
    draw: (L) => {
      const y = lin(ys.min, ys.max, L.bottom, L.top); const bw = (L.right - L.left) / Math.max(1, cats.length); const cx = (i: number) => L.left + bw * (i + 0.5);
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
          {series.map((s, si) => {
            const cl = col(pal, si);
            const pts = arr(s.values).map((v, i) => (nf(v) ? ([cx(i), y(v)] as const) : null));
            return (
              <g key={si}>
                <polyline fill="none" stroke={cl} strokeWidth={2} points={pts.filter(Boolean).map((q) => `${q![0]},${q![1]}`).join(' ')} />
                {pts.map((q, i) => (q ? <Marker key={i} shape={si} x={q[0]} y={q[1]} r={4} fill={cl}><title>{`${cats[i]}: ${fmt(s.values[i] as number)}`}</title></Marker> : null))}
              </g>
            );
          })}
          <XAxisCat pal={pal} L={L} cats={cats} x={cx} bw={bw} />
        </>
      );
    },
  };
}

function planQQ(d: QQData, p: PlotBlock, pal: Pal, c: Ctx): Plan {
  const xv = finite([...arr(d.theoretical), ...arr(d.line?.x)]); const yv = finite([...arr(d.sample), ...arr(d.line?.y)]);
  const xs = niceTicks(Math.min(...xv), Math.max(...xv), c.xc); const ys = niceTicks(Math.min(...yv), Math.max(...yv), c.yc);
  const yl = p.yLabel ?? 'Gözlenen değer';
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: yl, xLabel: p.xLabel ?? 'Beklenen normal değer' },
    draw: (L) => {
      const x = lin(xs.min, xs.max, L.left, L.right); const y = lin(ys.min, ys.max, L.bottom, L.top);
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={yl} />
          {d.line && <line x1={x(d.line.x[0])} x2={x(d.line.x[1])} y1={y(d.line.y[0])} y2={y(d.line.y[1])} stroke={col(pal, 4)} strokeWidth={1.8} />}
          {arr(d.theoretical).map((v, i) => (nf(v) && nf(d.sample[i]) ? <circle key={i} cx={x(v)} cy={y(d.sample[i])} r={3.3} fill={col(pal, 0)} fillOpacity={0.65} /> : null))}
          <XAxisNum pal={pal} L={L} ticks={xs.ticks} step={xs.step} x={x} />
        </>
      );
    },
  };
}

function planScree(d: ScreeData, p: PlotBlock, pal: Pal, c: Ctx): Plan {
  const ys = niceTicks(0, Math.max(...finite(arr(d.y)), 1), c.yc); const xsv = arr(d.x);
  const yl = p.yLabel ?? 'Özdeğer';
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: yl, xLabel: p.xLabel ?? 'Bileşen' },
    draw: (L) => {
      const y = lin(ys.min, ys.max, L.bottom, L.top); const xs = lin(Math.min(...xsv) - 0.5, Math.max(...xsv) + 0.5, L.left, L.right);
      const st = stepFor(xsv.length, Math.max(2, Math.floor((L.right - L.left) / 30)));
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={yl} />
          {1 <= ys.max && <g><line x1={L.left} x2={L.right} y1={y(1)} y2={y(1)} stroke={pal.muted} strokeDasharray="5 4" /><text x={L.right - 4} y={y(1) - 5} textAnchor="end" fontSize={11} fill={pal.muted}>Kaiser ölçütü (1)</text></g>}
          <polyline fill="none" stroke={col(pal, 0)} strokeWidth={2} points={xsv.map((v, i) => `${xs(v)},${y(d.y[i])}`).join(' ')} />
          {xsv.map((v, i) => <circle key={i} cx={xs(v)} cy={y(d.y[i])} r={4} fill={col(pal, 0)}><title>{`Bileşen ${v}: ${fmt(d.y[i])}`}</title></circle>)}
          {xsv.map((v, i) => (i % st === 0 ? <text key={v} x={xs(v)} y={L.bottom + 18} fontSize={12} fill={pal.muted} textAnchor="middle">{v}</text> : null))}
          <XTitle pal={pal} L={L} />
        </>
      );
    },
  };
}

// ---------------------------------------------------------------- v0.3 türleri
function planErrorBars(d: ErrorBarData, p: PlotBlock, pal: Pal, c: Ctx): Plan {
  const series = arr(d.series);
  const n = Math.max(arr(d.categories).length, ...series.map((s) => arr(s.mean).length), 0);
  const cats = Array.from({ length: n }, (_, i) => String(d.categories?.[i] ?? i + 1));
  const all = finite(series.flatMap((s) => [...arr(s.mean), ...arr(s.lower), ...arr(s.upper)]));
  const ys = niceTicks(Math.min(...all), Math.max(...all), c.yc);
  const k = Math.max(1, series.length);
  // SPSS dili: "Hata çubukları: %95 GA" ("Ortalama ve %95 GA" -> "%95 GA")
  const foot = d.note ? `Hata çubukları: ${String(d.note).replace(/^Ortalama( ve)?\s*/i, '') || '%95 GA'}` : undefined;
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: p.yLabel, xLabel: p.xLabel, xCats: cats, foot: foot && trunc(foot, 90), legend: series.length > 1 ? seriesLegend(series.map((s) => String(s.name)), pal, legendTitleOf(d), 'marker') : undefined },
    draw: (L) => {
      const y = lin(ys.min, ys.max, L.bottom, L.top); const bw = (L.right - L.left) / Math.max(1, n); const cx = (i: number) => L.left + bw * (i + 0.5);
      const gap = Math.min(bw * 0.7 / k, 28);
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
          {series.map((s, si) => {
            const cl = col(pal, si); const off = (si - (k - 1) / 2) * gap;
            return (
              <g key={si} stroke={cl} strokeWidth={1.5}>
                {Array.from({ length: n }, (_, i) => {
                  const m = s.mean?.[i]; if (!nf(m)) return null;
                  const lo = s.lower?.[i]; const up = s.upper?.[i]; const x = cx(i) + off; const has = nf(lo) && nf(up);
                  const tip = `${cats[i]}${k > 1 ? ` / ${s.name}` : ''}: ${fmt(m)}${has ? ` [${fmt(lo)}; ${fmt(up)}]` : ''}`;
                  return (
                    <g key={i}>
                      {has && <><line x1={x} x2={x} y1={y(lo)} y2={y(up)} /><line x1={x - 5} x2={x + 5} y1={y(up)} y2={y(up)} /><line x1={x - 5} x2={x + 5} y1={y(lo)} y2={y(lo)} /></>}
                      <Marker shape={si} x={x} y={y(m)} r={4.4} fill={cl}><title>{tip}</title></Marker>
                    </g>
                  );
                })}
              </g>
            );
          })}
          <XAxisCat pal={pal} L={L} cats={cats} x={cx} bw={bw} />
        </>
      );
    },
  };
}

/** Kırık çizgi parçaları: sonlu olmayan noktada böl. */
function segments(xs: (number | null)[], ys: (number | null)[], X: (v: number) => number, Y: (v: number) => number) {
  const segs: [number, number][][] = []; let cur: [number, number][] = [];
  const n = Math.min(xs.length, ys.length);
  for (let i = 0; i < n; i++) {
    const a = xs[i], b = ys[i];
    if (nf(a) && nf(b)) cur.push([X(a), Y(b)]); else if (cur.length) { segs.push(cur); cur = []; }
  }
  if (cur.length) segs.push(cur);
  return segs;
}

function planXY(d: XYData, p: PlotBlock, pal: Pal, c: Ctx): Plan {
  const series = arr(d.series); const cats = arr(d.xCategories).map(String); const hl = arr(d.hlines).filter((h) => nf(h?.y)); const vl = arr(d.vlines).filter((v) => nf(v?.x));
  const bands = arr(d.bands).filter((b) => arr(b?.x).length > 1);
  const xv = finite([...series.flatMap((s) => [...arr(s.x), ...arr(s.censor?.x)]), ...vl.map((v) => v.x), ...bands.flatMap((b) => arr(b.x))]);
  const yv = finite([...series.flatMap((s) => [...arr(s.y), ...arr(s.censor?.y)]), ...hl.map((h) => h.y), ...bands.flatMap((b) => [...arr(b.lower), ...arr(b.upper)])]);
  const ys = niceTicks(Math.min(...yv), Math.max(...yv), c.yc);
  const xmin = Math.min(...xv), xmax = Math.max(...xv);
  const xs = exactTicks(xmin, xmax, c.xc);
  // band rengi: ilk kesikli (öngörü) serinin rengi, yoksa sıradaki renk
  const dashIdx = series.findIndex((s) => s.dash);
  const bandColor = (bi: number) => col(pal, dashIdx >= 0 ? dashIdx : series.length + bi);
  const entries: LegendEntry[] = [
    ...series.map((s, i) => ({ label: String(s.name), color: col(pal, i), kind: (s.dash ? 'dash' : 'line') as LegendEntry['kind'], thin: !!s.thin })),
    ...bands.map((b, i) => ({ label: String(b.name), color: bandColor(i), kind: 'band' as const })),
  ];
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: p.yLabel, xLabel: p.xLabel, xCats: cats.length ? cats : undefined, legend: series.length > 1 || bands.length ? { entries } : undefined },
    draw: (L) => {
      const y = lin(ys.min, ys.max, L.bottom, L.top);
      let x: (v: number) => number; let xAxis: ReactElement;
      if (cats.length) {
        const lo = Math.min(1, ...xv) - 0.5; const hi = Math.max(cats.length, ...xv) + 0.5; x = lin(lo, hi, L.left, L.right);
        const st = stepFor(cats.length, Math.max(2, Math.min(12, Math.floor((L.right - L.left) / 38))));
        xAxis = (
          <g>
            {cats.map((cn, i) => (i % st === 0 ? (
              <g key={i}><line x1={x(i + 1)} x2={x(i + 1)} y1={L.bottom} y2={L.bottom + 4} stroke={pal.frame ?? pal.muted} />
                <text x={x(i + 1)} y={L.bottom + 18} fontSize={12} fill={pal.muted} textAnchor={L.rot ? 'end' : 'middle'} transform={L.rot ? `rotate(-30 ${x(i + 1)} ${L.bottom + 18})` : undefined}><title>{cn}</title>{trunc(cn, 14)}</text></g>
            ) : null))}
            <XTitle pal={pal} L={L} />
          </g>
        );
      } else {
        x = lin(xs.min, xs.max, L.left, L.right);
        xAxis = <XAxisNum pal={pal} L={L} ticks={xs.ticks} step={xs.step} x={x} />;
      }
      const maxPts = Math.max(0, ...series.map((s) => arr(s.x).length));
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
          {bands.map((b, bi) => {
            const bx = arr(b.x), lo = arr(b.lower), up = arr(b.upper); const m = Math.min(bx.length, lo.length, up.length);
            const idx = Array.from({ length: m }, (_, i) => i).filter((i) => nf(bx[i]) && nf(lo[i]) && nf(up[i]));
            if (idx.length < 2) return null;
            const top = idx.map((i) => `${x(bx[i] as number)},${y(up[i] as number)}`); const bot = [...idx].reverse().map((i) => `${x(bx[i] as number)},${y(lo[i] as number)}`);
            return <polygon key={`b${bi}`} points={[...top, ...bot].join(' ')} fill={bandColor(bi)} fillOpacity={0.22} stroke={bandColor(bi)} strokeOpacity={0.45} strokeWidth={0.8}><title>{String(b.name)}</title></polygon>;
          })}
          {vl.map((v, i) => (
            <g key={`v${i}`}><line x1={x(v.x)} x2={x(v.x)} y1={L.top} y2={L.bottom} stroke={pal.muted} strokeDasharray="5 4" />
              {v.label && <text x={x(v.x) + 4} y={L.top + 13 + (i % 3) * 14} fontSize={11} fill={pal.muted}>{trunc(String(v.label), 24)}</text>}</g>
          ))}
          {hl.map((h, i) => {
            const yy = y(h.y); const above = yy > L.top + 14;
            return (
              <g key={`h${i}`}><line x1={L.left} x2={L.right} y1={yy} y2={yy} stroke={col(pal, 4)} strokeWidth={1.3} strokeDasharray={h.dash ? '6 4' : undefined} />
                {h.label && <text x={L.right - 4} y={above ? yy - 4 : yy + 13} fontSize={11.5} fill={pal.fg} textAnchor="end">{trunc(String(h.label), 28)}</text>}</g>
            );
          })}
          {series.map((s, si) => {
            const cl = col(pal, si); const mode = s.mode ?? 'line';
            const segs = segments(arr(s.x), arr(s.y), x, y);
            const pathD = mode === 'points' ? '' : segs.map((sg) => sg.map(([px, py], i) => (i === 0 ? `M${px} ${py}` : mode === 'step' ? `H${px} V${py}` : `L${px} ${py}`)).join('')).join('');
            const dots = mode === 'points' || (mode === 'linepoints' && maxPts <= 400);
            const cx = arr(s.censor?.x); const cy = arr(s.censor?.y);
            return (
              <g key={si}>
                {pathD && <path d={pathD} fill="none" stroke={cl} strokeWidth={s.thin ? 1.1 : 2} strokeDasharray={s.dash ? '7 4' : undefined} strokeLinejoin="round" />}
                {dots && segs.flat().map(([px, py], i) => <circle key={i} cx={px} cy={py} r={mode === 'points' ? 3.4 : 3} fill={cl} fillOpacity={mode === 'points' ? 0.7 : 1} />)}
                {cx.map((cc, i) => (nf(cc) && nf(cy[i]) ? <path key={`c${i}`} d={`M${x(cc) - 4} ${y(cy[i])}h8M${x(cc)} ${y(cy[i]) - 4}v8`} stroke={cl} strokeWidth={1.6} fill="none" /> : null))}
              </g>
            );
          })}
          {xAxis}
        </>
      );
    },
  };
}

function planACF(d: ACFData, p: PlotBlock, pal: Pal, c: Ctx): Plan {
  const lags = arr(d.lags); const vals = arr(d.values); const n = Math.min(lags.length, vals.length);
  const b = nf(d.bound) && d.bound > 0 ? d.bound : null;
  const lv = finite(lags.slice(0, n));
  const ys = { min: -1, max: 1, step: 0.5, ticks: [-1, -0.5, 0, 0.5, 1] };
  const yl = p.yLabel ?? 'ACF';
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: yl, xLabel: p.xLabel ?? 'Gecikme', legend: b !== null ? { entries: [{ label: 'Güven sınırları', color: col(pal, 4), kind: 'conf' }] } : undefined },
    draw: (L) => {
      const y = lin(ys.min, ys.max, L.bottom, L.top);
      const lo = (lv.length ? Math.min(...lv) : 0) - 0.7; const hi = (lv.length ? Math.max(...lv) : 1) + 0.7; const x = lin(lo, hi, L.left, L.right);
      const bwid = Math.max(1.5, Math.min(9, ((L.right - L.left) / Math.max(1, hi - lo)) * 0.55));
      const st = stepFor(n, Math.max(4, Math.floor((L.right - L.left) / 26)));
      const clampY = (v: number) => clamp(v, -1, 1);
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={yl} />
          {Array.from({ length: n }, (_, i) => {
            const l = lags[i], v = vals[i]; if (!nf(l) || !nf(v)) return null;
            const out = b !== null && Math.abs(v) > b;
            return <rect key={i} x={x(l) - bwid / 2} y={Math.min(y(0), y(clampY(v)))} width={bwid} height={Math.max(1, Math.abs(y(0) - y(clampY(v))))} fill={out ? col(pal, 1) : col(pal, 0)}><title>{`Gecikme ${fmt(l)}: ${fmt(v)}${out ? ' (sınır dışı)' : ''}`}</title></rect>;
          })}
          <line x1={L.left} x2={L.right} y1={y(0)} y2={y(0)} stroke={pal.fg} strokeWidth={1} />
          {b !== null && [b, -b].map((v, i) => <line key={i} x1={L.left} x2={L.right} y1={y(clampY(v))} y2={y(clampY(v))} stroke={col(pal, 4)} strokeWidth={1.4} strokeDasharray="6 4"><title>{`Güven sınırı ${v > 0 ? '+' : '-'}${fmt(b)}`}</title></line>)}
          <g>
            {Array.from({ length: n }, (_, i) => (nf(lags[i]) && i % st === 0 ? (
              <g key={i}><line x1={x(lags[i])} x2={x(lags[i])} y1={L.bottom} y2={L.bottom + 4} stroke={pal.frame ?? pal.muted} /><text x={x(lags[i])} y={L.bottom + 18} fontSize={12} fill={pal.muted} textAnchor="middle">{fmt(lags[i])}</text></g>
            ) : null))}
            <XTitle pal={pal} L={L} />
          </g>
        </>
      );
    },
  };
}

// ---- dendrogram (R hclust biçimi) ----
const DENDRO = { leaf: 18, minW: 640, maxW: 3200, plotH: 300, left: 66, right: 24 };
const dendroN = (d: DendrogramData) => Math.max(arr(d?.order).length, arr(d?.merge).length + 1, 0);
const dendroLabelH = (d: DendrogramData) => Math.min(130, 14 + 6.4 * Math.min(18, Math.max(2, ...arr(d?.labels).map((l) => String(l).length))));
function dendroSize(d: DendrogramData, titleH: number) {
  const n = dendroN(d);
  return { w: Math.min(DENDRO.maxW, Math.max(DENDRO.minW, n * DENDRO.leaf + DENDRO.left + DENDRO.right)), h: Math.round(titleH + 12 + DENDRO.plotH + dendroLabelH(d) + 34) };
}

function planDendrogram(d: DendrogramData, p: PlotBlock, pal: Pal): Plan {
  const merge = arr(d.merge); const height = arr(d.height); const n = merge.length + 1;
  if (!merge.length) return { spec: { bare: true }, draw: () => <text x={20} y={60} fill={pal.fg}>Dendrogram için en az iki gözlem gerekir.</text> };
  if (height.length < merge.length) throw new Error('height eksik');
  const hmax = Math.max(...finite(height), 0);
  const ys = niceTicks(0, hmax > 0 ? hmax : 1, 6);
  const yl = p.yLabel ?? 'Birleşme uzaklığı';
  return {
    spec: { yTicks: yLabels(ys.ticks, ys.step), yLabel: yl, fixedPlotH: DENDRO.plotH },
    draw: (L) => {
      const ar = { left: L.left, right: L.right, bottom: L.bottom };
      let order = arr(d.order).map(Number);
      if (order.length !== n) order = Array.from({ length: n }, (_, i) => i + 1);
      if (Math.min(...order) === 0) order = order.map((o) => o + 1);
      const pos = new Map<number, number>(); order.forEach((o, i) => pos.set(o, i));
      const slot = (ar.right - ar.left) / n; const lx = (i: number) => ar.left + slot * (i + 0.5);
      const y = lin(ys.min, ys.max, L.bottom, L.top);
      const nodes: { x: number; h: number }[] = [];
      const ref = (r: number) => {
        if (!Number.isInteger(r) || r === 0) throw new Error('merge');
        if (r < 0) { const i = pos.get(-r); if (i === undefined) throw new Error('yaprak'); return { x: lx(i), h: 0 }; }
        const nd = nodes[r - 1]; if (!nd) throw new Error('düğüm'); return nd;
      };
      const paths: string[] = [];
      merge.forEach((m, k) => {
        const a = ref(m[0]); const b = ref(m[1]); const hh = Number.isFinite(height[k]) ? height[k] : 0;
        paths.push(`M${a.x} ${y(a.h)}V${y(hh)}H${b.x}V${y(b.h)}`);
        nodes.push({ x: (a.x + b.x) / 2, h: hh });
      });
      const st = stepFor(n, 170); const labels = arr(d.labels).map(String);
      const nameOf = (leafId: number) => labels[leafId - 1] ?? String(leafId);
      return (
        <>
          <YAxis pal={pal} L={L} ticks={ys.ticks} step={ys.step} y={y} label={yl} />
          <path d={paths.join('')} fill="none" stroke={col(pal, 0)} strokeWidth={1.5} strokeLinejoin="round" />
          {merge.map((_, k) => <circle key={k} cx={nodes[k].x} cy={y(nodes[k].h)} r={2.2} fill={col(pal, 0)}><title>{`Birleşme ${k + 1}: uzaklık ${fmt(nodes[k].h)}`}</title></circle>)}
          {order.map((o, i) => (i % st === 0 ? (
            <text key={i} transform={`translate(${lx(i) + 4} ${L.bottom + 8}) rotate(-90)`} fontSize={11.5} fill={pal.fg} textAnchor="end"><title>{nameOf(o)}</title>{trunc(nameOf(o), 18)}</text>
          ) : null))}
          <text x={(ar.left + ar.right) / 2} y={L.h - 8} fontSize={13} fill={pal.fg} textAnchor="middle">{p.xLabel ?? ''}</text>
        </>
      );
    },
  };
}

// ---- matris saçılım ----
const smCell = (k: number) => Math.min(150, Math.floor(600 / Math.max(1, k)));
function smSize(d: ScatterMatrixData, titleH: number) { const k = Math.min(6, Math.max(1, arr(d?.vars).length)); const s = k * smCell(k) + 40; return { w: s, h: s + titleH }; }

function planScatterMatrix(d: ScatterMatrixData, _p: PlotBlock, pal: Pal): Plan {
  const vars = arr(d.vars).slice(0, 6).map(String); const k = vars.length; const c = smCell(k);
  if (k < 2) return { spec: { bare: true, noFrame: true }, draw: () => <text x={20} y={60} fill={pal.fg}>Matris saçılım için en az iki değişken gerekir.</text> };
  const cols = vars.map((_, j) => arr(d.data?.[j]));
  const rng = cols.map((cl) => { const f = finite(cl); if (!f.length) return [0, 1] as const; const lo = Math.min(...f), hi = Math.max(...f); const pad = (hi - lo || Math.abs(hi) || 1) * 0.06; return [lo - pad, hi + pad] as const; });
  const n = Math.min(...cols.map((cl) => cl.length));
  const idx: number[] = []; const st = Math.max(1, Math.ceil(n / 250)); for (let i = 0; i < n; i += st) idx.push(i);
  return {
    spec: { bare: true, noFrame: true },
    draw: (L) => {
      const o = 20; const oy = L.top - 4; const pad = 6;
      return (
        <>
          {vars.map((vi, i) => vars.map((vj, j) => {
            const gx = o + j * c; const gy = oy + i * c;
            if (i === j) {
              const f = finite(cols[i]);
              return (
                <g key={`${i}-${j}`}>
                  <rect x={gx} y={gy} width={c} height={c} fill={pal.grid} fillOpacity={0.45} stroke={pal.frame ?? pal.grid}><title>{vi}</title></rect>
                  <text x={gx + c / 2} y={gy + c / 2} fontSize={13} fontWeight={600} fill={pal.fg} textAnchor="middle" dominantBaseline="middle"><title>{vi}</title>{trunc(vi, Math.max(6, Math.floor(c / 7.5)))}</text>
                  {f.length > 0 && <text x={gx + c / 2} y={gy + c / 2 + 18} fontSize={10.5} fill={pal.muted} textAnchor="middle">{`${fmt(Math.min(...f))} – ${fmt(Math.max(...f))}`}</text>}
                </g>
              );
            }
            const X = lin(rng[j][0], rng[j][1], gx + pad, gx + c - pad); const Y = lin(rng[i][0], rng[i][1], gy + c - pad, gy + pad);
            return (
              <g key={`${i}-${j}`}>
                <rect x={gx} y={gy} width={c} height={c} fill={pal.plot ?? 'none'} stroke={pal.frame ?? pal.grid}><title>{`${vi} (dikey) – ${vj} (yatay)`}</title></rect>
                {idx.map((r) => (nf(cols[j][r]) && nf(cols[i][r]) ? <circle key={r} cx={X(cols[j][r] as number)} cy={Y(cols[i][r] as number)} r={1.9} fill={col(pal, 0)} fillOpacity={0.55} /> : null))}
              </g>
            );
          }))}
        </>
      );
    },
  };
}

// ------------------------------------------------------------------ boyut ve başlık
const NEW_KINDS = new Set(['errorbar', 'xy', 'acf', 'dendrogram', 'scattermatrix']);
const NATURAL = new Set(['dendrogram', 'scattermatrix']);

function wrapTitle(s: string, maxCh: number): string[] {
  const words = String(s ?? '').trim().split(/\s+/).filter(Boolean); const lines: string[] = []; let cur = '';
  for (const w of words) { if (cur && (cur + ' ' + w).length > maxCh) { lines.push(cur); cur = w; } else cur = cur ? `${cur} ${w}` : w; }
  if (cur) lines.push(cur);
  if (lines.length > 2) { const rest = lines.slice(1).join(' '); return [lines[0], trunc(rest, maxCh)]; }
  return lines.map((l) => trunc(l, maxCh));
}
interface TitleInfo { h: number; nodes: (pal: Pal) => ReactElement | null }
function titleInfo(block: PlotBlock, w: number, mode: TitleMode, number?: number): TitleInfo {
  if (mode === 'none') return { h: 0, nodes: () => null };
  const cw = Math.min(w, MAX_W);
  if (mode === 'spss') {
    const lines = wrapTitle(block.title, Math.max(10, Math.floor((cw - 28) / 8.4)));
    return { h: lines.length * 19 + 8, nodes: (pal) => <g>{lines.map((l, i) => <text key={i} x={cw / 2} y={22 + i * 19} fontSize={15} fontWeight={700} fill={pal.fg} textAnchor="middle">{l}</text>)}</g> };
  }
  const lines = wrapTitle(block.title, Math.max(10, Math.floor((cw - 24) / 7.4)));
  const hasNo = number !== undefined; const first = hasNo ? 1 : 0;
  return {
    h: (first + lines.length) * 18 + 8,
    nodes: (pal) => (
      <g>
        {hasNo && <text x={12} y={20} fontSize={14} fontWeight={700} fill={pal.fg}>{`Şekil ${number}`}</text>}
        {lines.map((l, i) => <text key={i} x={12} y={20 + (first + i) * 18} fontSize={14} fontStyle="italic" fill={pal.fg}>{l}</text>)}
      </g>
    ),
  };
}

interface SizeOpts { width?: number; title?: TitleMode; number?: number }
/** Grafiğin boyutu. Standart türler: genişlik (varsayılan 720; ekranda 360–760) ve sabit en-boy oranı; dendrogram/matris doğal boyut. */
export function plotSize(block: PlotBlock, opts: SizeOpts = {}): { w: number; h: number } {
  const mode = opts.title ?? 'spss';
  try {
    if (block.kind === 'dendrogram') { const w0 = dendroSize(block.data as DendrogramData, 0).w; return dendroSize(block.data as DendrogramData, titleInfo(block, w0, mode, opts.number).h); }
    if (block.kind === 'scattermatrix') { const w0 = smSize(block.data as ScatterMatrixData, 0).w; return smSize(block.data as ScatterMatrixData, titleInfo(block, w0, mode, opts.number).h); }
  } catch { /* varsayılan boyut */ }
  const w = clamp(Math.round(opts.width ?? W), MIN_W, MAX_W);
  return { w, h: Math.round(w * ASPECT) };
}
/** Ekranda doğal genişlikte (yatay kaydırmalı) gösterilmesi gereken türler. */
export const isWidePlot = (block: PlotBlock) => NATURAL.has(block.kind);

function describe(block: PlotBlock): string {
  const dd = block.data as unknown as Record<string, unknown>;
  const len = (k: string) => (Array.isArray(dd?.[k]) ? (dd[k] as unknown[]).length : 0);
  switch (block.kind) {
    case 'errorbar': return `Hata çubuğu grafiği: ${len('categories')} kategori, ${len('series')} seri.`;
    case 'xy': return `Çizgi grafik: ${len('series')} seri.`;
    case 'acf': return `Otokorelasyon grafiği: ${len('lags')} gecikme.`;
    case 'dendrogram': return `Dendrogram: ${len('merge') + 1} gözlem.`;
    case 'scattermatrix': return `Matris saçılım grafiği: ${len('vars')} değişken.`;
    default: return '';
  }
}

function planFor(block: PlotBlock, pal: Pal, c: Ctx): Plan {
  switch (block.kind) {
    case 'histogram': return planHistogram(block.data as HistogramData, block, pal, c);
    case 'bar': return planBars(block.data as BarData, block, pal, c);
    case 'pie': return planPie(block.data as PieData, block, pal);
    case 'box': return planBox(block.data as BoxData, block, pal, c);
    case 'scatter': return planScatter(block.data as ScatterData, block, pal, c);
    case 'line': return planLine(block.data as LineData, block, pal, c);
    case 'qq': return planQQ(block.data as QQData, block, pal, c);
    case 'scree': return planScree(block.data as ScreeData, block, pal, c);
    case 'errorbar': return planErrorBars(block.data as ErrorBarData, block, pal, c);
    case 'xy': return planXY(block.data as XYData, block, pal, c);
    case 'acf': return planACF(block.data as ACFData, block, pal, c);
    case 'dendrogram': return planDendrogram(block.data as DendrogramData, block, pal);
    case 'scattermatrix': return planScatterMatrix(block.data as ScatterMatrixData, block, pal);
    default: return { spec: { bare: true, noFrame: true }, draw: () => <text x={20} y={60} fill={pal.fg}>Desteklenmeyen grafik türü: {String(block.kind)}</text> };
  }
}

export interface PlotSvgProps { block: PlotBlock; pal: Pal; number?: number; width?: number; titleMode?: TitleMode }
/** Saf SVG grafik (ekran + dışa aktarma aynı bileşeni kullanır). */
export function PlotSvg({ block, pal, number, width, titleMode = 'spss' }: PlotSvgProps): ReactElement {
  const { w, h } = plotSize(block, { width, title: titleMode, number });
  const ti = titleInfo(block, w, titleMode, number);
  const err = <text x={20} y={ti.h + 40} fill={pal.fg}>Grafik çizilemedi (veri biçimi beklenmedik).</text>;
  let body: ReactElement; let L: Lay | null = null;
  // Bileşenler kanca kullanmaz; doğrudan çağırmak, hataları try/catch ile (sunucu tarafı dışa aktarmada da) yakalar.
  try {
    const ctx: Ctx = { w, h, yc: clamp(Math.floor((h - 150) / 36), 4, 8), xc: clamp(Math.floor(w / 85), 4, 9) };
    const plan = planFor(block, pal, ctx);
    L = makeLayout(w, h, ti.h, plan.spec);
    body = <>{!plan.spec.noFrame && <Frame L={L} pal={pal} />}{plan.draw(L)}<Legend pal={pal} L={L} /><StatsBox pal={pal} L={L} /></>;
  } catch { body = err; }
  const label = `${number !== undefined ? `Şekil ${number}. ` : ''}${block.title}`;
  const desc = NEW_KINDS.has(block.kind) ? describe(block) : '';
  return (
    <svg xmlns="http://www.w3.org/2000/svg" viewBox={`0 0 ${w} ${h}`} width="100%" role="img" aria-label={label} fontFamily={FONT} style={{ maxWidth: w, display: 'block' }}>
      <title>{label}</title>
      {desc && <desc>{desc}</desc>}
      <rect width={w} height={h} fill={pal.bg} />
      {ti.nodes(pal)}
      <ErrorBoundary resetKey={block} fallback={err}>{body}</ErrorBoundary>
      {L?.foot && <text x={14} y={h - 8} fontSize={12} fill={pal.muted}>{L.foot}</text>}
    </svg>
  );
}

/** Ekran için duyarlı sarmalayıcı: kapsayıcı genişliğini ölçer (360–760 px), en-boy oranı sabit. */
export function ResponsivePlot({ block, pal, number, titleMode }: PlotSvgProps) {
  const ref = useRef<HTMLDivElement>(null);
  const [cw, setCw] = useState(0);
  const natural = isWidePlot(block);
  useEffect(() => {
    const el = ref.current; if (!el || natural || typeof ResizeObserver === 'undefined') return;
    const set = (v: number) => setCw(Math.round(v / 8) * 8);
    set(el.getBoundingClientRect().width);
    const ro = new ResizeObserver(([e]) => set(e.contentRect.width));
    ro.observe(el); return () => ro.disconnect();
  }, [natural]);
  if (natural) { const { w } = plotSize(block, { title: titleMode, number }); return <div style={{ width: w }}><PlotSvg block={block} pal={pal} number={number} titleMode={titleMode} /></div>; }
  const width = clamp(cw || 640, MIN_W, MAX_W);
  return <div ref={ref} style={{ width: '100%', minWidth: MIN_W, maxWidth: MAX_W }}><PlotSvg block={block} pal={pal} number={number} titleMode={titleMode} width={width} /></div>;
}
