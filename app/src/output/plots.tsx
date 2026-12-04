import type { ReactElement } from 'react';
import type { BarData, BoxData, HistogramData, LineData, PieData, PlotBlock, QQData, ScatterData, ScreeData } from '../engine/types';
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

function YAxis({ pal, ticks, step, y, label }: { pal: Pal; ticks: number[]; step: number; y: (v: number) => number; label?: string }) {
  return (
    <g>
      {ticks.map((t) => (
        <g key={t}>
          <line x1={area.left} x2={area.right} y1={y(t)} y2={y(t)} stroke={pal.grid} strokeWidth={1} />
          <text x={area.left - 8} y={y(t)} fontSize={12} fill={pal.muted} textAnchor="end" dominantBaseline="middle">{tickLabel(t, step).replace('.', ',')}</text>
        </g>
      ))}
      <line x1={area.left} x2={area.left} y1={area.top} y2={area.bottom} stroke={pal.fg} strokeWidth={1} />
      {label && <text transform={`translate(16 ${(area.top + area.bottom) / 2}) rotate(-90)`} fontSize={13} fill={pal.fg} textAnchor="middle">{label}</text>}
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
      {label && <text x={(area.left + area.right) / 2} y={H - 22} fontSize={13} fill={pal.fg} textAnchor="middle">{label}</text>}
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
      {label && <text x={(area.left + area.right) / 2} y={H - 6} fontSize={13} fill={pal.fg} textAnchor="middle">{label}</text>}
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

/** Saf SVG grafik (ekran + dışa aktarma aynı bileşeni kullanır). */
export function PlotSvg({ block, pal, number }: { block: PlotBlock; pal: Pal; number?: number }): ReactElement {
  let body: ReactElement;
  try {
    switch (block.kind) {
      case 'histogram': body = <Histogram d={block.data as HistogramData} p={block} pal={pal} />; break;
      case 'bar': body = <Bars d={block.data as BarData} p={block} pal={pal} />; break;
      case 'pie': body = <Pie d={block.data as PieData} pal={pal} />; break;
      case 'box': body = <Box d={block.data as BoxData} p={block} pal={pal} />; break;
      case 'scatter': body = <Scatter d={block.data as ScatterData} p={block} pal={pal} />; break;
      case 'line': body = <Line d={block.data as LineData} p={block} pal={pal} />; break;
      case 'qq': body = <QQ d={block.data as QQData} p={block} pal={pal} />; break;
      case 'scree': body = <Scree d={block.data as ScreeData} p={block} pal={pal} />; break;
      default: body = <text x={20} y={40} fill={pal.fg}>Desteklenmeyen grafik türü: {String(block.kind)}</text>;
    }
  } catch {
    body = <text x={20} y={40} fill={pal.fg}>Grafik çizilemedi (veri biçimi beklenmedik).</text>;
  }
  const label = `${number !== undefined ? `Şekil ${number}. ` : ''}${block.title}`;
  return (
    <svg xmlns="http://www.w3.org/2000/svg" viewBox={`0 0 ${W} ${H}`} width="100%" role="img" aria-label={label} fontFamily={FONT} style={{ maxWidth: W, display: 'block' }}>
      <title>{label}</title>
      <rect width={W} height={H} fill={pal.bg} />
      <ErrorBoundary resetKey={block} fallback={<text x={20} y={40} fill={pal.fg}>Grafik çizilemedi (veri biçimi beklenmedik).</text>}>{body}</ErrorBoundary>
    </svg>
  );
}
