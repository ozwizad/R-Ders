import { describe, expect, it } from 'vitest';
import { readFileSync } from 'node:fs';
import { contrast, DARK, LIGHT } from './tokens';
import { TABLE_DARK, TABLE_LIGHT } from './tableTokens';

const css = readFileSync(new URL('../index.css', import.meta.url), 'utf8');
const kebab = (k: string) => k.replace(/[A-Z]/g, (m) => '-' + m.toLowerCase());
function block(sel: string): string { const i = css.indexOf(sel); return css.slice(i, css.indexOf('}', i)); }

describe('SPSS tablo renkleri', () => {
  for (const [name, t, base, sel] of [['açık', TABLE_LIGHT, LIGHT, ':root {'], ['koyu', TABLE_DARK, DARK, ':root.dark {']] as const) {
    it(`${name} tema index.css ile aynı`, () => {
      const b = block(sel).toLowerCase();
      for (const [k, v] of Object.entries(t)) expect(b).toContain(`--t-${kebab(k)}: ${v.toLowerCase()}`);
    });
    it(`${name} tema WCAG AA (>= 4.5:1): başlık gölgesi, veri hücresi, dipnot`, () => {
      const pairs: [string, string][] = [[t.headFg, t.head], [t.cellFg, t.cell], [t.cellFg, t.head], [base.muted, base.panel], [base.fg, base.panel]];
      for (const [a, b] of pairs) expect(contrast(a, b), `${a} / ${b}`).toBeGreaterThanOrEqual(4.5);
    });
    it(`${name} tema: ızgara çizgisi hücre zemininden, çerçeve çizgiden ayırt edilir`, () => {
      expect(contrast(t.line, t.cell)).toBeGreaterThan(1.1);
      expect(contrast(t.frame, t.cell)).toBeGreaterThanOrEqual(1.6);
      expect(contrast(t.frame, t.cell)).toBeGreaterThan(contrast(t.line, t.cell));
    });
  }
});
