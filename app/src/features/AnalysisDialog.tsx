import { useEffect, useMemo, useRef, useState } from 'react';
import type { AnalysisOptions, CatalogOption, CatalogSlot, Variable } from '../engine/types';
import * as Accordion from '@radix-ui/react-accordion';
import { Button } from '../components/Button';
import { IconArrowLeft, IconArrowRight, IconChevron, IconWarn, MeasureIcon } from '../components/Icons';
import { Modal } from '../components/Modal';
import { FILTER_VAR } from '../lib/ext';
import { MEASURE_LABEL, measureWarning, slotMeasures } from '../lib/measure';
import { catalog, closeDialog, openDialog, pasteCode, previewCode, runAnalysis, saveMemory, toast } from '../state/actions';
import { getState, useStore } from '../state/store';

type Slots = Record<string, string[]>;

export function defaults(id: string): AnalysisOptions {
  const o: AnalysisOptions = {};
  for (const op of catalog.analyses[id].options) o[op.id] = op.default as AnalysisOptions[string];
  return o;
}

export function slotHint(s: CatalogSlot): string {
  const m = slotMeasures(s);
  const mm = m === 'any' ? 'her tür' : m.map((x) => MEASURE_LABEL[x]).join(' / ');
  const cnt = s.max === 1 ? (s.min === 0 ? 'isteğe bağlı, 1' : '1 değişken') : `${s.min === 0 ? 'isteğe bağlı' : `en az ${s.min}`}, en çok ${s.max}`;
  return `${mm} · ${cnt}`;
}

export function validate(id: string, slots: Slots, opts: AnalysisOptions): string[] {
  const a = catalog.analyses[id]; const out: string[] = [];
  for (const s of a.slots) {
    const n = (slots[s.id] ?? []).length;
    if (n < s.min) out.push(`"${s.label}" için en az ${s.min} değişken seçin.`);
    if (s.paired && n % 2 === 1) out.push(`"${s.label}" çiftlerden oluşur; bir değişken daha ekleyin.`);
  }
  for (const o of a.options) {
    if (o.type === 'number') {
      const v = Number(opts[o.id]);
      if (!Number.isFinite(v) || (o.min !== undefined && v < o.min) || (o.max !== undefined && v > o.max)) out.push(`"${o.label}" ${o.min ?? ''}–${o.max ?? ''} aralığında bir sayı olmalı.`);
    }
  }
  return out;
}

export function VarChip({ v, slot, selected, onClick, onDouble, onKey, draggable, onDragStart, label }: {
  v: Variable; slot?: CatalogSlot; selected: boolean; onClick: (e: React.MouseEvent) => void; onDouble: () => void; onKey: (e: React.KeyboardEvent) => void;
  draggable?: boolean; onDragStart?: (e: React.DragEvent) => void; label?: string;
}) {
  const warn = slot ? measureWarning(v, slot) : null;
  return (
    <div role="option" data-var={v.name} aria-selected={selected} tabIndex={0} draggable={draggable} onDragStart={onDragStart} onClick={onClick} onDoubleClick={onDouble} onKeyDown={onKey}
      title={warn ?? (v.label || v.name)}
      className={`flex cursor-pointer items-center gap-2 rounded px-2 py-1.5 text-sm ${selected ? 'bg-accent text-accentfg' : 'hover:bg-panel2'}`}>
      <span className={selected ? 'text-accentfg' : ''}><MeasureIcon measure={v.measure} type={v.type} title={false} /></span>
      <span className="min-w-0 flex-1 truncate">{label ?? v.name}{v.label && <span className={`ml-1.5 text-xs ${selected ? 'opacity-90' : 'text-muted'}`}>{v.label}</span>}</span>
      {warn && <span className={selected ? '' : 'text-warn'} role="img" aria-label="Ölçü uyarısı"><IconWarn /></span>}
    </div>
  );
}

export function focusSibling(e: React.KeyboardEvent, dir: 1 | -1) {
  const list = (e.currentTarget as HTMLElement).parentElement!;
  const items = Array.from(list.querySelectorAll<HTMLElement>('[role="option"]'));
  const i = items.indexOf(e.currentTarget as HTMLElement);
  items[Math.max(0, Math.min(items.length - 1, i + dir))]?.focus();
}

export function AnalysisDialog({ id, init, step }: { id: string; init?: AnalysisOptions; step?: number }) {
  const ds = useStore((s) => s.dataset)!;
  const a = catalog.analyses[id];
  const vars = useMemo(() => ds.variables.filter((v) => v.name !== FILTER_VAR), [ds.variables]);
  const byName = useMemo(() => new Map(vars.map((v) => [v.name, v])), [vars]);

  const [slots, setSlots] = useState<Slots>(() => {
    const mem = getState().memory[id];
    const out: Slots = {};
    for (const s of a.slots) {
      const src = init ? init[s.id] : mem?.slots?.[s.id];
      out[s.id] = (Array.isArray(src) ? src : []).filter((n) => byName.has(n)).slice(0, s.max);
    }
    return out;
  });
  const [opts, setOpts] = useState<AnalysisOptions>(() => {
    const o: AnalysisOptions = { ...defaults(id) };
    if (init) { for (const op of a.options) if (Object.hasOwn(init, op.id)) o[op.id] = init[op.id]; return o; }
    return { ...o, ...(getState().memory[id]?.opts ?? {}) };
  });
  const [srcSel, setSrcSel] = useState<string[]>([]);
  const [slotSel, setSlotSel] = useState<{ slot: string; names: string[] } | null>(null);
  const [search, setSearch] = useState('');
  const [compact, setCompact] = useState(step !== undefined);
  const [showHelp, setShowHelp] = useState(false);
  const lastClick = useRef<string | null>(null);

  const used = new Set(Object.values(slots).flat());
  const source = vars.filter((v) => !used.has(v.name) && (!search || `${v.name} ${v.label}`.toLowerCase().includes(search.toLowerCase())));
  const merged: AnalysisOptions = useMemo(() => ({ ...opts, ...slots }), [opts, slots]);
  const code = useMemo(() => previewCode(id, merged), [id, merged]);
  const problems = validate(id, slots, opts);

  useEffect(() => { setSrcSel((s) => s.filter((n) => !used.has(n))); /* eslint-disable-next-line */ }, [slots]);

  const addTo = (slotId: string, names: string[]) => {
    const s = a.slots.find((x) => x.id === slotId)!;
    setSlots((cur) => {
      let list = (cur[slotId] ?? []).slice();
      const add = names.filter((n) => byName.has(n));
      if (s.max === 1) list = add.slice(0, 1);
      else {
        for (const n of add) { if (list.length >= s.max) { toast(`"${s.label}" kutusuna en çok ${s.max} değişken konabilir.`, 'info'); break; } list.push(n); }
      }
      const next: Slots = {};
      for (const [k, arr] of Object.entries(cur)) next[k] = k === slotId ? list : arr.filter((n) => !add.includes(n));
      return next;
    });
    setSrcSel([]);
  };
  const removeFrom = (slotId: string, names: string[]) => { setSlots((cur) => ({ ...cur, [slotId]: cur[slotId].filter((n) => !names.includes(n)) })); setSlotSel(null); };
  const autoAdd = (names: string[]) => {
    const first = byName.get(names[0]);
    const room = a.slots.filter((s) => (slots[s.id] ?? []).length < s.max || s.max === 1);
    const under = room.filter((s) => (slots[s.id] ?? []).length < s.min);
    const fits = (list: CatalogSlot[]) => list.find((s) => !first || !measureWarning(first, s)) ?? list[0];
    const target = fits(under) ?? fits(room) ?? a.slots[0];
    addTo(target.id, names);
  };

  const dropOn = (slotId: string | 'src') => (e: React.DragEvent) => {
    e.preventDefault();
    try {
      const d = JSON.parse(e.dataTransfer.getData('application/x-rders-var')) as { names: string[]; from: string };
      if (slotId === 'src') { if (d.from !== 'src') removeFrom(d.from, d.names); }
      else addTo(slotId, d.names);
    } catch { /* geçersiz bırakma */ }
  };
  const dragStart = (names: string[], from: string) => (e: React.DragEvent) => {
    e.dataTransfer.setData('application/x-rders-var', JSON.stringify({ names, from }));
    e.dataTransfer.effectAllowed = 'move';
  };

  const run = () => { saveMemory(id, { slots, opts }); closeDialog(); void runAnalysis(id, merged, step); };
  const paste = () => { saveMemory(id, { slots, opts }); pasteCode(code); closeDialog(); toast('Kod düzenleyiciye yapıştırıldı.', 'ok'); };
  const reset = () => { setSlots(Object.fromEntries(a.slots.map((s) => [s.id, []]))); setOpts(defaults(id)); setSrcSel([]); setSlotSel(null); };

  const groups = useMemo(() => {
    const m = new Map<string, CatalogOption[]>();
    for (const o of a.options) { const g = o.group || 'Seçenekler'; m.set(g, [...(m.get(g) ?? []), o]); }
    return Array.from(m.entries());
  }, [a]);

  const srcClick = (n: string, e: React.MouseEvent) => {
    if (e.shiftKey && lastClick.current) {
      const names = source.map((v) => v.name); const i = names.indexOf(lastClick.current); const j = names.indexOf(n);
      setSrcSel(names.slice(Math.min(i, j), Math.max(i, j) + 1)); return;
    }
    lastClick.current = n;
    setSrcSel((s) => (e.ctrlKey || e.metaKey ? (s.includes(n) ? s.filter((x) => x !== n) : [...s, n]) : [n]));
    setSlotSel(null);
  };

  if (compact) return (
    <Modal open onClose={closeDialog} title={a.title} width={540}
      footer={<>
        <Button variant="primary" disabled={problems.length > 0} onClick={run}>Tamam</Button>
        <Button disabled={problems.length > 0} onClick={paste}>Kodu Yapıştır</Button>
        <Button onClick={closeDialog}>İptal</Button>
      </>}>
      <div className="space-y-4">
        <p>Ders için seçilen değişkenleri kontrol edin.</p>
        <dl className="rounded-lg bg-panel2 px-4 py-2">
          {a.slots.filter((s) => slots[s.id]?.length).map((s) => (
            <div key={s.id} className="py-2">
              <dt className="text-sm text-muted">{s.label}</dt>
              <dd className="break-words font-medium">{slots[s.id].join(', ')}</dd>
            </div>
          ))}
        </dl>
        {problems.length > 0 && <p role="alert" className="text-warn">{problems[0]}</p>}
        <Button onClick={() => setCompact(false)}>Ayarları düzenle</Button>
      </div>
    </Modal>
  );
  return (
    <Modal open onClose={closeDialog} title={a.title} width={1080} tall
      footer={<>
        <span className="mr-auto text-sm text-warn" role="status">{problems[0]}</span>
        <Button variant="primary" disabled={problems.length > 0} onClick={run}>Tamam</Button>
        <Button disabled={problems.length > 0} onClick={paste}>Kodu Yapıştır</Button>
        <Button onClick={reset}>Sıfırla</Button>
        <Button onClick={closeDialog}>İptal</Button>
        <Button onClick={() => setShowHelp((v) => !v)} aria-pressed={showHelp}>Yardım</Button>
      </>}>
      <div className="flex h-full min-h-0 flex-wrap gap-4 lg:flex-nowrap">
        {/* Kaynak liste */}
        <div className="flex min-h-[12rem] w-full flex-col gap-1.5 lg:w-[14.5rem] lg:shrink-0">
          <label htmlFor="src-search" className="text-sm font-medium">Değişkenler</label>
          <input id="src-search" type="search" placeholder="Ara…" value={search} onChange={(e) => setSearch(e.target.value)} className="rounded border border-line bg-panel px-2 py-1 text-sm" />
          <div role="listbox" aria-multiselectable aria-label="Değişken listesi" onDragOver={(e) => e.preventDefault()} onDrop={dropOn('src')}
            className="min-h-0 flex-1 overflow-auto rounded-md border border-line bg-panel p-1">
            {source.map((v) => (
              <VarChip key={v.name} v={v} selected={srcSel.includes(v.name)} draggable onDragStart={dragStart(srcSel.includes(v.name) ? srcSel : [v.name], 'src')}
                onClick={(e) => srcClick(v.name, e)} onDouble={() => autoAdd([v.name])}
                onKey={(e) => {
                  if (e.key === 'ArrowDown') { e.preventDefault(); focusSibling(e, 1); } else if (e.key === 'ArrowUp') { e.preventDefault(); focusSibling(e, -1); }
                  else if (e.key === ' ') { e.preventDefault(); setSrcSel((s) => (s.includes(v.name) ? s.filter((x) => x !== v.name) : [...s, v.name])); }
                  else if (e.key === 'Enter' || e.key === 'ArrowRight') { e.preventDefault(); autoAdd(srcSel.length ? srcSel : [v.name]); }
                }} />
            ))}
            {!source.length && <p className="p-2 text-sm text-muted">{search ? 'Eşleşen değişken yok.' : 'Tüm değişkenler kullanıldı.'}</p>}
          </div>
          <p className="text-xs text-muted">Çift tıkla, sürükle ya da → düğmesini kullan. Ctrl/Shift ile çoklu seçim.</p>
        </div>

        {/* Hedef kutular */}
        <div className="flex min-w-0 flex-1 flex-col gap-3 lg:max-w-[20rem]">
          {a.slots.map((s) => {
            const list = slots[s.id] ?? [];
            const selHere = slotSel?.slot === s.id ? slotSel.names : [];
            const canAdd = srcSel.length > 0 && list.length < s.max + (s.max === 1 ? 1 : 0);
            const arrowLabel = canAdd ? `Seçilenleri "${s.label}" kutusuna taşı` : selHere.length ? `Seçilenleri "${s.label}" kutusundan çıkar` : `"${s.label}" için önce bir değişken seçin`;
            return (
              <div key={s.id} className="flex items-start gap-2">
                <button type="button" aria-label={arrowLabel} title={arrowLabel} disabled={!canAdd && !selHere.length}
                  onClick={() => (canAdd ? addTo(s.id, srcSel) : removeFrom(s.id, selHere))}
                  className="mt-6 grid h-8 w-8 shrink-0 place-items-center rounded border border-line bg-panel text-accent hover:bg-panel2 disabled:text-muted disabled:opacity-60">
                  {!canAdd && selHere.length ? <IconArrowLeft /> : <IconArrowRight />}
                </button>
                <div className="flex min-w-0 flex-1 flex-col gap-1">
                  <span className="text-sm font-medium" id={`slot-${s.id}`}>{s.label}</span>
                  <span className="text-xs text-muted">{slotHint(s)}</span>
                  <div role="listbox" aria-multiselectable aria-labelledby={`slot-${s.id}`} onDragOver={(e) => e.preventDefault()} onDrop={dropOn(s.id)}
                    className={`min-h-[3rem] rounded-md border bg-panel p-1 ${s.max > 1 ? 'min-h-[7rem]' : ''} ${list.length < s.min ? 'border-warn' : 'border-line'}`}>
                    {s.paired ? Array.from({ length: Math.ceil(list.length / 2) }, (_, p) => (
                      <div key={p} className="mb-1 rounded border border-line/70 bg-panel2/50 p-0.5">
                        <div className="px-1 text-[0.6875rem] text-muted">Çift {p + 1}</div>
                        {[list[2 * p], list[2 * p + 1]].map((n, k) => n ? (
                          <VarChip key={n} v={byName.get(n)!} slot={s} label={`${k + 1}. ${n}`} selected={selHere.includes(n)} draggable onDragStart={dragStart([n], s.id)}
                            onClick={(e) => { setSrcSel([]); setSlotSel({ slot: s.id, names: e.ctrlKey ? (selHere.includes(n) ? selHere.filter((x) => x !== n) : [...selHere, n]) : [n] }); }}
                            onDouble={() => removeFrom(s.id, [n])}
                            onKey={(e) => { if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); removeFrom(s.id, [n]); } else if (e.key === 'ArrowDown') { e.preventDefault(); focusSibling(e, 1); } else if (e.key === 'ArrowUp') { e.preventDefault(); focusSibling(e, -1); } }} />
                        ) : <div key={k} className="px-2 py-1.5 text-xs text-muted">{k + 1}. eşi bekleniyor…</div>)}
                      </div>
                    )) : list.map((n) => (
                      <VarChip key={n} v={byName.get(n)!} slot={s} selected={selHere.includes(n)} draggable onDragStart={dragStart([n], s.id)}
                        onClick={(e) => { setSrcSel([]); setSlotSel({ slot: s.id, names: e.ctrlKey ? (selHere.includes(n) ? selHere.filter((x) => x !== n) : [...selHere, n]) : [n] }); }}
                        onDouble={() => removeFrom(s.id, [n])}
                        onKey={(e) => { if (e.key === 'Delete' || e.key === 'Backspace') { e.preventDefault(); removeFrom(s.id, [n]); } else if (e.key === 'ArrowDown') { e.preventDefault(); focusSibling(e, 1); } else if (e.key === 'ArrowUp') { e.preventDefault(); focusSibling(e, -1); } }} />
                    ))}
                    {!list.length && <p className="px-2 py-1.5 text-xs text-muted">Değişkeni buraya sürükleyin</p>}
                  </div>
                  {list.some((n) => byName.get(n) && measureWarning(byName.get(n)!, s)) && (
                    <p className="flex items-start gap-1 text-xs text-warn"><IconWarn /><span>{list.map((n) => byName.get(n) && measureWarning(byName.get(n)!, s)).find(Boolean)}</span></p>
                  )}
                </div>
              </div>
            );
          })}
        </div>

        {/* Seçenekler + kod */}
        <div className="flex min-h-0 w-full min-w-0 flex-1 flex-col gap-3">
          {showHelp && (
            <div className="rounded-md border border-line bg-accentsoft p-3 text-sm" role="region" aria-label="Yardım">
              <p className="font-medium">{a.title}</p>
              <p className="mt-1">{a.help}</p>
              <ul className="mt-2 list-disc pl-5 text-xs text-muted">
                {a.slots.map((s) => <li key={s.id}><b className="font-medium text-fg">{s.label}:</b> {slotHint(s)}</li>)}
              </ul>
              <p className="mt-2 text-xs">Emin değil misiniz? <button className="text-accent underline" onClick={() => openDialog({ kind: 'wizard' })}>Hangi testi seçmeliyim?</button></p>
            </div>
          )}
          {groups.length > 0 && (
            <Accordion.Root type="multiple" defaultValue={groups.slice(0, 2).map(([g]) => g)} className="min-h-0 flex-1 overflow-auto rounded-md border border-line">
              {groups.map(([g, list]) => (
                <Accordion.Item key={g} value={g} className="border-b border-line last:border-b-0">
                  <Accordion.Header className="m-0">
                    <Accordion.Trigger className="group flex w-full items-center gap-2 bg-panel2 px-3 py-2 text-left text-sm font-medium">
                      <span className="transition-none group-data-[state=open]:rotate-90"><IconChevron /></span>{g}
                    </Accordion.Trigger>
                  </Accordion.Header>
                  <Accordion.Content className="flex flex-col gap-2 px-3 py-2.5">
                    {list.map((o) => <OptionField key={o.id} o={o} value={opts[o.id]} onChange={(v) => setOpts((c) => ({ ...c, [o.id]: v }))} />)}
                  </Accordion.Content>
                </Accordion.Item>
              ))}
            </Accordion.Root>
          )}
          <div className="flex min-h-[8rem] flex-col rounded-md border border-line" style={{ flex: '0 0 38%' }}>
            <div className="border-b border-line bg-panel2 px-3 py-1 text-xs font-medium text-muted">Üretilecek R kodu (canlı önizleme)</div>
            <pre className="m-0 flex-1 overflow-auto whitespace-pre px-3 py-2 font-mono text-[0.75rem] leading-relaxed" aria-label="R kodu önizlemesi">{code}</pre>
          </div>
        </div>
      </div>
    </Modal>
  );
}

export function OptionField({ o, value, onChange }: { o: CatalogOption; value: AnalysisOptions[string]; onChange: (v: AnalysisOptions[string]) => void }) {
  const inputId = `opt-${o.id}`;
  if (o.type === 'bool') {
    return <label className="flex items-start gap-2 text-sm"><input type="checkbox" className="mt-1 h-4 w-4 accent-[var(--accent)]" checked={!!value} onChange={(e) => onChange(e.target.checked)} />{o.label}</label>;
  }
  if (o.type === 'enum') {
    const ch = o.choices ?? [];
    if (ch.length <= 4) {
      return (
        <fieldset className="flex flex-col gap-1"><legend className="mb-0.5 text-sm font-medium">{o.label}</legend>
          {ch.map(([v, l]) => <label key={v} className="flex items-center gap-2 text-sm"><input type="radio" name={inputId} className="accent-[var(--accent)]" checked={value === v} onChange={() => onChange(v)} />{l}</label>)}
        </fieldset>
      );
    }
    return (
      <label className="flex flex-col gap-1 text-sm"><span className="font-medium">{o.label}</span>
        <select value={String(value)} onChange={(e) => onChange(e.target.value)} className="rounded border border-line bg-panel px-2 py-1">{ch.map(([v, l]) => <option key={v} value={v}>{l}</option>)}</select>
      </label>
    );
  }
  if (o.type === 'multi') {
    const cur = Array.isArray(value) ? value : [];
    return (
      <fieldset className="flex flex-col gap-1"><legend className="mb-0.5 text-sm font-medium">{o.label}</legend>
        <div className="grid grid-cols-1 gap-x-4 gap-y-1 sm:grid-cols-2">
          {(o.choices ?? []).map(([v, l]) => (
            <label key={v} className="flex items-center gap-2 text-sm"><input type="checkbox" className="accent-[var(--accent)]" checked={cur.includes(v)} onChange={(e) => onChange(e.target.checked ? [...cur, v] : cur.filter((x) => x !== v))} />{l}</label>
          ))}
        </div>
      </fieldset>
    );
  }
  if (o.type === 'number') {
    const n = Number(value);
    const bad = !Number.isFinite(n) || (o.min !== undefined && n < o.min) || (o.max !== undefined && n > o.max);
    return (
      <label className="flex flex-col gap-1 text-sm"><span>{o.label}</span>
        <input id={inputId} type="number" step="any" min={o.min} max={o.max} value={String(value ?? '')} aria-invalid={bad} onChange={(e) => onChange(e.target.value === '' ? ('' as unknown as number) : Number(e.target.value))}
          className={`w-32 rounded border bg-panel px-2 py-1 tnum ${bad ? 'border-danger' : 'border-line'}`} />
        {bad && <span className="text-xs text-danger">{o.min}–{o.max} aralığında olmalı.</span>}
      </label>
    );
  }
  return (
    <label className="flex flex-col gap-1 text-sm"><span>{o.label}</span>
      <input id={inputId} type="text" value={String(value ?? '')} onChange={(e) => onChange(e.target.value)} className="rounded border border-line bg-panel px-2 py-1" />
    </label>
  );
}
