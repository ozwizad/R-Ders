import { useEffect, useMemo, useRef, useState } from 'react';
import type { Block, OutputItem } from '../engine/types';
import { Button } from '../components/Button';
import { ErrorBoundary } from '../components/ErrorBoundary';
import { IconChevron, IconCopy, IconEye, IconEyeOff, IconTrash } from '../components/Icons';
import { exportOutput } from '../export';
import { copyText } from '../lib/clipboard';
import { clearOutputs, moveOutput, removeOutput, toast, toggleOutputHidden } from '../state/actions';
import { setState, useStore } from '../state/store';
import { hasTinyP } from '../lib/apa';
import { P_CARD_ANALYSES, summarizeP } from '../lib/resultSummary';
import { AssumptionsView, ErrorCard, PlotBlockView, TableBlockView, TextBlockView } from './blocks';

interface Node { key: string; label: string; anchor: string; kind: string; level: number }

/** Çıktı ağacı + tablo/şekil numaraları (görünür öğeler üzerinde sıralı). */
function buildTree(items: OutputItem[]) {
  let t = 0, f = 0;
  const nums = new Map<string, number>();
  let tip: string | null = null; // "< .001" ipucu yalnızca ilk uygun tabloda
  const trees = items.map((it) => {
    const nodes: Node[] = [];
    it.result.blocks.forEach((b, i) => {
      const anchor = `blk-${it.id}-${i}`;
      if (b.type === 'heading') nodes.push({ key: anchor, label: b.text, anchor, kind: 'heading', level: 1 });
      else if (b.type === 'table') { if (!it.hidden) t++; if (!it.hidden && tip === null && hasTinyP(b)) tip = anchor; nums.set(anchor, it.hidden ? 0 : t); nodes.push({ key: anchor, label: `Tablo ${it.hidden ? '' : t}: ${b.title}`.replace('Tablo : ', 'Tablo: '), anchor, kind: 'table', level: 2 }); }
      else if (b.type === 'plot') { if (!it.hidden) f++; nums.set(anchor, it.hidden ? 0 : f); nodes.push({ key: anchor, label: `Şekil ${it.hidden ? '' : f}: ${b.title}`.replace('Şekil : ', 'Şekil: '), anchor, kind: 'plot', level: 2 }); }
      else if (b.type === 'text') nodes.push({ key: anchor, label: ({ apa: 'APA cümlesi', interpretation: 'Yorum', note: 'Not', console: 'Konsol' } as const)[b.style], anchor, kind: 'text', level: 2 });
      else nodes.push({ key: anchor, label: 'Varsayımlar', anchor, kind: 'assumptions', level: 2 });
    });
    return nodes;
  });
  return { trees, nums, tip };
}

function scrollToId(id: string) {
  const el = document.getElementById(id);
  el?.scrollIntoView({ block: 'start' });
  if (el) { el.setAttribute('tabindex', '-1'); el.focus({ preventScroll: true }); }
}

function Outline({ items, trees }: { items: OutputItem[]; trees: Node[][] }) {
  const selected = useStore((s) => s.selectedOutput);
  const [collapsed, setCollapsed] = useState<Record<string, boolean>>({});
  const root = useRef<HTMLUListElement>(null);
  const onKey = (e: React.KeyboardEvent) => {
    const els = Array.from(root.current?.querySelectorAll<HTMLElement>('[role="treeitem"] > .row-main') ?? []);
    const i = els.indexOf(document.activeElement as HTMLElement);
    if (e.key === 'ArrowDown') { e.preventDefault(); els[Math.min(els.length - 1, i + 1)]?.focus(); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); els[Math.max(0, i - 1)]?.focus(); }
  };
  return (
    <ul ref={root} role="tree" aria-label="Çıktı ağacı" className="m-0 list-none p-1" onKeyDown={onKey}>
      {items.map((it, ii) => {
        const open = !collapsed[it.id];
        return (
          <li key={it.id} role="treeitem" aria-expanded={open} aria-selected={selected === it.id} className={it.hidden ? 'opacity-60' : ''}>
            <div className="flex items-center gap-0.5 rounded hover:bg-panel2">
              <button type="button" aria-label={open ? 'Daralt' : 'Genişlet'} className="grid h-6 w-5 shrink-0 place-items-center text-muted" onClick={() => setCollapsed({ ...collapsed, [it.id]: open })}><IconChevron open={open} /></button>
              <button type="button" className={`row-main min-w-0 flex-1 truncate rounded px-1 py-1 text-left text-sm font-medium ${selected === it.id ? 'bg-sel' : ''}`} title={it.title}
                onClick={() => { setState({ selectedOutput: it.id }); scrollToId(`item-${it.id}`); }}>{ii + 1}. {it.title}</button>
              <button type="button" className="grid h-6 w-6 place-items-center text-muted hover:text-fg" aria-label={it.hidden ? 'Göster' : 'Gizle'} title={it.hidden ? 'Göster' : 'Gizle'} onClick={() => toggleOutputHidden(it.id)}>{it.hidden ? <IconEyeOff /> : <IconEye />}</button>
              <button type="button" className="grid h-6 w-6 place-items-center text-muted hover:text-danger" aria-label={`"${it.title}" çıktısını sil`} title="Sil" onClick={() => removeOutput(it.id)}><IconTrash /></button>
            </div>
            {open && (
              <ul role="group" className="m-0 ml-5 list-none border-l border-line p-0 pl-1">
                {trees[ii].map((n) => (
                  <li key={n.key} role="treeitem" aria-selected="false">
                    <button type="button" className="row-main block w-full truncate rounded px-1.5 py-0.5 text-left text-[0.8125rem] text-muted hover:bg-panel2 hover:text-fg" style={{ paddingLeft: `${0.4 + (n.level - 1) * 0.6}rem` }} title={n.label}
                      onClick={() => scrollToId(n.anchor)}>{n.label}</button>
                  </li>
                ))}
                <li role="none" className="flex gap-1 px-1 py-0.5"><button className="text-xs text-muted underline hover:text-fg" onClick={() => moveOutput(it.id, -1)} disabled={ii === 0} aria-label="Yukarı taşı">↑ yukarı</button><button className="text-xs text-muted underline hover:text-fg" onClick={() => moveOutput(it.id, 1)} disabled={ii === items.length - 1} aria-label="Aşağı taşı">↓ aşağı</button></li>
              </ul>
            )}
          </li>
        );
      })}
    </ul>
  );
}

function renderBlock(b: Block, anchor: string, num: number, tip: string | null, itemId: string, bi: number) {
  return <ErrorBoundary key={anchor} label="Bu çıktı bloğu gösterilemedi.">{renderBlockInner(b, anchor, num, tip === anchor, itemId, bi)}</ErrorBoundary>;
}
function renderBlockInner(b: Block, anchor: string, num: number, tip: boolean, itemId: string, bi: number) {
  switch (b.type) {
    case 'heading': return <h3 id={anchor} key={anchor} className="output-block m-0 mt-3 px-3 text-base font-semibold">{b.text}</h3>;
    case 'table': return <TableBlockView key={anchor} block={b} number={num} anchor={anchor} pTip={tip} itemId={itemId} blockIndex={bi} />;
    case 'plot': return <PlotBlockView key={anchor} block={b} number={num} anchor={anchor} />;
    case 'text': return <div id={anchor} key={anchor} className="px-3"><TextBlockView block={b} /></div>;
    case 'assumptions': return <div id={anchor} key={anchor} className="px-3"><AssumptionsView block={b} /></div>;
    default: return null;
  }
}

/** Çıktı kartının üstünde tek satırlık sonuç: APA cümlesindeki tek p değeri ve α'ya göre karar. */
function ResultCard({ it }: { it: OutputItem }) {
  const alpha = useStore((s) => (s.lesson && s.lessonItem ? s.lesson.pack.items.find((i) => i.id === s.lessonItem)?.alpha : undefined));
  const a = typeof alpha === 'number' && alpha > 0 && alpha < 1 ? alpha : 0.05;
  const sum = useMemo(() => (P_CARD_ANALYSES.has(it.analysisId) ? summarizeP(it.result.blocks, a) : null), [it.analysisId, it.result.blocks, a]);
  if (!sum || it.result.error) return null;
  const aTxt = String(sum.alpha).replace(/^0/, '');
  return (
    <div className="result-card mx-3 flex flex-wrap items-baseline gap-x-5 gap-y-1 rounded-lg border border-line border-l-4 border-l-accent bg-accentsoft px-4 py-2.5" role="note" aria-label="Sonuç özeti" data-testid="result-card">
      <span className="text-2xl font-semibold tnum">{sum.pText}</span>
      <span className="text-sm">α = {aTxt} düzeyinde <b className="font-semibold">{sum.reject ? 'anlamlı' : 'anlamlı değil'}</b> · H<sub>0</sub> {sum.reject ? 'reddedilir' : 'reddedilemez'}</span>
    </div>
  );
}

function ItemView({ it, index, nums, tip }: { it: OutputItem; index: number; nums: Map<string, number>; tip: string | null }) {
  const time = new Date(it.createdAt).toLocaleTimeString('tr-TR', { hour: '2-digit', minute: '2-digit' });
  if (it.hidden) {
    return <section id={`item-${it.id}`} className="output-item is-hidden flex items-center gap-2 rounded-md border border-dashed border-line px-3 py-1.5 text-sm text-muted"><span className="flex-1">{index + 1}. {it.title} (gizli)</span><Button variant="ghost" onClick={() => toggleOutputHidden(it.id)}>Göster</Button></section>;
  }
  const r = it.result;
  return (
    <section id={`item-${it.id}`} aria-labelledby={`h-${it.id}`} className="output-item fade-in flex flex-col gap-3 rounded-lg border border-line bg-panel pb-3">
      <header className="flex items-baseline gap-3 border-b border-line px-3 py-2">
        <h2 id={`h-${it.id}`} className="m-0 flex-1 text-[1.0625rem] font-semibold">{index + 1}. {it.title}</h2>
        <time className="text-xs text-muted tnum" dateTime={it.createdAt}>{time}</time>
        <span className="item-actions flex"><Button variant="ghost" aria-label="Çıktıyı sil" title="Sil" onClick={() => removeOutput(it.id)}><IconTrash /></Button></span>
      </header>
      <ResultCard it={it} />
      {(it.callCode || r.code) && (
        <details className="code-disclosure px-3 text-sm">
          <summary className="cursor-pointer select-none text-accent">Bu çıktıyı üreten kod</summary>
          {it.callCode && <CodeBlock title="Çağrı" code={it.callCode} />}
          {r.code && <CodeBlock title="Düz R karşılığı (öğretim)" code={r.code} />}
        </details>
      )}
      {r.warnings?.length ? (
        <ul className="m-0 mx-3 list-none rounded-md border border-warn bg-warnsoft px-3 py-2 text-sm" aria-label="Uyarılar">{r.warnings.map((w, i) => <li key={i} className="flex gap-2"><span aria-hidden>⚠</span><span>{w.message}</span></li>)}</ul>
      ) : null}
      {r.error ? <div className="px-3"><ErrorCard error={r.error} /></div> : r.blocks.map((b, i) => (b.type === 'heading' && i === 0 && b.text === it.title ? null : renderBlock(b, `blk-${it.id}-${i}`, nums.get(`blk-${it.id}-${i}`) ?? 0, tip, it.id, i)))}
    </section>
  );
}

function CodeBlock({ title, code }: { title: string; code: string }) {
  return (
    <div className="mt-2">
      <div className="flex items-center gap-2 text-xs text-muted"><span className="flex-1">{title}</span>
        <button className="inline-flex items-center gap-1 text-xs text-accent" onClick={() => void copyText(code).then(() => toast('Kod kopyalandı.', 'ok', 1800)).catch(() => toast('Kopyalanamadı.', 'error'))}><IconCopy />Kopyala</button></div>
      <pre className="m-0 mt-1 max-h-72 overflow-auto rounded-md border border-line bg-panel2/60 p-2.5 font-mono text-[0.75rem] leading-relaxed">{code}</pre>
    </div>
  );
}

export function LessonResult({ item }: { item: OutputItem }) {
  const outputs = useStore((s) => s.outputs);
  const { nums, tip } = useMemo(() => buildTree(outputs), [outputs]);
  return (
    <ErrorBoundary label="Adım sonucu gösterilemedi.">
      <ItemView it={item} index={outputs.indexOf(item)} nums={nums} tip={tip} />
    </ErrorBoundary>
  );
}

export function OutputViewer() {
  return <ErrorBoundary label="Çıktı paneli gösterilemedi."><OutputViewerInner /></ErrorBoundary>;
}
function OutputViewerInner() {
  const outputs = useStore((s) => s.outputs);
  const { trees, nums, tip } = useMemo(() => { try { return buildTree(outputs); } catch { return { trees: outputs.map(() => [] as Node[]), nums: new Map<string, number>(), tip: null as string | null }; } }, [outputs]);
  const [userOutline, setUserOutline] = useState<boolean | null>(null);
  const panel = useRef<HTMLElement>(null);
  const [wide, setWide] = useState(true);
  useEffect(() => {
    const el = panel.current; if (!el || typeof ResizeObserver === 'undefined') return;
    const ro = new ResizeObserver(([e]) => setWide(e.contentRect.width >= 1250));
    ro.observe(el); return () => ro.disconnect();
  }, []);
  const outline = userOutline ?? wide;
  const setOutline = (v: boolean) => setUserOutline(v);
  return (
    <section ref={panel} className="panel-output flex h-full min-h-0 min-w-0 flex-col bg-bg" aria-label="Çıktı">
      <div className="output-toolbar flex flex-wrap items-center gap-2 border-b border-line bg-panel px-3 py-2">
        <h2 className="m-0 text-sm font-semibold">Çıktı</h2>
        <span className="text-xs text-muted">{outputs.length ? `${outputs.length} öğe` : ''}</span>
        <div className="flex-1" />
        <Button variant="ghost" aria-pressed={outline} onClick={() => setOutline(!outline)}>Ağaç</Button>
        <Button disabled={!outputs.length} onClick={() => void exportOutput('docx')}>Word (.docx)</Button>
        <Button disabled={!outputs.length} onClick={() => void exportOutput('print')}>PDF / Yazdır</Button>
        <Button disabled={!outputs.length} onClick={() => void exportOutput('html')}>HTML</Button>
        <Button variant="ghost" disabled={!outputs.length} onClick={() => { if (confirm('Tüm çıktı silinsin mi?')) clearOutputs(); }}>Temizle</Button>
      </div>
      <div className="output-body flex min-h-0 flex-1">
        {outline && outputs.length > 0 && <nav aria-label="Çıktı içindekiler" className="output-outline w-[13rem] shrink-0 overflow-auto border-r border-line bg-panel"><Outline items={outputs} trees={trees} /></nav>}
        <div className="output-scroll min-w-0 flex-1 overflow-auto p-3" id="output-print-root">
          {outputs.length === 0 ? (
            <div className="mx-auto mt-16 max-w-sm text-center text-muted"><p className="text-base text-fg">Henüz çıktı yok</p><p className="mt-1 text-sm">Analiz menüsünden bir test seçin ya da editörde R kodu çalıştırın. Sonuçlar burada APA tablosu olarak görünür.</p></div>
          ) : <div className="flex flex-col gap-4">{outputs.map((it, i) => <ErrorBoundary key={it.id} label={`${i + 1}. çıktı gösterilemedi.`}><ItemView it={it} index={i} nums={nums} tip={tip} /></ErrorBoundary>)}</div>}
        </div>
      </div>
    </section>
  );
}
