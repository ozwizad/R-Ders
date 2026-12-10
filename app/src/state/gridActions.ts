// Veri Görünümü eylemleri (kopyala/yapıştır, seçimi temizle, aşağı doldur, git, değiştir). Mantık data/grid.ts'te saftır;
// burada yalnızca depoya uygulanır: her eylem TEK geri al adımıdır.
import type { Dataset } from '../engine/types';
import { clampRange, clearRange, fillDown, findVariable, normRange, parseCaseNumber, parseTsv, gridCells, pasteGrid, rangeToTsv, replaceAll, replaceCell, type CellRange, type FindOptions } from '../data/grid';
import { PASTE_CONFIRM_CELLS } from '../data/limits';
import { commit, toast } from './actions';
import { getState, setState, type Sel } from './store';

const errMsg = (e: unknown) => (e instanceof Error ? e.message : String(e));

/** Seçimin dikdörtgeni (hücre seçimi), satır ya da sütun seçimi de dikdörtgene çevrilir. */
export function selectionRange(sel: Sel = getState().sel, ds: Dataset | null = getState().dataset): CellRange | null {
  if (!ds || !sel || !ds.rows.length || !ds.variables.length) return null;
  if (sel.kind === 'cell') return clampRange(ds, normRange({ row: sel.row, col: sel.col }, { row: sel.endRow ?? sel.row, col: sel.endCol ?? sel.col }));
  if (sel.kind === 'row') return clampRange(ds, { r1: sel.row, r2: sel.row, c1: 0, c2: ds.variables.length - 1 });
  return clampRange(ds, { r1: 0, r2: ds.rows.length - 1, c1: sel.col, c2: sel.col });
}

export function selectRange(r: CellRange, anchor?: { row: number; col: number }) {
  const a = anchor ?? { row: r.r1, col: r.c1 };
  const single = r.r1 === r.r2 && r.c1 === r.c2;
  const endRow = a.row === r.r1 ? r.r2 : r.r1, endCol = a.col === r.c1 ? r.c2 : r.c1;
  setState({ sel: single ? { kind: 'cell', row: r.r1, col: r.c1 } : { kind: 'cell', row: a.row, col: a.col, endRow, endCol } });
}

/** Türkçe yerel ayarda (ondalık virgül) kopyalanan sayılar virgülle yazılır: Türkçe Excel doğru okur. */
export function prefersDecimalComma(): boolean {
  try { return /^(tr|az|de|fr|es|it|pt|ru|pl|nl)/i.test(navigator.language || ''); } catch { return false; }
}

/** Seçimin panoya konacak TSV metni (kopyalanacak bir şey yoksa null). */
export function copyText(): string | null {
  const ds = getState().dataset; const r = selectionRange();
  if (!ds || !r) return null;
  return rangeToTsv(ds, r, prefersDecimalComma());
}

export function clearSelectionCells(): boolean {
  const ds = getState().dataset; const r = selectionRange();
  if (!ds || !r) return false;
  const out = clearRange(ds, r);
  if (!out.count) return false;
  commit(out.dataset);
  return true;
}

export function fillSelectionDown(): boolean {
  const ds = getState().dataset; const r = selectionRange();
  if (!ds || !r) return false;
  const out = fillDown(ds, r);
  if (!out.count) { toast('Aşağı doldurmak için birden çok satır seçin (ya da üstte dolu bir hücre olsun).', 'info'); return false; }
  commit(out.dataset);
  toast(`${out.count.toLocaleString('tr-TR')} hücre aşağı dolduruldu.`, 'ok');
  return true;
}

/** Panodaki metni etkin hücreden başlayarak yapıştırır; gerekirse gözlem/değişken ekler. Büyük yapıştırmada onay ister. */
export function pasteText(text: string): boolean {
  const ds = getState().dataset; const sel = getState().sel;
  if (!ds) return false;
  try {
    const grid = parseTsv(text);
    if (!grid.length) return false;
    const cells = gridCells(grid);
    if (cells > PASTE_CONFIRM_CELLS && !window.confirm(`${cells.toLocaleString('tr-TR')} hücre yapıştırılacak. Büyük veri tarayıcıyı yavaşlatabilir. Devam edilsin mi? (İşlem geri alınabilir.)`)) return false;
    const rng = selectionRange(sel, ds);
    const start = sel?.kind === 'cell' ? { row: Math.min(sel.row, sel.endRow ?? sel.row), col: Math.min(sel.col, sel.endCol ?? sel.col) }
      : sel?.kind === 'row' ? { row: sel.row, col: 0 } : sel?.kind === 'col' ? { row: 0, col: sel.col } : { row: 0, col: 0 };
    const res = pasteGrid(ds, start.row, start.col, grid, { fillRange: rng ?? undefined });
    if (!res.written && !res.addedRows && !res.addedVars) { toast(res.skippedCount ? `Yapıştırılamadı: ${res.skippedCount} hücre sayı değil.` : res.note, 'warn'); return false; }
    commit(res.dataset);
    const h = grid.length, w = grid.reduce((m, r) => Math.max(m, r.length), 0);
    const filled = grid.length === 1 && grid[0].length === 1 && rng && (rng.r1 !== rng.r2 || rng.c1 !== rng.c2);
    const r0 = filled ? rng!.r1 : start.row, c0 = filled ? rng!.c1 : start.col;
    const r2 = filled ? rng!.r2 : r0 + h - 1, c2 = filled ? rng!.c2 : c0 + w - 1;
    selectRange(clampRange(res.dataset, { r1: r0, c1: c0, r2, c2 }));
    toast(res.note, res.skippedCount ? 'warn' : 'ok', res.skippedCount ? 8000 : 4000);
    if (res.skipped.length) toast(`Atlanan örnekler: ${res.skipped.slice(0, 3).map((s) => `"${s.text}" (${res.dataset.variables[s.col].name}, gözlem ${s.row + 1})`).join('; ')}`, 'warn', 8000);
    return true;
  } catch (e) { toast(errMsg(e), 'error', 8000); return false; }
}

// ---- gezinme ----
export function goToCell(row: number, col: number) {
  const ds = getState().dataset; if (!ds) return;
  setState({ dataTab: 'data', sel: { kind: 'cell', row: Math.max(0, Math.min(ds.rows.length - 1, row)), col: Math.max(0, Math.min(ds.variables.length - 1, col)) } });
}
export function gotoCase(text: string): string | null {
  const ds = getState().dataset; if (!ds) return 'Veri yok.';
  const r = parseCaseNumber(text, ds.rows.length);
  if ('error' in r) return r.error;
  const s = getState().sel;
  goToCell(r.row, s?.kind === 'cell' ? s.col : 0);
  return null;
}
export function gotoVariable(text: string): string | null {
  const ds = getState().dataset; if (!ds) return 'Veri yok.';
  const c = findVariable(ds, text);
  if (c < 0) return `"${text.trim().slice(0, 40)}" adlı ya da etiketli değişken bulunamadı.`;
  const s = getState().sel;
  goToCell(s?.kind === 'cell' ? s.row : 0, c);
  return null;
}

// ---- Bul / Değiştir ----
export function replaceOne(row: number, col: number, o: FindOptions, rep: string): boolean {
  const ds = getState().dataset; if (!ds) return false;
  try {
    const r = replaceCell(ds, row, col, o, rep);
    if (r.skipped) { toast('Değiştirilemedi: sonuç sayı değil (sayısal değişken).', 'warn'); return false; }
    if (!r.replaced) return false;
    commit(r.dataset); return true;
  } catch (e) { toast(errMsg(e), 'error'); return false; }
}
export function replaceEverywhere(o: FindOptions, rep: string): number {
  const ds = getState().dataset; if (!ds) return 0;
  try {
    const r = replaceAll(ds, o, rep);
    if (!r.replaced && !r.skipped) { toast('Eşleşme bulunamadı.', 'info'); return 0; }
    if (r.replaced) commit(r.dataset);
    toast(`${r.replaced.toLocaleString('tr-TR')} hücre değiştirildi${r.skipped ? `; ${r.skipped} hücre sayı olmayacağı için atlandı` : ''}.`, r.skipped ? 'warn' : 'ok', 5000);
    return r.replaced;
  } catch (e) { toast(errMsg(e), 'error'); return 0; }
}
