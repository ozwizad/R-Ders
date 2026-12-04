import { describe, it, expect } from 'vitest';
import type { ProjectFile } from '../src/engine/types.ts';
import { saveProject, loadProject, validateProject, ProjectError } from '../src/data/project.ts';
import { defaultVariable } from '../src/data/names.ts';

const good = (): ProjectFile => ({
  format: 'rders', version: 1,
  dataset: { name: 'd', variables: [defaultVariable('a'), defaultVariable('s', { type: 'string', measure: 'nominal' })], rows: [[1, 'x'], [null, null]] },
  outputs: [{
    id: 'o1', analysisId: 'descriptives', title: 'Betimsel', createdAt: '2026-01-01T00:00:00Z', opts: { vars: ['a'], conf: 95, flag: true },
    result: {
      analysis: 'descriptives', title: 'Betimsel', warnings: [{ code: 'W', message: 'm' }],
      blocks: [
        { type: 'heading', text: 'h' },
        { type: 'table', id: 't', title: 'T', columns: [{ key: 'k', label: 'K', type: 'text' }, { key: 'p', label: 'p', type: 'pvalue' }], rows: [{ k: 'a', p: 0.01, _bold: true }, { k: 'b', p: { v: 1, flag: '*' } }] },
        { type: 'plot', id: 'p', title: 'P', kind: 'histogram', data: { breaks: [0, 1], counts: [3] } },
        { type: 'text', style: 'apa', text: 'x' },
        { type: 'assumptions', items: [{ name: 'n', p: 0.5, passed: true, message: 'ok' }] },
      ],
    },
  }],
  editorCode: 'print(1)', savedAt: '2026-01-01T00:00:00Z',
});
const clone = () => JSON.parse(JSON.stringify(good()));

describe('proje dosyası', () => {
  it('gidiş-dönüş', async () => {
    const blob = saveProject(good());
    const back = await loadProject(new File([blob], 'p.rders'));
    expect(back).toEqual(good());
  });
  it('geçerli dosya doğrulanır', () => expect(() => validateProject(clone())).not.toThrow());
  const mutations: [string, (p: any) => void][] = [
    ['yanlış format', (p) => { p.format = 'x'; }],
    ['yanlış sürüm', (p) => { p.version = 2; }],
    ['bilinmeyen üst alan', (p) => { p.evil = 1; }],
    ['bilinmeyen değişken alanı', (p) => { p.dataset.variables[0].x = 1; }],
    ['hücre türü uyumsuz', (p) => { p.dataset.rows[0][0] = 'metin'; }],
    ['satır uzunluğu', (p) => { p.dataset.rows[0].push(1); }],
    ['yinelenen ad', (p) => { p.dataset.variables[1].name = 'A'; }],
    ['bilinmeyen blok', (p) => { p.outputs[0].result.blocks.push({ type: 'html', html: '<script>' }); }],
    ['tablo bilinmeyen alan', (p) => { p.outputs[0].result.blocks[1].onclick = 'x'; }],
    ['hücre nesnesi alanı', (p) => { p.outputs[0].result.blocks[1].rows[0].p = { v: 1, html: 'x' }; }],
    ['plot kind', (p) => { p.outputs[0].result.blocks[2].kind = 'evil'; }],
    ['editorCode sayı', (p) => { p.editorCode = 5; }],
    ['opts nesne', (p) => { p.outputs[0].opts.vars = { a: 1 }; }],
    ['sonuç bilinmeyen alan', (p) => { p.outputs[0].result.html = '<img>'; }],
    ['çok uzun metin alanı', (p) => { p.outputs[0].title = 'x'.repeat(5000); }],
  ];
  for (const [name, mut] of mutations) {
    it(`reddeder: ${name}`, () => { const p = clone(); mut(p); expect(() => validateProject(p)).toThrow(ProjectError); });
  }
  it('__proto__ anahtarı reddedilir', () => {
    expect(() => validateProject(JSON.parse('{"format":"rders","version":1,"__proto__":{"a":1}}'))).toThrow(/yasak/);
  });
  it('bozuk JSON / UTF-8 / aşırı büyük', async () => {
    await expect(loadProject(new File(['{bozuk'], 'a.rders'))).rejects.toThrow(/JSON/);
    await expect(loadProject(new File([new Uint8Array([0xff, 0xfe, 0xfd])], 'a.rders'))).rejects.toThrow(/UTF-8/);
    await expect(loadProject(new File(['[]'], 'a.rders'))).rejects.toThrow(ProjectError);
  });
  it('editorCode yalnızca metin olarak taşınır (çalıştırılmaz)', async () => {
    const p = good(); p.editorCode = 'system("rm -rf /")';
    const back = await loadProject(new File([saveProject(p)], 'p.rders'));
    expect(back.editorCode).toBe('system("rm -rf /")');
  });
});
