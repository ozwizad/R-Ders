// Veri Görünümü: Bul/Değiştir paneli (kalıcı, modal değil) ve Gözleme Git / Değişkene Git pencereleri.
import { useEffect, useRef, useState } from 'react';
import { Button } from '../components/Button';
import { Modal } from '../components/Modal';
import { findMatches, stepMatch, type FindOptions } from '../data/grid';
import { closeDialog } from '../state/actions';
import { goToCell, gotoCase, gotoVariable, replaceEverywhere, replaceOne } from '../state/gridActions';
import { useStore } from '../state/store';

const field = 'rounded border border-line bg-panel px-2 py-1 text-sm';

export function FindBar() {
  const d = useStore((s) => s.dialog);
  const ds = useStore((s) => s.dataset)!;
  const sel = useStore((s) => s.sel);
  const [q, setQ] = useState('');
  const [rep, setRep] = useState('');
  const [matchCase, setMatchCase] = useState(false);
  const [whole, setWhole] = useState(false);
  const [scope, setScope] = useState<'var' | 'all'>('all');
  const [msg, setMsg] = useState('');
  const input = useRef<HTMLInputElement>(null);
  const showReplace = d?.kind === 'find' && d.replace;
  useEffect(() => { input.current?.focus(); input.current?.select(); }, [d]);
  const cur = sel?.kind === 'cell' ? { row: sel.row, col: sel.col } : sel?.kind === 'col' ? { row: -1, col: sel.col } : null;
  const opts = (): FindOptions => ({ query: q, matchCase, wholeCell: whole, scope: scope === 'var' && cur ? 'var' : 'all', col: cur?.col });
  const go = (dir: 1 | -1) => {
    if (!q) { setMsg('Aranacak metni yazın.'); return; }
    const m = findMatches(ds, opts());
    if (!m.length) { setMsg('Eşleşme yok.'); return; }
    const i = stepMatch(m, cur, dir);
    goToCell(m[i].row, m[i].col);
    setMsg(`${(i + 1).toLocaleString('tr-TR')} / ${m.length.toLocaleString('tr-TR')} eşleşme`);
  };
  const replaceCurrent = () => {
    if (!q) { setMsg('Aranacak metni yazın.'); return; }
    if (sel?.kind === 'cell') {
      // etkin hücre eşleşiyorsa onu değiştir, sonra sonrakine geç
      const at = { row: sel.row, col: sel.col };
      const m = findMatches(ds, { ...opts(), scope: 'all' }).some((x) => x.row === at.row && x.col === at.col);
      if (m && replaceOne(at.row, at.col, { ...opts(), scope: 'all' }, rep)) { go(1); return; }
    }
    go(1);
  };
  const all = () => { if (!q) { setMsg('Aranacak metni yazın.'); return; } const n = replaceEverywhere(opts(), rep); setMsg(n ? `${n.toLocaleString('tr-TR')} hücre değiştirildi.` : 'Eşleşme yok.'); };
  return (
    <div role="search" aria-label="Bul ve değiştir" data-testid="findbar"
      className="absolute right-2 top-2 z-10 flex w-[min(26rem,calc(100%-1rem))] flex-col gap-2 rounded-md border border-line bg-panel p-2.5 text-sm shadow-sm"
      onKeyDown={(e) => { if (e.key === 'Escape') { e.preventDefault(); closeDialog(); } }}>
      <div className="flex items-center gap-1.5">
        <input ref={input} data-testid="find-input" aria-label="Bul" placeholder="Bul…" value={q} onChange={(e) => { setQ(e.target.value); setMsg(''); }} className={`${field} min-w-0 flex-1`}
          onKeyDown={(e) => { if (e.key === 'Enter') { e.preventDefault(); go(e.shiftKey ? -1 : 1); } }} />
        <Button aria-label="Önceki eşleşme" data-testid="find-prev" onClick={() => go(-1)}>Önceki</Button>
        <Button aria-label="Sonraki eşleşme" data-testid="find-next" onClick={() => go(1)}>Sonraki</Button>
        <button aria-label="Kapat" className="grid h-7 w-7 place-items-center rounded text-muted hover:bg-panel2" onClick={closeDialog}>✕</button>
      </div>
      {showReplace && (
        <div className="flex items-center gap-1.5">
          <input data-testid="replace-input" aria-label="Değiştir" placeholder="Şununla değiştir…" value={rep} onChange={(e) => setRep(e.target.value)} className={`${field} min-w-0 flex-1`}
            onKeyDown={(e) => { if (e.key === 'Enter') { e.preventDefault(); replaceCurrent(); } }} />
          <Button data-testid="replace-one" onClick={replaceCurrent}>Değiştir</Button>
          <Button data-testid="replace-all" onClick={all}>Tümünü değiştir</Button>
        </div>
      )}
      <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-xs">
        <label className="flex items-center gap-1"><input type="checkbox" className="accent-[var(--accent)]" checked={matchCase} onChange={(e) => setMatchCase(e.target.checked)} />Büyük/küçük harf</label>
        <label className="flex items-center gap-1"><input type="checkbox" className="accent-[var(--accent)]" checked={whole} onChange={(e) => setWhole(e.target.checked)} />Tam eşleşme</label>
        <label className="flex items-center gap-1">Kapsam
          <select aria-label="Kapsam" value={scope} onChange={(e) => setScope(e.target.value as 'var' | 'all')} className={`${field} !py-0.5 text-xs`}>
            <option value="all">Tüm değişkenler</option>
            <option value="var" disabled={!cur}>Seçili değişken{cur ? `: ${ds.variables[cur.col]?.name ?? ''}` : ''}</option>
          </select></label>
        <span className="ml-auto text-muted" role="status" data-testid="find-status">{msg}</span>
      </div>
    </div>
  );
}

function GotoModal({ title, label, hint, onGo }: { title: string; label: string; hint: string; onGo: (v: string) => string | null }) {
  const [v, setV] = useState('');
  const [err, setErr] = useState<string | null>(null);
  const go = () => { const e = onGo(v); if (e) setErr(e); else closeDialog(); };
  return (
    <Modal open onClose={closeDialog} title={title} width={420}
      footer={<><Button onClick={closeDialog}>İptal</Button><Button variant="primary" onClick={go}>Git</Button></>}>
      <label className="flex flex-col gap-1 text-sm">{label}
        <input autoFocus data-testid="goto-input" value={v} onChange={(e) => { setV(e.target.value); setErr(null); }} className={`${field} ${err ? 'border-danger' : ''}`} aria-invalid={!!err}
          onKeyDown={(e) => { if (e.key === 'Enter') { e.preventDefault(); go(); } }} />
        <span className="text-xs text-muted">{hint}</span>
        {err && <span role="alert" className="text-xs text-danger">{err}</span>}
      </label>
    </Modal>
  );
}
export function GotoCaseDialog() { return <GotoModal title="Gözleme Git" label="Gözlem (satır) numarası" hint="1 tabanlı satır numarası; örn. 25." onGo={gotoCase} />; }
export function GotoVarDialog() { return <GotoModal title="Değişkene Git" label="Değişken adı ya da etiketi" hint="Adın ilk harfleri yeterlidir; büyük/küçük harf önemsizdir." onGo={gotoVariable} />; }
