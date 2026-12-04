import { useMemo, useState, type ReactNode } from 'react';
import type { AnalysisOptions, CatalogSlot } from '../engine/types';
import { Button } from '../components/Button';
import { IconArrowLeft, IconArrowRight, IconWarn } from '../components/Icons';
import { Modal } from '../components/Modal';
import { FILTER_VAR } from '../lib/ext';
import { measureWarning } from '../lib/measure';
import { catalog, closeDialog, pasteCode, previewCode, runAnalysis, saveMemory, toast } from '../state/actions';
import { useStore } from '../state/store';
import { OptionField, VarChip, defaults, focusSibling, slotHint, validate } from './AnalysisDialog';

/**
 * Grafik Oluşturucu (SPSS Chart Builder'ın öğretime yetecek alt kümesi).
 * Yeni R kodu yoktur: seçilen grafik türü, mevcut graph_* analizinin yuvalarına eşlenir.
 */
type Field = 'x' | 'y' | 'c';
const FIELDS: Field[] = ['x', 'y', 'c'];
interface FieldSpec { slot: string; label: string; required?: boolean }
interface Kind { id: string; label: string; target: string; fields: Partial<Record<Field, FieldSpec>>; glyph: ReactNode }

const G = (children: ReactNode) => (
  <svg width="44" height="30" viewBox="0 0 44 30" aria-hidden="true" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round">{children}</svg>
);
export const KINDS: Kind[] = [
  { id: 'bar', label: 'Çubuk', target: 'graph_bar', glyph: G(<><path d="M4 27h36" /><rect x="7" y="14" width="6" height="13" /><rect x="17" y="6" width="6" height="21" /><rect x="27" y="18" width="6" height="9" /></>),
    fields: { x: { slot: 'x', label: 'X Ekseni (kategori)', required: true }, y: { slot: 'y', label: 'Y Ekseni (değer; boşsa frekans)' }, c: { slot: 'cluster', label: 'Renk (küme)' } } },
  { id: 'line', label: 'Çizgi', target: 'graph_line', glyph: G(<><path d="M4 27h36" /><path d="M6 20l9-8 8 5 13-11" /><circle cx="15" cy="12" r="1.6" /><circle cx="23" cy="17" r="1.6" /></>),
    fields: { x: { slot: 'x', label: 'X Ekseni (kategori)', required: true }, y: { slot: 'y', label: 'Y Ekseni (değer)', required: true }, c: { slot: 'group', label: 'Renk (ayrı çizgiler)' } } },
  { id: 'pie', label: 'Pasta', target: 'graph_pie', glyph: G(<><circle cx="22" cy="15" r="11" /><path d="M22 15V4M22 15l9 6.5" /></>),
    fields: { x: { slot: 'var', label: 'Dilimler (kategori)', required: true } } },
  { id: 'hist', label: 'Histogram', target: 'graph_histogram', glyph: G(<><path d="M4 27h36" /><rect x="6" y="19" width="6" height="8" /><rect x="12" y="10" width="6" height="17" /><rect x="18" y="4" width="6" height="23" /><rect x="24" y="12" width="6" height="15" /><rect x="30" y="21" width="6" height="6" /></>),
    fields: { x: { slot: 'var', label: 'X Ekseni (sayısal)', required: true }, c: { slot: 'panel', label: 'Panel (gruba göre ayrı)' } } },
  { id: 'box', label: 'Kutu', target: 'graph_box', glyph: G(<><path d="M4 27h36" /><rect x="13" y="10" width="18" height="10" /><path d="M13 15h18M22 4v6M22 20v7M18 4h8M18 27h8" /></>),
    fields: { y: { slot: 'vars', label: 'Y Ekseni (sayısal)', required: true }, x: { slot: 'group', label: 'X Ekseni (grup)' } } },
  { id: 'scatter', label: 'Saçılım', target: 'graph_scatter', glyph: G(<><path d="M4 27h36M4 27V3" /><circle cx="12" cy="21" r="1.7" /><circle cx="19" cy="15" r="1.7" /><circle cx="25" cy="17" r="1.7" /><circle cx="32" cy="8" r="1.7" /></>),
    fields: { x: { slot: 'x', label: 'X Ekseni (sayısal)', required: true }, y: { slot: 'y', label: 'Y Ekseni (sayısal)', required: true }, c: { slot: 'group', label: 'Renk (grup)' } } },
  { id: 'errorbar', label: 'Hata çubuğu', target: 'graph_errorbar', glyph: G(<><path d="M4 27h36" /><path d="M12 8v14M8 8h8M8 22h8M30 5v12M26 5h8M26 17h8" /><circle cx="12" cy="15" r="2" /><circle cx="30" cy="11" r="2" /></>),
    fields: { x: { slot: 'x', label: 'X Ekseni (kategori)', required: true }, y: { slot: 'y', label: 'Y Ekseni (değer)', required: true }, c: { slot: 'group', label: 'Renk (ayrı seriler)' } } },
  { id: 'qq', label: 'Q-Q', target: 'graph_qq', glyph: G(<><path d="M4 27h36M4 27V3" /><path d="M7 24 37 6" /><circle cx="11" cy="23" r="1.6" /><circle cx="18" cy="17" r="1.6" /><circle cx="25" cy="13" r="1.6" /><circle cx="33" cy="9" r="1.6" /></>),
    fields: { x: { slot: 'vars', label: 'Değişken (sayısal)', required: true } } },
];

type Assign = Record<Field, string[]>;
const EMPTY: Assign = { x: [], y: [], c: [] };

export function ChartBuilderDialog() {
  const ds = useStore((s) => s.dataset)!;
  const vars = useMemo(() => ds.variables.filter((v) => v.name !== FILTER_VAR), [ds.variables]);
  const byName = useMemo(() => new Map(vars.map((v) => [v.name, v])), [vars]);
  const [kindId, setKindId] = useState('bar');
  const [assign, setAssign] = useState<Assign>(EMPTY);
  const [optsBy, setOptsBy] = useState<Record<string, AnalysisOptions>>({});
  const [srcSel, setSrcSel] = useState<string[]>([]);
  const [fieldSel, setFieldSel] = useState<{ field: Field; name: string } | null>(null);
  const [search, setSearch] = useState('');

  const kind = KINDS.find((k) => k.id === kindId)!;
  const target = catalog.analyses[kind.target];
  const opts = optsBy[kind.id] ?? defaults(kind.target);
  const usedFields = FIELDS.filter((f) => kind.fields[f]);
  const slotOf = (f: Field): CatalogSlot | undefined => { const sp = kind.fields[f]; return sp ? target.slots.find((s) => s.id === sp.slot) : undefined; };

  // alan -> katalog yuvası
  const slots = useMemo(() => {
    const out: Record<string, string[]> = {};
    for (const s of target.slots) out[s.id] = [];
    for (const f of usedFields) { const sp = kind.fields[f]!; out[sp.slot] = assign[f].filter((n) => byName.has(n)); }
    return out;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [assign, kind, target, byName]);
  const merged: AnalysisOptions = useMemo(() => ({ ...opts, ...slots }), [opts, slots]);
  const code = useMemo(() => previewCode(kind.target, merged), [kind.target, merged]);
  const problems = useMemo(() => {
    const p: string[] = [];
    for (const f of usedFields) { const sp = kind.fields[f]!; if (sp.required && !assign[f].length) p.push(`"${sp.label}" alanına bir değişken sürükleyin.`); }
    return p.length ? p : validate(kind.target, slots, opts);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [assign, kind, slots, opts]);

  const used = new Set(FIELDS.flatMap((f) => assign[f]));
  const source = vars.filter((v) => !used.has(v.name) && (!search || `${v.name} ${v.label}`.toLowerCase().includes(search.toLowerCase())));

  const pickKind = (id: string) => {
    const k = KINDS.find((x) => x.id === id)!;
    setKindId(id); setSrcSel([]); setFieldSel(null);
    setAssign((cur) => ({ x: k.fields.x ? cur.x : [], y: k.fields.y ? cur.y : [], c: k.fields.c ? cur.c : [] }));
  };
  const addTo = (f: Field, names: string[]) => {
    const n = names.find((x) => byName.has(x)); if (!n) return;
    setAssign((cur) => {
      const next: Assign = { x: cur.x.filter((v) => v !== n), y: cur.y.filter((v) => v !== n), c: cur.c.filter((v) => v !== n) };
      next[f] = [n]; return next;
    });
    setSrcSel([]); setFieldSel(null);
  };
  const removeFrom = (f: Field) => { setAssign((cur) => ({ ...cur, [f]: [] })); setFieldSel(null); };
  const autoAdd = (names: string[]) => {
    const first = byName.get(names[0]);
    const empty = usedFields.filter((f) => !assign[f].length);
    const fits = (list: Field[]) => list.find((f) => { const s = slotOf(f); return !first || !s || !measureWarning(first, s); });
    const req = empty.filter((f) => kind.fields[f]!.required);
    const t = fits(req) ?? fits(empty) ?? req[0] ?? empty[0] ?? usedFields[0];
    if (t) addTo(t, names);
  };
  const dropOn = (f: Field | 'src') => (e: React.DragEvent) => {
    e.preventDefault();
    try {
      const d = JSON.parse(e.dataTransfer.getData('application/x-rders-var')) as { names: string[]; from: string };
      if (f === 'src') { if (d.from !== 'src') removeFrom(d.from as Field); } else addTo(f, d.names);
    } catch { /* geçersiz bırakma */ }
  };
  const dragStart = (names: string[], from: string) => (e: React.DragEvent) => {
    e.dataTransfer.setData('application/x-rders-var', JSON.stringify({ names, from }));
    e.dataTransfer.effectAllowed = 'move';
  };

  const run = () => { saveMemory(kind.target, { slots, opts }); closeDialog(); void runAnalysis(kind.target, merged); };
  const paste = () => { saveMemory(kind.target, { slots, opts }); pasteCode(code); closeDialog(); toast('Kod düzenleyiciye yapıştırıldı.', 'ok'); };
  const reset = () => { setAssign(EMPTY); setOptsBy((c) => ({ ...c, [kind.id]: defaults(kind.target) })); setSrcSel([]); setFieldSel(null); };

  return (
    <Modal open onClose={closeDialog} title="Grafik Oluşturucu" width={1080} tall
      footer={<>
        <span className="mr-auto text-sm text-warn" role="status">{problems[0]}</span>
        <Button variant="primary" disabled={problems.length > 0} onClick={run}>Tamam</Button>
        <Button disabled={problems.length > 0} onClick={paste}>Kodu Yapıştır</Button>
        <Button onClick={reset}>Sıfırla</Button>
        <Button onClick={closeDialog}>İptal</Button>
      </>}>
      <div className="flex h-full min-h-0 flex-col gap-3">
        <div role="radiogroup" aria-label="Grafik türü" className="grid grid-cols-4 gap-2 sm:grid-cols-8">
          {KINDS.map((k) => (
            <button key={k.id} type="button" role="radio" aria-checked={k.id === kindId} onClick={() => pickKind(k.id)} data-kind={k.id}
              className={`flex flex-col items-center gap-1 rounded-md border px-1 py-1.5 text-xs ${k.id === kindId ? 'border-accent bg-accentsoft text-accent' : 'border-line bg-panel text-fg hover:bg-panel2'}`}>
              {k.glyph}<span>{k.label}</span>
            </button>
          ))}
        </div>
        <p className="m-0 text-xs text-muted">{target.help} Değişkenleri alanlara sürükleyin; seçenekler seçilen türe göre değişir.</p>

        <div className="flex min-h-0 flex-1 flex-wrap gap-4 lg:flex-nowrap">
          <div className="flex min-h-[10rem] w-full flex-col gap-1.5 lg:w-[14.5rem] lg:shrink-0">
            <label htmlFor="cb-search" className="text-sm font-medium">Değişkenler</label>
            <input id="cb-search" type="search" placeholder="Ara…" value={search} onChange={(e) => setSearch(e.target.value)} className="rounded border border-line bg-panel px-2 py-1 text-sm" />
            <div role="listbox" aria-multiselectable aria-label="Değişken listesi" onDragOver={(e) => e.preventDefault()} onDrop={dropOn('src')}
              className="min-h-0 flex-1 overflow-auto rounded-md border border-line bg-panel p-1">
              {source.map((v) => (
                <VarChip key={v.name} v={v} selected={srcSel.includes(v.name)} draggable onDragStart={dragStart([v.name], 'src')}
                  onClick={() => { setSrcSel([v.name]); setFieldSel(null); }} onDouble={() => autoAdd([v.name])}
                  onKey={(e) => {
                    if (e.key === 'ArrowDown') { e.preventDefault(); focusSibling(e, 1); } else if (e.key === 'ArrowUp') { e.preventDefault(); focusSibling(e, -1); }
                    else if (e.key === ' ') { e.preventDefault(); setSrcSel([v.name]); }
                    else if (e.key === 'Enter' || e.key === 'ArrowRight') { e.preventDefault(); autoAdd(srcSel.length ? srcSel : [v.name]); }
                  }} />
              ))}
              {!source.length && <p className="p-2 text-sm text-muted">{search ? 'Eşleşen değişken yok.' : 'Tüm değişkenler kullanıldı.'}</p>}
            </div>
            <p className="text-xs text-muted">Çift tıkla, sürükle ya da → düğmesini kullan.</p>
          </div>

          <div className="flex min-w-0 flex-1 flex-col gap-3 lg:max-w-[20rem]">
            {usedFields.map((f) => {
              const sp = kind.fields[f]!; const s = slotOf(f); const list = assign[f];
              const selHere = fieldSel?.field === f ? [fieldSel.name] : [];
              const canAdd = srcSel.length > 0;
              const arrowLabel = canAdd ? `Seçilenleri "${sp.label}" kutusuna taşı` : selHere.length ? `Seçilenleri "${sp.label}" kutusundan çıkar` : `"${sp.label}" için önce bir değişken seçin`;
              const warn = list[0] && s && byName.get(list[0]) ? measureWarning(byName.get(list[0])!, s) : null;
              return (
                <div key={f} className="flex items-start gap-2">
                  <button type="button" aria-label={arrowLabel} title={arrowLabel} disabled={!canAdd && !selHere.length}
                    onClick={() => (canAdd ? addTo(f, srcSel) : removeFrom(f))}
                    className="mt-6 grid h-8 w-8 shrink-0 place-items-center rounded border border-line bg-panel text-accent hover:bg-panel2 disabled:text-muted disabled:opacity-60">
                    {!canAdd && selHere.length ? <IconArrowLeft /> : <IconArrowRight />}
                  </button>
                  <div className="flex min-w-0 flex-1 flex-col gap-1">
                    <span className="text-sm font-medium" id={`cb-${f}`}>{sp.label}</span>
                    {s && <span className="text-xs text-muted">{slotHint(s)}</span>}
                    <div role="listbox" aria-labelledby={`cb-${f}`} onDragOver={(e) => e.preventDefault()} onDrop={dropOn(f)}
                      className={`min-h-[3rem] rounded-md border bg-panel p-1 ${sp.required && !list.length ? 'border-warn' : 'border-line'}`}>
                      {list.map((n) => byName.get(n) && (
                        <VarChip key={n} v={byName.get(n)!} slot={s} selected={selHere.includes(n)} draggable onDragStart={dragStart([n], f)}
                          onClick={() => { setSrcSel([]); setFieldSel({ field: f, name: n }); }} onDouble={() => removeFrom(f)}
                          onKey={(e) => { if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); removeFrom(f); } else if (e.key === 'ArrowDown') { e.preventDefault(); focusSibling(e, 1); } else if (e.key === 'ArrowUp') { e.preventDefault(); focusSibling(e, -1); } }} />
                      ))}
                      {!list.length && <p className="px-2 py-1.5 text-xs text-muted">Değişkeni buraya sürükleyin</p>}
                    </div>
                    {warn && <p className="flex items-start gap-1 text-xs text-warn"><IconWarn /><span>{warn}</span></p>}
                  </div>
                </div>
              );
            })}
          </div>

          <div className="flex min-h-0 w-full min-w-0 flex-1 flex-col gap-3">
            {target.options.length > 0 && (
              <div className="min-h-0 flex-1 overflow-auto rounded-md border border-line">
                <div className="border-b border-line bg-panel2 px-3 py-1 text-xs font-medium text-muted">Seçenekler: {target.title}</div>
                <div className="flex flex-col gap-2 px-3 py-2.5">
                  {target.options.map((o) => <OptionField key={`${kind.id}-${o.id}`} o={o} value={opts[o.id]} onChange={(v) => setOptsBy((c) => ({ ...c, [kind.id]: { ...(c[kind.id] ?? defaults(kind.target)), [o.id]: v } }))} />)}
                </div>
              </div>
            )}
            <div className="flex min-h-[8rem] flex-col rounded-md border border-line" style={{ flex: '0 0 40%' }}>
              <div className="border-b border-line bg-panel2 px-3 py-1 text-xs font-medium text-muted">Üretilecek R kodu (canlı önizleme)</div>
              <pre className="m-0 flex-1 overflow-auto whitespace-pre px-3 py-2 font-mono text-[0.75rem] leading-relaxed" aria-label="R kodu önizlemesi">{code}</pre>
            </div>
          </div>
        </div>
      </div>
    </Modal>
  );
}
