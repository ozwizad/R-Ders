import type { ReactElement } from 'react';
import type { ACFData, BarData, BoxData, DendrogramData, ErrorBarData, HistogramData, LineData, PieData, PlotBlock, QQData, ScatterData, ScatterMatrixData, ScreeData, XYData } from '../engine/types';
import { ErrorBoundary } from '../components/ErrorBoundary';
import { niceTicks, tickLabel } from '../lib/ticks';
import { DARK, LIGHT, PLOT_COLORS } from '../lib/tokens';

export interface Pal { fg: string; muted: string; grid: string; bg: string; series: string[] }
export const PAL_LIGHT: Pal = { fg: '#22262B', muted: '#5A616A', grid: '#E2DED3', bg: '#FFFFFF', series: PLOT_COLORS };
export const PAL_SCREEN_LIGHT: Pal = { fg: LIGHT.fg, muted: LIGHT.muted, grid: '#E2DED3', bg: LIGHT.panel, series: PLOT_COLORS };
export const PAL_SCREEN_DARK: Pal = { fg: DARK.fg, muted: DARK.muted, grid: '#383D42', bg: DARK.panel, series: ['#4DA3E0', '#F0B43C', '#3CC79A', '#E58FC0', '#7CCBF2', '#F0804A', '#A9A9A9', '#D6C84A'] };

export const W = 640;
export const H = 400;
const M = { l: 66, r: 24, t: 24, b: 74 };
const FONT = "'Segoe UI', system-ui, -apple-system, Arial, sans-serif";

const lin = (d0: number, d1: number, r0: number, r1: number) => (v: number) => (d1 === d0 ? (r0 + r1) / 2 : r0 + ((v - d0) / (d1 - d0)) * (r1 - r0));
const fmt = (n: number) => (Number.isFinite(n) ? String(Math.round(n * 1000) / 1000).replace('.', ',') : '');
const trunc = (s: string, n: number) => (s.length > n ? `${s.slice(0, n - 1)}…` : s);
const finite = (a: (number | null | undefined)[]) => a.filter((x): x is number => typeof x === 'number' && Number.isFinite(x));

interface Axes { left: number; right: number; top: number; bottom: number }
const area: Axes = { left: M.l, right: W - M.r, top: M.t, bottom: H - M.b };

function YAxis({ pal, ticks, step, y, label, ar = area }: { pal: Pal; ticks: number[]; step: number; y: (v: number) => number; label?: string; ar?: Axes }) {
  return (
    <g>
      {ticks.map((t) => (
        <g key={t}>
          <line x1={ar.left} x2={ar.right} y1={y(t)} y2={y(t)} stroke={pal.grid} strokeWidth={1} />
          <text x={ar.left - 8} y={y(t)} fontSize={12} fill={pal.muted} textAnchor="end" dominantBaseline="middle">{tickLabel(t, step).replace('.', ',')}</text>
        </g>
      ))}
      <line x1={ar.left} x2={ar.left} y1={ar.top} y2={ar.bottom} stroke={pal.fg} strokeWidth={1} />
      {label && <text transform={`translate(16 ${(ar.top + ar.bottom) / 2}) rotate(-90)`} fontSize={13} fill={pal.fg} textAnchor="middle">{trunc(label, 70)}</text>}
    </g>
  );
}
function XAxisNum({ pal, ticks, step, x, label }: { pal: Pal; ticks: number[]; step: number; x: (v: number) => number; label?: string }) {
  return (
    <g>
      <line x1={area.left} x2={area.right} y1={area.bottom} y2={area.bottom} stroke={pal.fg} strokeWidth={1} />
      {ticks.map((t) => (
        <g key={t}><line x1={x(t)} x2={x(t)} y1={area.bottom} y2={area.bottom + 5} stroke={pal.fg} />
          <text x={x(t)} y={area.bottom + 19} fontSize={12} fill={pal.muted} textAnchor="middle">{tickLabel(t, step).replace('.', ',')}</text></g>
      ))}
      {label && <text x={(area.left + area.right) / 2} y={H - 22} fontSize={13} fill={pal.fg} textAnchor="middle">{trunc(label, 70)}</text>}
    </g>
  );
}
function XAxisCat({ pal, cats, x, bw, label }: { pal: Pal; cats: string[]; x: (i: number) => number; bw: number; label?: string }) {
  const rot = cats.some((c) => c.length * 6.5 > bw * 0.95) && cats.length > 3;
  return (
    <g>
      <line x1={area.left} x2={area.right} y1={area.bottom} y2={area.bottom} stroke={pal.fg} />
      {cats.map((c, i) => (
        <text key={i} x={x(i)} y={area.bottom + 18} fontSize={12} fill={pal.muted} textAnchor={rot ? 'end' : 'middle'}
          transform={rot ? `rotate(-30 ${x(i)} ${area.bottom + 18})` : undefined}><title>{c}</title>{trunc(c, rot ? 14 : Math.max(8, Math.floor(bw / 6.5)))}</text>
      ))}
      {label && <text x={(area.left + area.right) / 2} y={H - 6} fontSize={13} fill={pal.fg} textAnchor="middle">{trunc(label, 70)}</text>}
    </g>
  );
}
function Legend({ pal, names, x = area.right - 4, y = area.top + 4 }: { pal: Pal; names: string[]; x?: number; y?: number }) {
  if (names.length < 2) return null;
  const w = Math.min(190, 40 + Math.max(...names.map((n) => n.length)) * 6.6);
  return (
    <g transform={`translate(${x - w} ${y})`}>
      <rect width={w} height={names.length * 18 + 8} fill={pal.bg} fillOpacity={0.85} stroke={pal.grid} rx={3} />
      {names.map((n, i) => (
        <g key={i} transform={`translate(8 ${16 + i * 18})`}>
          <rect x={0} y={-9} width={12} height={12} fill={pal.series[i % pal.series.length]} />
          <text x={18} y={0} fontSize={12} fill={pal.fg}>{trunc(n, 22)}</text>
        </g>
      ))}
    </g>
  );
}

function Histogram({ d, p, pal }: { d: HistogramData; p: PlotBlock; pal: Pal }) {
  const lo = d.breaks[0], hi = d.breaks[d.breaks.length - 1];
  const xs = niceTicks(lo, hi, 7); const x = lin(xs.min, xs.max, area.left, area.right);
  const ymax = Math.max(1, ...d.counts, ...(d.normal ? finite(d.normal.y) : []));
  const ys = niceTicks(0, ymax, 6); const y = lin(ys.min, ys.max, area.bottom, area.top);
  return (
    <>
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel ?? 'Frekans'} />
      {d.counts.map((c, i) => (
        <rect key={i} x={x(d.breaks[i]) + 0.5} y={y(c)} width={Math.max(0, x(d.breaks[i + 1]) - x(d.breaks[i]) - 1)} height={Math.max(0, y(0) - y(c))} fill={pal.series[0]} fillOpacity={0.8}><title>{`${fmt(d.breaks[i])}–${fmt(d.breaks[i + 1])}: ${c}`}</title></rect>
      ))}
      {d.normal && <polyline fill="none" stroke={pal.series[5]} strokeWidth={2.2} points={d.normal.x.map((v, i) => `${x(v)},${y(d.normal!.y[i])}`).join(' ')} />}
      <XAxisNum pal={pal} ticks={xs.ticks} step={xs.step} x={x} label={p.xLabel} />
      {(d.mean !== undefined || d.n !== undefined) && (
        <text x={area.right - 4} y={area.top + 12} fontSize={12} fill={pal.fg} textAnchor="end">
          {[d.mean !== undefined ? `Ort. = ${fmt(d.mean)}` : '', d.sd !== undefined ? `SS = ${fmt(d.sd)}` : '', d.n !== undefined ? `N = ${d.n}` : ''].filter(Boolean).join(', ')}
        </text>
      )}
    </>
  );
}

function Bars({ d, p, pal }: { d: BarData; p: PlotBlock; pal: Pal }) {
  const all = d.series.flatMap((s) => [...finite(s.values), ...finite(s.upper ?? []), ...finite(s.lower ?? [])]);
  const ys = niceTicks(Math.min(0, ...all), Math.max(0, ...all, 1), 6); const y = lin(ys.min, ys.max, area.bottom, area.top);
  const n = d.categories.length; const bw = (area.right - area.left) / Math.max(1, n);
  const cx = (i: number) => area.left + bw * (i + 0.5);
  const k = d.series.length; const gw = bw * 0.72; const w1 = gw / k;
  return (
    <>
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
      {d.series.map((s, si) => s.values.map((v, i) => v === null || v === undefined ? null : (
        <g key={`${si}-${i}`}>
          <rect x={cx(i) - gw / 2 + si * w1 + 1} y={Math.min(y(v), y(0))} width={Math.max(1, w1 - 2)} height={Math.abs(y(0) - y(v))} fill={pal.series[si % pal.series.length]}><title>{`${d.categories[i]}${k > 1 ? ` / ${s.name}` : ''}: ${fmt(v)}`}</title></rect>
          {s.lower?.[i] != null && s.upper?.[i] != null && (
            <g stroke={pal.fg} strokeWidth={1.4}>
              <line x1={cx(i) - gw / 2 + si * w1 + w1 / 2} x2={cx(i) - gw / 2 + si * w1 + w1 / 2} y1={y(s.lower[i]!)} y2={y(s.upper[i]!)} />
              <line x1={cx(i) - gw / 2 + si * w1 + w1 / 2 - 4} x2={cx(i) - gw / 2 + si * w1 + w1 / 2 + 4} y1={y(s.upper[i]!)} y2={y(s.upper[i]!)} />
              <line x1={cx(i) - gw / 2 + si * w1 + w1 / 2 - 4} x2={cx(i) - gw / 2 + si * w1 + w1 / 2 + 4} y1={y(s.lower[i]!)} y2={y(s.lower[i]!)} />
            </g>
          )}
        </g>
      )))}
      <XAxisCat pal={pal} cats={d.categories} x={cx} bw={bw} label={p.xLabel} />
      {k > 1 && <Legend pal={pal} names={d.series.map((s) => s.name)} />}
    </>
  );
}

function Pie({ d, pal }: { d: PieData; pal: Pal }) {
  const total = d.values.reduce((a, b) => a + (b > 0 ? b : 0), 0) || 1;
  const cx = 230, cy = 205, r = 150;
  let a0 = -Math.PI / 2;
  const slices = d.values.map((v, i) => {
    const frac = Math.max(0, v) / total; const a1 = a0 + frac * 2 * Math.PI;
    const large = a1 - a0 > Math.PI ? 1 : 0;
    const pt = (a: number, rad = r) => `${cx + rad * Math.cos(a)},${cy + rad * Math.sin(a)}`;
    const path = frac >= 0.9999 ? `M ${cx - r} ${cy} A ${r} ${r} 0 1 1 ${cx + r} ${cy} A ${r} ${r} 0 1 1 ${cx - r} ${cy} Z` : `M ${cx},${cy} L ${pt(a0)} A ${r} ${r} 0 ${large} 1 ${pt(a1)} Z`;
    const mid = (a0 + a1) / 2; const lab = { x: cx + r * 0.62 * Math.cos(mid), y: cy + r * 0.62 * Math.sin(mid) };
    a0 = a1;
    return { path, frac, lab, i };
  });
  return (
    <>
      {slices.map((s) => (
        <g key={s.i}><path d={s.path} fill={pal.series[s.i % pal.series.length]} stroke={pal.bg} strokeWidth={2}><title>{`${d.categories[s.i]}: ${fmt(d.values[s.i])} (%${fmt(s.frac * 100)})`}</title></path>
          {s.frac > 0.04 && <text x={s.lab.x} y={s.lab.y} fontSize={12} fontWeight={600} textAnchor="middle" dominantBaseline="middle" fill="#fff" stroke="#00000066" strokeWidth={0.4} paintOrder="stroke">{`%${fmt(s.frac * 100)}`}</text>}</g>
      ))}
      <g transform={`translate(${cx + r + 28} 40)`}>
        {d.categories.slice(0, 14).map((c, i) => (
          <g key={i} transform={`translate(0 ${i * 20})`}><rect y={-10} width={12} height={12} fill={pal.series[i % pal.series.length]} /><text x={18} fontSize={12} fill={pal.fg}>{trunc(c, 22)}</text></g>
        ))}
      </g>
    </>
  );
}

function Box({ d, p, pal }: { d: BoxData; p: PlotBlock; pal: Pal }) {
  const vals = d.groups.flatMap((g) => [g.min, g.max, ...g.outliers.map((o) => o.value)]);
  const ys = niceTicks(Math.min(...vals), Math.max(...vals), 6); const y = lin(ys.min, ys.max, area.bottom, area.top);
  const n = d.groups.length; const bw = (area.right - area.left) / Math.max(1, n); const cx = (i: number) => area.left + bw * (i + 0.5); const w = Math.min(70, bw * 0.5);
  return (
    <>
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
      {d.groups.map((g, i) => (
        <g key={i} stroke={pal.fg} strokeWidth={1.3}>
          <line x1={cx(i)} x2={cx(i)} y1={y(g.max)} y2={y(g.q3)} /><line x1={cx(i)} x2={cx(i)} y1={y(g.q1)} y2={y(g.min)} />
          <line x1={cx(i) - w / 4} x2={cx(i) + w / 4} y1={y(g.max)} y2={y(g.max)} /><line x1={cx(i) - w / 4} x2={cx(i) + w / 4} y1={y(g.min)} y2={y(g.min)} />
          <rect x={cx(i) - w / 2} y={y(g.q3)} width={w} height={Math.max(1, y(g.q1) - y(g.q3))} fill={pal.series[i % pal.series.length]} fillOpacity={0.55}>
            <title>{`${g.name}: min ${fmt(g.min)}, Q1 ${fmt(g.q1)}, medyan ${fmt(g.median)}, Q3 ${fmt(g.q3)}, maks ${fmt(g.max)}`}</title></rect>
          <line x1={cx(i) - w / 2} x2={cx(i) + w / 2} y1={y(g.median)} y2={y(g.median)} strokeWidth={2.6} />
          {g.outliers.map((o, k) => (
            <g key={k}>{o.extreme ? <text x={cx(i)} y={y(o.value)} textAnchor="middle" dominantBaseline="middle" fontSize={16} fill={pal.fg} stroke="none">*</text> : <circle cx={cx(i)} cy={y(o.value)} r={3.4} fill="none" />}
              <text x={cx(i) + 9} y={y(o.value)} dominantBaseline="middle" fontSize={10.5} fill={pal.muted} stroke="none">{o.row}</text></g>
          ))}
        </g>
      ))}
      <XAxisCat pal={pal} cats={d.groups.map((g) => g.name)} x={cx} bw={bw} label={p.xLabel} />
    </>
  );
}

function Scatter({ d, p, pal }: { d: ScatterData; p: PlotBlock; pal: Pal }) {
  const xv = finite([...d.series.flatMap((s) => s.x), ...(d.fit?.x ?? [])]); const yv = finite([...d.series.flatMap((s) => s.y), ...(d.fit?.y ?? [])]);
  const xs = niceTicks(Math.min(...xv), Math.max(...xv), 7); const ys = niceTicks(Math.min(...yv), Math.max(...yv), 6);
  const x = lin(xs.min, xs.max, area.left, area.right); const y = lin(ys.min, ys.max, area.bottom, area.top);
  return (
    <>
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
      {d.series.map((s, si) => s.x.map((v, i) => (Number.isFinite(v) && Number.isFinite(s.y[i]) ? <circle key={`${si}-${i}`} cx={x(v)} cy={y(s.y[i])} r={3.6} fill={pal.series[si % pal.series.length]} fillOpacity={0.6} stroke={pal.series[si % pal.series.length]} strokeWidth={0.8} /> : null)))}
      {d.fit && <polyline fill="none" stroke={pal.fg} strokeWidth={2} strokeDasharray="7 4" points={d.fit.x.map((v, i) => `${x(v)},${y(d.fit!.y[i])}`).join(' ')} />}
      <XAxisNum pal={pal} ticks={xs.ticks} step={xs.step} x={x} label={p.xLabel} />
      {d.fit?.label && <text x={area.left + 10} y={area.top + 14} fontSize={12.5} fill={pal.fg} fontStyle="italic">{d.fit.label}</text>}
      {d.series.length > 1 && <Legend pal={pal} names={d.series.map((s) => s.name)} />}
    </>
  );
}

function Line({ d, p, pal }: { d: LineData; p: PlotBlock; pal: Pal }) {
  const all = finite(d.series.flatMap((s) => s.values));
  const ys = niceTicks(Math.min(...all), Math.max(...all), 6); const y = lin(ys.min, ys.max, area.bottom, area.top);
  const bw = (area.right - area.left) / Math.max(1, d.categories.length); const cx = (i: number) => area.left + bw * (i + 0.5);
  return (
    <>
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
      {d.series.map((s, si) => {
        const col = pal.series[si % pal.series.length];
        const pts = s.values.map((v, i) => (v === null || v === undefined ? null : [cx(i), y(v)] as const));
        return (
          <g key={si}>
            <polyline fill="none" stroke={col} strokeWidth={2.2} strokeDasharray={si % 2 ? '6 3' : undefined} points={pts.filter(Boolean).map((q) => `${q![0]},${q![1]}`).join(' ')} />
            {pts.map((q, i) => (q ? (si % 2 ? <rect key={i} x={q[0] - 4} y={q[1] - 4} width={8} height={8} fill={col}><title>{`${d.categories[i]}: ${fmt(s.values[i] as number)}`}</title></rect> : <circle key={i} cx={q[0]} cy={q[1]} r={4.2} fill={col}><title>{`${d.categories[i]}: ${fmt(s.values[i] as number)}`}</title></circle>) : null))}
          </g>
        );
      })}
      <XAxisCat pal={pal} cats={d.categories} x={cx} bw={bw} label={p.xLabel} />
      {d.series.length > 1 && <Legend pal={pal} names={d.series.map((s) => s.name)} />}
    </>
  );
}

function QQ({ d, p, pal }: { d: QQData; p: PlotBlock; pal: Pal }) {
  const xv = finite([...d.theoretical, ...(d.line?.x ?? [])]); const yv = finite([...d.sample, ...(d.line?.y ?? [])]);
  const xs = niceTicks(Math.min(...xv), Math.max(...xv), 7); const ys = niceTicks(Math.min(...yv), Math.max(...yv), 6);
  const x = lin(xs.min, xs.max, area.left, area.right); const y = lin(ys.min, ys.max, area.bottom, area.top);
  return (
    <>
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel ?? 'Gözlenen değer'} />
      {d.line && <line x1={x(d.line.x[0])} x2={x(d.line.x[1])} y1={y(d.line.y[0])} y2={y(d.line.y[1])} stroke={pal.series[5]} strokeWidth={2} />}
      {d.theoretical.map((v, i) => <circle key={i} cx={x(v)} cy={y(d.sample[i])} r={3.3} fill={pal.series[0]} fillOpacity={0.65} />)}
      <XAxisNum pal={pal} ticks={xs.ticks} step={xs.step} x={x} label={p.xLabel ?? 'Beklenen normal değer'} />
    </>
  );
}

function Scree({ d, p, pal }: { d: ScreeData; p: PlotBlock; pal: Pal }) {
  const ys = niceTicks(0, Math.max(...finite(d.y), 1), 6); const y = lin(ys.min, ys.max, area.bottom, area.top);
  const xs = lin(Math.min(...d.x) - 0.5, Math.max(...d.x) + 0.5, area.left, area.right);
  return (
    <>
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel ?? 'Özdeğer'} />
      {1 <= ys.max && <g><line x1={area.left} x2={area.right} y1={y(1)} y2={y(1)} stroke={pal.muted} strokeDasharray="5 4" /><text x={area.right - 4} y={y(1) - 5} textAnchor="end" fontSize={11} fill={pal.muted}>Kaiser ölçütü (1)</text></g>}
      <polyline fill="none" stroke={pal.series[0]} strokeWidth={2.2} points={d.x.map((v, i) => `${xs(v)},${y(d.y[i])}`).join(' ')} />
      {d.x.map((v, i) => <circle key={i} cx={xs(v)} cy={y(d.y[i])} r={4.2} fill={pal.series[0]}><title>{`Bileşen ${v}: ${fmt(d.y[i])}`}</title></circle>)}
      <g>
        <line x1={area.left} x2={area.right} y1={area.bottom} y2={area.bottom} stroke={pal.fg} />
        {d.x.map((v) => <text key={v} x={xs(v)} y={area.bottom + 19} fontSize={12} fill={pal.muted} textAnchor="middle">{v}</text>)}
        <text x={(area.left + area.right) / 2} y={H - 22} fontSize={13} fill={pal.fg} textAnchor="middle">{p.xLabel ?? 'Bileşen'}</text>
      </g>
    </>
  );
}

// ---------------------------------------------------------------- v0.3 türleri
const nf = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v);
const arr = <T,>(a: T[] | null | undefined): T[] => (Array.isArray(a) ? a : []);
/** En çok `max` etiket kalacak biçimde indeks adımı. */
const stepFor = (n: number, max: number) => Math.max(1, Math.ceil(n / max));

function ErrorBars({ d, p, pal }: { d: ErrorBarData; p: PlotBlock; pal: Pal }) {
  const series = arr(d.series);
  const n = Math.max(arr(d.categories).length, ...series.map((s) => arr(s.mean).length), 0);
  const cats = Array.from({ length: n }, (_, i) => String(d.categories?.[i] ?? i + 1));
  const all = finite(series.flatMap((s) => [...arr(s.mean), ...arr(s.lower), ...arr(s.upper)]));
  const ys = niceTicks(Math.min(...all), Math.max(...all), 6); const y = lin(ys.min, ys.max, area.bottom, area.top);
  const bw = (area.right - area.left) / Math.max(1, n); const cx = (i: number) => area.left + bw * (i + 0.5);
  const k = Math.max(1, series.length); const gap = Math.min(bw * 0.7 / k, 28);
  return (
    <>
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
      {series.map((s, si) => {
        const col = pal.series[si % pal.series.length]; const off = (si - (k - 1) / 2) * gap;
        return (
          <g key={si} stroke={col} strokeWidth={1.6}>
            {Array.from({ length: n }, (_, i) => {
              const m = s.mean?.[i]; if (!nf(m)) return null;
              const lo = s.lower?.[i]; const up = s.upper?.[i]; const x = cx(i) + off; const has = nf(lo) && nf(up);
              const tip = `${cats[i]}${k > 1 ? ` / ${s.name}` : ''}: ${fmt(m)}${has ? ` [${fmt(lo)}; ${fmt(up)}]` : ''}`;
              return (
                <g key={i}>
                  {has && <><line x1={x} x2={x} y1={y(lo)} y2={y(up)} /><line x1={x - 5} x2={x + 5} y1={y(up)} y2={y(up)} /><line x1={x - 5} x2={x + 5} y1={y(lo)} y2={y(lo)} /></>}
                  {si % 2 ? <rect x={x - 4.2} y={y(m) - 4.2} width={8.4} height={8.4} fill={col}><title>{tip}</title></rect> : <circle cx={x} cy={y(m)} r={4.6} fill={col}><title>{tip}</title></circle>}
                </g>
              );
            })}
          </g>
        );
      })}
      <XAxisCat pal={pal} cats={cats} x={cx} bw={bw} label={p.xLabel} />
      {d.note && <text x={area.left + 8} y={area.top + 12} fontSize={12} fill={pal.muted}>{trunc(String(d.note), 60)}</text>}
      {k > 1 && <Legend pal={pal} names={series.map((s) => String(s.name))} />}
    </>
  );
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

function XY({ d, p, pal }: { d: XYData; p: PlotBlock; pal: Pal }) {
  const series = arr(d.series); const cats = arr(d.xCategories).map(String); const hl = arr(d.hlines).filter((h) => nf(h?.y)); const vl = arr(d.vlines).filter((v) => nf(v?.x));
  const xv = finite([...series.flatMap((s) => [...arr(s.x), ...arr(s.censor?.x)]), ...vl.map((v) => v.x)]);
  const yv = finite([...series.flatMap((s) => [...arr(s.y), ...arr(s.censor?.y)]), ...hl.map((h) => h.y)]);
  const ys = niceTicks(Math.min(...yv), Math.max(...yv), 6); const y = lin(ys.min, ys.max, area.bottom, area.top);
  let x: (v: number) => number; let xAxis;
  if (cats.length) {
    const lo = Math.min(1, ...xv) - 0.5; const hi = Math.max(cats.length, ...xv) + 0.5; x = lin(lo, hi, area.left, area.right);
    const st = stepFor(cats.length, 12); const rot = cats.some((c) => c.length > 6) && cats.length > 3;
    xAxis = (
      <g>
        <line x1={area.left} x2={area.right} y1={area.bottom} y2={area.bottom} stroke={pal.fg} />
        {cats.map((c, i) => (i % st === 0 ? (
          <g key={i}><line x1={x(i + 1)} x2={x(i + 1)} y1={area.bottom} y2={area.bottom + 5} stroke={pal.fg} />
            <text x={x(i + 1)} y={area.bottom + 19} fontSize={12} fill={pal.muted} textAnchor={rot ? 'end' : 'middle'} transform={rot ? `rotate(-30 ${x(i + 1)} ${area.bottom + 19})` : undefined}><title>{c}</title>{trunc(c, 14)}</text></g>
        ) : null))}
        {p.xLabel && <text x={(area.left + area.right) / 2} y={H - 6} fontSize={13} fill={pal.fg} textAnchor="middle">{p.xLabel}</text>}
      </g>
    );
  } else {
    const xs = niceTicks(Math.min(...xv), Math.max(...xv), 7); x = lin(xs.min, xs.max, area.left, area.right);
    xAxis = <XAxisNum pal={pal} ticks={xs.ticks} step={xs.step} x={x} label={p.xLabel} />;
  }
  const maxPts = Math.max(0, ...series.map((s) => arr(s.x).length));
  return (
    <>
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel} />
      {vl.map((v, i) => (
        <g key={`v${i}`}><line x1={x(v.x)} x2={x(v.x)} y1={area.top} y2={area.bottom} stroke={pal.muted} strokeDasharray="5 4" />
          {v.label && <text x={x(v.x) + 4} y={area.top + 12 + (i % 3) * 14} fontSize={11} fill={pal.muted}>{trunc(String(v.label), 24)}</text>}</g>
      ))}
      {hl.map((h, i) => {
        const yy = y(h.y); const above = yy > area.top + 14;
        return (
          <g key={`h${i}`}><line x1={area.left} x2={area.right} y1={yy} y2={yy} stroke={pal.series[5]} strokeWidth={1.4} strokeDasharray={h.dash ? '6 4' : undefined} />
            {h.label && <text x={area.right - 4} y={above ? yy - 4 : yy + 13} fontSize={11.5} fill={pal.fg} textAnchor="end">{trunc(String(h.label), 28)}</text>}</g>
        );
      })}
      {series.map((s, si) => {
        const col = pal.series[si % pal.series.length]; const mode = s.mode ?? 'line';
        const segs = segments(arr(s.x), arr(s.y), x, y);
        const pathD = mode === 'points' ? '' : segs.map((sg) => sg.map(([px, py], i) => (i === 0 ? `M${px} ${py}` : mode === 'step' ? `H${px} V${py}` : `L${px} ${py}`)).join('')).join('');
        const dots = mode === 'points' || (mode === 'linepoints' && maxPts <= 400);
        const cx = arr(s.censor?.x); const cy = arr(s.censor?.y);
        return (
          <g key={si}>
            {pathD && <path d={pathD} fill="none" stroke={col} strokeWidth={2} strokeDasharray={s.dash ? '7 4' : undefined} strokeLinejoin="round" />}
            {dots && segs.flat().map(([px, py], i) => <circle key={i} cx={px} cy={py} r={mode === 'points' ? 3.4 : 3} fill={col} fillOpacity={mode === 'points' ? 0.7 : 1} />)}
            {cx.map((c, i) => (nf(c) && nf(cy[i]) ? <path key={`c${i}`} d={`M${x(c) - 4} ${y(cy[i])}h8M${x(c)} ${y(cy[i]) - 4}v8`} stroke={col} strokeWidth={1.6} fill="none" /> : null))}
          </g>
        );
      })}
      {xAxis}
      {series.length > 1 && <Legend pal={pal} names={series.map((s) => String(s.name))} />}
    </>
  );
}

function ACF({ d, p, pal }: { d: ACFData; p: PlotBlock; pal: Pal }) {
  const lags = arr(d.lags); const vals = arr(d.values); const n = Math.min(lags.length, vals.length);
  const b = nf(d.bound) && d.bound > 0 ? d.bound : null;
  const lv = finite(lags.slice(0, n));
  const ys = niceTicks(Math.min(0, ...finite(vals), b === null ? 0 : -b), Math.max(0, ...finite(vals), b ?? 0), 6); const y = lin(ys.min, ys.max, area.bottom, area.top);
  const lo = (lv.length ? Math.min(...lv) : 0) - 0.7; const hi = (lv.length ? Math.max(...lv) : 1) + 0.7; const x = lin(lo, hi, area.left, area.right);
  const bwid = Math.max(1.5, Math.min(9, ((area.right - area.left) / Math.max(1, hi - lo)) * 0.55));
  const st = stepFor(n, 24);
  return (
    <>
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel ?? 'ACF'} />
      {Array.from({ length: n }, (_, i) => {
        const l = lags[i], v = vals[i]; if (!nf(l) || !nf(v)) return null;
        const out = b !== null && Math.abs(v) > b;
        return <rect key={i} x={x(l) - bwid / 2} y={Math.min(y(0), y(v))} width={bwid} height={Math.max(1, Math.abs(y(0) - y(v)))} fill={out ? pal.series[1] : pal.series[0]}><title>{`Gecikme ${fmt(l)}: ${fmt(v)}${out ? ' (sınır dışı)' : ''}`}</title></rect>;
      })}
      <line x1={area.left} x2={area.right} y1={y(0)} y2={y(0)} stroke={pal.fg} strokeWidth={1} />
      {b !== null && [b, -b].map((v, i) => (
        <g key={i}><line x1={area.left} x2={area.right} y1={y(v)} y2={y(v)} stroke={pal.series[5]} strokeWidth={1.4} strokeDasharray="6 4" />
          <text x={area.right - 4} y={i === 0 ? y(v) - 4 : y(v) + 13} fontSize={11} fill={pal.muted} textAnchor="end">{`${i === 0 ? '+' : '−'}${fmt(b)}`}</text></g>
      ))}
      <g>
        <line x1={area.left} x2={area.right} y1={area.bottom} y2={area.bottom} stroke={pal.fg} />
        {Array.from({ length: n }, (_, i) => (nf(lags[i]) && i % st === 0 ? (
          <g key={i}><line x1={x(lags[i])} x2={x(lags[i])} y1={area.bottom} y2={area.bottom + 5} stroke={pal.fg} /><text x={x(lags[i])} y={area.bottom + 19} fontSize={12} fill={pal.muted} textAnchor="middle">{fmt(lags[i])}</text></g>
        ) : null))}
        <text x={(area.left + area.right) / 2} y={H - 22} fontSize={13} fill={pal.fg} textAnchor="middle">{p.xLabel ?? 'Gecikme'}</text>
      </g>
    </>
  );
}

// ---- dendrogram (R hclust biçimi) ----
const DENDRO = { leaf: 18, minW: 640, maxW: 3200, top: 24, plotH: 300, left: 66, right: 24 };
const dendroN = (d: DendrogramData) => Math.max(arr(d?.order).length, arr(d?.merge).length + 1, 0);
const dendroLabelH = (d: DendrogramData) => Math.min(130, 14 + 6.4 * Math.min(18, Math.max(2, ...arr(d?.labels).map((l) => String(l).length))));
function dendroSize(d: DendrogramData) {
  const n = dendroN(d);
  return { w: Math.min(DENDRO.maxW, Math.max(DENDRO.minW, n * DENDRO.leaf + DENDRO.left + DENDRO.right)), h: Math.round(DENDRO.top + DENDRO.plotH + dendroLabelH(d) + 34) };
}

function Dendrogram({ d, p, pal }: { d: DendrogramData; p: PlotBlock; pal: Pal }) {
  const merge = arr(d.merge); const height = arr(d.height); const n = merge.length + 1;
  if (!merge.length) return <text x={20} y={40} fill={pal.fg}>Dendrogram için en az iki gözlem gerekir.</text>;
  if (height.length < merge.length) throw new Error('height eksik');
  const { w, h } = dendroSize(d);
  const ar: Axes = { left: DENDRO.left, right: w - DENDRO.right, top: DENDRO.top, bottom: DENDRO.top + DENDRO.plotH };
  let order = arr(d.order).map(Number);
  if (order.length !== n) order = Array.from({ length: n }, (_, i) => i + 1);
  if (Math.min(...order) === 0) order = order.map((o) => o + 1); // 0 tabanlı gelirse
  const pos = new Map<number, number>(); order.forEach((o, i) => pos.set(o, i));
  const slot = (ar.right - ar.left) / n; const lx = (i: number) => ar.left + slot * (i + 0.5);
  const hmax = Math.max(...finite(height), 0);
  const ys = niceTicks(0, hmax > 0 ? hmax : 1, 6); const y = lin(ys.min, ys.max, ar.bottom, ar.top);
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
      <YAxis pal={pal} ticks={ys.ticks} step={ys.step} y={y} label={p.yLabel ?? 'Birleşme uzaklığı'} ar={ar} />
      <path d={paths.join('')} fill="none" stroke={pal.series[0]} strokeWidth={1.6} strokeLinejoin="round" />
      {merge.map((_, k) => <circle key={k} cx={nodes[k].x} cy={y(nodes[k].h)} r={2.2} fill={pal.series[0]}><title>{`Birleşme ${k + 1}: uzaklık ${fmt(nodes[k].h)}`}</title></circle>)}
      <line x1={ar.left} x2={ar.right} y1={ar.bottom} y2={ar.bottom} stroke={pal.fg} />
      {order.map((o, i) => (i % st === 0 ? (
        <text key={i} transform={`translate(${lx(i) + 4} ${ar.bottom + 8}) rotate(-90)`} fontSize={11.5} fill={pal.fg} textAnchor="end"><title>{nameOf(o)}</title>{trunc(nameOf(o), 18)}</text>
      ) : null))}
      <text x={(ar.left + ar.right) / 2} y={h - 8} fontSize={13} fill={pal.fg} textAnchor="middle">{p.xLabel ?? ''}</text>
    </>
  );
}

// ---- matris saçılım ----
const smCell = (k: number) => Math.min(150, Math.floor(600 / Math.max(1, k)));
function smSize(d: ScatterMatrixData) { const k = Math.min(6, Math.max(1, arr(d?.vars).length)); const s = k * smCell(k) + 40; return { w: s, h: s }; }

function ScatterMatrix({ d, pal }: { d: ScatterMatrixData; p: PlotBlock; pal: Pal }) {
  const vars = arr(d.vars).slice(0, 6).map(String); const k = vars.length; const c = smCell(k);
  if (k < 2) return <text x={20} y={40} fill={pal.fg}>Matris saçılım için en az iki değişken gerekir.</text>;
  const cols = vars.map((_, j) => arr(d.data?.[j]));
  const rng = cols.map((col) => { const f = finite(col); if (!f.length) return [0, 1] as const; const lo = Math.min(...f), hi = Math.max(...f); const pad = (hi - lo || Math.abs(hi) || 1) * 0.06; return [lo - pad, hi + pad] as const; });
  const n = Math.min(...cols.map((col) => col.length));
  const idx: number[] = []; const st = Math.max(1, Math.ceil(n / 250)); for (let i = 0; i < n; i += st) idx.push(i);
  const o = 20; const pad = 6;
  return (
    <>
      {vars.map((vi, i) => vars.map((vj, j) => {
        const gx = o + j * c; const gy = o + i * c;
        if (i === j) {
          const f = finite(cols[i]);
          return (
            <g key={`${i}-${j}`}>
              <rect x={gx} y={gy} width={c} height={c} fill={pal.grid} fillOpacity={0.35} stroke={pal.grid}><title>{vi}</title></rect>
              <text x={gx + c / 2} y={gy + c / 2} fontSize={13} fontWeight={600} fill={pal.fg} textAnchor="middle" dominantBaseline="middle"><title>{vi}</title>{trunc(vi, Math.max(6, Math.floor(c / 7.5)))}</text>
              {f.length > 0 && <text x={gx + c / 2} y={gy + c / 2 + 18} fontSize={10.5} fill={pal.muted} textAnchor="middle">{`${fmt(Math.min(...f))} – ${fmt(Math.max(...f))}`}</text>}
            </g>
          );
        }
        const X = lin(rng[j][0], rng[j][1], gx + pad, gx + c - pad); const Y = lin(rng[i][0], rng[i][1], gy + c - pad, gy + pad);
        return (
          <g key={`${i}-${j}`}>
            <rect x={gx} y={gy} width={c} height={c} fill="none" stroke={pal.grid}><title>{`${vi} (dikey) – ${vj} (yatay)`}</title></rect>
            {idx.map((r) => (nf(cols[j][r]) && nf(cols[i][r]) ? <circle key={r} cx={X(cols[j][r] as number)} cy={Y(cols[i][r] as number)} r={1.9} fill={pal.series[0]} fillOpacity={0.55} /> : null))}
          </g>
        );
      }))}
    </>
  );
}

const NEW_KINDS = new Set(['errorbar', 'xy', 'acf', 'dendrogram', 'scattermatrix']);
/** Grafiğin doğal boyutu (ekran, SVG/PNG ve Word/HTML çıktısı aynı değeri kullanır). */
export function plotSize(block: PlotBlock): { w: number; h: number } {
  try {
    if (block.kind === 'dendrogram') return dendroSize(block.data as DendrogramData);
    if (block.kind === 'scattermatrix') return smSize(block.data as ScatterMatrixData);
  } catch { /* varsayılan boyut */ }
  return { w: W, h: H };
}
/** Ekranda doğal genişlikte (yatay kaydırmalı) gösterilmesi gereken türler. */
export const isWidePlot = (block: PlotBlock) => block.kind === 'dendrogram' || plotSize(block).w > W;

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

/** Saf SVG grafik (ekran + dışa aktarma aynı bileşeni kullanır). */
export function PlotSvg({ block, pal, number }: { block: PlotBlock; pal: Pal; number?: number }): ReactElement {
  const { w, h } = plotSize(block);
  let body: ReactElement;
  // Bileşenler kanca kullanmaz; doğrudan çağırmak, hataları try/catch ile (sunucu tarafı dışa aktarmada da) yakalar.
  try {
    switch (block.kind) {
      case 'histogram': body = Histogram({ d: block.data as HistogramData, p: block, pal }); break;
      case 'bar': body = Bars({ d: block.data as BarData, p: block, pal }); break;
      case 'pie': body = Pie({ d: block.data as PieData, pal }); break;
      case 'box': body = Box({ d: block.data as BoxData, p: block, pal }); break;
      case 'scatter': body = Scatter({ d: block.data as ScatterData, p: block, pal }); break;
      case 'line': body = Line({ d: block.data as LineData, p: block, pal }); break;
      case 'qq': body = QQ({ d: block.data as QQData, p: block, pal }); break;
      case 'scree': body = Scree({ d: block.data as ScreeData, p: block, pal }); break;
      case 'errorbar': body = ErrorBars({ d: block.data as ErrorBarData, p: block, pal }); break;
      case 'xy': body = XY({ d: block.data as XYData, p: block, pal }); break;
      case 'acf': body = ACF({ d: block.data as ACFData, p: block, pal }); break;
      case 'dendrogram': body = Dendrogram({ d: block.data as DendrogramData, p: block, pal }); break;
      case 'scattermatrix': body = ScatterMatrix({ d: block.data as ScatterMatrixData, p: block, pal }); break;
      default: body = <text x={20} y={40} fill={pal.fg}>Desteklenmeyen grafik türü: {String(block.kind)}</text>;
    }
  } catch {
    body = <text x={20} y={40} fill={pal.fg}>Grafik çizilemedi (veri biçimi beklenmedik).</text>;
  }
  const label = `${number !== undefined ? `Şekil ${number}. ` : ''}${block.title}`;
  const desc = NEW_KINDS.has(block.kind) ? describe(block) : '';
  return (
    <svg xmlns="http://www.w3.org/2000/svg" viewBox={`0 0 ${w} ${h}`} width="100%" role="img" aria-label={label} fontFamily={FONT} style={{ maxWidth: w, display: 'block' }}>
      <title>{label}</title>
      {desc && <desc>{desc}</desc>}
      <rect width={w} height={h} fill={pal.bg} />
      <ErrorBoundary resetKey={block} fallback={<text x={20} y={40} fill={pal.fg}>Grafik çizilemedi (veri biçimi beklenmedik).</text>}>{body}</ErrorBoundary>
    </svg>
  );
}
