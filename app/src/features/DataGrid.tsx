import { useVirtualizer } from '@tanstack/react-virtual';
import { memo, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { CellValue, Dataset, Variable } from '../engine/types';
import { MeasureIcon } from '../components/Icons';
import { FILTER_VAR } from '../lib/ext';
import { getState, setState, useStore } from '../state/store';
import { editCell, openDialog } from '../state/actions';
import { clearSelectionCells, copyText, fillSelectionDown, pasteText, selectionRange } from '../state/gridActions';
import { inRange } from '../data/grid';

const ROW_NUM_W = 56;

export function displayValue(v: Variable, x: CellValue, showLabels: boolean): { text: string; kind: 'sys' | 'user' | 'val' } {
  if (x === null || x === undefined) return { text: v.type === 'string' ? '' : '.', kind: 'sys' };
  if (v.missing.some((m) => m === x || String(m) === String(x))) return { text: showLabels ? (v.valueLabels.find((l) => String(l.value) === String(x))?.label ?? String(x)) : String(x), kind: 'user' };
  if (showLabels) {
    const l = v.valueLabels.find((l) => String(l.value) === String(x));
    if (l) return { text: l.label, kind: 'val' };
  }
  if (typeof x === 'number') {
    const d = v.decimals;
    return { text: Number.isInteger(x) && d === 0 ? String(x) : d > 0 && d <= 8 ? x.toFixed(d) : String(x), kind: 'val' };
  }
  return { text: String(x), kind: 'val' };
}

function colWidth(v: Variable): number {
  const base = Math.max(v.name.length + 4, Math.min(v.width, 24), 8);
  return Math.min(220, Math.max(80, base * 7.6 + 20));
}

interface RowProps {
  ds: Dataset; r: number; top: number; h: number; widths: number[]; showLabels: boolean; filtered: boolean;
  activeCol: number | null; rowSel: boolean; colSel: number | null; editing: { col: number; text: string } | null;
  /** Dikdörtgen seçimin bu satırdaki sütun aralığı (satır aralık dışındaysa -1) */
  selC1: number; selC2: number;
  onEditText: (t: string) => void; onCommit: (move: 'down' | 'right' | 'none') => void; onCancel: () => void;
}

const Row = memo(function Row(p: RowProps) {
  const { ds, r, widths } = p;
  const row = ds.rows[r];
  return (
    <div role="row" aria-rowindex={r + 2} className={`absolute left-0 flex ${r % 2 ? 'bg-rowalt' : 'bg-panel'} ${p.filtered ? 'opacity-55' : ''}`} style={{ top: p.top, height: p.h }}>
      <div role="rowheader" data-rownum={r}
        className={`sticky left-0 z-[1] flex shrink-0 cursor-pointer items-center justify-end border-b border-r border-line px-2 text-xs tnum ${p.rowSel ? 'bg-sel text-fg' : 'bg-panel2 text-muted'} ${p.filtered ? 'line-through' : ''}`}
        style={{ width: ROW_NUM_W }}>{r + 1}</div>
      {ds.variables.map((v, c) => {
        const active = p.activeCol === c;
        const editing = p.editing?.col === c;
        const dv = displayValue(v, row[c], p.showLabels);
        return (
          <div key={c} role="gridcell" aria-colindex={c + 2} data-r={r} data-c={c}
            className={`relative shrink-0 overflow-hidden border-b border-r border-line px-2 ${v.type === 'string' ? 'text-left' : 'text-right'} tnum leading-none ${active ? 'outline outline-2 -outline-offset-2 outline-accent' : ''} ${p.colSel === c || p.rowSel || (c >= p.selC1 && c <= p.selC2) ? 'bg-sel' : ''}`}
            style={{ width: widths[c], lineHeight: `${p.h - 1}px` }}>
            {editing ? (
              <input autoFocus aria-label={`${v.name}, gözlem ${r + 1}`} value={p.editing!.text} inputMode={v.type === 'numeric' ? 'decimal' : undefined}
                className={`absolute inset-0 w-full select-text bg-panel px-2 outline-none ${v.type === 'string' ? 'text-left' : 'text-right'}`}
                onFocus={(e) => { if (p.editing!.text === String(ds.rows[r][c] ?? '')) e.target.select(); }} onChange={(e) => p.onEditText(e.target.value)} onBlur={() => p.onCommit('none')}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') { e.preventDefault(); p.onCommit('down'); }
                  else if (e.key === 'Tab') { e.preventDefault(); p.onCommit('right'); }
                  else if (e.key === 'Escape') { e.preventDefault(); p.onCancel(); }
                  e.stopPropagation();
                }} />
            ) : (
              <span className={`${p.filtered ? 'line-through' : ''} ${dv.kind === 'sys' ? 'text-muted/70' : dv.kind === 'user' ? 'italic text-muted' : ''}`} title={dv.kind === 'user' ? 'Kullanıcı tanımlı eksik değer' : undefined}>{dv.text}</span>
            )}
          </div>
        );
      })}
    </div>
  );
});

export function DataGrid() {
  const ds = useStore((s) => s.dataset)!;
  const sel = useStore((s) => s.sel);
  const showLabels = useStore((s) => s.showLabels);
  const scroller = useRef<HTMLDivElement>(null);
  const [editing, setEditing] = useState<{ row: number; col: number; text: string; orig: string } | null>(null);
  const rootPx = typeof document !== 'undefined' ? parseFloat(getComputedStyle(document.documentElement).fontSize) || 16 : 16;
  const rowH = Math.round(rootPx * 1.75);
  const widths = useMemo(() => ds.variables.map(colWidth), [ds.variables]);
  const total = ROW_NUM_W + widths.reduce((a, b) => a + b, 0);
  const filterCol = ds.variables.findIndex((v) => v.name === FILTER_VAR);

  const virt = useVirtualizer({ count: ds.rows.length, getScrollElement: () => scroller.current, estimateSize: () => rowH, overscan: 12 });
  const active = sel?.kind === 'cell' ? sel : null;
  // dikdörtgen seçim (tek hücre de bir aralıktır)
  const rng = active ? selectionRange(sel, ds) : null;
  const ext = active ? { row: active.endRow ?? active.row, col: active.endCol ?? active.col } : null;

  useEffect(() => {
    if (ext) {
      virt.scrollToIndex(ext.row, { align: 'auto' });
      const el = scroller.current?.querySelector<HTMLElement>(`[data-r="${ext.row}"][data-c="${ext.col}"]`);
      el?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ext?.row, ext?.col]);

  const select = useCallback((row: number, col: number) => setState({ sel: { kind: 'cell', row, col } }), []);
  /** Bağ noktası (anchor) sabit, karşı köşe (row, col): dikdörtgen seçim. */
  const extend = useCallback((row: number, col: number) => {
    const s = getState().sel;
    const a = s?.kind === 'cell' ? s : { row: 0, col: 0 };
    if (a.row === row && a.col === col) setState({ sel: { kind: 'cell', row: a.row, col: a.col } });
    else setState({ sel: { kind: 'cell', row: a.row, col: a.col, endRow: row, endCol: col } });
  }, []);
  const startEdit = useCallback((row: number, col: number, initial?: string) => {
    const cur = ds.rows[row][col];
    const orig = cur === null ? '' : String(cur);
    setEditing({ row, col, text: initial ?? orig, orig });
  }, [ds]);

  const editingRef = useRef(editing);
  editingRef.current = editing;
  const commit = useCallback((move: 'down' | 'right' | 'none') => {
    const e = editingRef.current;
    if (!e) return;
    editingRef.current = null;
    setEditing(null);
    editCell(e.row, e.col, e.text);
    if (move === 'down') select(Math.min(ds.rows.length - 1, e.row + 1), e.col);
    if (move === 'right') select(e.row, Math.min(ds.variables.length - 1, e.col + 1));
    if (move !== 'none') queueMicrotask(() => scroller.current?.focus());
  }, [ds.rows.length, ds.variables.length, select]);

  const onKeyDown = (e: React.KeyboardEvent) => {
    if (editing) return;
    const mod = e.ctrlKey || e.metaKey;
    const a = active ?? (ds.rows.length ? { row: 0, col: 0 } : null);
    if (!a) return;
    if (mod && !e.altKey) {
      const k = e.key.toLowerCase();
      if (k === 'f') { e.preventDefault(); openDialog({ kind: 'find', replace: false }); return; }
      if (k === 'h') { e.preventDefault(); openDialog({ kind: 'find', replace: true }); return; }
      if (k === 'g') { e.preventDefault(); openDialog({ kind: 'gotocase' }); return; }
      if (k === 'd') { e.preventDefault(); fillSelectionDown(); return; }
      if (k === ' ') { e.preventDefault(); setState({ sel: { kind: 'col', col: a.col } }); return; } // Ctrl+Boşluk: sütunu seç (Excel/SPSS)
      if (k === 'a') { e.preventDefault(); setState({ sel: { kind: 'cell', row: 0, col: 0, endRow: ds.rows.length - 1, endCol: ds.variables.length - 1 } }); return; }
      return; // Ctrl+C/X/V tarayıcının kopyala/kes/yapıştır olaylarıyla (onCopy/onCut/onPaste) işlenir
    }
    const cur = ext ?? a;
    // Shift: bağ noktası sabit, karşı köşe hareket eder; Shift yoksa etkin hücre hareket eder ve seçim tek hücreye iner.
    const mv = (dr: number, dc: number) => {
      e.preventDefault();
      const base = e.shiftKey && e.key !== 'Tab' ? cur : a;
      const nr = Math.max(0, Math.min(ds.rows.length - 1, base.row + dr)), nc = Math.max(0, Math.min(ds.variables.length - 1, base.col + dc));
      if (e.shiftKey && !(e.key === 'Tab')) extend(nr, nc); else select(nr, nc);
    };
    switch (e.key) {
      case 'ArrowDown': return mv(1, 0);
      case 'ArrowUp': return mv(-1, 0);
      case 'ArrowLeft': return mv(0, -1);
      case 'ArrowRight': return mv(0, 1);
      case 'Tab':
        // Son/ilk sütunda Tab odağı tablodan çıkarır (klavye tuzağı olmasın, WCAG 2.1.2)
        if (e.shiftKey ? a.col === 0 : a.col === ds.variables.length - 1) return;
        return mv(0, e.shiftKey ? -1 : 1);
      case 'PageDown': return mv(15, 0);
      case 'PageUp': return mv(-15, 0);
      case 'Home': return mv(0, -(e.shiftKey ? cur.col : a.col));
      case 'End': return mv(0, ds.variables.length);
      case 'Enter': case 'F2': e.preventDefault(); return startEdit(a.row, a.col);
      case 'Escape': if (active && (active.endRow !== undefined || active.endCol !== undefined)) { e.preventDefault(); select(a.row, a.col); } return;
      case 'Delete': case 'Backspace':
        if (sel?.kind === 'cell') { e.preventDefault(); clearSelectionCells(); }
        return;
      default:
        if (e.key.length === 1 && !e.altKey) { e.preventDefault(); startEdit(a.row, a.col, e.key); }
    }
  };

  const cellAt = (t: EventTarget | null) => (t as HTMLElement | null)?.closest?.<HTMLElement>('[data-c]') ?? null;
  const dragging = useRef(false);
  const onPointerDown = (e: React.PointerEvent) => {
    if (e.button !== 0 || editing) return;
    const cell = cellAt(e.target);
    if (!cell) return;
    const r = Number(cell.dataset.r), c = Number(cell.dataset.c);
    if (e.shiftKey && active) { e.preventDefault(); extend(r, c); return; }
    // dokunmatik: etkin hücreye ikinci dokunuş düzenlemeyi açar (sanal klavye)
    if (e.pointerType === 'touch') {
      if (active && active.row === r && active.col === c && active.endRow === undefined) startEdit(r, c);
      else select(r, c);
      return;
    }
    select(r, c);
    dragging.current = true;
    const move = (ev: PointerEvent) => {
      if (!dragging.current) return;
      const el = cellAt(document.elementFromPoint(ev.clientX, ev.clientY));
      if (el) extend(Number(el.dataset.r), Number(el.dataset.c));
    };
    const up = () => { dragging.current = false; window.removeEventListener('pointermove', move); window.removeEventListener('pointerup', up); window.removeEventListener('pointercancel', up); };
    window.addEventListener('pointermove', move); window.addEventListener('pointerup', up); window.addEventListener('pointercancel', up);
  };
  const onClick = (e: React.MouseEvent) => {
    const rn = (e.target as HTMLElement).closest<HTMLElement>('[data-rownum]');
    if (rn) setState({ sel: { kind: 'row', row: Number(rn.dataset.rownum) } });
  };
  const onDouble = (e: React.MouseEvent) => {
    const cell = cellAt(e.target);
    if (cell) startEdit(Number(cell.dataset.r), Number(cell.dataset.c));
  };
  const inInput = (e: React.ClipboardEvent) => !!editingRef.current || (e.target as HTMLElement).tagName === 'INPUT';
  const onCopy = (e: React.ClipboardEvent) => {
    if (inInput(e)) return;
    const t = copyText(); if (t === null) return;
    e.clipboardData.setData('text/plain', t); e.preventDefault();
  };
  const onCut = (e: React.ClipboardEvent) => {
    if (inInput(e)) return;
    const t = copyText(); if (t === null) return;
    e.clipboardData.setData('text/plain', t); e.preventDefault(); clearSelectionCells();
  };
  const onPaste = (e: React.ClipboardEvent) => {
    if (inInput(e)) return;
    const t = e.clipboardData.getData('text/plain'); if (!t) return;
    e.preventDefault(); pasteText(t);
  };

  return (
    <div ref={scroller} tabIndex={0} role="grid" aria-label="Veri Görünümü" aria-rowcount={ds.rows.length + 1} aria-colcount={ds.variables.length + 1} aria-multiselectable="true"
      className="h-full select-none overflow-auto text-[0.8125rem] outline-none focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-accent"
      onKeyDown={onKeyDown} onPointerDown={onPointerDown} onClick={onClick} onDoubleClick={onDouble} onCopy={onCopy} onCut={onCut} onPaste={onPaste}>
      <div style={{ width: total, height: virt.getTotalSize() + rowH + 4, position: 'relative' }}>
        <div role="row" className="sticky top-0 z-[2] flex bg-panel2" style={{ height: rowH + 4 }}>
          <div className="sticky left-0 z-[3] shrink-0 border-b border-r border-line bg-panel2" style={{ width: ROW_NUM_W }} />
          {ds.variables.map((v, c) => (
            <button key={c} role="columnheader" tabIndex={-1} aria-sort="none" title={`${v.label || v.name}`} onClick={() => setState({ sel: { kind: 'col', col: c } })}
              className={`flex shrink-0 items-center gap-1.5 overflow-hidden border-b border-r border-line px-2 text-left font-medium ${sel?.kind === 'col' && sel.col === c ? 'bg-sel' : rng && c >= rng.c1 && c <= rng.c2 && sel?.kind === 'cell' ? 'bg-sel/60' : 'hover:bg-sel/60'}`}
              style={{ width: widths[c] }}>
              <MeasureIcon measure={v.measure} type={v.type} />
              <span className="truncate">{v.name}</span>
            </button>
          ))}
        </div>
        <div style={{ position: 'absolute', top: rowH + 4, left: 0, width: total, height: virt.getTotalSize() }}>
          {virt.getVirtualItems().map((vi) => {
            const inR = sel?.kind === 'cell' && rng && inRange(rng, vi.index, rng.c1);
            const multi = !!rng && (rng.r1 !== rng.r2 || rng.c1 !== rng.c2);
            return (
              <Row key={vi.index} ds={ds} r={vi.index} top={vi.start} h={rowH} widths={widths} showLabels={showLabels}
                filtered={filterCol >= 0 && ds.rows[vi.index][filterCol] === 0}
                activeCol={active?.row === vi.index ? active.col : null}
                rowSel={sel?.kind === 'row' && sel.row === vi.index}
                colSel={sel?.kind === 'col' ? sel.col : null}
                selC1={inR && multi ? rng!.c1 : -1} selC2={inR && multi ? rng!.c2 : -1}
                editing={editing?.row === vi.index ? { col: editing.col, text: editing.text } : null}
                onEditText={(t) => setEditing((e) => (e ? { ...e, text: t } : e))}
                onCommit={commit} onCancel={() => { editingRef.current = null; setEditing(null); queueMicrotask(() => scroller.current?.focus()); }} />
            );
          })}
        </div>
      </div>
    </div>
  );
}
