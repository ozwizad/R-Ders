import { describe, it, expect, vi } from 'vitest';
import { readFileSync } from 'node:fs';
import type { Catalog, Dataset } from '../src/engine/types.ts';
import { defaultVariable } from '../src/data/names.ts';
import { DataError, deleteVariable, updateVariable, filterCases, sortCases } from '../src/data/transforms.ts';
import { dataPrepOpts, previewSplit, setSplit, setWeight, splitCode, weightCode, wrapRunCode } from '../src/data/prep.ts';
import { rankCases, rankValues } from '../src/data/rank.ts';
import { aggregateData, findDuplicates, transposeData } from '../src/data/aggregate.ts';
import { restructureToLong, restructureToWide } from '../src/data/restructure.ts';
import { binVariable, defaultBinLabels, quantile6, suggestCutpoints } from '../src/data/binning.ts';
import { applyDefinitions, scanValues } from '../src/data/defprops.ts';
import { datasetFromFreqTable } from '../src/data/freqdata.ts';
import { validateProject, ProjectError } from '../src/data/project.ts';
import { prepareTransfer, cleanOpts } from '../src/engine/webr/transfer.ts';
import { validateRun } from '../src/engine/webr/validate.ts';
import { generateRunCode } from '../src/codegen/index.ts';
import { HAS_R, runR, sameTable } from './rhelper.ts';

const catalog = JSON.parse(readFileSync(new URL('../../shared/katalog.json', import.meta.url), 'utf8')) as Catalog;
const V = defaultVariable;
const R_IT = HAS_R ? it : it.skip;
vi.mock('../src/engine/factory.ts', () => ({ createEngine: async () => { throw new Error('test: motor yok'); } }));

const base = (): Dataset => ({
  name: 'd',
  variables: [V('id', { measure: 'scale', decimals: 0 }), V('g', { type: 'string', measure: 'nominal' }), V('x', { measure: 'scale' }), V('y', { measure: 'scale', missing: [99] })],
  rows: [[1, 'a', 10, 5], [2, 'a', 10, 99], [3, 'b', 20, 7], [4, 'b', 30, null], [5, 'a', 30, 1], [6, 'b', null, 2]],
});

describe('Olguları Ağırlıklandır / Dosyayı Böl: ayarlar', () => {
  it('setWeight: sayısal değişken, kapatma, hatalar', () => {
    const d = setWeight(base(), 'x');
    expect(d.weightVar).toBe('x');
    expect('weightVar' in setWeight(d, null)).toBe(false);
    expect(() => setWeight(base(), 'g')).toThrow(/sayısal olmalı/);
    expect(() => setWeight(base(), 'yok')).toThrow(DataError);
  });
  it('setWeight girdiyi değiştirmez', () => { const b = base(); const s = JSON.stringify(b); setWeight(b, 'x'); expect(JSON.stringify(b)).toBe(s); });
  it('setSplit: 1-3 değişken, benzersiz, kip', () => {
    expect(setSplit(base(), { vars: ['g'], mode: 'compare' }).splitBy).toEqual({ vars: ['g'], mode: 'compare' });
    expect(() => setSplit(base(), { vars: [], mode: 'organize' })).toThrow(/en az bir/);
    expect(() => setSplit(base(), { vars: ['id', 'g', 'x', 'y'], mode: 'organize' })).toThrow(/En fazla 3/);
    expect(() => setSplit(base(), { vars: ['g', 'g'], mode: 'organize' })).toThrow(/iki kez/);
    expect(() => setSplit(base(), { vars: ['zz'], mode: 'organize' })).toThrow(DataError);
    expect(() => setSplit(base(), { vars: ['g'], mode: 'x' as 'organize' })).toThrow(/kip/);
    expect('splitBy' in setSplit(setSplit(base(), { vars: ['g'], mode: 'organize' }), null)).toBe(false);
  });
  it('değişken silinince / adı değişince başvurular tutarlı kalır', () => {
    let d = setSplit(setWeight(base(), 'x'), { vars: ['g', 'id'], mode: 'organize' });
    const renamed = updateVariable(d, 2, { name: 'xx' });
    expect(renamed.weightVar).toBe('xx');
    expect(updateVariable(d, 1, { name: 'grup' }).splitBy!.vars).toEqual(['grup', 'id']);
    d = deleteVariable(d, 2);
    expect(d.weightVar).toBeUndefined();
    d = deleteVariable(d, 1);
    expect(d.splitBy!.vars).toEqual(['id']);
    d = deleteVariable(d, 0);
    expect(d.splitBy).toBeUndefined();
  });
  it('ağırlık değişkeni metne çevrilirse ağırlık kapanır', () => {
    const d = updateVariable(setWeight(base(), 'x'), 2, { type: 'string' });
    expect(d.weightVar).toBeUndefined();
  });
  it('süzme / sıralama ayarları korur', () => {
    const d = setSplit(setWeight(base(), 'x'), { vars: ['g'], mode: 'compare' });
    expect(filterCases(d, 'id > 1').dataset.weightVar).toBe('x');
    expect(sortCases(d, [{ name: 'id', desc: true }]).splitBy!.mode).toBe('compare');
  });
  it('dataPrepOpts: motora giden seçenekler', () => {
    expect(dataPrepOpts(base())).toEqual({});
    expect(dataPrepOpts(null)).toEqual({});
    const d = setSplit(setWeight(base(), 'x'), { vars: ['g', 'id'], mode: 'compare' });
    expect(dataPrepOpts(d)).toEqual({ '.weight': 'x', '.split': ['g', 'id'], '.split_mode': 'compare' });
    // geçersiz başvurular atlanır (savunma)
    expect(dataPrepOpts({ ...base(), weightVar: 'g' })).toEqual({});
    expect(dataPrepOpts({ ...base(), weightVar: 'yok', splitBy: { vars: ['yok'], mode: 'organize' } })).toEqual({});
    expect(dataPrepOpts({ ...base(), splitBy: { vars: ['g', 'id', 'x', 'y'], mode: 'organize' } })).toEqual({});
  });
  it('.weight kullanıcı seçeneği olarak REDDEDİLİR (yalnızca motor ekler)', () => {
    const v = validateRun(catalog, base(), 'descriptives', { vars: ['x'], '.weight': 'x' } as never);
    expect(v.ok).toBe(false);
    const v2 = validateRun(catalog, base(), 'descriptives', { vars: ['x'], '.split': ['g'] } as never);
    expect(v2.ok).toBe(false);
  });
  it('cleanOpts: .weight / .split R listesine düz değer olarak gider', () => {
    const o = cleanOpts({ vars: ['x'], ...dataPrepOpts(setSplit(setWeight(base(), 'x'), { vars: ['g'], mode: 'organize' })) });
    expect(o).toEqual({ vars: ['x'], '.weight': 'x', '.split': ['g'], '.split_mode': 'organize' });
  });
  it('aktarımda ağırlık değişkeni ölçeği ne olursa olsun sayısaldır', () => {
    const d: Dataset = { name: 'f', variables: [V('k', { measure: 'nominal' }), V('f', { measure: 'nominal', decimals: 0 })], rows: [[1, 10], [2, 20]], weightVar: 'f' };
    const p = prepareTransfer(d);
    expect(p.columns[0].kind).toBe('factor');
    expect(p.columns[1]).toMatchObject({ kind: 'numeric', values: [10, 20] });
    expect(prepareTransfer({ ...d, weightVar: undefined }).columns[1].kind).toBe('factor');
  });
  it('previewSplit: grup etiketleri ve sayıları, eksikler dışarıda', () => {
    const d = base(); d.variables[1] = V('g', { type: 'string', measure: 'nominal', valueLabels: [{ value: 'a', label: 'Alfa' }] });
    d.rows[5][1] = null;
    const p = previewSplit(d, ['g']);
    expect(p.groups).toEqual([{ label: 'g = Alfa', n: 3 }, { label: 'g = b', n: 2 }]);
    expect(p.missing).toBe(1);
    expect(previewSplit(d, ['zz']).groups).toEqual([]);
  });
});

describe('proje dosyasında ağırlık / bölme', () => {
  const proj = (ds: Dataset) => ({ format: 'rders', version: 1, dataset: ds, outputs: [], editorCode: '', savedAt: 'x' });
  it('geçerli ayarlar kabul edilir ve JSON gidiş-dönüşünde korunur', () => {
    const ds = setSplit(setWeight(base(), 'x'), { vars: ['g'], mode: 'compare' });
    const p = validateProject(JSON.parse(JSON.stringify(proj(ds))));
    expect(p.dataset.weightVar).toBe('x');
    expect(p.dataset.splitBy).toEqual({ vars: ['g'], mode: 'compare' });
  });
  const bad: [string, (d: Record<string, unknown>) => void][] = [
    ['ağırlık: olmayan değişken', (d) => { d.weightVar = 'yok'; }],
    ['ağırlık: metin değişken', (d) => { d.weightVar = 'g'; }],
    ['ağırlık: sayı', (d) => { d.weightVar = 3; }],
    ['bölme: boş liste', (d) => { d.splitBy = { vars: [], mode: 'organize' }; }],
    ['bölme: 4 değişken', (d) => { d.splitBy = { vars: ['id', 'g', 'x', 'y'], mode: 'organize' }; }],
    ['bölme: kip', (d) => { d.splitBy = { vars: ['g'], mode: 'x' }; }],
    ['bölme: olmayan değişken', (d) => { d.splitBy = { vars: ['zz'], mode: 'organize' }; }],
    ['bölme: tekrar', (d) => { d.splitBy = { vars: ['g', 'g'], mode: 'organize' }; }],
    ['bölme: ek alan', (d) => { d.splitBy = { vars: ['g'], mode: 'organize', evil: 1 }; }],
  ];
  for (const [name, mut] of bad) it(`reddeder: ${name}`, () => { const p = JSON.parse(JSON.stringify(proj(base()))); mut(p.dataset); expect(() => validateProject(p)).toThrow(ProjectError); });
});

describe('üretilen kod: ağırlık ve bölme', () => {
  const run = generateRunCode('descriptives', { vars: ['x'] }, base());
  it('ayar yoksa kod değişmez', () => expect(wrapRunCode(run, base())).toBe(run));
  it('ağırlık: rep() satırı ve veri_a kullanımı', () => {
    const c = wrapRunCode(run, setWeight(base(), 'x'));
    expect(c).toContain('veri_a <- veri[rep(seq_len(nrow(veri)), agirlik), , drop = FALSE]');
    expect(c).toContain('agirlik <- round(veri[["x"]])');
    expect(c).toMatch(/sonuc <- rders_run\("descriptives", veri_a, /);
    expect(c.indexOf('veri_a <-')).toBeLessThan(c.indexOf('sonuc <-'));
  });
  it('bölme: .split / .split_mode eklenir, eşdeğer split() döngüsü yorumda', () => {
    const c = wrapRunCode(run, setSplit(base(), { vars: ['g'], mode: 'compare' }));
    expect(c).toContain('.split = c("g"), .split_mode = "compare"');
    expect(c).toContain('#   gruplar <- split(veri, list(veri[["g"]]), drop = TRUE)');
    expect(c).toMatch(/\)\)\ncat\(sonuc\)/);
  });
  it('seçeneksiz çağrıda da (list()) çalışır', () => {
    const c = wrapRunCode(generateRunCode('descriptives', {}, base()), setSplit(base(), { vars: ['g'], mode: 'organize' }));
    expect(c).toContain('list(.split = c("g"), .split_mode = "organize"))');
  });
  it('tehlikeli değişken adı koda yalnızca kaçışlı dize olarak girer', () => {
    const evil = 'a"); system("x';
    const d: Dataset = { name: 'e', variables: [V(evil), V('y')], rows: [[1, 2]], weightVar: evil };
    expect(wrapRunCode(run, d)).toContain('veri[["a\\"); system(\\"x"]]');
    expect(weightCode(evil)).toContain('veri[["a\\"); system(\\"x"]]');
    expect(splitCode([evil], 'organize')).toContain('veri[["a\\"); system(\\"x"]]');
    // gerçek bir değişken adı bu biçimi taşıyamaz (doğrulama): kod yine de güvenli
  });
  it('weightCode / splitCode başlıkları', () => {
    expect(weightCode('x')).toMatch(/^# Olguları ağırlıklandır: x/);
    expect(splitCode(['g'], 'compare')).toContain('split(veri, list(veri[["g"]]), drop = TRUE)');
  });
  R_IT('ağırlık kodu gerçek R\'da satırları çoğaltır', () => {
    const d: Dataset = { name: 'w', variables: [V('k'), V('f')], rows: [[1, 2], [2, 3], [3, null], [4, 0], [5, 1.4]] };
    const out = runR(d, weightCode('f'));
    expect(out.rows.map((r) => r[0])).toEqual([1, 1, 2, 2, 2, 5]);
  });
});

describe('Olguları Sırala (rank)', () => {
  const x = [10, 10, 20, 30, 30];
  it('bağ yöntemleri', () => {
    expect(rankValues(x, 'mean', 'asc')).toEqual([1.5, 1.5, 3, 4.5, 4.5]);
    expect(rankValues(x, 'low', 'asc')).toEqual([1, 1, 3, 4, 4]);
    expect(rankValues(x, 'high', 'asc')).toEqual([2, 2, 3, 5, 5]);
    expect(rankValues(x, 'dense', 'asc')).toEqual([1, 1, 2, 3, 3]);
  });
  it('azalan', () => {
    expect(rankValues(x, 'mean', 'desc')).toEqual([4.5, 4.5, 3, 1.5, 1.5]);
    expect(rankValues(x, 'dense', 'desc')).toEqual([3, 3, 2, 1, 1]);
  });
  it('eksik değer eksik kalır, kullanıcı tanımlı eksik kod dışarıda', () => {
    expect(rankValues([3, null, 1], 'mean', 'asc')).toEqual([2, null, 1]);
    const r = rankCases(base(), { vars: ['y'] });
    // y: 5, 99(eksik), 7, null, 1, 2  -> 4 geçerli: 1->1, 2->2, 5->3, 7->4
    expect(r.dataset.rows.map((row) => row[4])).toEqual([3, null, 4, null, 1, 2]);
  });
  it('yeni değişken R<ad>, etiket ve ad çakışması', () => {
    const r = rankCases(base(), { vars: ['x'] });
    expect(r.dataset.variables.at(-1)!.name).toBe('Rx');
    const r2 = rankCases(r.dataset, { vars: ['x'] });
    expect(r2.dataset.variables.at(-1)!.name).toBe('Rx_2');
    expect(r.dataset.variables.length).toBe(5);
  });
  it('gruplara göre', () => {
    const r = rankCases(base(), { vars: ['x'], by: ['g'] });
    // a: 10,10,30 -> 1.5,1.5,3 ; b: 20,30,null -> 1,2,null
    expect(r.dataset.rows.map((row) => row[4])).toEqual([1.5, 1.5, 1, 2, 3, null]);
  });
  it('eksik grup değeri: sıra sayısı eksik', () => {
    const d = base(); d.rows[0][1] = null;
    expect(rankCases(d, { vars: ['x'], by: ['g'] }).dataset.rows[0][4]).toBeNull();
  });
  it('çoklu değişken, hatalar', () => {
    const r = rankCases(base(), { vars: ['x', 'id'] });
    expect(r.dataset.variables.slice(-2).map((v) => v.name)).toEqual(['Rx', 'Rid']);
    expect(() => rankCases(base(), { vars: [] })).toThrow(/en az bir/);
    expect(() => rankCases(base(), { vars: ['g'] })).toThrow(/sayısal olmalı/);
    expect(() => rankCases(base(), { vars: ['x'], by: ['x'] })).toThrow(/hem sıralanan/);
    expect(() => rankCases(base(), { vars: ['x', 'x'] })).toThrow(/birden fazla/);
    expect(() => rankCases(base(), { vars: ['yok'] })).toThrow(DataError);
  });
  it('girdi değişmez; kod rank() içerir', () => {
    const b = base(); const s = JSON.stringify(b);
    const r = rankCases(b, { vars: ['x'], ties: 'low', order: 'desc' });
    expect(JSON.stringify(b)).toBe(s);
    expect(r.code).toContain('rank(-z, ties.method = "min", na.last = "keep")');
  });
  for (const ties of ['mean', 'low', 'high', 'dense'] as const) for (const order of ['asc', 'desc'] as const) for (const by of [[], ['g']]) {
    R_IT(`R ile aynı: ${ties} ${order} ${by.length ? 'gruplu' : 'tek grup'}`, () => {
      const d = base(); d.rows[5][2] = 20; d.rows[3][3] = 7;
      const r = rankCases(d, { vars: ['x'], by, ties, order });
      expect(sameTable(runR(d, r.code), r.dataset.rows)).toBeNull();
    });
  }
});

describe('Toplulaştır', () => {
  const fns = ['mean', 'sum', 'n', 'min', 'max', 'sd', 'median'] as const;
  const all = () => aggregateData(base(), { breaks: ['g'], summaries: fns.map((fn) => ({ source: 'x', fn, name: `x_${fn}` })), target: 'new', countName: 'N' });
  it('yeni veri kümesi: grup başına bir satır, sıralı', () => {
    const r = all();
    expect(r.dataset.variables.map((v) => v.name)).toEqual(['g', 'x_mean', 'x_sum', 'x_n', 'x_min', 'x_max', 'x_sd', 'x_median', 'N']);
    // a: 10,10,30  b: 20,30,(null)
    expect(r.dataset.rows[0]).toEqual(['a', 50 / 3, 50, 3, 10, 30, Math.sqrt(((10 - 50 / 3) ** 2 * 2 + (30 - 50 / 3) ** 2) / 2), 10, 3]);
    expect(r.dataset.rows[1].slice(0, 4)).toEqual(['b', 25, 50, 2]);
    expect(r.dataset.rows[1][8]).toBe(3);
    expect(r.dataset.name).toBe('Toplulaştırılmış');
  });
  it('kırılma değişkeninin özellikleri (etiket, ölçek) korunur', () => {
    const d = base(); d.variables[1] = V('g', { type: 'string', measure: 'nominal', label: 'Grup' });
    expect(aggregateData(d, { breaks: ['g'], summaries: [{ source: 'x', fn: 'mean', name: 'o' }], target: 'new' }).dataset.variables[0].label).toBe('Grup');
  });
  it('mevcut veriye ekle: her gözleme grubunun değeri', () => {
    const r = aggregateData(base(), { breaks: ['g'], summaries: [{ source: 'x', fn: 'mean', name: 'xm' }], target: 'add', countName: 'N' });
    expect(r.dataset.rows.map((row) => row[4])).toEqual([50 / 3, 50 / 3, 25, 25, 50 / 3, 25]);
    expect(r.dataset.rows.map((row) => row[5])).toEqual([3, 3, 3, 3, 3, 3]);
    expect(r.dataset.variables.length).toBe(6);
  });
  it('kullanıcı tanımlı eksik değerler (99) hesaba katılmaz; tamamı eksik grup -> eksik', () => {
    const r = aggregateData(base(), { breaks: ['g'], summaries: [{ source: 'y', fn: 'sum', name: 'ys' }, { source: 'y', fn: 'n', name: 'yn' }], target: 'new' });
    expect(r.dataset.rows).toEqual([['a', 6, 2], ['b', 9, 2]]);
    const d = base(); d.rows = d.rows.map((row) => [row[0], row[1], row[2], null]);
    expect(aggregateData(d, { breaks: ['g'], summaries: [{ source: 'y', fn: 'mean', name: 'ym' }], target: 'new' }).dataset.rows[0][1]).toBeNull();
  });
  it('eksik kırılma değeri gruba girmez', () => {
    const d = base(); d.rows[0][1] = null;
    const r = aggregateData(d, { breaks: ['g'], summaries: [], target: 'new', countName: 'N' });
    expect(r.dataset.rows).toEqual([['a', 2], ['b', 3]]);
    const a = aggregateData(d, { breaks: ['g'], summaries: [{ source: 'x', fn: 'sum', name: 's' }], target: 'add' });
    expect(a.dataset.rows[0][4]).toBeNull();
  });
  it('kırılmasız: tüm veri tek grup; sayısal kırılma sıralaması', () => {
    expect(aggregateData(base(), { breaks: [], summaries: [{ source: 'id', fn: 'sum', name: 't' }], target: 'new' }).dataset.rows).toEqual([[21]]);
    const r = aggregateData(base(), { breaks: ['x'], summaries: [], target: 'new', countName: 'N' });
    expect(r.dataset.rows).toEqual([[10, 2], [20, 1], [30, 2]]);
  });
  it('hatalar', () => {
    const b = base();
    expect(() => aggregateData(b, { breaks: ['g'], summaries: [], target: 'new' })).toThrow(/En az bir özet/);
    expect(() => aggregateData(b, { breaks: ['g'], summaries: [{ source: 'g', fn: 'mean', name: 'a' }], target: 'new' })).toThrow(/hem kırılma/);
    expect(() => aggregateData(b, { breaks: [], summaries: [{ source: 'g', fn: 'mean', name: 'a' }], target: 'new' })).toThrow(/metin değişken/);
    expect(aggregateData(b, { breaks: ['x'], summaries: [{ source: 'g', fn: 'n', name: 'a' }], target: 'new' }).dataset.rows.length).toBe(3);
    expect(() => aggregateData(b, { breaks: ['g'], summaries: [{ source: 'x', fn: 'mean', name: 'id' }], target: 'add' })).toThrow(/zaten var/);
    expect(() => aggregateData(b, { breaks: ['g'], summaries: [{ source: 'x', fn: 'mean', name: '1x' }], target: 'new' })).toThrow(/harfle/);
    expect(() => aggregateData(b, { breaks: ['g'], summaries: [{ source: 'x', fn: 'mean', name: 'a' }, { source: 'x', fn: 'sum', name: 'a' }], target: 'new' })).toThrow(/zaten var/);
    expect(() => aggregateData(b, { breaks: ['yok'], summaries: [], target: 'new', countName: 'n' })).toThrow(DataError);
  });
  R_IT('R kodu aynı sonucu verir (yeni veri kümesi)', () => {
    const r = aggregateData(base(), { breaks: ['g'], summaries: fns.map((fn) => ({ source: 'x', fn, name: `x_${fn}` })), target: 'new', countName: 'N' });
    expect(sameTable(runR(base(), r.code), r.dataset.rows)).toBeNull();
  });
  R_IT('R kodu aynı sonucu verir (ekle, eksik kırılma ile)', () => {
    const d = base(); d.rows[1][1] = null;
    const r = aggregateData(d, { breaks: ['g'], summaries: [{ source: 'x', fn: 'mean', name: 'xm' }, { source: 'x', fn: 'n', name: 'xn' }], target: 'add', countName: 'N' });
    expect(sameTable(runR(d, r.code), r.dataset.rows)).toBeNull();
  });
});

describe('Yinelenen olgular', () => {
  const d = (): Dataset => ({ name: 'd', variables: [V('a'), V('b', { type: 'string', measure: 'nominal' })], rows: [[1, 'x'], [2, 'y'], [1, 'x'], [1, 'x'], [2, null], [2, null]] });
  it('ilk olgu birincil', () => {
    const r = findDuplicates(d(), { vars: ['a', 'b'], primary: 'first', indicatorName: 'P', sequenceName: 'S' });
    expect(r.dataset.rows.map((x) => x[2])).toEqual([1, 1, 0, 0, 1, 0]);
    expect(r.dataset.rows.map((x) => x[3])).toEqual([0, 0, 1, 2, 0, 1]);
    expect(r.duplicates).toBe(3);
    expect(r.primaryCount).toBe(3);
    expect(r.dataset.variables[2].valueLabels).toEqual([{ value: 0, label: 'Yinelenen olgu' }, { value: 1, label: 'Birincil olgu' }]);
  });
  it('son olgu birincil', () => {
    const r = findDuplicates(d(), { vars: ['a', 'b'], primary: 'last', indicatorName: 'P', sequenceName: 'S' });
    expect(r.dataset.rows.map((x) => x[2])).toEqual([0, 1, 0, 1, 0, 1]);
    expect(r.dataset.rows.map((x) => x[3])).toEqual([2, 0, 1, 0, 1, 0]);
  });
  it('tek değişkenle eşleşme; kullanıcı eksik kodları eşleşir', () => {
    expect(findDuplicates(d(), { vars: ['a'], primary: 'first', indicatorName: 'P' }).duplicates).toBe(4);
    const e = d(); e.variables[0] = V('a', { missing: [1] });
    expect(findDuplicates(e, { vars: ['a'], primary: 'first', indicatorName: 'P' }).dataset.rows.map((x) => x[2])).toEqual([1, 1, 0, 0, 0, 0]);
  });
  it('hatalar', () => {
    expect(() => findDuplicates(d(), { vars: [], primary: 'first', indicatorName: 'P' })).toThrow(/en az bir/);
    expect(() => findDuplicates(d(), { vars: ['a'], primary: 'first', indicatorName: 'a' })).toThrow(/zaten var/);
    expect(() => findDuplicates(d(), { vars: ['a'], primary: 'first', indicatorName: 'P', sequenceName: 'P' })).toThrow(/zaten var/);
    expect(() => findDuplicates(d(), { vars: ['a', 'a'], primary: 'first', indicatorName: 'P' })).toThrow(/iki kez/);
  });
  for (const primary of ['first', 'last'] as const) R_IT(`R ile aynı (${primary})`, () => {
    const r = findDuplicates(d(), { vars: ['a', 'b'], primary, indicatorName: 'P', sequenceName: 'S' });
    expect(sameTable(runR(d(), r.code), r.dataset.rows)).toBeNull();
  });
});

describe('Devrik', () => {
  const d = (): Dataset => ({ name: 'd', variables: [V('ad', { type: 'string', measure: 'nominal' }), V('p', { decimals: 0 }), V('q')], rows: [['Ali', 1, 10], ['Ayşe', 2, 20], ['Ali', 3, null]] });
  it('değişkenler satır, gözlemler sütun', () => {
    const r = transposeData(d(), { vars: ['p', 'q'] });
    expect(r.dataset.variables.map((v) => v.name)).toEqual(['degisken_adi', 'V1', 'V2', 'V3']);
    expect(r.dataset.rows).toEqual([['p', 1, 2, 3], ['q', 10, 20, null]]);
  });
  it('ad değişkeni: geçerli, benzersiz adlar', () => {
    const r = transposeData(d(), { vars: ['p'], nameVar: 'ad' });
    expect(r.dataset.variables.map((v) => v.name)).toEqual(['degisken_adi', 'Ali', 'Ayşe', 'Ali_2']);
  });
  it('hatalar', () => {
    expect(() => transposeData(d(), { vars: [] })).toThrow(/en az bir/);
    expect(() => transposeData(d(), { vars: ['ad', 'p'] })).toThrow(/hepsi sayısal/);
    expect(() => transposeData(d(), { vars: ['p'], nameVar: 'p' })).toThrow(/ad değişkeni/i);
    expect(() => transposeData(d(), { vars: ['p'], labelName: '1a' })).toThrow(/harfle/);
    const big: Dataset = { name: 'b', variables: [V('a')], rows: Array.from({ length: 5001 }, (_, i) => [i]) };
    expect(() => transposeData(big, { vars: ['a'] })).toThrow(/en fazla 5000/);
  });
  R_IT('R kodu aynı sonucu verir', () => {
    const r = transposeData(d(), { vars: ['p', 'q'] });
    const got = runR(d(), r.code);
    expect(sameTable(got, r.dataset.rows)).toBeNull();
    expect(got.names).toEqual(['degisken_adi', 'V1', 'V2', 'V3']);
  });
});

describe('Yeniden Yapılandır', () => {
  const wide = (): Dataset => ({
    name: 'w',
    variables: [V('ad', { type: 'string', measure: 'nominal' }), V('t1', { label: 'Ön test', decimals: 1 }), V('t2', { label: 'Son test', decimals: 1 }), V('t3', { decimals: 1 }), V('cins', { measure: 'nominal', valueLabels: [{ value: 1, label: 'K' }, { value: 2, label: 'E' }] })],
    rows: [['Ali', 5, 6, 7, 1], ['Ayşe', 8, null, 9, 2]],
  });
  const spec = { vars: ['t1', 't2', 't3'], idMode: 'rowno' as const, idName: 'kimlik', fixed: ['cins'], indexName: 'zaman', valueName: 'puan' };
  it('geniş -> uzun: satır düzeni, indeks etiketleri, kimlik', () => {
    const r = restructureToLong(wide(), spec);
    expect(r.dataset.variables.map((v) => v.name)).toEqual(['kimlik', 'cins', 'zaman', 'puan']);
    expect(r.dataset.rows).toEqual([[1, 1, 1, 5], [1, 1, 2, 6], [1, 1, 3, 7], [2, 2, 1, 8], [2, 2, 2, null], [2, 2, 3, 9]]);
    const z = r.dataset.variables[2];
    expect(z.valueLabels).toEqual([{ value: 1, label: 'Ön test' }, { value: 2, label: 'Son test' }, { value: 3, label: 't3' }]);
    expect(z.measure).toBe('nominal');
    expect(r.dataset.variables[1].valueLabels).toEqual(wide().variables[4].valueLabels); // sabit değişkenin özellikleri
  });
  it('değer değişkeni: ortak özellikler korunur; farklıysa sıfırlanır', () => {
    const r = restructureToLong(wide(), spec);
    expect(r.dataset.variables[3]).toMatchObject({ name: 'puan', measure: 'scale', decimals: 1 });
    const w = wide(); w.variables[1] = V('t1', { label: 'Ön', valueLabels: [{ value: 1, label: 'Düşük' }], measure: 'ordinal', decimals: 0 });
    w.variables[2] = V('t2', { label: 'Son', valueLabels: [{ value: 1, label: 'Düşük' }], measure: 'ordinal', decimals: 0 });
    w.variables[3] = V('t3', { label: 'Sonra', valueLabels: [{ value: 1, label: 'Düşük' }], measure: 'ordinal', decimals: 0 });
    const r2 = restructureToLong(w, spec);
    expect(r2.dataset.variables[3].valueLabels).toEqual([{ value: 1, label: 'Düşük' }]);
    expect(r2.dataset.variables[3].measure).toBe('ordinal');
    w.variables[3] = V('t3', { valueLabels: [{ value: 1, label: 'Başka' }] });
    expect(restructureToLong(w, spec).dataset.variables[3].valueLabels).toEqual([]);
  });
  it('mevcut kimlik değişkeni; kendi etiketlerimiz', () => {
    const r = restructureToLong(wide(), { ...spec, idMode: 'variable', idVar: 'ad', idName: undefined, fixed: [], indexLabels: ['A', 'B', 'C'] });
    expect(r.dataset.variables.map((v) => v.name)).toEqual(['ad', 'zaman', 'puan']);
    expect(r.dataset.rows[0]).toEqual(['Ali', 1, 5]);
    expect(r.dataset.variables[1].valueLabels.map((l) => l.label)).toEqual(['A', 'B', 'C']);
  });
  it('geniş -> uzun hataları', () => {
    expect(() => restructureToLong(wide(), { ...spec, vars: ['t1'] })).toThrow(/en az iki/);
    expect(() => restructureToLong(wide(), { ...spec, vars: ['t1', 'ad'] })).toThrow(/hepsi sayısal/);
    expect(() => restructureToLong(wide(), { ...spec, indexName: 'puan' })).toThrow(/zaten var/);
    expect(() => restructureToLong(wide(), { ...spec, idName: 'kimlik', indexName: 'kimlik' })).toThrow(/zaten var/);
    expect(() => restructureToLong(wide(), { ...spec, fixed: ['t1'] })).toThrow(/Sabit/);
    expect(() => restructureToLong(wide(), { ...spec, idMode: 'variable' })).toThrow(/Kimlik değişkenini/);
    expect(() => restructureToLong(wide(), { ...spec, indexLabels: ['a', 'a', 'a'] })).toThrow(/farklı/);
    expect(() => restructureToLong(wide(), { ...spec, valueName: '9x' })).toThrow(/harfle/);
  });
  it('uzun -> geniş ve gidiş-dönüş', () => {
    const l = restructureToLong(wide(), { ...spec, idMode: 'variable', idVar: 'ad', fixed: [] }).dataset;
    const w = restructureToWide(l, { idVars: ['ad'], indexVar: 'zaman', valueVars: ['puan'] });
    expect(w.dataset.variables.map((v) => v.name)).toEqual(['ad', 'puan_1', 'puan_2', 'puan_3']);
    expect(w.dataset.rows).toEqual([['Ali', 5, 6, 7], ['Ayşe', 8, null, 9]]);
    expect(w.dataset.variables[2].label).toContain('zaman = Son test'); // değer etiketi kullanılır
    expect(w.dataset.variables[1]).toMatchObject({ decimals: 1, measure: 'scale' });
  });
  it('uzun -> geniş: birden fazla değer değişkeni, birden fazla kimlik, eksik olgu', () => {
    const long: Dataset = { name: 'l', variables: [V('k1'), V('k2'), V('t', { decimals: 0 }), V('a'), V('b')], rows: [[1, 1, 1, 1, 2], [1, 1, 2, 3, 4], [1, 2, 1, 5, 6], [2, 1, 2, 7, 8]] };
    const w = restructureToWide(long, { idVars: ['k1', 'k2'], indexVar: 't', valueVars: ['a', 'b'] });
    expect(w.dataset.variables.map((v) => v.name)).toEqual(['k1', 'k2', 'a_1', 'b_1', 'a_2', 'b_2']);
    expect(w.dataset.rows).toEqual([[1, 1, 1, 2, 3, 4], [1, 2, 5, 6, null, null], [2, 1, null, null, 7, 8]]);
  });
  it('uzun -> geniş hataları', () => {
    const long: Dataset = { name: 'l', variables: [V('k'), V('t'), V('v')], rows: [[1, 1, 5], [1, 1, 6]] };
    expect(() => restructureToWide(long, { idVars: ['k'], indexVar: 't', valueVars: ['v'] })).toThrow(/birden fazla gözlem/);
    expect(() => restructureToWide(long, { idVars: [], indexVar: 't', valueVars: ['v'] })).toThrow(/kimlik/);
    expect(() => restructureToWide(long, { idVars: ['k'], indexVar: 'k', valueVars: ['v'] })).toThrow(/farklı olmalı/);
    expect(() => restructureToWide(long, { idVars: ['k'], indexVar: 't', valueVars: [] })).toThrow(/en az bir/);
    const miss: Dataset = { ...long, rows: [[1, null, 5]] };
    expect(() => restructureToWide(miss, { idVars: ['k'], indexVar: 't', valueVars: ['v'] })).toThrow(/eksik değer/);
  });
  it('girdi değişmez', () => { const w = wide(); const s = JSON.stringify(w); restructureToLong(w, spec); expect(JSON.stringify(w)).toBe(s); });
  R_IT('R reshape() geniş -> uzun ile aynı', () => {
    const w: Dataset = { name: 'w', variables: [V('id'), V('a'), V('b'), V('c')], rows: [[1, 5, 6, 7], [2, 8, 9, 10]] };
    const r = restructureToLong(w, { vars: ['a', 'b', 'c'], idMode: 'variable', idVar: 'id', fixed: [], indexName: 't', valueName: 'v' });
    const got = runR(w, r.code);
    expect(got.names).toEqual(['id', 't', 'v']);
    // R'da indeks etiketli faktör (a, b, c); JS'te 1, 2, 3 + değer etiketleri
    const code = (x: unknown) => ['a', 'b', 'c'].indexOf(String(x)) + 1;
    expect(sameTable({ rows: got.rows.map((x) => [x[0], code(x[1]), x[2]]) }, r.dataset.rows)).toBeNull();
  });
  R_IT('R reshape() uzun -> geniş ile aynı', () => {
    const long: Dataset = { name: 'l', variables: [V('k'), V('t'), V('v')], rows: [[1, 1, 5], [1, 2, 6], [2, 1, 7], [2, 2, 8], [3, 2, 9]] };
    const r = restructureToWide(long, { idVars: ['k'], indexVar: 't', valueVars: ['v'] });
    const got = runR(long, r.code);
    expect(got.names).toEqual(['k', 'v_1', 'v_2']);
    expect(sameTable(got, r.dataset.rows)).toBeNull();
  });
});

describe('Görsel Gruplama', () => {
  const d = (): Dataset => ({ name: 'd', variables: [V('x'), V('s', { type: 'string', measure: 'nominal' })], rows: [[1, 'a'], [5, 'a'], [10, 'a'], [10.5, 'a'], [20, 'a'], [null, 'a'], [99, 'a']] });
  it('kesim noktası grubun üst sınırıdır (dahil)', () => {
    const r = binVariable(d(), { source: 'x', target: 'xg', cutpoints: [5, 10] });
    expect(r.dataset.rows.map((x) => x[2])).toEqual([1, 1, 2, 3, 3, null, 3]);
    expect(r.counts).toEqual([2, 1, 3]);
    expect(r.dataset.variables[2]).toMatchObject({ name: 'xg', measure: 'ordinal', decimals: 0 });
    expect(r.dataset.variables[2].valueLabels.map((l) => l.label)).toEqual(['≤ 5', '> 5 ve ≤ 10', '> 10']);
  });
  it('kullanıcı eksik kodu dışarıda; özel etiketler', () => {
    const e = d(); e.variables[0] = V('x', { missing: [99] });
    const r = binVariable(e, { source: 'x', target: 'xg', cutpoints: [10], labels: ['Düşük', 'Yüksek'] });
    expect(r.dataset.rows.map((x) => x[2])).toEqual([1, 1, 1, 2, 2, null, null]);
    expect(r.dataset.variables[2].valueLabels).toEqual([{ value: 1, label: 'Düşük' }, { value: 2, label: 'Yüksek' }]);
  });
  it('eşit genişlik ve yüzdelik önerileri', () => {
    const v = [0, 10, 20, 30, 40, null];
    expect(suggestCutpoints(v, 'width', 4)).toEqual([10, 20, 30]);
    expect(suggestCutpoints([1, 2, 3, 4, 5, 6, 7, 8], 'percentile', 4)).toEqual([2.25, 4.5, 6.75]); // R type 6
    expect(quantile6([1, 2, 3, 4], 0.5)).toBe(2.5);
    expect(() => suggestCutpoints([1, 1, 1], 'width', 3)).toThrow(/sabit/);
    expect(() => suggestCutpoints([1], 'width', 3)).toThrow(/iki geçerli/);
    expect(() => suggestCutpoints([1, 2], 'width', 1)).toThrow(/2 ile 50/);
  });
  it('hatalar', () => {
    const b = (cut: number[], extra: object = {}) => () => binVariable(d(), { source: 'x', target: 'xg', cutpoints: cut, ...extra });
    expect(b([])).toThrow(/En az bir kesim/);
    expect(b([5, 5])).toThrow(/artan/);
    expect(b([10, 5])).toThrow(/artan/);
    expect(b([NaN])).toThrow(/sayı olmalı/);
    expect(b([5], { labels: ['a', 'a'] })).toThrow(/farklı/);
    expect(b([5], { target: 'x' })).toThrow(/zaten var/);
    expect(() => binVariable(d(), { source: 's', target: 'sg', cutpoints: [1] })).toThrow(/sayısal olmalı/);
    expect(b(Array.from({ length: 50 }, (_, i) => i))).toThrow(/En fazla 49/);
  });
  it('varsayılan etiketler', () => expect(defaultBinLabels([1.5, 3])).toEqual(['≤ 1.5', '> 1.5 ve ≤ 3', '> 3']));
  R_IT('R cut() ile aynı', () => {
    const r = binVariable(d(), { source: 'x', target: 'xg', cutpoints: [5, 10] });
    const got = runR(d(), r.code.replace(/\ntable.*$/s, ''));
    const lv = ['≤ 5', '> 5 ve ≤ 10', '> 10'];
    expect(got.rows.map((x) => (x[2] === null ? null : lv.indexOf(String(x[2])) + 1))).toEqual(r.dataset.rows.map((x) => x[2]));
  });
});

describe('Değişken Özelliklerini Tanımla', () => {
  const d = (): Dataset => ({ name: 'd', variables: [V('k', { measure: 'nominal', valueLabels: [{ value: 1, label: 'Evet' }, { value: 7, label: 'Hiç yok' }], missing: [9] }), V('s', { type: 'string', measure: 'nominal' })], rows: [[1, 'a'], [2, 'b '], [1, null], [9, 'a'], [null, '']] });
  it('tarama: değerler, sayılar, etiketler, eksik kodlar', () => {
    const s = scanValues(d(), 'k');
    expect(s.values).toEqual([{ value: 1, count: 2, label: 'Evet', missing: false }, { value: 2, count: 1, label: '', missing: false }, { value: 9, count: 1, label: '', missing: true }]);
    expect(s.systemMissing).toBe(1);
    expect(s.n).toBe(5);
    const t = scanValues(d(), 's');
    expect(t.values.map((v) => [v.value, v.count])).toEqual([['a', 2], ['b', 1]]);
    expect(t.systemMissing).toBe(2);
  });
  it('tarama sınırlı', () => {
    const big: Dataset = { name: 'b', variables: [V('a')], rows: Array.from({ length: 1000 }, (_, i) => [i]) };
    const s = scanValues(big, 'a');
    expect(s.values.length).toBe(200);
    expect(s.truncated).toBe(true);
    expect(() => scanValues(big, 'yok')).toThrow(DataError);
  });
  it('tanımları tek adımda uygular', () => {
    const r = applyDefinitions(d(), [{ name: 'k', label: 'Katıldı mı', measure: 'ordinal', valueLabels: [{ value: 1, label: 'Evet' }, { value: 2, label: 'Hayır' }], missing: [9, 7] }]);
    expect(r.dataset.variables[0]).toMatchObject({ label: 'Katıldı mı', measure: 'ordinal', missing: [9, 7] });
    expect(r.dataset.variables[0].valueLabels).toEqual([{ value: 1, label: 'Evet' }, { value: 2, label: 'Hayır' }]);
    expect(r.code).toContain('factor(veri[["k"]], levels = c(1, 2), labels = c("Evet", "Hayır"))');
    expect(r.code).toContain('veri[["k"]][veri[["k"]] %in% c(9, 7)] <- NA');
  });
  it('boş etiket = etiket yok; metin değişken ölçüsü nominal kalır', () => {
    const r = applyDefinitions(d(), [{ name: 's', measure: 'scale', valueLabels: [{ value: 'a', label: ' ' }], missing: ['b'] }]);
    expect(r.dataset.variables[1]).toMatchObject({ measure: 'nominal', valueLabels: [], missing: ['b'] });
  });
  it('hatalar', () => {
    expect(() => applyDefinitions(d(), [])).toThrow(/yok/);
    expect(() => applyDefinitions(d(), [{ name: 'k', valueLabels: [{ value: 1, label: 'a' }, { value: 1, label: 'b' }], missing: [] }])).toThrow(/iki kez/);
    expect(() => applyDefinitions(d(), [{ name: 'k', valueLabels: [{ value: 'x', label: 'a' }], missing: [] }])).toThrow(/sayı olmalı/);
    expect(() => applyDefinitions(d(), [{ name: 'k', valueLabels: [], missing: ['x'] }])).toThrow(/uyumsuz/);
    expect(() => applyDefinitions(d(), [{ name: 'yok', valueLabels: [], missing: [] }])).toThrow(DataError);
    expect(() => applyDefinitions(d(), [{ name: 'k', label: 'x'.repeat(2001), valueLabels: [], missing: [] }])).toThrow(/uzun/);
  });
  it('girdi değişmez', () => { const b = d(); const s = JSON.stringify(b); applyDefinitions(b, [{ name: 'k', valueLabels: [], missing: [] }]); expect(JSON.stringify(b)).toBe(s); });
});

describe('Tablodan Veri Gir', () => {
  const cross = () => ({ kind: 'cross' as const, rowName: 'once', rowCats: ['Evet', 'Hayır'], colName: 'sonra', colCats: ['Evet', 'Hayır'], counts: [[30, 11], [20, 52]] as (number | null)[][], freqName: 'f', weight: true });
  it('çapraz tablo: satır-sütun çarpımı, etiketli kategoriler, frekansla ağırlıklı', () => {
    const r = datasetFromFreqTable(cross());
    expect(r.dataset.variables.map((v) => v.name)).toEqual(['once', 'sonra', 'f']);
    expect(r.dataset.rows).toEqual([[1, 1, 30], [1, 2, 11], [2, 1, 20], [2, 2, 52]]);
    expect(r.dataset.variables[0].valueLabels).toEqual([{ value: 1, label: 'Evet' }, { value: 2, label: 'Hayır' }]);
    expect(r.dataset.weightVar).toBe('f');
    expect(r.note).toContain('N = 113');
    expect(datasetFromFreqTable({ ...cross(), weight: false }).dataset.weightVar).toBeUndefined();
  });
  it('R tarafına nominal değişkenler etiketli faktör, frekans sayısal gider', () => {
    const p = prepareTransfer(datasetFromFreqTable(cross()).dataset);
    expect(p.columns.map((c) => c.kind)).toEqual(['factor', 'factor', 'numeric']);
    expect(p.columns[0].levels).toEqual(['Evet', 'Hayır']);
  });
  it('tek değişkenli liste', () => {
    const r = datasetFromFreqTable({ kind: 'single', rowName: 'zar', rowCats: ['1', '2', '3'], counts: [[10], [20], [0]], freqName: 'n', weight: true });
    expect(r.dataset.rows).toEqual([[1, 10], [2, 20], [3, 0]]);
    expect(r.dataset.variables.length).toBe(2);
  });
  it('hatalar', () => {
    const c = cross();
    expect(() => datasetFromFreqTable({ ...c, counts: [[30, null], [20, 52]] })).toThrow(/Boş hücre/);
    expect(() => datasetFromFreqTable({ ...c, counts: [[30, -1], [20, 52]] })).toThrow(/pozitif/);
    expect(() => datasetFromFreqTable({ ...c, counts: [[NaN, 1], [20, 52]] })).toThrow(/pozitif/);
    expect(() => datasetFromFreqTable({ ...c, counts: [[0, 0], [0, 0]] })).toThrow(/sıfır/);
    expect(() => datasetFromFreqTable({ ...c, rowCats: ['A', 'a'] })).toThrow(/farklı/);
    expect(() => datasetFromFreqTable({ ...c, rowCats: ['A', ' '] })).toThrow(/boş/);
    expect(() => datasetFromFreqTable({ ...c, rowCats: ['A'] })).toThrow(/en az iki/);
    expect(() => datasetFromFreqTable({ ...c, colName: 'once' })).toThrow(/zaten var/);
    expect(() => datasetFromFreqTable({ ...c, freqName: '1f' })).toThrow(/harfle/);
    expect(() => datasetFromFreqTable({ ...c, rowCats: Array.from({ length: 31 }, (_, i) => `k${i}`) })).toThrow(/en fazla 30/);
    expect(() => datasetFromFreqTable({ ...c, rowCats: ['A', 'x'.repeat(101)] })).toThrow(/uzun/);
  });
  R_IT('R kodu aynı tabloyu kurar', () => {
    const r = datasetFromFreqTable({ ...cross(), weight: false });
    const got = runR({ name: 'e', variables: [V('z')], rows: [[1]] }, r.code);
    expect(got.names).toEqual(['once', 'sonra', 'f']);
    expect(got.rows.map((x) => x.map(String))).toEqual([['Evet', 'Evet', '30'], ['Evet', 'Hayır', '11'], ['Hayır', 'Evet', '20'], ['Hayır', 'Hayır', '52']]);
  });
});

describe('Geri al (undo) ve yeniden yapılandırma etkileşimi', () => {
  it('uygulanan her işlem tek geri al adımıdır; ağırlık / bölme geri alınır', async () => {
    const A = await import('../src/state/actions.ts');
    const S = await import('../src/state/store.ts');
    A.replaceDataset(base());
    expect(A.doWeight('x')).toBeNull();
    expect(S.getState().dataset!.weightVar).toBe('x');
    expect(A.doSplit({ vars: ['g'], mode: 'organize' })).toBeNull();
    expect(S.getState().dataset!.splitBy!.vars).toEqual(['g']);
    A.undo(); expect(S.getState().dataset!.splitBy).toBeUndefined(); expect(S.getState().dataset!.weightVar).toBe('x');
    A.undo(); expect(S.getState().dataset!.weightVar).toBeUndefined();
    A.redo(); expect(S.getState().dataset!.weightVar).toBe('x');
    expect(A.doWeight('g')).toMatch(/sayısal/);
    // yeniden yapılandırma: geri alınabilir
    const before = S.getState().dataset!;
    expect(A.applyOp('Devrik', (ds) => transposeData(ds, { vars: ['x', 'id'] }))).toBeNull();
    expect(S.getState().dataset!.variables[0].name).toBe('degisken_adi');
    A.undo(); expect(S.getState().dataset).toBe(before);
    expect(A.applyOp('Sırala', (ds) => rankCases(ds, { vars: ['g'] }))).toMatch(/sayısal/);
    expect(S.getState().dataset).toBe(before); // hata: değişiklik yok
    // tablodan veri gir mevcut verinin yerine geçer ve geri alınır
    A.adoptDataset('Tablodan Veri Gir', datasetFromFreqTable({ kind: 'single', rowName: 'a', rowCats: ['x', 'y'], counts: [[1], [2]], freqName: 'f', weight: true }));
    expect(S.getState().dataset!.weightVar).toBe('f');
    A.undo(); expect(S.getState().dataset).toBe(before);
  });
  it('previewCode ağırlık / bölme satırlarını içerir', async () => {
    const A = await import('../src/state/actions.ts');
    A.replaceDataset(setSplit(setWeight(base(), 'x'), { vars: ['g'], mode: 'organize' }));
    const c = A.previewCode('descriptives', { vars: ['y'] });
    expect(c).toContain('veri_a <- veri[rep(');
    expect(c).toContain('.split = c("g")');
  });
});

describe('motor: RCore her analize ağırlık / bölme seçeneklerini ekler', () => {
  it('rders_run çağrısına .weight/.split bind edilir; kullanıcı seçenekleri doğrulanır', async () => {
    const { RCore } = await import('../src/engine/webr/core.ts');
    const bound: Record<string, unknown> = {};
    class Box { v: unknown; constructor(v: unknown) { this.v = v; } }
    const fake = {
      RDouble: Box, RInteger: Box, RCharacter: Box, RList: Box,
      objs: { globalEnv: { bind: async (n: string, v: unknown) => { bound[n] = v; } } },
      evalRVoid: async () => undefined,
      evalRString: async () => JSON.stringify({ analysis: 'descriptives', title: 'x', blocks: [], warnings: [] }),
      FS: { mkdir: async () => undefined, writeFile: async () => undefined },
      evalR: async () => ({ toArray: async () => [] }), destroy: async () => undefined,
    };
    const core = new RCore(fake as never, catalog);
    await core.setData(setSplit(setWeight(base(), 'x'), { vars: ['g'], mode: 'compare' }));
    const r = await core.runAnalysis('descriptives', { vars: ['y'] });
    expect(r.error).toBeUndefined();
    const o = (bound['.rders_opts'] as { v: Record<string, unknown> }).v;
    expect(o['.weight']).toBe('x');
    expect(o['.split']).toEqual(['g']);
    expect(o['.split_mode']).toBe('compare');
    expect(o.vars).toEqual(['y']);
    // kullanıcı (ya da ders paketi) .weight geçirmeye çalışırsa reddedilir
    const bad = await core.runAnalysis('descriptives', { vars: ['y'], '.weight': 'id' } as never);
    expect(bad.error?.code).toBe('BAD_OPTION');
    // ayar yoksa seçenek eklenmez
    await core.setData(base());
    await core.runAnalysis('descriptives', { vars: ['y'] });
    const o2 = (bound['.rders_opts'] as { v: Record<string, unknown> }).v;
    expect('.weight' in o2).toBe(false);
    expect('.split' in o2).toBe(false);
  });
});
