import { describe, expect, it } from 'vitest';
import { Packer } from 'docx';
import showcase from '../output/__fixtures__/showcase.json';
import type { AnalysisResult, OutputItem } from '../engine/types';
import { buildDocx } from './docx';
import { renderReport } from './html';

const item: OutputItem = { id: 'o1', analysisId: 'x', title: 'Deneme <b>', createdAt: new Date().toISOString(), result: showcase as unknown as AnalysisResult, callCode: 'x <- 1 # <script>' };

describe('dışa aktarma', () => {
  it('docx üretir (zip imzası) ve hatasız tüm blokları işler', async () => {
    const buf = await Packer.toBuffer(await buildDocx([item]));
    expect(buf[0]).toBe(0x50); expect(buf[1]).toBe(0x4b);
    expect(buf.length).toBeGreaterThan(5000);
  });
  it('HTML raporu kaçışlıdır, SVG ve APA tablosu içerir', async () => {
    const html = await renderReport([item]);
    expect(html.startsWith('<!doctype html>')).toBe(true);
    expect(html).toContain('<svg');
    expect(html).toContain('class="apa-table"');
    expect(html).not.toContain('<script>');
    expect(html).toContain('Deneme &lt;b&gt;');
    expect(html).toContain('&lt;script&gt;');
    expect(html.replaceAll('http://www.w3.org/2000/svg', '')).not.toMatch(/https?:\/\//);
  });
});

describe('dışa aktarma stili', () => {
  it('HTML: SPSS stilinde numarasız başlık, APA stilinde Tablo n', async () => {
    const spss = await renderReport([item], 'spss');
    const apa = await renderReport([item], 'apa');
    expect(spss).toContain('tbl-spss');
    expect(spss).not.toMatch(/>Tablo 1</);
    expect(apa).toContain('tbl-apa');
    expect(apa).toMatch(/Tablo 1/);
  });
  it('docx: her iki stil geçerli zip üretir', async () => {
    for (const st of ['spss', 'apa'] as const) {
      const buf = await Packer.toBuffer(await buildDocx([item], undefined, st));
      expect(buf[0]).toBe(0x50);
    }
  });
});

describe('tablo düzenlemeleri dışa aktarmada', () => {
  const bi = (showcase as unknown as AnalysisResult).blocks.findIndex((b) => b.type === 'table');
  const edited: OutputItem = { ...item, edits: { [String(bi)]: { title: 'ELLE_BASLIK_ÇĞ', cells: { '0,0': 'ELLE_HUCRE' }, footnotes: ['z. ELLE_DIPNOT'] } } };
  it('HTML ve docx düzenlenmiş görünümü kullanır; özgün sonuç bozulmaz', async () => {
    const html = await renderReport([edited], 'spss');
    expect(html).toContain('ELLE_BASLIK_ÇĞ'); expect(html).toContain('ELLE_HUCRE'); expect(html).toContain('z. ELLE_DIPNOT');
    expect((await renderReport([item], 'spss'))).not.toContain('ELLE_BASLIK');
    const { unzipSync, strFromU8 } = await import('fflate');
    const files = unzipSync(await Packer.toBuffer(await buildDocx([edited])));
    const xml = strFromU8(files['word/document.xml']);
    expect(xml).toContain('ELLE_HUCRE'); expect(xml).toContain('ELLE_DIPNOT');
    expect(strFromU8(unzipSync(await Packer.toBuffer(await buildDocx([item])))['word/document.xml'])).not.toContain('ELLE_HUCRE');
  });
});
