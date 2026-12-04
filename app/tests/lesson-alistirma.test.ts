// Faz D: alıştırma modu (check), kalıcılık, yazdırılabilir çıktı.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { readFileSync } from 'node:fs';
import { LessonError, saveLesson, validateLesson } from '../src/data/lesson.ts';
import { checkAnswer, checkFromCell, evaluateCheck, expectedNumber, itemAnalyses, parseNumber, readCheckCell, withinTol } from '../src/data/lessonCheck.ts';
import { _resetProgressMemory, clearProgress, loadProgress, saveProgress } from '../src/data/lessonProgress.ts';
import { renderLessonSheet, summarizeDataset } from '../src/export/lessonSheet.tsx';
import type { AnalysisResult, Dataset, LessonCheck, OutputItem, TableBlock } from '../src/engine/types.ts';

const raw = readFileSync(new URL('./fixtures/ornek-ders.rders', import.meta.url), 'utf8');
const clone = (): any => JSON.parse(raw);
const CHECK = { analysis: 'descriptives', table: 'tanim', row: 'puan', column: 'M', value: 18.67, tol: 0.005, label: 'Ortalama' };

describe('check doğrulayıcı', () => {
  it('geçerli check kabul edilir ve gidiş-dönüş korunur', () => {
    const p = clone(); p.items[0].check = [CHECK];
    const { pack, warnings } = validateLesson(p);
    expect(warnings).toEqual([]);
    expect(pack.items[0].check).toEqual([CHECK]);
    expect(validateLesson(JSON.parse(JSON.stringify(pack))).pack).toEqual(pack);
    expect(pack.version).toBe(1);
  });
  it('version 1 paketi check olmadan aynen açılır', () => {
    expect(validateLesson(clone()).pack.items[0].check).toBeUndefined();
  });
  it('tablo/satır/tol isteğe bağlıdır; boş dizeler atılır', () => {
    const p = clone(); p.items[0].check = [{ analysis: 'descriptives', column: 'M', value: 1, label: 'x', table: ' ', row: '' }];
    expect(validateLesson(p).pack.items[0].check).toEqual([{ analysis: 'descriptives', column: 'M', value: 1, label: 'x' }]);
  });
  it('katalogda olmayan analiz: kontrol atılır, uyarı', () => {
    for (const a of ['yok_boyle', 'toString', '__proto__']) {
      const p = clone(); p.items[0].check = [{ ...CHECK, analysis: a }];
      const { pack, warnings } = validateLesson(p);
      expect(pack.items[0].check, a).toBeUndefined();
      expect(warnings[0], a).toMatch(/katalogda yok/);
    }
  });
  it('katı tür/sınır denetimi', () => {
    const bad = (mut: (c: any) => void) => { const p = clone(); const c = { ...CHECK }; mut(c); p.items[0].check = [c]; expect(() => validateLesson(p)).toThrow(LessonError); };
    bad((c) => { c.value = '18'; });
    bad((c) => { c.value = 1e13; });
    bad((c) => { c.value = null; });
    bad((c) => { c.tol = -1; });
    bad((c) => { c.tol = 1e7; });
    bad((c) => { c.tol = '0.1'; });
    bad((c) => { c.column = ''; });
    bad((c) => { c.column = 'a'.repeat(201); });
    bad((c) => { c.label = '  '; });
    bad((c) => { c.label = 'a'.repeat(301); });
    bad((c) => { c.table = 5; });
    bad((c) => { c.evil = 1; });
    bad((c) => { delete c.analysis; });
    const p = clone(); p.items[0].check = 'tek'; expect(() => validateLesson(p)).toThrow(LessonError);
    const q = clone(); q.items[0].check = Array.from({ length: 51 }, () => CHECK); expect(() => validateLesson(q)).toThrow(/çok uzun/);
    const r = clone(); r.items[0].check = Array.from({ length: 50 }, () => CHECK); expect(() => validateLesson(r)).not.toThrow();
  });
  it('prototip kirletme anahtarı check içinde reddedilir', () => {
    const p = JSON.parse(raw.replace('"alpha":0.05,"dataset":"ornek","steps"', '"alpha":0.05,"dataset":"ornek","check":[{"analysis":"descriptives","column":"M","value":1,"label":"x","__proto__":{"a":1}}],"steps"'));
    expect(() => validateLesson(p)).toThrow(/yasaklı/);
  });
  it('kaydet: check korunur', async () => {
    const p = clone(); p.items[0].check = [CHECK];
    const { pack } = validateLesson(p);
    const back = JSON.parse(await saveLesson(pack).text());
    expect(back.items[0].check).toEqual([CHECK]);
  });
});

const tbl: TableBlock = {
  type: 'table', id: 'tanim', title: 'Betimsel istatistikler',
  columns: [{ key: 'v', label: 'Değişken', type: 'text' }, { key: 'M', label: 'M', type: 'number', digits: 2 }, { key: 'p', label: 'p', type: 'pvalue', digits: 3 }, { key: 'n', label: 'N', type: 'integer' }],
  rows: [{ v: 'puan', M: 18.6667, p: { v: 0.0341, flag: 'a' }, n: 12 }, { v: 'Yaş', M: 20, p: 0.5, n: 11 }],
};
const out = (analysis: string, blocks: any[], extra: Partial<OutputItem> = {}): OutputItem => ({ id: Math.random().toString(36), analysisId: analysis, title: analysis, result: { analysis, title: analysis, blocks } as AnalysisResult, createdAt: '', ...extra });
const ck = (o: Partial<LessonCheck> = {}): LessonCheck => ({ ...CHECK, ...o });

describe('check karşılaştırma mantığı', () => {
  it('sayı ayrıştırma', () => {
    expect(parseNumber('0,034')).toBe(0.034);
    expect(parseNumber(' .5 ')).toBe(0.5);
    expect(parseNumber('-1.5e2')).toBe(-150);
    for (const s of ['', 'abc', '1,2,3', '< .001', 'NaN', 'Infinity', '0x10', '1 2x']) expect(parseNumber(s), s).toBeNull();
  });
  it('tolerans', () => {
    expect(withinTol(18.67, 18.6667, 0.005)).toBe(true);
    expect(withinTol(18.68, 18.6667, 0.005)).toBe(false);
    expect(withinTol(1.01, 1)).toBe(true);
    expect(withinTol(NaN, 1)).toBe(false);
  });
  it('öğrenci cevabı', () => {
    expect(checkAnswer('', 1)).toBe('empty');
    expect(checkAnswer('abc', 1)).toBe('invalid');
    expect(checkAnswer('18,67', 18.6667, 0.005)).toBe('ok');
    expect(checkAnswer('19', 18.6667, 0.005)).toBe('wrong');
  });
  it('expected metninden sayı ve tolerans', () => {
    expect(expectedNumber('18,67')).toEqual({ value: 18.67, tol: 0.005 });
    expect(expectedNumber('12')?.tol).toBeLessThan(0.001);
    expect(expectedNumber('p < .05')).toBeNull();
    expect(expectedNumber('Evet')).toBeNull();
  });
  it('çıktı yok → pending; hatalı/gizli çıktı sayılmaz', () => {
    expect(evaluateCheck(ck(), []).state).toBe('pending');
    expect(evaluateCheck(ck(), [out('frequencies', [tbl])]).state).toBe('pending');
    expect(evaluateCheck(ck(), [out('descriptives', [tbl], { hidden: true })]).state).toBe('pending');
    const err = out('descriptives', []); err.result.error = { code: 'X', message: 'm' };
    expect(evaluateCheck(ck(), [err]).state).toBe('pending');
  });
  it('doğru / yanlış / okunamadı', () => {
    expect(evaluateCheck(ck(), [out('descriptives', [tbl])])).toEqual({ state: 'ok', actual: 18.6667 });
    expect(evaluateCheck(ck({ value: 25 }), [out('descriptives', [tbl])]).state).toBe('wrong');
    expect(evaluateCheck(ck({ column: 'yok' }), [out('descriptives', [tbl])]).state).toBe('nocell');
    expect(evaluateCheck(ck({ row: 'yok_satir' }), [out('descriptives', [tbl])]).state).toBe('nocell');
    expect(evaluateCheck(ck({ table: 'baska' }), [out('descriptives', [tbl])]).state).toBe('nocell');
    expect(evaluateCheck(ck({ analysis: 'descriptives' }), [out('descriptives', [{ type: 'text', style: 'note', text: 'x' }])]).state).toBe('nocell');
  });
  it('en son çıktı kullanılır', () => {
    const eski = out('descriptives', [{ ...tbl, rows: [{ ...tbl.rows[0], M: 1 }] }]);
    const yeni = out('descriptives', [tbl]);
    expect(evaluateCheck(ck(), [yeni, eski]).state).toBe('wrong');
    expect(evaluateCheck(ck(), [eski, yeni]).state).toBe('ok');
  });
  it('satır/sütun/tablo eşleşmesi: büyük-küçük harf, Türkçe harf, başlık, kısmi', () => {
    const o = [out('descriptives', [tbl])];
    expect(readCheckCell(ck({ row: 'PUAN' }), o)).toEqual({ state: 'found', actual: 18.6667 });
    expect(readCheckCell(ck({ row: 'yas', column: 'M' }), o)).toEqual({ state: 'found', actual: 20 });
    expect(readCheckCell(ck({ table: 'betimsel', column: 'M' }), o).state).toBe('found');
    expect(readCheckCell(ck({ column: 'v' }), o).state).toBe('nocell'); // metin hücre
    expect(readCheckCell(ck({ row: undefined }), o)).toEqual({ state: 'found', actual: 18.6667 }); // ilk satır
  });
  it('işaretli (flag) hücre, p-değeri, dizi ve boş hücre', () => {
    const o = [out('descriptives', [tbl])];
    expect(evaluateCheck(ck({ column: 'p', value: 0.034, tol: 0.0005 }), o).state).toBe('ok');
    const t2: TableBlock = { ...tbl, rows: [{ v: 'puan', M: [1, 2], p: null, n: 'x' }] };
    expect(evaluateCheck(ck({ column: 'M' }), [out('descriptives', [t2])]).state).toBe('nocell');
    expect(evaluateCheck(ck({ column: 'p' }), [out('descriptives', [t2])]).state).toBe('nocell');
  });
  it('_group ile satır eşleşmesi', () => {
    const t3: TableBlock = { ...tbl, rows: [{ _group: 'A grubu', v: '', M: 3, p: 0.1, n: 5 }, { _group: 'B grubu', v: '', M: 4, p: 0.2, n: 6 }] };
    expect(readCheckCell(ck({ row: 'B grubu', value: 4 }), [out('descriptives', [t3])])).toEqual({ state: 'found', actual: 4 });
  });
  it('hücreden kontrol üretimi (düzenleyici)', () => {
    const c = checkFromCell('descriptives', tbl, 0, 'p')!;
    expect(c).toMatchObject({ analysis: 'descriptives', table: 'tanim', row: 'puan', column: 'p', value: 0.0341, tol: 0.0005 });
    expect(c.label).toBe('puan · p');
    expect(evaluateCheck(c, [out('descriptives', [tbl])]).state).toBe('ok');
    const n = checkFromCell('descriptives', tbl, 1, 'n')!;
    expect(n.tol).toBe(0);
    expect(evaluateCheck(n, [out('descriptives', [tbl])]).state).toBe('ok');
    expect(checkFromCell('descriptives', tbl, 0, 'v')).toBeNull(); // metin
    expect(checkFromCell('descriptives', tbl, 9, 'M')).toBeNull();
    // doğrulayıcıdan geçmeli
    const p = clone(); p.items[0].check = [c];
    expect(() => validateLesson(p)).not.toThrow();
  });
  it('itemAnalyses: adım + kontrol analizleri', () => {
    const p = clone(); p.items[0].check = [ck({ analysis: 'frequencies' })];
    const it = validateLesson(p).pack.items[0];
    expect([...itemAnalyses(it)].sort()).toEqual(['descriptives', 'frequencies']);
  });
});

describe('ilerleme kalıcılığı', () => {
  const store = new Map<string, string>();
  beforeEach(() => { _resetProgressMemory(); store.clear(); });
  afterEach(() => { vi.unstubAllGlobals(); });
  const fakeLS = () => ({ getItem: (k: string) => store.get(k) ?? null, setItem: (k: string, v: string) => { store.set(k, v); }, removeItem: (k: string) => { store.delete(k); } });
  it('localStorage ile kaydet / yükle / sıfırla', () => {
    vi.stubGlobal('localStorage', fakeLS());
    saveProgress('Paket A', { soru_1: true, soru_2: true });
    expect(store.size).toBe(1);
    expect(loadProgress('Paket A', ['soru_1', 'soru_3'])).toEqual({ soru_1: true }); // yalnızca geçerli kimlikler
    expect(loadProgress('Paket B', ['soru_1'])).toEqual({});
    clearProgress('Paket A');
    expect(store.size).toBe(0);
    expect(loadProgress('Paket A', ['soru_1'])).toEqual({});
  });
  it('localStorage yok (ReferenceError): sessizce bellek', () => {
    expect((globalThis as any).localStorage).toBeUndefined();
    expect(() => saveProgress('P', { a: true })).not.toThrow();
    expect(loadProgress('P', ['a'])).toEqual({ a: true });
    clearProgress('P');
    expect(loadProgress('P', ['a'])).toEqual({});
  });
  it('localStorage hata fırlatıyor (kota/özel mod): bellek yedeği', () => {
    const boom = () => { throw new Error('QuotaExceeded'); };
    vi.stubGlobal('localStorage', { getItem: boom, setItem: boom, removeItem: boom });
    expect(() => saveProgress('P', { a: true })).not.toThrow();
    expect(loadProgress('P', ['a'])).toEqual({ a: true });
    expect(() => clearProgress('P')).not.toThrow();
    expect(loadProgress('P', ['a'])).toEqual({});
  });
  it('bozuk / saldırgan kayıt yok sayılır', () => {
    vi.stubGlobal('localStorage', fakeLS());
    for (const bad of ['{bozuk', '{"a":1}', '"x"', '[1,2,{"a":1}]', '["__proto__","A B","a".repeat(41)]'.replace('"a".repeat(41)', `"${'a'.repeat(41)}"`)]) {
      store.set('rders-ders-ilerleme:P', bad);
      expect(loadProgress('P', ['a', '__proto__']), bad).toEqual({});
    }
    expect(({} as any).polluted).toBeUndefined();
  });
  it('başlık anahtarı: farklı paketler karışmaz', () => {
    vi.stubGlobal('localStorage', fakeLS());
    saveProgress('P1', { a: true }); saveProgress('P2', { b: true });
    expect(loadProgress('P1', ['a', 'b'])).toEqual({ a: true });
    expect(loadProgress('P2', ['a', 'b'])).toEqual({ b: true });
  });
});

describe('yazdırılabilir çıktı', () => {
  const ds = (n: number): Dataset => ({
    name: 'veri', sourceFile: 'v.csv',
    variables: [
      { name: 'grup', type: 'numeric', label: 'Yöntem', valueLabels: [{ value: 1, label: 'A' }, { value: 2, label: 'B' }], missing: [], measure: 'nominal', decimals: 0, width: 8, role: 'input' },
      { name: 'puan', type: 'numeric', label: 'Puan', valueLabels: [], missing: [99], measure: 'scale', decimals: 1, width: 8, role: 'input' },
    ],
    rows: Array.from({ length: n }, (_, i) => [(i % 2) + 1, i === 3 ? 99 : 10 + (i % 7)]),
  });
  const pack = (n: number) => {
    const p = clone();
    p.datasets.ornek = ds(n);
    p.items[0].text = 'Soru <script>alert(1)</script> & "tırnak"';
    p.items[0].expected = [{ label: 'Ortalama', value: 'GIZLI_BEKLENEN_18,67' }];
    p.items[0].check = [CHECK];
    p.items[0].answer = 'GIZLI_YORUM';
    p.items[0].notes = ['GIZLI_NOT'];
    p.items[0].rCode = [{ title: 'k', code: 'GIZLI_RKOD <- 1' }];
    return validateLesson(p).pack;
  };
  it('öğrenci föyü cevap/yorum/kod/beklenen içermez; soru, hipotez, veri, adım içerir', async () => {
    const html = await renderLessonSheet(pack(12), 'foy');
    for (const gizli of ['GIZLI_BEKLENEN', 'GIZLI_YORUM', 'GIZLI_NOT', 'GIZLI_RKOD', '18.67', 'Çözüm anahtarı']) expect(html, gizli).not.toContain(gizli);
    expect(html).toContain('Öğrenci föyü');
    expect(html).toContain('Grup dağılımları aynı.'); // 2. sorunun H0'ı
    expect(html).toContain('Betimsel istatistikler'); // adım düğmesi başlığı
    expect(html).toContain('<table');
    expect(html).toContain('1 = A');
  });
  it('HTML enjeksiyonu kaçışlanır', async () => {
    const html = await renderLessonSheet(pack(12), 'foy');
    expect(html).not.toContain('<script>alert(1)</script>');
    expect(html).toContain('&lt;script&gt;');
    expect(html).not.toMatch(/<script/i);
  });
  it('çözüm anahtarı beklenen, kontrol, yorum, not, R kodu içerir', async () => {
    const html = await renderLessonSheet(pack(12), 'cozum');
    for (const g of ['GIZLI_BEKLENEN_18,67', 'GIZLI_YORUM', 'GIZLI_NOT', 'GIZLI_RKOD', 'Çözüm anahtarı', 'Ortalama', '18,67 ± 0,005']) expect(html, g).toContain(g);
  });
  it('≤ 50 satır tam tablo; fazlası özet', async () => {
    const small = await renderLessonSheet(pack(50), 'foy');
    expect((small.match(/<tr>/g) ?? []).length).toBeGreaterThan(50);
    const big = await renderLessonSheet(pack(51), 'foy');
    expect(big).toContain('özet verilmiştir');
    expect((big.match(/<tr>/g) ?? []).length).toBeLessThan(30);
    expect(big).toContain('Geçerli N');
  });
  it('özet: eksik değer (99) hariç', () => {
    const s = summarizeDataset(ds(60));
    expect(s[1].missing).toBe(1);
    expect(s[1].valid).toBe(59);
    expect(s[1].summary).toMatch(/en büyük = 16/);
    expect(s[0].summary).toBe('A: 30; B: 30');
  });
  it('aynı veri ikinci soruda tekrar basılmaz', async () => {
    const html = await renderLessonSheet(pack(12), 'foy');
    expect((html.match(/<h3>Veri: /g) ?? []).length).toBe(1);
    expect(html).toContain('ilk kullanıldığı soruda');
  });
});
