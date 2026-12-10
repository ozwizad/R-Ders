import { describe, expect, it } from 'vitest';
import type { TableBlock, TableEdit } from '../engine/types';
import { validateProject, ProjectError } from '../data/project';
import { buildTableModel, modelMatrix } from './apa';
import { buildEditedModel, canPivot, currentDigits, editOps, isEmptyEdit, normalizeEdit } from './tableEdit';

const simple: TableBlock = {
  type: 'table', id: 't', title: 'Betimsel',
  columns: [{ key: 'v', label: 'Değişken', type: 'text' }, { key: 'm', label: 'M', type: 'number', digits: 2 }, { key: 'n', label: 'N', type: 'integer' }, { key: 'p', label: 'p', type: 'pvalue' }],
  rows: [{ v: 'a', m: 1.2347, n: 10, p: 0.04 }, { v: 'b', m: 2.5, n: 12, p: 0.0004 }, { v: 'c', m: 3.75, n: 9, p: 0.5 }],
  footnotes: ['x'],
};
const grouped: TableBlock = {
  type: 'table', id: 'g', title: 'Gruplu', columnGroups: [{ label: '', span: 1 }, { label: 'A', span: 2 }, { label: 'B', span: 2 }], columnGroups2: [{ label: 'Üst', span: 5 }],
  columns: [{ key: 'l', label: 'Etiket', type: 'text' }, { key: 'a1', label: 'N', type: 'integer' }, { key: 'a2', label: '%', type: 'percent' }, { key: 'b1', label: 'N', type: 'integer' }, { key: 'b2', label: '%', type: 'percent' }],
  rows: [
    { l: 'x1', a1: 1, a2: 10, b1: 2, b2: 20, _group: 'G1' }, { l: 'x2', a1: 3, a2: 30, b1: 4, b2: 40, _group: 'G1' },
    { l: 'y1', a1: 5, a2: 50, b1: 6, b2: 60, _group: 'G2' }, { l: 'y2', a1: 7, a2: 70, b1: 8, b2: 80, _group: 'G2' },
  ],
};

describe('columnGroups2', () => {
  it('model iki üst başlık satırı üretir ve modelMatrix yazar', () => {
    const m = buildTableModel(grouped);
    expect(m.headerGroups2?.map((g) => g.span)).toEqual([1, 5]);
    expect(m.headerGroups?.map((g) => g.span)).toEqual([1, 1, 2, 2]);
    const mat = modelMatrix(m);
    expect(mat[0]).toEqual(['', 'Üst', '', '', '', '']);
    expect(mat[1][2]).toBe('A');
  });
});

describe('buildEditedModel', () => {
  it('düzenleme yoksa özgün model ile aynıdır', () => {
    expect(buildEditedModel(simple, 1, undefined)).toEqual(buildTableModel(simple, 1));
    expect(buildEditedModel(simple, 1, {})).toEqual(buildTableModel(simple, 1));
  });
  it('hücre, başlık ve başlık metni düzenlenir; özgün blok değişmez; hücre işaretlenir', () => {
    const snap = JSON.stringify(simple);
    let e: TableEdit | undefined = editOps.cell(undefined, 1, 1, '2,50 (elle)');
    e = editOps.header(e, 1, 'Ort.'); e = editOps.title(e, 'Yeni başlık');
    const m = buildEditedModel(simple, 1, e);
    expect(m.rows[1].cells[1].text).toBe('2,50 (elle)'); expect(m.rows[1].cells[1].edited).toBe(true);
    expect(m.rows[0].cells[1].edited).toBeUndefined();
    expect(m.headers[1].label).toBe('Ort.'); expect(m.headers[1].edited).toBe(true);
    expect(m.title).toBe('Yeni başlık'); expect(m.titleEdited).toBe(true);
    expect(JSON.stringify(simple)).toBe(snap);
  });
  it('düz metin: HTML etiketi metin olarak kalır, kontrol karakterleri atılır', () => {
    const e = editOps.cell(undefined, 0, 0, '<b>x</b>\u0007\n')!;
    expect(buildEditedModel(simple, 1, e).rows[0].cells[0].text).toBe('<b>x</b> ');
  });
  it('ondalık: sütun ve satır, özgün değerden yeniden biçimlenir', () => {
    expect(currentDigits(simple, undefined, { col: 'm' })).toBe(2);
    let e = editOps.digits(undefined, { col: 'm' }, 3);
    let m = buildEditedModel(simple, 1, e);
    expect(m.rows[0].cells[1].text).toBe('1.235'); expect(m.rows[1].cells[1].text).toBe('2.500');
    e = editOps.digits(e, { col: 'm' }, 0); m = buildEditedModel(simple, 1, e);
    expect(m.rows[0].cells[1].text).toBe('1');
    e = editOps.digits(undefined, { row: 2 }, 1); m = buildEditedModel(simple, 1, e);
    expect(m.rows[2].cells[1].text).toBe('3.8'); expect(m.rows[2].cells[2].text).toBe('9.0'); // satır: tüm sayısal hücreler
    expect(m.rows[0].cells[1].text).toBe('1.23');
    // metin sütununa dokunmaz
    expect(m.rows[2].cells[0].text).toBe('c');
  });
  it('satır ve sütun gizleme; gizlenenleri göster', () => {
    let e = editOps.hide(undefined, 'row', 1); e = editOps.hide(e, 'col', 2);
    const m = buildEditedModel(simple, 1, e);
    expect(m.rows.length).toBe(2); expect(m.headers.map((h) => h.label)).toEqual(['Değişken', 'M', 'p']); expect(m.rowIds).toEqual([0, 2]); expect(m.colIds).toEqual([0, 1, 3]);
    expect(buildEditedModel(simple, 1, editOps.showHidden(e)).rows.length).toBe(3);
    // hepsini gizlemek yok sayılır
    const all = { hiddenCols: [0, 1, 2, 3] };
    expect(buildEditedModel(simple, 1, all).headers.length).toBe(4);
  });
  it('grup sütunu: satır gizlenince birleşik hücre yeniden kurulur; üst başlık açıklıkları daralır', () => {
    const m0 = buildEditedModel(grouped, 1, { hiddenRows: [0] });
    expect(m0.rows.length).toBe(3);
    expect(m0.rows[0].cells[0].text).toBe('G1'); expect(m0.rows[0].cells[0].rowSpan).toBe(1);
    expect(m0.rows[1].cells[0].rowSpan).toBe(2); expect(m0.rows[2].cells[0].skip).toBe(true);
    const m1 = buildEditedModel(grouped, 1, { hiddenCols: [4, 5] });
    expect(m1.headerGroups?.map((g) => [g.label, g.span])).toEqual([['', 1], ['', 1], ['A', 2]]);
    expect(m1.headerGroups2?.map((g) => g.span)).toEqual([1, 3]);
    expect(m1.groupIds?.[1]).toEqual([0, 1, 2]);
  });
  it('grup hücresi düzenlenince tüm birleşik grup güncellenir', () => {
    const e = editOps.cell(undefined, 2, 0, 'İkinci');
    const m = buildEditedModel(grouped, 1, { ...e, hiddenRows: [2] });
    expect(m.rows[2].cells[0].text).toBe('İkinci'); expect(m.rows[2].cells[0].edited).toBe(true);
  });
  it('dipnotlar tamamen değiştirilir; üst başlık düzenlenir', () => {
    const e = editOps.footnotes(undefined, ['a. yeni', 'b. ikinci'])!;
    expect(buildEditedModel(simple, 1, e).footnotes).toEqual(['a. yeni', 'b. ikinci']);
    expect(buildEditedModel(simple, 1, editOps.footnotes(undefined, [])).footnotes).toEqual([]);
    const g = buildEditedModel(grouped, 1, editOps.group(undefined, 2, 1, 'Yeni üst'));
    expect(g.headerGroups2?.[1].label).toBe('Yeni üst');
  });
  it('yer değiştirme (pivot): yalnızca basit tabloda; ikinci kez geri döner', () => {
    expect(canPivot(buildTableModel(simple))).toBe(true);
    expect(canPivot(buildTableModel(grouped))).toBe(false);
    const m = buildEditedModel(simple, 1, { pivot: true });
    expect(m.pivoted).toBe(true);
    expect(m.headers.map((h) => h.label)).toEqual(['Değişken', 'a', 'b', 'c']);
    expect(m.rows.map((r) => r.cells[0].text)).toEqual(['M', 'N', 'p']);
    expect(m.rows[0].cells.slice(1).map((c) => c.text)).toEqual(['1.23', '2.50', '3.75']);
    expect(m.rows[2].cells.slice(1).map((c) => c.text)).toEqual(['.040', '< .001', '.500']);
    // etiketsiz (boş) üst başlık satırı pivotu engellemez
    const blankGroups: TableBlock = { ...simple, columnGroups: simple.columns.map(() => ({ label: '', span: 1 })) };
    expect(canPivot(buildTableModel(blankGroups))).toBe(true);
    expect(buildEditedModel(blankGroups, 1, { pivot: true }).headerGroups).toBeUndefined();
    // gruplu tabloda pivot yok sayılır
    expect(buildEditedModel(grouped, 1, { pivot: true }).pivoted).toBeUndefined();
    // iki kez: geri
    expect(editOps.pivot(editOps.pivot(undefined))).toBeUndefined();
    // dışa aktarım yönü ekrandaki yönü izler (modelMatrix)
    expect(modelMatrix(m)[0]).toEqual(['Değişken', 'a', 'b', 'c']);
  });
  it('düzenleme + gizleme + yer değiştirme birlikte', () => {
    let e = editOps.cell(undefined, 0, 1, 'X')!; e = editOps.hide(e, 'row', 2)!; e = { ...e, pivot: true };
    const m = buildEditedModel(simple, 1, e);
    expect(m.headers.length).toBe(3); expect(m.rows[0].cells[1].text).toBe('X'); expect(m.rows[0].cells[1].edited).toBe(true);
  });
  it('normalizeEdit boşları temizler', () => {
    expect(normalizeEdit({ cells: {}, hiddenRows: [] })).toBeUndefined();
    expect(isEmptyEdit(undefined)).toBe(true);
    expect(editOps.hide(editOps.hide(undefined, 'row', 1), 'row', 1)?.hiddenRows).toEqual([1]);
  });
});

describe('proje doğrulaması: edits', () => {
  const base = (edits: unknown) => ({
    format: 'rders', version: 1, savedAt: 'x', editorCode: '',
    dataset: { name: 'd', variables: [{ name: 'a', type: 'numeric', label: '', valueLabels: [], missing: [], measure: 'scale', decimals: 2, width: 8, role: 'input' }], rows: [[1]] },
    outputs: [{ id: 'o1', analysisId: 'x', title: 't', createdAt: 'z', result: { analysis: 'x', title: 't', blocks: [simple] }, edits }],
  });
  it('geçerli düzenleme kabul edilir (columnGroups2 dahil)', () => {
    const e: TableEdit = { title: 'T', headers: { '1': 'x' }, groups: { '2:0': 'g' }, cells: { '0,1': 'y' }, colDigits: { m: 3 }, rowDigits: { '2': 1 }, hiddenRows: [1], hiddenCols: [2], footnotes: ['n'], pivot: true };
    expect(() => validateProject(base({ '0': e }))).not.toThrow();
    const p = base({}); (p.outputs[0].result.blocks[0] as TableBlock) = { ...grouped };
    expect(() => validateProject(p)).not.toThrow();
  });
  it('bozuk düzenlemeler reddedilir', () => {
    const bad: unknown[] = [
      { '5': { title: 'x' } }, { '0': { evil: 1 } }, { '0': { cells: { 'a,b': 'x' } } }, { '0': { cells: { '0,1': 5 } } }, { '0': { colDigits: { m: 99 } } },
      { '0': { hiddenRows: [-1] } }, { '0': { footnotes: 'x' } }, { '0': { pivot: 'evet' } }, { '0': { headers: { x: 'a' } } }, { '0': { title: 'x'.repeat(501) } },
    ];
    for (const b of bad) expect(() => validateProject(base(b)), JSON.stringify(b)).toThrow(ProjectError);
  });
  it('düzenlemesiz projeler aynen geçerli', () => {
    const p = base(undefined); delete (p.outputs[0] as { edits?: unknown }).edits;
    expect(() => validateProject(p)).not.toThrow();
  });
});
