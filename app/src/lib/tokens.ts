/** Tema belirteçleri: index.css ile BİREBİR aynı olmalı (tokens.test.ts bunu ve WCAG AA kontrastını doğrular). */
export const LIGHT = {
  bg: '#F6F4EF', panel: '#FBFAF7', panel2: '#EFECE4', border: '#D6D1C4', fg: '#22262B', muted: '#5A616A',
  accent: '#2B5A96', accentFg: '#FFFFFF', accentSoft: '#E1E9F3', ok: '#2A6A3C', warn: '#8A5300', danger: '#A3302A',
  okSoft: '#E4EFE4', warnSoft: '#F4EAD3', dangerSoft: '#F5E2DF', rowAlt: '#F3F0E9', sel: '#D8E4F2',
} as const;
export const DARK = {
  bg: '#1E2124', panel: '#25282C', panel2: '#2D3135', border: '#3E4349', fg: '#E3E1DC', muted: '#A3A8AE',
  accent: '#8DB4E8', accentFg: '#14181D', accentSoft: '#2B3745', ok: '#7DC595', warn: '#E0B060', danger: '#F09A92',
  okSoft: '#243229', warnSoft: '#3A3223', dangerSoft: '#3D2A28', rowAlt: '#292D31', sel: '#33465C',
} as const;
export type Tokens = Record<keyof typeof LIGHT, string>;

function lin(c: number): number { const s = c / 255; return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4); }
export function luminance(hex: string): number {
  const h = hex.replace('#', '');
  const [r, g, b] = [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
  return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
}
export function contrast(a: string, b: string): number {
  const [la, lb] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (la + 0.05) / (lb + 0.05);
}

/** Grafik paleti: Okabe-Ito (renk körlüğüne dayanıklı). */
export const PLOT_COLORS = ['#0072B2', '#E69F00', '#009E73', '#CC79A7', '#56B4E9', '#D55E00', '#7A7A7A', '#B8A200'];
