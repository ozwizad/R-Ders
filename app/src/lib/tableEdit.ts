// Çıktı tablolarının elle düzenlenmesi (SPSS Pivot Tablo Düzenleyicisi karşılığı).
// Düzenlemeler yalnızca GÖRÜNÜMÜ değiştirir: özgün R değerleri blokta kalır, düzenleme `OutputItem.edits` içinde ayrı saklanır.
// Metin düz metindir (HTML yok). Ekran, panoya kopyalama, Word/HTML/PDF dışa aktarma hep buildEditedModel'i kullanır.
import type { TableBlock, TableEdit } from '../engine/types';
import { MAX_EDIT_FOOTNOTES, MAX_EDIT_FOOTNOTE_LEN, MAX_EDIT_TEXT } from '../data/limits';
import { buildTableModel, dropRedundantGroupColumns, formatCell, isFlagged, isNum, type ModelCell, type TableModel } from './apa';

/** Kontrol karakterlerini atar, uzunluğu sınırlar. */
export function cleanEditText(s: string, max = MAX_EDIT_TEXT): string {
  // eslint-disable-next-line no-control-regex
  return s.replace(/[\u0000-\u0008\u000b-\u001f\u007f]/g, '').replace(/[\r\n]+/g, ' ').slice(0, max);
}

export function isEmptyEdit(e: TableEdit | undefined): boolean {
  if (!e) return true;
  const empty = (o: object | undefined) => !o || Object.keys(o).length === 0;
  return e.title === undefined && empty(e.headers) && empty(e.groups) && empty(e.cells) && empty(e.colDigits) && empty(e.rowDigits) &&
    !e.hiddenRows?.length && !e.hiddenCols?.length && e.footnotes === undefined && !e.pivot;
}

/** Boş alanları temizler; hiç düzenleme kalmadıysa undefined döner. */
export function normalizeEdit(e: TableEdit): TableEdit | undefined {
  const out: TableEdit = {};
  if (e.title !== undefined) out.title = e.title;
  for (const k of ['headers', 'groups', 'cells', 'colDigits', 'rowDigits'] as const) {
    const v = e[k] as Record<string, unknown> | undefined;
    if (v && Object.keys(v).length) (out as Record<string, unknown>)[k] = v;
  }
  if (e.hiddenRows?.length) out.hiddenRows = [...new Set(e.hiddenRows)].sort((a, b) => a - b);
  if (e.hiddenCols?.length) out.hiddenCols = [...new Set(e.hiddenCols)].sort((a, b) => a - b);
  if (e.footnotes !== undefined) out.footnotes = e.footnotes;
  if (e.pivot) out.pivot = true;
  return isEmptyEdit(out) ? undefined : out;
}

/** Yer değiştirme (pivot) yapılabilir mi: basit (grupsuz, birleşik hücresiz, tek etiket sütunlu) tablo. */
export function canPivot(m: TableModel): boolean {
  const blank = (g: { label: string }[] | undefined) => !g || g.every((x) => !x.label);   // etiketsiz üst başlık satırı "grup" sayılmaz
  return !m.hasGroupCol && blank(m.headerGroups) && blank(m.headerGroups2) && m.headers.length >= 2 && m.rows.length >= 1 && m.stubCols <= 1 &&
    m.headers[0].align === 'left' && !m.rows.some((r) => r.cells.some((c) => c.rowSpan));
}

export function pivotModel(m: TableModel): TableModel {
  const lead = (r: TableModel['rows'][number]) => r.cells[0];
  const headers = [{ label: m.headers[0].label, italic: false, align: 'left' as const }, ...m.rows.map((r) => ({ label: lead(r).text, italic: false, align: 'right' as const, edited: lead(r).edited }))];
  const rows = m.headers.slice(1).map((h, ci) => ({
    cells: [{ text: h.label, bold: false, align: 'left' as const, indent: 0, edited: h.edited } as ModelCell, ...m.rows.map((r) => ({ ...r.cells[ci + 1], indent: 0, bold: false, rowSpan: undefined, skip: undefined }))],
  }));
  return { ...m, headers, rows, stubCols: 1, headerGroups: undefined, headerGroups2: undefined, colIds: undefined, rowIds: undefined, colKeys: undefined, pivoted: true, hasGroupCol: false };
}

function shrinkGroups(groups: { label: string; span: number }[] | undefined, hidden: Set<number>, ids: number[]): { label: string; span: number }[] | undefined {
  if (!groups) return groups;
  const out: { label: string; span: number }[] = [];
  const keptIds: number[] = [];
  let start = 0;
  groups.forEach((g, gi) => {
    let kept = 0;
    for (let k = start; k < start + g.span; k++) if (!hidden.has(k)) kept++;
    if (kept > 0) { out.push({ label: g.label, span: kept }); keptIds.push(ids[gi] ?? gi); }
    start += g.span;
  });
  ids.splice(0, ids.length, ...keptIds);
  return out;
}

/** Seçili sütun/satırın şu anki ondalık sayısı (düzenleme dahil). */
export function currentDigits(block: TableBlock, edit: TableEdit | undefined, target: { col: string } | { row: number }): number {
  const t = dropRedundantGroupColumns(block);
  if ('row' in target) {
    const d = edit?.rowDigits?.[String(target.row)];
    if (d !== undefined) return d;
    const rd = t.rows[target.row]?._digits;
    if (typeof rd === 'number') return rd;
    return 2;
  }
  const d = edit?.colDigits?.[target.col];
  if (d !== undefined) return d;
  const col = t.columns.find((c) => c.key === target.col);
  if (!col) return 2;
  return col.digits ?? (col.type === 'integer' ? 0 : col.type === 'percent' ? 1 : col.type === 'pvalue' ? 3 : 2);
}

/** Düzenlemeleri uygulanmış tablo modeli. edit yoksa buildTableModel ile aynıdır. */
export function buildEditedModel(block: TableBlock, number: number | undefined, edit?: TableEdit): TableModel {
  const base = buildTableModel(block, number);
  if (!edit || isEmptyEdit(edit)) return base;
  const t = dropRedundantGroupColumns(block);
  const gids = { 1: (base.headerGroups ?? []).map((_, i) => i), 2: (base.headerGroups2 ?? []).map((_, i) => i) };
  const m: TableModel = { ...base, headers: base.headers.map((h) => ({ ...h })), rows: base.rows.map((r) => ({ ...r, cells: r.cells.map((c) => ({ ...c })) })) };
  const keys = m.colKeys ?? [];
  // 1) ondalık (hücre düzeyinde yeniden biçimlendirme; özgün değerden)
  if (edit.colDigits || edit.rowDigits) {
    m.rows.forEach((row, ri) => {
      const tr = t.rows[ri];
      row.cells.forEach((cell, ci) => {
        const key = keys[ci];
        if (!key || cell.skip) return;
        const dg = edit.rowDigits?.[String(ri)] ?? edit.colDigits?.[key];
        if (dg === undefined) return;
        const col = t.columns.find((c) => c.key === key);
        if (!col || col.type === 'text' || col.type === 'ci' || tr._type === 'text') return;
        const raw = tr[key];
        const v = isFlagged(raw) ? raw.v : raw;
        if (!isNum(v)) return;
        const f = formatCell(raw as never, { ...col, type: col.type === 'percent' ? 'percent' : 'number', digits: Math.max(0, Math.min(10, Math.trunc(dg))) });
        cell.text = f.text; cell.sup = f.sup;
      });
    });
  }
  // grup hücresi metinleri satır başına (birleşik hücre yeniden kurulurken)
  const hasGrp = m.hasGroupCol && keys[0] === null;
  const runId: number[] = []; const gtext: string[] = []; let run = -1;
  if (hasGrp) {
    m.rows.forEach((r, ri) => {
      const first = !r.cells[0].skip;
      if (first) { run++; gtext[run] = r.cells[0].text; }
      runId[ri] = run;
    });
  }
  const gEdited = new Set<number>();
  // 2) hücre metinleri
  for (const [k, text] of Object.entries(edit.cells ?? {})) {
    const [rs, cs] = k.split(',');
    const ri = Number(rs), ci = Number(cs);
    const cell = m.rows[ri]?.cells[ci];
    if (!cell) continue;
    if (hasGrp && ci === 0) { if (runId[ri] !== undefined) { gtext[runId[ri]] = text; gEdited.add(runId[ri]); } }
    cell.text = text; cell.sup = undefined; cell.edited = true;
  }
  // 3) başlıklar, üst başlıklar, başlık
  for (const [k, text] of Object.entries(edit.headers ?? {})) { const h = m.headers[Number(k)]; if (h) { h.label = text; h.edited = true; } }
  for (const [k, text] of Object.entries(edit.groups ?? {})) {
    const [lv, ix] = k.split(':'); const arr = lv === '2' ? m.headerGroups2 : m.headerGroups;
    if (arr?.[Number(ix)]) { arr[Number(ix)] = { ...arr[Number(ix)], label: text }; }
  }
  if (m.headerGroups) m.headerGroups = m.headerGroups.map((g) => ({ ...g }));
  if (m.headerGroups2) m.headerGroups2 = m.headerGroups2.map((g) => ({ ...g }));
  if (edit.title !== undefined) { m.title = edit.title; m.titleEdited = true; }
  // 4) sütun gizleme (hiçbir sütun kalmayacaksa yok sayılır)
  const nCols = m.headers.length;
  const hc = new Set((edit.hiddenCols ?? []).filter((i) => Number.isInteger(i) && i >= 0 && i < nCols));
  if (hc.size && hc.size < nCols) {
    const keep = (_: unknown, i: number) => !hc.has(i);
    m.headerGroups = shrinkGroups(m.headerGroups, hc, gids[1]); m.headerGroups2 = shrinkGroups(m.headerGroups2, hc, gids[2]);
    m.headers = m.headers.filter(keep);
    m.rows = m.rows.map((r) => ({ ...r, cells: r.cells.filter(keep) }));
    m.colKeys = m.colKeys?.filter(keep); m.colIds = m.colIds?.filter(keep);
    m.stubCols = Math.max(0, m.stubCols - [...hc].filter((i) => i < base.stubCols).length);
    if (hasGrp && hc.has(0)) m.hasGroupCol = false;
  }
  m.groupIds = gids;
  // 5) satır gizleme + birleşik grup hücrelerini yeniden kur
  const hr = new Set((edit.hiddenRows ?? []).filter((i) => Number.isInteger(i) && i >= 0 && i < m.rows.length));
  if (hr.size && hr.size < m.rows.length) {
    const kept: number[] = []; m.rows.forEach((_, i) => { if (!hr.has(i)) kept.push(i); });
    const rowIds = kept.map((i) => m.rowIds?.[i] ?? i);
    const rows = kept.map((i) => ({ ...m.rows[i], cells: m.rows[i].cells.map((c) => ({ ...c })) }));
    if (hasGrp && m.hasGroupCol) {
      let i = 0;
      while (i < rows.length) {
        const id = runId[kept[i]]; let j = i + 1;
        while (j < rows.length && runId[kept[j]] === id) j++;
        rows[i].cells[0] = { ...rows[i].cells[0], text: gtext[id] ?? '', rowSpan: j - i, skip: undefined, edited: gEdited.has(id) || undefined };
        for (let k = i + 1; k < j; k++) rows[k].cells[0] = { ...rows[k].cells[0], skip: true, rowSpan: undefined };
        i = j;
      }
    }
    m.rows = rows; m.rowIds = rowIds;
  }
  // 6) dipnotlar
  if (edit.footnotes !== undefined) m.footnotes = edit.footnotes.slice(0, MAX_EDIT_FOOTNOTES).map((f) => cleanEditText(f, MAX_EDIT_FOOTNOTE_LEN));
  // 7) yer değiştirme
  if (edit.pivot && canPivot(m)) return pivotModel(m);
  return m;
}

// ---- Saf düzenleme işlemleri (geri alınabilir tek adım = yeni TableEdit nesnesi) ----
const clone = (e: TableEdit | undefined): TableEdit => JSON.parse(JSON.stringify(e ?? {})) as TableEdit;

export const editOps = {
  title(e: TableEdit | undefined, text: string): TableEdit | undefined { const n = clone(e); n.title = cleanEditText(text); return normalizeEdit(n); },
  cell(e: TableEdit | undefined, r: number, c: number, text: string): TableEdit | undefined { const n = clone(e); (n.cells ??= {})[`${r},${c}`] = cleanEditText(text); return normalizeEdit(n); },
  header(e: TableEdit | undefined, c: number, text: string): TableEdit | undefined { const n = clone(e); (n.headers ??= {})[String(c)] = cleanEditText(text); return normalizeEdit(n); },
  group(e: TableEdit | undefined, level: 1 | 2, i: number, text: string): TableEdit | undefined { const n = clone(e); (n.groups ??= {})[`${level}:${i}`] = cleanEditText(text); return normalizeEdit(n); },
  digits(e: TableEdit | undefined, target: { col: string } | { row: number }, d: number): TableEdit | undefined {
    const n = clone(e); const v = Math.max(0, Math.min(10, Math.trunc(d)));
    if ('col' in target) (n.colDigits ??= {})[target.col] = v; else (n.rowDigits ??= {})[String(target.row)] = v;
    return normalizeEdit(n);
  },
  hide(e: TableEdit | undefined, kind: 'row' | 'col', i: number): TableEdit | undefined { const n = clone(e); const k = kind === 'row' ? 'hiddenRows' : 'hiddenCols'; n[k] = [...(n[k] ?? []), i]; return normalizeEdit(n); },
  showHidden(e: TableEdit | undefined): TableEdit | undefined { const n = clone(e); delete n.hiddenRows; delete n.hiddenCols; return normalizeEdit(n); },
  footnotes(e: TableEdit | undefined, list: string[]): TableEdit | undefined { const n = clone(e); n.footnotes = list.slice(0, MAX_EDIT_FOOTNOTES).map((f) => cleanEditText(f, MAX_EDIT_FOOTNOTE_LEN)); return normalizeEdit(n); },
  pivot(e: TableEdit | undefined): TableEdit | undefined { const n = clone(e); if (n.pivot) delete n.pivot; else n.pivot = true; return normalizeEdit(n); },
};
