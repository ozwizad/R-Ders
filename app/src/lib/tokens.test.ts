import { describe, expect, it } from 'vitest';
import { readFileSync } from 'node:fs';
import { contrast, DARK, LIGHT } from './tokens';

const css = readFileSync(new URL('../index.css', import.meta.url), 'utf8');
const kebab = (k: string) => k.replace(/[A-Z]/g, (m) => '-' + m.toLowerCase());

function block(sel: string): string { const i = css.indexOf(sel); return css.slice(i, css.indexOf('}', i)); }

describe('tema belirteçleri', () => {
  for (const [name, t, sel] of [['açık', LIGHT, ':root {'], ['koyu', DARK, ':root.dark {']] as const) {
    it(`${name} tema index.css ile aynı`, () => {
      const b = block(sel);
      for (const [k, v] of Object.entries(t)) expect(b.toLowerCase()).toContain(`--${kebab(k)}: ${v.toLowerCase()}`);
    });
    it(`${name} tema WCAG AA (>= 4.5:1)`, () => {
      const pairs: [string, string][] = [
        [t.fg, t.bg], [t.fg, t.panel], [t.fg, t.panel2], [t.muted, t.bg], [t.muted, t.panel], [t.muted, t.panel2],
        [t.accent, t.bg], [t.accent, t.panel], [t.accent, t.accentSoft], [t.accentFg, t.accent],
        [t.ok, t.panel], [t.ok, t.okSoft], [t.warn, t.panel], [t.warn, t.warnSoft], [t.danger, t.panel], [t.danger, t.dangerSoft],
        [t.fg, t.sel], [t.fg, t.rowAlt], [t.muted, t.rowAlt],
        [t.chromeFg, t.chrome], [t.chromeFg, t.chromeSoft], [t.chromeMuted, t.chromeSoft], [t.chromeMuted, t.chrome],
      ];
      for (const [a, b] of pairs) expect(contrast(a, b), `${a} / ${b}`).toBeGreaterThanOrEqual(4.5);
    });
  }
});
