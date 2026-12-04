import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { LessonError, loadLesson, parseLessonIndex, parseRdersFile, saveLesson, validateLesson } from '../src/data/lesson.ts';
import { saveProject } from '../src/data/project.ts';
import { defaultVariable } from '../src/data/names.ts';
import { MAX_PROJECT_BYTES } from '../src/data/limits.ts';

const raw = readFileSync(new URL('./fixtures/ornek-ders.rders', import.meta.url), 'utf8');
const clone = (): any => JSON.parse(raw);
const bad = (mut: (p: any) => void, re?: RegExp) => {
  const p = clone(); mut(p);
  expect(() => validateLesson(p)).toThrow(LessonError);
  if (re) expect(() => validateLesson(p)).toThrow(re);
};
const file = (text: string) => { const b = new TextEncoder().encode(text); return { size: b.length, arrayBuffer: async () => b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength) as ArrayBuffer }; };

describe('ders paketi doğrulayıcı', () => {
  it('geçerli paket kabul edilir', () => {
    const { pack, warnings } = validateLesson(clone());
    expect(pack.items).toHaveLength(2);
    expect(warnings).toEqual([]);
    expect(pack.items[0].steps[0].action?.analysis).toBe('descriptives');
  });
  it('gidiş-dönüş (kaydet + yükle)', async () => {
    const { pack } = validateLesson(clone());
    const back = await loadLesson(saveLesson(pack) as unknown as File);
    expect(back.pack).toEqual(pack);
  });
  it('bozuk JSON', async () => { await expect(loadLesson(file('{bozuk'))).rejects.toThrow(/JSON/); });
  it('UTF-8 olmayan', async () => { const b = new Uint8Array([0xff, 0xfe, 0xfa]); await expect(loadLesson({ size: 3, arrayBuffer: async () => b.buffer })).rejects.toThrow(/UTF-8/); });
  it('fazla büyük dosya', async () => { await expect(loadLesson({ size: MAX_PROJECT_BYTES + 1, arrayBuffer: async () => new ArrayBuffer(0) })).rejects.toThrow(/büyük/); });
  it('yanlış format / sürüm', () => {
    bad((p) => { p.format = 'rders'; }, /rders-ders/);
    bad((p) => { p.version = 2; }, /desteklenmiyor/);
  });
  it('bilinmeyen alanlar reddedilir', () => {
    bad((p) => { p.evil = 1; });
    bad((p) => { p.items[0].evil = 1; });
    bad((p) => { p.items[0].steps[0].evil = 1; });
  });
  it('prototype pollution anahtarları', () => {
    for (const k of ['__proto__', 'constructor', 'prototype']) {
      const p = JSON.parse(raw.replace('"format":"rders-ders"', `"format":"rders-ders","${k}":{"x":1}`));
      expect(() => validateLesson(p), k).toThrow(/yasaklı anahtar/);
    }
    const q = JSON.parse(raw.replace('"vars":["puan"]', '"vars":["puan"],"__proto__":{"a":1}'));
    expect(() => validateLesson(q)).toThrow(/yasaklı/);
    const r = JSON.parse(raw.replace('"datasets":{"ornek"', '"datasets":{"__proto__"'));
    expect(() => validateLesson(r)).toThrow(LessonError);
    expect(({} as any).a).toBeUndefined();
  });
  it('kimlik kuralları', () => {
    bad((p) => { p.items[1].id = 'soru_1'; }, /tekrarlanıyor/);
    bad((p) => { p.items[0].id = 'Soru 1'; });
    bad((p) => { p.items[0].id = 'a'.repeat(41); });
    bad((p) => { p.datasets['Kötü Ad'] = p.datasets.ornek; });
  });
  it('öğe sayısı ve adım sınırı', () => {
    bad((p) => { p.items = []; }, /en az 1/);
    bad((p) => { p.items = Array.from({ length: 201 }, (_, i) => ({ ...p.items[0], id: `s${i}` })); }, /çok uzun/);
    bad((p) => { p.items[0].steps = Array.from({ length: 31 }, () => ({ text: 'x' })); }, /çok uzun/);
  });
  it('metin uzunluk sınırları', () => {
    bad((p) => { p.items[0].text = 'a'.repeat(20_001); }, /çok uzun/);
    bad((p) => { p.title = 'a'.repeat(301); });
    bad((p) => { p.items[0].answer = 'a'.repeat(20_001); });
    expect(() => validateLesson((() => { const p = clone(); p.items[0].text = 'a'.repeat(20_000); return p; })())).not.toThrow();
  });
  it('tür hataları', () => {
    bad((p) => { p.items[0].text = 5; });
    bad((p) => { p.items[0].kind = 'sinav'; });
    bad((p) => { p.items[0].alpha = 0.5; });
    bad((p) => { p.items[0].notes = 'tek'; });
    bad((p) => { p.title = '  '; }, /boş/);
  });
  it('olmayan veri kümesi', () => bad((p) => { p.items[0].dataset = 'yok'; }, /veri kümeleri arasında yok/));
  it('bozuk veri kümesi / geçersiz değişken adı', () => {
    bad((p) => { p.datasets.ornek.variables[0].name = 'a`);system("x'; }, /datasets\.ornek/);
    bad((p) => { p.datasets.ornek.rows[0] = [1]; });
  });
  it('bilinmeyen analiz: düğme atılır, paket açılır', () => {
    const p = clone(); p.items[0].steps[0].action.analysis = 'yok_boyle_analiz';
    const { pack, warnings } = validateLesson(p);
    expect(pack.items[0].steps[0].action).toBeUndefined();
    expect(pack.items[0].steps[0].text).toBeTruthy();
    expect(warnings[0]).toMatch(/katalogda yok/);
  });
  it('prototip adı analiz olarak reddedilir', () => {
    const p = clone(); p.items[0].steps[0].action.analysis = 'toString';
    expect(validateLesson(p).warnings[0]).toMatch(/katalogda yok/);
  });
  it('yanlış option tipleri: düğme atılır', () => {
    const cases: [string, any][] = [
      ['stats', 'n'],                 // multi: liste olmalı
      ['stats', ['n', 'yok_istatistik']],
      ['save_z', 'evet'],             // bool
      ['vars', 'puan'],               // slot: liste
      ['vars', [5]],
      ['vars', ['a`b']],              // geçersiz ad
      ['bilinmeyen_secenek', true],
    ];
    for (const [k, v] of cases) {
      const p = clone(); p.items[0].steps[0].action.opts[k] = v;
      const { pack, warnings } = validateLesson(p);
      expect(pack.items[0].steps[0].action, k).toBeUndefined();
      expect(warnings.length, k).toBe(1);
    }
    const p = clone(); p.items[1].steps[0].action = { analysis: 'ttest_ind', opts: { dv: ['puan'], group: ['grup'], conf: 150 } };
    expect(validateLesson(p).pack.items[1].steps[0].action).toBeUndefined();
    const q = clone(); q.items[1].steps[0].action = { analysis: 'ttest_ind', opts: { dv: ['puan'], group: ['grup'], conf: 90, effect: false, levels: '1,2' } };
    expect(validateLesson(q).pack.items[1].steps[0].action?.opts.conf).toBe(90);
    const r = clone(); r.items[1].steps[0].action.opts.group = ['grup', 'puan']; // slot.max = 1
    expect(validateLesson(r).pack.items[1].steps[0].action).toBeUndefined();
    const t = clone(); r.items[1].steps[0].action.opts.dv = ['puan']; t.items[1].steps[0].action.opts.group = ['puan'];
    expect(validateLesson(t).pack.items[1].steps[0].action).toBeUndefined(); // aynı değişken iki kutuda
  });
  it('action bilinmeyen alan / opts dizi', () => {
    const p = clone(); p.items[0].steps[0].action.x = 1;
    expect(validateLesson(p).pack.items[0].steps[0].action).toBeUndefined();
    const q = clone(); q.items[0].steps[0].action.opts = [];
    expect(validateLesson(q).pack.items[0].steps[0].action).toBeUndefined();
  });
  it('veride olmayan değişken: uyarı, düğme kalır', () => {
    const p = clone(); p.items[0].steps[0].action.opts.vars = ['yokdegisken'];
    const { pack, warnings } = validateLesson(p);
    expect(pack.items[0].steps[0].action).toBeDefined();
    expect(warnings[0]).toMatch(/bulunmayan değişken: yokdegisken/);
  });
  it('düz metin: HTML olduğu gibi saklanır (arayüz kaçışlar)', () => {
    const p = clone(); p.items[0].text = '<img src=x onerror=alert(1)>';
    expect(validateLesson(p).pack.items[0].text).toBe('<img src=x onerror=alert(1)>');
  });
});

describe('.rders ayırıcı ve liste', () => {
  it('ders paketi ayrılır', async () => { expect((await parseRdersFile(file(raw))).kind).toBe('lesson'); });
  it('proje dosyası ayrılır', async () => {
    const blob = saveProject({ format: 'rders', version: 1, dataset: { name: 'd', variables: [defaultVariable('a')], rows: [[1]] }, outputs: [], editorCode: '', savedAt: 'x' });
    const r = await parseRdersFile(file(await blob.text()));
    expect(r.kind).toBe('project');
  });
  it('index.json süzgeci', () => {
    const l = parseLessonIndex([
      { file: 'a.rders', title: 'A', course: 'C', description: 'D', items: 3 },
      { file: '../x.rders', title: 'kötü' }, { file: 'dir/x.rders' }, { file: 'x.txt' }, 5, null,
      { file: 'b.rders', items: 'çok' },
    ]);
    expect(l.map((e) => e.file)).toEqual(['a.rders', 'b.rders']);
    expect(l[1].title).toBe('b.rders');
    expect(l[1].items).toBe(0);
    expect(parseLessonIndex([])).toEqual([]);
    expect(() => parseLessonIndex({})).toThrow(LessonError);
  });
});
