import { useEffect, useRef, useState } from 'react';
import { isLongTable, LONG_TABLE_PREVIEW, splitNote, visibleRowCount, type OutputStyle, type TableModel } from '../lib/apa';

interface Props {
  model: TableModel;
  /** 'spss' (varsayılan) ya da 'apa'. */
  style?: OutputStyle;
  captionId?: string;
  /** Ekran: kaydırma ipucu/gölgesi ve uzun tabloda "Tümünü göster". Statik HTML dışa aktarmada kapalı (tam tablo). */
  interactive?: boolean;
  /** SPSS "< .001" ipucunu göster (yalnızca ilk tabloda). */
  pTip?: boolean;
}

/** Çıktı tablosu (SPSS ya da APA stili). Ekranda ve statik HTML dışa aktarmada aynı bileşen. */
export function ApaTable({ model, style = 'spss', captionId, interactive = false, pTip = false }: Props) {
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
    <div className={`tbl-wrap tbl-${style}`} data-style={style} data-total-rows={total} data-expanded={expanded ? 'true' : 'false'}>
      <div className="tbl-box">
        <div id={captionId} className="tbl-cap">
          {style === 'apa' ? (
            <>
              {model.number !== undefined && <div style={{ fontWeight: 'bold' }}>Tablo {model.number}</div>}
              <div style={{ fontStyle: 'italic' }}>{model.title}</div>
            </>
          ) : <div>{model.title}</div>}
        </div>
        {interactive && flags.overflow && !flags.hintGone && <div className="tbl-hint" role="note">yana kaydırın →</div>}
        <div ref={frame} className="tbl-frame" data-more-right={flags.moreRight} data-scrolled={flags.scrolled}>
          <div ref={scroller} className="tbl-scroll" tabIndex={interactive && flags.overflow ? 0 : undefined} role={interactive && flags.overflow ? 'region' : undefined} aria-label={interactive && flags.overflow ? `${model.title} (yatay kaydırılabilir tablo)` : undefined}>
            <table className="apa-table" data-total-rows={total}>
              <thead>
                {model.headerGroups && (
                  <tr>{model.headerGroups.map((g, i) => <th key={i} colSpan={g.span} scope="colgroup" className={`grp ${g.label ? 'has-label' : ''} ${grpCls(i)}`}>{g.label}</th>)}</tr>
                )}
                <tr>
                  {model.headers.map((h, i) => <th key={i} scope="col" className={`${h.align === 'left' ? 'txt' : 'num'} ${stubCls(i)}`} style={{ fontStyle: h.italic && style === 'apa' ? 'italic' : 'normal' }}>{h.label}</th>)}
                </tr>
              </thead>
              <tbody>
                {model.rows.map((r, ri) => (
                  <tr key={ri} className={long && ri >= LONG_TABLE_PREVIEW ? 'row-extra' : undefined}>
                    {r.cells.map((c, ci) => c.skip ? null : (
                      <td key={ci} rowSpan={c.rowSpan}
                        className={`${c.align === 'left' ? 'txt' : 'num'} ${c.rowSpan ? 'grpcell' : ''} ${stubCls(ci)} ${ri + (c.rowSpan ?? 1) >= visible ? 'edge-b' : ''}`}
                        style={{ fontWeight: c.bold ? 'bold' : undefined, paddingLeft: c.indent ? `${0.6 + c.indent * 1.1}rem` : undefined }}>
                        {c.text}{c.sup && <sup>{c.sup}</sup>}
                      </td>
                    ))}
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
