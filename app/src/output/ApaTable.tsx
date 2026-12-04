
import { splitNote, type TableModel } from '../lib/apa';

/** APA 7 tablosu. Ekranda ve statik HTML dışa aktarmada aynı bileşen. */
export function ApaTable({ model, captionId }: { model: TableModel; captionId?: string }) {
  return (
    <div className="apa-wrap" style={{ overflowX: 'auto' }}>
      <div id={captionId}>
        {model.number !== undefined && <div style={{ fontWeight: 'bold' }}>Tablo {model.number}</div>}
        <div style={{ fontStyle: 'italic', marginBottom: '0.5rem' }}>{model.title}</div>
      </div>
      <table className="apa-table">
        <thead>
          {model.headerGroups && (
            <tr>{model.headerGroups.map((g, i) => <th key={i} colSpan={g.span} scope="colgroup" className={`grp ${g.label ? 'has-label' : ''}`}>{g.label}</th>)}</tr>
          )}
          <tr>
            {model.headers.map((h, i) => <th key={i} scope="col" className={h.align === 'left' ? 'txt' : 'num'} style={{ fontStyle: h.italic ? 'italic' : 'normal' }}>{h.label}</th>)}
          </tr>
        </thead>
        <tbody>
          {model.rows.map((r, ri) => (
            <tr key={ri}>
              {r.cells.map((c, ci) => c.skip ? null : (
                <td key={ci} rowSpan={c.rowSpan} className={`${c.align === 'left' ? 'txt' : 'num'} ${c.rowSpan ? 'grpcell' : ''}`}
                  style={{ fontWeight: c.bold ? 'bold' : undefined, paddingLeft: c.indent ? `${0.6 + c.indent * 1.1}rem` : undefined }}>
                  {c.text}{c.sup && <sup>{c.sup}</sup>}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
      {(model.footnotes.length > 0 || model.note) && (
        <div style={{ fontSize: '0.875rem', marginTop: '0.25rem' }}>
          {model.footnotes.map((f, i) => <div key={i}>{f}</div>)}
          {model.note && (() => { const { lead, rest } = splitNote(model.note); return <div>{lead && <i>{lead}</i>}{rest}</div>; })()}
        </div>
      )}
    </div>
  );
}
