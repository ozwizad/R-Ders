/** Tema belirteçleri: index.css ile BİREBİR aynı olmalı (tokens.test.ts bunu ve WCAG AA kontrastını doğrular). */
export const LIGHT = {
  bg: '#F2F4F8', panel: '#FBFCFE', panel2: '#E9EDF4', border: '#D3D9E3', fg: '#1B2430', muted: '#536072',
  accent: '#2F5DA8', accentFg: '#FFFFFF', accentSoft: '#E3EAF5', ok: '#2A6A3C', warn: '#8A5300', danger: '#A3302A',
  okSoft: '#E4EFE4', warnSoft: '#F4EAD3', dangerSoft: '#F5E2DF', rowAlt: '#F0F3F8', sel: '#D6E2F3',
  chrome: '#1F3A5F', chromeFg: '#F2F5FA', chromeSoft: '#2E4D78', chromeMuted: '#C3CFE0',
} as const;
export const DARK = {
  bg: '#1E2124', panel: '#25282C', panel2: '#2D3135', border: '#3E4349', fg: '#E3E1DC', muted: '#A3A8AE',
  accent: '#8DB4E8', accentFg: '#14181D', accentSoft: '#2B3745', ok: '#7DC595', warn: '#E0B060', danger: '#F09A92',
  okSoft: '#243229', warnSoft: '#3A3223', dangerSoft: '#3D2A28', rowAlt: '#292D31', sel: '#33465C',
  chrome: '#172233', chromeFg: '#E6EAF0', chromeSoft: '#25344A', chromeMuted: '#AEB9C9',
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
