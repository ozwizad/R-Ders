import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { importDelimitedBytes } from '../src/data/text.ts';
import { importXlsxBytes } from '../src/data/xlsx.ts';
import { importSavBytes } from '../src/data/sav.ts';
import { ImportError } from '../src/data/limits.ts';
import { validateProject } from '../src/data/project.ts';

const fx = (n: string) => new Uint8Array(readFileSync(new URL(`./fixtures/${n}`, import.meta.url)));

function rng(seed: number) {
  let a = seed >>> 0;
  return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}

/** Çökmemeli / asılmamalı: ya geçerli sonuç ya ImportError. */
function mustBeClean(fn: () => unknown) {
  const t = performance.now();
  try { fn(); } catch (e) {
    if (!(e instanceof ImportError)) throw new Error('Temiz olmayan hata: ' + (e instanceof Error ? e.stack : String(e)));
  }
  expect(performance.now() - t).toBeLessThan(5000);
}

const parsers: [string, (b: Uint8Array) => unknown, string][] = [
  ['sav', (b) => importSavBytes(b), 'basic_byte.sav'],
  ['sav-none', (b) => importSavBytes(b), 'basic_none.sav'],
  ['sav-py', (b) => importSavBytes(b), 'py_basic.sav'],
  ['xlsx', (b) => importXlsxBytes(b), 'basic.xlsx'],
  ['csv', (b) => importDelimitedBytes(b), 'tr_semicolon.csv'],
];

describe('fuzz: bozuk girdi', () => {
  for (const [name, fn, file] of parsers) {
    it(`${name}: rastgele baytlar`, () => {
      const r = rng(1);
      for (let i = 0; i < 200; i++) {
        const b = new Uint8Array(Math.floor(r() * 600));
        for (let k = 0; k < b.length; k++) b[k] = Math.floor(r() * 256);
        mustBeClean(() => fn(b));
      }
    });
    it(`${name}: her uzunlukta kesilmiş dosya`, () => {
      const src = fx(file);
      const step = Math.max(1, Math.floor(src.length / 300));
      for (let n = 0; n < src.length; n += step) mustBeClean(() => fn(src.slice(0, n)));
    });
    it(`${name}: rastgele bit/bayt bozma`, () => {
      const src = fx(file);
      const r = rng(7);
      for (let i = 0; i < 300; i++) {
        const b = src.slice();
        const flips = 1 + Math.floor(r() * 6);
        for (let k = 0; k < flips; k++) b[Math.floor(r() * b.length)] = Math.floor(r() * 256);
        mustBeClean(() => fn(b));
      }
    });
  }
  it('sav: başlık alanlarına uç değerler', () => {
    const src = fx('basic_none.sav');
    const dv = (b: Uint8Array) => new DataView(b.buffer, b.byteOffset, b.byteLength);
    for (const off of [68, 72, 76, 84]) for (const v of [-1, 0, 0x7fffffff, -0x80000000, 1e9]) {
      const b = src.slice();
      dv(b).setInt32(off, v, true);
      mustBeClean(() => importSavBytes(b));
    }
  });
  it('proje: derin iç içe ve kötü JSON reddedilir', () => {
    let deep: unknown = 1;
    for (let i = 0; i < 200; i++) deep = [deep];
    expect(() => validateProject(deep)).toThrow();
    expect(() => validateProject(JSON.parse('{"__proto__": {"x":1}, "format":"rders"}'))).toThrow();
  });
});
