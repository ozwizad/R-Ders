// Üst çubuktaki "Analiz ara" kutusu (Ctrl+K): analizi menüde aramak yerine adını yazarak açar.
import { useEffect, useId, useMemo, useRef, useState } from 'react';
import { buildEntries, searchAnalyses, type SearchEntry } from '../lib/search';
import { catalog, openDialog, toast } from '../state/actions';
import { getState } from '../state/store';
import { IconSearch } from './Icons';

const QUICK = ['descriptives', 'ttest_ind', 'glm_univariate', 'correlation', 'linreg', 'crosstabs'];

export function AnalysisSearch() {
  const entries = useMemo(() => buildEntries(catalog), []);
  const [q, setQ] = useState('');
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);
  const input = useRef<HTMLInputElement>(null);
  const box = useRef<HTMLDivElement>(null);
  const lid = useId();
  const results: SearchEntry[] = useMemo(() => {
    if (q.trim()) return searchAnalyses(entries, q, 8);
    return QUICK.map((id) => entries.find((e) => e.id === id)).filter((e): e is SearchEntry => !!e);
  }, [q, entries]);
  const total = results.length + 1; // son satır: sihirbaz

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); input.current?.focus(); input.current?.select(); setOpen(true); }
    };
    const onDown = (e: MouseEvent) => { if (box.current && !box.current.contains(e.target as Node)) setOpen(false); };
    window.addEventListener('keydown', onKey); window.addEventListener('mousedown', onDown);
    return () => { window.removeEventListener('keydown', onKey); window.removeEventListener('mousedown', onDown); };
  }, []);
  useEffect(() => setActive(0), [q]);

  const pick = (i: number) => {
    setOpen(false); setQ(''); input.current?.blur();
    if (i >= results.length) { openDialog({ kind: 'wizard' }); return; }
    if (!getState().dataset) { toast('Önce bir veri dosyası açın ya da örnek veriyi yükleyin.', 'info'); return; }
    openDialog({ kind: 'analysis', id: results[i].id });
  };
  const onKey = (e: React.KeyboardEvent) => {
    if (e.key === 'ArrowDown') { e.preventDefault(); setOpen(true); setActive((a) => (a + 1) % total); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setActive((a) => (a - 1 + total) % total); }
    else if (e.key === 'Enter' && open) { e.preventDefault(); pick(active); }
    else if (e.key === 'Escape') { if (open) { e.preventDefault(); e.stopPropagation(); setOpen(false); } else { setQ(''); input.current?.blur(); } }
  };

  return (
    <div ref={box} className="analysis-search relative min-w-0 flex-1" style={{ maxWidth: '34rem' }}>
      <label className="flex items-center gap-2 rounded-lg bg-chromesoft px-3 py-1.5 text-chromefg focus-within:ring-2 focus-within:ring-chromefg">
        <span className="text-chromemuted"><IconSearch /></span>
        <input ref={input} type="search" role="combobox" aria-label="Analiz ara" aria-expanded={open} aria-controls={lid} aria-autocomplete="list"
          aria-activedescendant={open ? `${lid}-${active}` : undefined} autoComplete="off" maxLength={80} value={q}
          placeholder="Analiz ara: t testi, ANOVA, Wilcoxon…" onChange={(e) => { setQ(e.target.value); setOpen(true); }} onFocus={() => setOpen(true)} onKeyDown={onKey}
          className="min-w-0 flex-1 border-0 bg-transparent text-sm text-chromefg outline-none placeholder:text-chromemuted [&::-webkit-search-cancel-button]:hidden" />
        <kbd className="hidden rounded border border-chromemuted/50 px-1.5 text-[0.6875rem] text-chromemuted sm:inline">Ctrl K</kbd>
      </label>
      {open && (
        <ul id={lid} role="listbox" aria-label="Analiz önerileri" className="fade-in absolute left-0 right-0 top-full z-50 mt-1 max-h-[70vh] overflow-auto rounded-lg border border-line bg-panel p-1 text-fg shadow-md">
          {!q.trim() && <li role="presentation" className="px-3 pb-1 pt-1.5 text-xs text-muted">Sık kullanılanlar</li>}
          {q.trim() && results.length === 0 && <li role="presentation" className="px-3 py-2 text-sm text-muted">Eşleşen analiz yok. Aşağıdaki sihirbaz doğru testi bulmanıza yardım eder.</li>}
          {results.map((r, i) => (
            <li key={r.id} id={`${lid}-${i}`} role="option" aria-selected={active === i} onMouseEnter={() => setActive(i)} onMouseDown={(e) => { e.preventDefault(); pick(i); }}
              className={`flex cursor-pointer items-baseline gap-3 rounded-md px-3 py-2 ${active === i ? 'bg-accentsoft text-accent' : ''}`}>
              <span className="min-w-0 flex-1 truncate text-sm font-medium">{r.title}</span>
              <span className="shrink-0 text-xs text-muted">{r.menu}</span>
            </li>
          ))}
          <li id={`${lid}-${results.length}`} role="option" aria-selected={active === results.length} onMouseEnter={() => setActive(results.length)} onMouseDown={(e) => { e.preventDefault(); pick(results.length); }}
            className={`mt-1 cursor-pointer rounded-md border-t border-line px-3 py-2 text-sm ${active === results.length ? 'bg-accentsoft text-accent' : ''}`}>
            Hangi testi seçmeliyim? <span className="text-xs text-muted">sihirbaz</span>
          </li>
        </ul>
      )}
    </div>
  );
}
