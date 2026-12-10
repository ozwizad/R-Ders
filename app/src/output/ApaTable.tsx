import { useEffect, useRef, useState } from 'react';
import { isLongTable, LONG_TABLE_PREVIEW, splitNote, visibleRowCount, type OutputStyle, type TableModel } from '../lib/apa';

export type EditSel = { kind: 'cell'; r: number; c: number } | { kind: 'col'; c: number } | { kind: 'row'; r: number } | null;
export type EditTarget = { kind: 'title' } | { kind: 'header'; c: number } | { kind: 'group'; level: 1 | 2; i: number } | { kind: 'cell'; r: number; c: number };
/** Düzenleme kipi (TableBlockView sağlar). Koordinatlar EKRANDAKİ (gizlemeden sonraki) modeldedir. */
export interface TableEditorProps {
  sel: EditSel;
  onSelect: (s: EditSel) => void;
  onCommit: (t: EditTarget, text: string) => void;
}

function InlineInput({ value, label, onDone, className }: { value: string; label: string; onDone: (text: string | null) => void; className?: string }) {
  const [v, setV] = useState(value);
  const done = useRef(false);
  const finish = (t: string | null) => { if (done.current) return; done.current = true; onDone(t); };
  return (
    <input autoFocus aria-label={label} value={v} maxLength={500} className={`tbl-inline ${className ?? ''}`} onFocus={(e) => e.target.select()}
      onChange={(e) => setV(e.target.value)} onBlur={() => finish(v)} onClick={(e) => e.stopPropagation()} onDoubleClick={(e) => e.stopPropagation()}
      onKeyDown={(e) => { e.stopPropagation(); if (e.key === 'Enter') { e.preventDefault(); finish(v); } else if (e.key === 'Escape') { e.preventDefault(); finish(null); } }} />
  );
}

interface Props {
  model: TableModel;
  /** Yerinde düzenleme kipi (yalnızca ekran). */
  editor?: TableEditorProps;
  /** 'spss' (varsayılan) ya da 'apa'. */
  style?: OutputStyle;
  captionId?: string;
  /** Ekran: kaydırma ipucu/gölgesi ve uzun tabloda "Tümünü göster". Statik HTML dışa aktarmada kapalı (tam tablo). */
  interactive?: boolean;
  /** SPSS "< .001" ipucunu göster (yalnızca ilk tabloda). */
  pTip?: boolean;
}

function EditedMark() { return <span className="tbl-mark" role="img" aria-label="elle düzenlendi">✎</span>; }

/** Çıktı tablosu (SPSS ya da APA stili). Ekranda ve statik HTML dışa aktarmada aynı bileşen. */
export function ApaTable({ model, style = 'spss', captionId, interactive = false, pTip = false, editor }: Props) {
  const [ed, setEd] = useState<EditTarget | null>(null);
  const canEditCells = !!editor && !model.pivoted;
  const same = (a: EditTarget | null, b: EditTarget) => !!a && JSON.stringify(a) === JSON.stringify(b);
  const finishEdit = (t: EditTarget, text: string | null) => { setEd(null); if (text !== null) editor?.onCommit(t, text); };
  const total = model.rows.length;
  const long = interactive && isLongTable(total);
  const [expanded, setExpanded] = useState(false);
  const visible = long ? visibleRowCount(total, expanded) : total;
  const frame = useRef<HTMLDivElement>(null);
  const scroller = useRef<HTMLDivElement>(null);
  const [flags, setFlags] = useState({ overflow: false, moreRight: false, scrolled: false, hintGone: false });

  useEffect(() => {
    if (!interactive) return;
    const sc = scroller.current, fr = frame.current;
    if (!sc || !fr) return;
    const measure = () => {
      const over = sc.scrollWidth > sc.clientWidth + 1;
      const left = sc.scrollLeft;
      setFlags((f) => {
        const next = { overflow: over, moreRight: over && left + sc.clientWidth < sc.scrollWidth - 1, scrolled: over && left > 0, hintGone: f.hintGone || left > 8 };
        return next.overflow === f.overflow && next.moreRight === f.moreRight && next.scrolled === f.scrolled && next.hintGone === f.hintGone ? f : next;
      });
      // Yapışkan stub sütunlarının genişliği (ikinci stub sütununun sol kaydırması ve gölge konumu için)
      const ths = sc.querySelectorAll<HTMLElement>('thead tr:last-child th');
      const w1 = model.stubCols > 0 ? ths[0]?.offsetWidth ?? 0 : 0;
      const w2 = model.stubCols > 1 ? ths[1]?.offsetWidth ?? 0 : 0;
      fr.style.setProperty('--stub1-w', `${w1}px`);
      fr.style.setProperty('--stub-w', `${w1 + w2}px`);
    };
    measure();
    sc.addEventListener('scroll', measure, { passive: true });
    let ro: ResizeObserver | undefined;
    if (typeof ResizeObserver !== 'undefined') { ro = new ResizeObserver(measure); ro.observe(sc); const t = sc.querySelector('table'); if (t) ro.observe(t); }
    return () => { sc.removeEventListener('scroll', measure); ro?.disconnect(); };
  }, [interactive, model, expanded]);

  const stubCls = (ci: number) => (ci < model.stubCols ? `stub stub-${ci + 1}` : '');
  const grpCls = (gi: number) => (gi === 0 && model.stubCols > 0 ? 'stub-1' : gi === 1 && model.stubCols > 1 && model.headerGroups?.[0].span === 1 ? 'stub-2' : '');

  return (
    <div className={`tbl-wrap tbl-${style}`} data-style={style} data-editing={editor ? "true" : undefined} data-total-rows={total} data-expanded={expanded ? 'true' : 'false'}>
      <div className="tbl-box">
        <div id={captionId} className="tbl-cap" onDoubleClick={editor ? () => setEd({ kind: 'title' }) : undefined} title={editor ? 'Başlığı düzenlemek için çift tıklayın' : undefined}>
          {editor && same(ed, { kind: 'title' }) ? <InlineInput value={model.title} label="Tablo başlığı" onDone={(t) => finishEdit({ kind: 'title' }, t)} /> : style === 'apa' ? (
            <>
              {model.number !== undefined && <div style={{ fontWeight: 'bold' }}>Tablo {model.number}</div>}
              <div style={{ fontStyle: 'italic' }}>{model.title}{model.titleEdited && interactive && <EditedMark />}</div>
            </>
          ) : <div>{model.title}{model.titleEdited && interactive && <EditedMark />}</div>}
        </div>
        {interactive && flags.overflow && !flags.hintGone && <div className="tbl-hint" role="note">yana kaydırın →</div>}
        <div ref={frame} className="tbl-frame" data-more-right={flags.moreRight} data-scrolled={flags.scrolled}>
          <div ref={scroller} className="tbl-scroll" tabIndex={interactive && flags.overflow ? 0 : undefined} role={interactive && flags.overflow ? 'region' : undefined} aria-label={interactive && flags.overflow ? `${model.title} (yatay kaydırılabilir tablo)` : undefined}>
            <table className="apa-table" data-total-rows={total}>
              <thead>
                {([[model.headerGroups2, 2], [model.headerGroups, 1]] as const).map(([groups, level]) => groups && (
                  <tr key={level}>{groups.map((g, i) => {
                    const t: EditTarget = { kind: 'group', level, i };
                    const editable = canEditCells && !(model.hasGroupCol && i === 0 && !g.label);
                    return (
                      <th key={i} colSpan={g.span} scope="colgroup" className={`grp ${g.label ? 'has-label' : ''} ${grpCls(i)}`} onDoubleClick={editable ? () => setEd(t) : undefined}>
                        {editable && same(ed, t) ? <InlineInput value={g.label} label="Üst başlık" onDone={(x) => finishEdit(t, x)} /> : g.label}
                      </th>
                    );
                  })}</tr>
                ))}
                <tr>
                  {model.headers.map((h, i) => {
                    const t: EditTarget = { kind: 'header', c: i };
                    const selected = editor?.sel?.kind === 'col' && editor.sel.c === i;
                    return (
                      <th key={i} scope="col" className={`${h.align === 'left' ? 'txt' : 'num'} ${stubCls(i)} ${selected ? 'tbl-sel' : ''}`} style={{ fontStyle: h.italic && style === 'apa' ? 'italic' : 'normal' }}
                        onClick={canEditCells ? () => editor!.onSelect({ kind: 'col', c: i }) : undefined} onDoubleClick={canEditCells && !(model.hasGroupCol && i === 0) ? () => setEd(t) : undefined}>
                        {canEditCells && same(ed, t) ? <InlineInput value={h.label} label="Sütun başlığı" onDone={(x) => finishEdit(t, x)} /> : h.label}{h.edited && interactive && <EditedMark />}
                      </th>
                    );
                  })}
                </tr>
              </thead>
              <tbody>
                {model.rows.map((r, ri) => (
                  <tr key={ri} className={long && ri >= LONG_TABLE_PREVIEW ? 'row-extra' : undefined}>
                    {r.cells.map((c, ci) => {
                      if (c.skip) return null;
                      const t: EditTarget = { kind: 'cell', r: ri, c: ci };
                      const sl = editor?.sel;
                      const selected = !!sl && ((sl.kind === 'cell' && sl.r === ri && sl.c === ci) || (sl.kind === 'row' && sl.r === ri) || (sl.kind === 'col' && sl.c === ci));
                      return (
                        <td key={ci} rowSpan={c.rowSpan} data-edited={c.edited ? 'true' : undefined}
                          title={c.edited && interactive ? 'Elle düzenlendi: gösterilen metin R\'ın özgün değerinden farklı olabilir' : undefined}
                          className={`${c.align === 'left' ? 'txt' : 'num'} ${c.rowSpan ? 'grpcell' : ''} ${stubCls(ci)} ${ri + (c.rowSpan ?? 1) >= visible ? 'edge-b' : ''} ${selected ? 'tbl-sel' : ''}`}
                          style={{ fontWeight: c.bold ? 'bold' : undefined, paddingLeft: c.indent ? `${0.6 + c.indent * 1.1}rem` : undefined }}
                          onClick={canEditCells ? () => editor!.onSelect(ci === 0 && model.hasGroupCol ? { kind: 'row', r: ri } : { kind: 'cell', r: ri, c: ci }) : undefined}
                          onDoubleClick={canEditCells ? () => setEd(t) : undefined}>
                          {canEditCells && same(ed, t) ? <InlineInput value={c.text} label="Hücre metni" className={c.align === 'right' ? 'text-right' : ''} onDone={(x) => finishEdit(t, x)} /> : <>{c.text}{c.sup && <sup>{c.sup}</sup>}{c.edited && interactive && <EditedMark />}</>}
                        </td>
                      );
                    })}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
        {long && (
          <div className="tbl-more">
            <button type="button" className="text-accent underline" aria-expanded={expanded} onClick={() => setExpanded(!expanded)}>
              {expanded ? 'Daralt' : `Tümünü göster (${total} satır)`}
            </button>
            {!expanded && <span className="text-muted"> · ilk {LONG_TABLE_PREVIEW} satır gösteriliyor</span>}
          </div>
        )}
        {(model.footnotes.length > 0 || model.note || pTip) && (
          <div className="tbl-notes">
            {model.footnotes.map((f, i) => <div key={i}>{f}</div>)}
            {model.note && (() => {
              const { lead, rest } = splitNote(model.note);
              return style === 'apa' ? <div>{lead && <i>{lead}</i>}{rest}</div> : <div>{(lead ? rest.trimStart() : rest)}</div>;
            })()}
            {pTip && style === 'spss' && <div className="tbl-tip">Not: “&lt; .001”, SPSS çıktısında “.000” olarak görünür.</div>}
          </div>
        )}
      </div>
    </div>
  );
}
