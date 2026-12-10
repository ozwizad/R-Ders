import { useState } from 'react';
import type { Assumption, AssumptionsBlock, PlotBlock, RError, TableBlock, TextBlock } from '../engine/types';
import { Button } from '../components/Button';
import { IconCheck, IconCopy, IconDownload, IconWarn } from '../components/Icons';
import type { TableEdit } from '../engine/types';
import { formatNumber, formatP, modelToCsv, safeFileName } from '../lib/apa';
import { buildEditedModel, canPivot, currentDigits, editOps } from '../lib/tableEdit';
import { copyTableToClipboard, copyText } from '../lib/clipboard';
import { downloadBlob, downloadText } from '../lib/download';
import { isDarkNow, redoTableEdit, setTableEdit, tableEditHistory, toast, undoTableEdit } from '../state/actions';
import { useStore } from '../state/store';
import { ApaTable, type EditSel, type EditTarget } from './ApaTable';
import { plotToSvgString, svgToPngBlob } from './exportPlot';
import { PAL_SCREEN_DARK, PAL_SCREEN_LIGHT, ResponsivePlot } from './plots';

export function TableBlockView({ block, number, anchor, pTip = false, itemId, blockIndex }: { block: TableBlock; number: number; anchor: string; pTip?: boolean; itemId?: string; blockIndex?: number }) {
  const style = useStore((s) => s.outputStyle);
  const edit = useStore((s) => (itemId ? s.outputs.find((o) => o.id === itemId)?.edits?.[String(blockIndex)] : undefined));
  const [editing, setEditing] = useState(false);
  const [sel, setSel] = useState<EditSel>(null);
  const canEdit = itemId !== undefined && blockIndex !== undefined;
  const model = buildEditedModel(block, number, edit);
  const plain = edit?.pivot ? buildEditedModel(block, number, { ...edit, pivot: false }) : model;
  const pivotOk = !!edit?.pivot || canPivot(plain);
  const hist = canEdit ? tableEditHistory(itemId!, blockIndex!) : { canUndo: false, canRedo: false };
  const guard = async (fn: () => Promise<unknown> | unknown, ok: string) => { try { if ((await fn()) !== false) toast(ok, 'ok', 2500); } catch (e) { toast(`İşlem başarısız: ${e instanceof Error ? e.message : String(e)}`, 'error'); } };
  const put = (e: TableEdit | undefined) => { if (canEdit) setTableEdit(itemId!, blockIndex!, e); };
  const colId = (c: number) => model.colIds?.[c] ?? c;
  const rowId = (r: number) => model.rowIds?.[r] ?? r;
  const onCommit = (t: EditTarget, text: string) => {
    if (t.kind === 'title') put(editOps.title(edit, text));
    else if (t.kind === 'header') put(editOps.header(edit, colId(t.c), text));
    else if (t.kind === 'group') put(editOps.group(edit, t.level, model.groupIds?.[t.level][t.i] ?? t.i, text));
    else put(editOps.cell(edit, rowId(t.r), colId(t.c), text));
  };
  const selCol = sel?.kind === 'col' || sel?.kind === 'cell' ? sel.c : null;
  const selRow = sel?.kind === 'row' || sel?.kind === 'cell' ? sel.r : null;
  const colKey = selCol !== null ? model.colKeys?.[selCol] ?? null : null;
  const bump = (target: { col: string } | { row: number }, dir: 1 | -1) => put(editOps.digits(edit, target, currentDigits(block, edit, target) + dir));
  const nHidden = (edit?.hiddenRows?.length ?? 0) + (edit?.hiddenCols?.length ?? 0);
  const pivoted = !!model.pivoted;
  const tb = 'rounded border border-line bg-panel px-2 py-0.5 text-xs hover:bg-panel2 disabled:opacity-40';
  const setFootnote = (i: number, text: string | null) => {
    const list = [...model.footnotes];
    if (text === null) list.splice(i, 1); else if (i >= list.length) { if (text.trim()) list.push(text); } else list[i] = text;
    put(editOps.footnotes(edit, list));
  };
  const [newNote, setNewNote] = useState('');
  return (
    <figure id={anchor} className={`output-block group relative m-0 rounded-md border border-transparent px-3 py-2 hover:border-line ${editing ? '!pt-11' : ''}`} data-table-edit={editing ? 'on' : undefined}
      onDoubleClick={canEdit && !editing ? () => setEditing(true) : undefined}>
      <div className={`block-actions absolute right-2 top-2 flex gap-1 rounded-md bg-panel/90 transition-none focus-within:opacity-100 group-hover:opacity-100 ${editing ? 'opacity-100' : 'opacity-0'}`}>
        {canEdit && <Button aria-pressed={editing} onClick={() => { setEditing(!editing); setSel(null); }}>{editing ? 'Düzenlemeyi bitir' : 'Düzenle'}</Button>}
        {canEdit && <Button aria-pressed={pivoted} disabled={!pivotOk} title={pivotOk ? 'Satırları ve sütunları değiştir' : 'Yer değiştirme yalnızca basit (grupsuz) tablolarda kullanılabilir'} onClick={() => { put(editOps.pivot(edit)); setSel(null); }}>⇄ Yer değiştir</Button>}
        <Button onClick={() => void guard(() => copyTableToClipboard(model), 'Tablo panoya kopyalandı; Word\'e yapıştırabilirsiniz.')}><IconCopy />Word'e kopyala</Button>
        <Button onClick={() => void guard(() => downloadText(modelToCsv(model), `${safeFileName(block.title, 'tablo')}.csv`, 'text/csv', true), 'CSV indirildi.')}><IconDownload />CSV indir</Button>
      </div>
      {editing && canEdit && (
        <div role="toolbar" aria-label="Tablo düzenleme araçları" className="mb-2 mr-0 flex flex-wrap items-center gap-1 rounded-md border border-accent/50 bg-accentsoft px-2 py-1.5 text-xs">
          <span className="font-medium">Tablo düzenleme</span>
          <span className="text-muted">{pivoted ? 'Yer değiştirmişken yalnızca başlık ve dipnot düzenlenir.' : 'Hücreye tıklayın; metni değiştirmek için çift tıklayın (Enter onay, Esc iptal).'}</span>
          <span className="flex-1" />
          <button className={tb} disabled={!hist.canUndo} onClick={() => undoTableEdit(itemId!, blockIndex!)} aria-label="Tablo düzenlemesini geri al">↶ Geri al</button>
          <button className={tb} disabled={!hist.canRedo} onClick={() => redoTableEdit(itemId!, blockIndex!)} aria-label="Tablo düzenlemesini yinele">↷ Yinele</button>
          <button className={tb} disabled={pivoted || colKey === null} onClick={() => colKey && bump({ col: colKey }, 1)}>Sütun ondalık +</button>
          <button className={tb} disabled={pivoted || colKey === null} onClick={() => colKey && bump({ col: colKey }, -1)}>Sütun ondalık −</button>
          <button className={tb} disabled={pivoted || selRow === null} onClick={() => selRow !== null && bump({ row: rowId(selRow) }, 1)}>Satır ondalık +</button>
          <button className={tb} disabled={pivoted || selRow === null} onClick={() => selRow !== null && bump({ row: rowId(selRow) }, -1)}>Satır ondalık −</button>
          <button className={tb} disabled={pivoted || selCol === null || model.headers.length < 2} onClick={() => { if (selCol !== null) { put(editOps.hide(edit, 'col', colId(selCol))); setSel(null); } }}>Sütunu gizle</button>
          <button className={tb} disabled={pivoted || selRow === null || model.rows.length < 2} onClick={() => { if (selRow !== null) { put(editOps.hide(edit, 'row', rowId(selRow))); setSel(null); } }}>Satırı gizle</button>
          <button className={tb} disabled={!nHidden} onClick={() => put(editOps.showHidden(edit))}>Gizlenenleri göster{nHidden ? ` (${nHidden})` : ''}</button>
          <button className={tb} disabled={!edit} onClick={() => { put(undefined); setSel(null); }}>Özgün haline döndür</button>
          <button className={`${tb} font-medium`} onClick={() => { setEditing(false); setSel(null); }}>Bitti</button>
        </div>
      )}
      <ApaTable model={model} style={style} interactive pTip={pTip} editor={editing && canEdit ? { sel, onSelect: setSel, onCommit } : undefined} />
      {editing && canEdit && (
        <div className="mt-1 flex flex-col gap-1 text-xs" aria-label="Dipnotlar">
          {model.footnotes.map((f, i) => (
            <div key={`${i}-${f}`} className="flex items-center gap-1">
              <input aria-label={`Dipnot ${i + 1}`} defaultValue={f} maxLength={2000} className="min-w-0 flex-1 rounded border border-line bg-panel px-1.5 py-0.5"
                onBlur={(e) => { if (e.target.value !== f) setFootnote(i, e.target.value); }} onKeyDown={(e) => { if (e.key === 'Enter') (e.target as HTMLInputElement).blur(); }} />
              <button className={tb} aria-label={`Dipnot ${i + 1} sil`} onClick={() => setFootnote(i, null)}>Sil</button>
            </div>
          ))}
          <div className="flex items-center gap-1">
            <input aria-label="Yeni dipnot" placeholder="Yeni dipnot…" value={newNote} maxLength={2000} onChange={(e) => setNewNote(e.target.value)} className="min-w-0 flex-1 rounded border border-line bg-panel px-1.5 py-0.5"
              onKeyDown={(e) => { if (e.key === 'Enter' && newNote.trim()) { setFootnote(model.footnotes.length, newNote); setNewNote(''); } }} />
            <button className={tb} disabled={!newNote.trim()} onClick={() => { setFootnote(model.footnotes.length, newNote); setNewNote(''); }}>Dipnot ekle</button>
          </div>
        </div>
      )}
    </figure>
  );
}

export function PlotBlockView({ block, number, anchor }: { block: PlotBlock; number: number; anchor: string }) {
  useStore((s) => s.theme);
  const style = useStore((s) => s.outputStyle);
  const pal = isDarkNow() ? PAL_SCREEN_DARK : PAL_SCREEN_LIGHT;
  const name = safeFileName(block.title, 'grafik');
  const guard = async (fn: () => Promise<unknown>, ok: string) => { try { if ((await fn()) !== false) toast(ok, 'ok', 2500); } catch (e) { toast(`İşlem başarısız: ${e instanceof Error ? e.message : String(e)}`, 'error'); } };
  return (
    <figure id={anchor} className="output-block group relative m-0 rounded-md border border-transparent px-3 py-2 hover:border-line">
      <div className="block-actions absolute right-2 top-2 z-[1] flex gap-1 rounded-md bg-panel/90 opacity-0 focus-within:opacity-100 group-hover:opacity-100">
        <Button onClick={() => void guard(async () => downloadBlob(new Blob([await plotToSvgString(block, number, style)], { type: 'image/svg+xml' }), `${name}.svg`), 'SVG indirildi.')}><IconDownload />SVG indir</Button>
        <Button onClick={() => void guard(async () => downloadBlob(await svgToPngBlob(await plotToSvgString(block, number, style), 2), `${name}.png`), 'PNG indirildi.')}><IconDownload />PNG indir</Button>
      </div>
      {style === 'apa' && <figcaption className="apa-wrap mb-1"><div style={{ fontWeight: 'bold' }}>Şekil {number}</div><div style={{ fontStyle: 'italic' }}>{block.title}</div></figcaption>}
      <div className="overflow-x-auto"><ResponsivePlot block={block} pal={pal} number={number} titleMode={style === 'apa' ? 'none' : 'spss'} /></div>
    </figure>
  );
}

export function TextBlockView({ block }: { block: TextBlock }) {
  const [copied, setCopied] = useState(false);
  if (block.style === 'apa') {
    return (
      <div className="output-block relative rounded-md border border-accent/50 bg-accentsoft px-3 py-2.5">
        <div className="mb-1 flex items-center gap-2"><span className="rounded bg-accent px-1.5 py-0.5 text-[0.6875rem] font-bold tracking-wide text-accentfg">APA</span><span className="text-xs text-muted">Raporlama cümlesi</span>
          <span className="flex-1" />
          <Button className="!py-0.5 text-xs" aria-label="APA cümlesini kopyala" onClick={() => void copyText(block.text).then(() => { setCopied(true); setTimeout(() => setCopied(false), 1800); }).catch(() => toast('Kopyalanamadı.', 'error'))}>{copied ? <><IconCheck />Kopyalandı</> : <><IconCopy />Kopyala</>}</Button></div>
        <p className="m-0 font-apa text-base">{block.text}</p>
      </div>
    );
  }
  if (block.style === 'interpretation') {
    return (
      <div className="output-block rounded-md border border-line bg-panel2/60 px-3 py-2.5">
        <div className="mb-1 text-xs font-semibold uppercase tracking-wide text-muted">Yorum</div>
        <p className="m-0 text-sm">{block.text}</p>
      </div>
    );
  }
  if (block.style === 'console') return <pre className="output-block m-0 overflow-auto rounded-md border border-line bg-panel2/60 p-3 font-mono text-[0.8125rem] whitespace-pre-wrap">{block.text}</pre>;
  return <p className="output-block m-0 px-3 text-sm italic text-muted">{block.text}</p>;
}

function AssumptionRow({ a }: { a: Assumption }) {
  const stats = [a.statistic !== null && a.statistic !== undefined ? `istatistik = ${formatNumber(a.statistic, 3)}` : '', a.p !== null && a.p !== undefined ? `p ${formatP(a.p).startsWith('<') ? formatP(a.p) : `= ${formatP(a.p)}`}` : ''].filter(Boolean).join(', ');
  return (
    <li className="flex items-start gap-2 py-1.5">
      <span className={`mt-0.5 shrink-0 ${a.passed ? 'text-ok' : 'text-warn'}`} role="img" aria-label={a.passed ? 'Geçti' : 'Uyarı'}>{a.passed ? <IconCheck /> : <IconWarn />}</span>
      <span className="text-sm"><b className="font-medium">{a.name}</b>{stats && <span className="ml-2 text-muted tnum">({stats})</span>}<br /><span>{a.message}</span></span>
    </li>
  );
}
export function AssumptionsView({ block }: { block: AssumptionsBlock }) {
  return (
    <div className="output-block rounded-md border border-line px-3 py-2">
      <div className="mb-0.5 text-xs font-semibold uppercase tracking-wide text-muted">Varsayım kontrolleri</div>
      <ul className="m-0 list-none divide-y divide-line p-0">{block.items.map((a, i) => <AssumptionRow key={i} a={a} />)}</ul>
    </div>
  );
}

export function ErrorCard({ error }: { error: RError }) {
  return (
    <div role="alert" className="rounded-md border border-danger bg-dangersoft px-4 py-3">
      <div className="flex items-start gap-2"><span className="mt-0.5 text-danger"><IconWarn /></span>
        <div className="min-w-0 flex-1">
          <p className="m-0 text-sm font-semibold">Bu analiz çalıştırılamadı</p>
          <p className="mt-1 text-sm">{error.trMessage || error.message}</p>
          {error.fix && <div className="mt-2 text-sm"><span className="font-medium">Nasıl düzeltilir: </span><code className="rounded bg-panel px-1.5 py-0.5 font-mono text-[0.8125rem]">{error.fix}</code></div>}
          {error.trMessage && error.message !== error.trMessage && <details className="mt-2 text-xs text-muted"><summary className="cursor-pointer">Teknik ayrıntı ({error.code})</summary><pre className="m-0 mt-1 whitespace-pre-wrap font-mono">{error.message}</pre></details>}
        </div>
      </div>
    </div>
  );
}
