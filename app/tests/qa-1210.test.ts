import { describe, it, expect } from 'vitest';
import { importDelimitedBytes } from '../src/data/text.ts';
import { ImportError } from '../src/data/limits.ts';

describe('QA 2026-12-10', () => {
  it('ikili içerik (NUL baytları) metin dosyası olarak açılmaz', () => {
    const junk = new Uint8Array(400);
    junk.set([0x67, 0x61, 0x72, 0x62], 0); // "garb" + NUL'lar
    expect(() => importDelimitedBytes(junk, { fileName: 'bozuk.csv' })).toThrow(ImportError);
  });
  it('UTF-16LE (BOM) csv hâlâ açılır', () => {
    const t = 'a;b\n1;2\n3;4\n';
    const u = new Uint8Array(2 + t.length * 2); u[0] = 0xff; u[1] = 0xfe;
    for (let i = 0; i < t.length; i++) u[2 + i * 2] = t.charCodeAt(i);
    const { dataset } = importDelimitedBytes(u, { fileName: 'u16.csv' });
    expect(dataset.rows.length).toBe(2);
  });
  it('Türkçe ve boşluklu başlıklar geçerli değişken adına çevrilir', () => {
    const csv = 'Ders Çalışma Saati,Önceki Not\n1,2\n3,4\n';
    const { dataset } = importDelimitedBytes(new TextEncoder().encode(csv), { fileName: 'x.csv' });
    expect(dataset.variables.map((v) => v.name)).toEqual(['Ders_Çalışma_Saati', 'Önceki_Not']);
  });
});
