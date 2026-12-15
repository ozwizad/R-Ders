// Sol paneldeki "Ders" sekmesi: soru listesi ve soru görünümü. Tüm metin düz metindir (React kaçışlar; HTML yok).
import { lazy, Suspense, useEffect, useMemo, useRef, useState } from 'react';
import type { LessonCheck, LessonItem, LessonStep } from '../engine/types';
import { checkAnswer, DEFAULT_TOL, evaluateCheck, expectedNumber, fold } from '../data/lessonCheck';
import { Button } from '../components/Button';
import { IconArrowLeft, IconCheck, IconCopy, IconWarn } from '../components/Icons';
import { catalog, closeLesson, lessonAction, openDialog, pasteCode, resetLessonProgress, selectLessonItem, toast } from '../state/actions';
import { getState, useStore } from '../state/store';

const LessonResult = lazy(() => import('../output/OutputViewer').then((m) => ({ default: m.LessonResult })));

function Paragraphs({ text }: { text: string }) {
  const parts = text.split(/\n{2,}/).filter((p) => p.trim());
  return <>{parts.map((p, i) => <p key={i} className="m-0 whitespace-pre-line break-words">{p}</p>)}</>;
}

const SEARCH_MIN = 20;


function ItemList() {
  const lesson = useStore((s) => s.lesson)!;
  const done = useStore((s) => s.lessonDone);
  const current = useStore((s) => s.lessonItem);
  const { pack, warnings } = lesson;
  const [q, setQ] = useState('');
  const [toggled, setToggled] = useState<Record<string, boolean>>({});
  const query = fold(q);
  const searchable = pack.items.length >= SEARCH_MIN;
  const groups = useMemo(() => {
    const m = new Map<string, LessonItem[]>();
    for (const it of pack.items) {
      if (query && !fold(`${it.title} ${it.section ?? ''} ${it.text}`).includes(query)) continue;
      const k = it.section ?? ''; m.set(k, [...(m.get(k) ?? []), it]);
    }
    return Array.from(m.entries());
  }, [pack, query]);
  const onlyUngrouped = groups.length === 1 && groups[0][0] === '';
  // Uzun paketlerde (≥ 20 soru, birden çok bölüm) bölümler varsayılan kapalı gelir; arama yapılırken hepsi açık.
  const collapsible = pack.items.length >= SEARCH_MIN && !onlyUngrouped;
  const isOpen = (sec: string) => !collapsible || !!query || (toggled[sec] ?? pack.items.some((it) => it.id === current && (it.section ?? '') === sec));
  const setAll = (open: boolean) => setToggled(Object.fromEntries(groups.map(([k]) => [k, open])));
  return (
    <div className="flex flex-col gap-3 p-3">
      <header className="flex flex-col gap-2">
        <h2 className="m-0 text-lg font-semibold leading-snug">{pack.title}</h2>
        <progress className="h-1.5 w-full accent-[var(--accent)]" aria-label="Ders ilerlemesi" value={Object.keys(done).length} max={pack.items.length || 1} />
        <span className="text-xs text-muted" role="status">{Object.keys(done).length} / {pack.items.length} soru tamamlandı</span>
        <details className="text-sm text-muted">
          <summary className="cursor-pointer">Ders bilgileri ve ayarlar</summary>
          <div className="flex flex-col gap-2 py-3">
            {pack.course && <span>{pack.course}</span>}
            {pack.author && <span>{pack.author}</span>}
            {pack.description && <Paragraphs text={pack.description} />}
            <Button onClick={() => openDialog({ kind: 'lessoneditor' })}>Ders paketini düzenle…</Button>
            <Button onClick={resetLessonProgress} disabled={!Object.keys(done).length}>İlerlemeyi sıfırla</Button>
            <Button onClick={closeLesson}>Ders paketini kapat</Button>
          </div>
        </details>
      </header>
      {warnings.length > 0 && (
        <details className="rounded-md border border-warn bg-warnsoft p-2 text-sm">
          <summary className="cursor-pointer font-medium"><IconWarn /> Paket uyarıları ({warnings.length})</summary>
          <ul className="m-0 mt-1 list-disc pl-5 text-xs">{warnings.map((w, i) => <li key={i} className="break-words">{w}</li>)}</ul>
        </details>
      )}
      {searchable && (
        <div className="flex items-center gap-2">
          <input type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Soru ara…" aria-label="Soru ara" maxLength={100}
            className="min-w-0 flex-1 rounded border border-line bg-panel px-2 py-1 text-sm" />
          {collapsible && !query && <>
            <button type="button" className="shrink-0 text-xs text-accent underline" onClick={() => setAll(true)}>Tümünü aç</button>
            <button type="button" className="shrink-0 text-xs text-accent underline" onClick={() => setAll(false)}>Kapat</button>
          </>}
        </div>
      )}
      {query && groups.length === 0 && <p className="m-0 text-sm text-muted" role="status">Eşleşen soru yok.</p>}
      <nav aria-label="Sorular" className="flex flex-col gap-3">
        {groups.map(([section, list]) => (
          <section key={section || '_'} aria-label={section || 'Sorular'}>
            {!onlyUngrouped && (collapsible && !query
              ? <h3 className="m-0 mb-1 text-sm font-semibold text-muted">
                  <button type="button" aria-expanded={isOpen(section)} data-lesson-section={section} onClick={() => setToggled((t) => ({ ...t, [section]: !isOpen(section) }))}
                    className="flex w-full items-start gap-1.5 break-words text-left">
                    <span aria-hidden="true">{isOpen(section) ? '▾' : '▸'}</span><span className="min-w-0 flex-1">{section || 'Diğer'}</span><span className="font-normal normal-case tnum">{list.length}</span>
                  </button>
                </h3>
              : <h3 className="m-0 mb-1 break-words text-sm font-semibold text-muted">{section || 'Diğer'}</h3>)}
            {isOpen(section) && <ul className="m-0 flex list-none flex-col gap-1 p-0">
              {list.map((it) => (
                <li key={it.id}>
                  <button type="button" onClick={() => selectLessonItem(it.id)} data-lesson-item={it.id} aria-current={current === it.id ? 'step' : undefined}
                    className="flex w-full items-start gap-2 rounded-md px-2 py-2 text-left text-sm hover:bg-panel2 aria-current:bg-accentsoft aria-current:font-semibold aria-current:text-accent">
                    <span className={`mt-0.5 grid h-4 w-4 shrink-0 place-items-center ${done[it.id] ? 'text-ok' : 'text-transparent'}`} role="img" aria-label={done[it.id] ? 'Tamamlandı' : 'Henüz yapılmadı'}>{done[it.id] ? <IconCheck /> : null}</span>
                    <span className="min-w-0 flex-1 break-words">{it.title}</span>
                    {it.kind === 'ornek' && <span className="shrink-0 rounded border border-line px-1.5 text-xs text-muted">Örnek</span>}
                  </button>
                </li>
              ))}
            </ul>}
          </section>
        ))}
      </nav>
    </div>
  );
}

function StepRow({ step, index }: { step: LessonStep; index: number }) {
  const ds = useStore((s) => s.dataset);
  const outputs = useStore((s) => s.outputs);
  const a = step.action;
  const missing = useMemo(() => {
    if (!a) return [] as string[];
    const names = new Set((ds?.variables ?? []).map((v) => v.name.toLocaleLowerCase('tr')));
    const slotIds = new Set(catalog.analyses[a.analysis]?.slots.map((s) => s.id) ?? []);
    const out: string[] = [];
    for (const [k, v] of Object.entries(a.opts)) if (slotIds.has(k) && Array.isArray(v)) for (const n of v) if (!names.has(n.toLocaleLowerCase('tr'))) out.push(n);
    return out;
  }, [a, ds]);
  const title = a ? catalog.analyses[a.analysis]?.title : undefined;
  const current = useStore((s) => s.lessonItem);
  const result = outputs.filter((o) => o.lessonItemId === current && o.lessonStep === index && o.analysisId === a?.analysis).at(-1);
  const ran = !!result && !result.result.error;
  const resultRef = useRef<HTMLDetailsElement>(null);
  const prior = useRef(result?.id);
  useEffect(() => {
    if (result && result.id !== prior.current) requestAnimationFrame(() => resultRef.current?.scrollIntoView({ block: 'start' }));
    prior.current = result?.id;
  }, [result]);
  const [instruction, ...extra] = step.text.replace(/^Adım \d+\s*[—–-]\s*/, '').split(/\s*\(SPSS:/);
  return (
    <li className="flex min-w-0 gap-3 border-t border-line py-4" data-step-done={ran ? 'true' : 'false'}>
      <span className={`grid h-7 w-7 shrink-0 place-items-center rounded-full text-sm font-semibold ${ran ? 'bg-ok text-accentfg' : 'bg-accentsoft text-accent'}`} aria-hidden="true">{ran ? '✓' : index + 1}</span>
      <div className="min-w-0 flex-1">
        <span className="block break-words whitespace-pre-line leading-relaxed">{ran && <span className="sr-only">Yapıldı. </span>}{instruction}</span>
        {extra.length > 0 && <details className="mt-1 text-sm text-muted"><summary className="cursor-pointer">SPSS menü yolu</summary>{extra.join('(SPSS:').replace(/\)$/, '')}</details>}
        {a && title && (
          <span className="mt-2 flex flex-wrap items-center gap-2">
            <Button variant={ran ? 'ghost' : 'primary'} disabled={!ds || missing.length > 0}
              onClick={() => lessonAction(a.analysis, a.opts, index)} title={title}>
              {ran ? 'Tekrar çalıştır' : 'Analizi başlat'}
            </Button>
            {missing.length > 0 && <span className="flex items-start gap-1 text-xs text-warn" role="status"><IconWarn /><span>Veride bulunmayan değişken: {missing.slice(0, 5).join(', ')}</span></span>}
          </span>
        )}
        {result && <details key={result.id} open ref={resultRef} className="max-sm:-ml-10 mt-3 min-w-0 scroll-mt-3">
          <summary className="mb-2 cursor-pointer text-sm font-medium text-accent">Analiz sonucu</summary>
          <Suspense fallback={<span>Sonuç yükleniyor…</span>}><LessonResult item={result} /></Suspense>
        </details>}
      </div>
    </li>
  );
}

type AnswerState = 'empty' | 'invalid' | 'ok' | 'wrong';

/** Sayı kutusu: Enter / odak kaybında denetlenir (yazarken ✗ göstermez). */
function AnswerBox({ label, expected, tol, id }: { label: string; expected: number; tol: number; id: string }) {
  const [text, setText] = useState('');
  const [res, setRes] = useState<AnswerState>('empty');
  const run = () => setRes(checkAnswer(text, expected, tol));
  const msg = res === 'ok' ? '✓ Doğru' : res === 'wrong' ? '✗ Yanlış, tekrar deneyin' : res === 'invalid' ? 'Bir sayı yazın (ör. 0,034)' : '';
  return (
    <span className="flex flex-wrap items-center gap-1.5">
      <input id={id} inputMode="decimal" autoComplete="off" maxLength={24} value={text} aria-label={`Cevabın: ${label}`} placeholder="Cevabın"
        data-answer-input={id} onChange={(e) => { setText(e.target.value); setRes('empty'); }} onBlur={run}
        onKeyDown={(e) => { if (e.key === 'Enter') { e.preventDefault(); run(); } }}
        className="w-24 rounded border border-line bg-panel px-1.5 py-0.5 text-sm tnum" />
      <span data-answer-status={res} role="status" className={`text-xs ${res === 'ok' ? 'text-ok' : res === 'wrong' ? 'text-danger' : 'text-warn'}`}>{msg}</span>
    </span>
  );
}

function CheckRow({ c, index }: { c: LessonCheck; index: number }) {
  const outputs = useStore((s) => s.outputs);
  const current = useStore((s) => s.lessonItem);
  const r = useMemo(() => evaluateCheck(c, outputs.filter((o) => o.lessonItemId === current)), [c, outputs, current]);
  const where = [c.table, c.row, c.column].filter(Boolean).join(' › ');
  const title = catalog.analyses[c.analysis]?.title ?? c.analysis;
  return (
    <li className="rounded-md border border-line p-2 text-sm" data-check-index={index}>
      <div className="break-words font-medium">{c.label}</div>
      <div data-check-status={r.state} role="status" className={`mt-0.5 flex items-start gap-1 text-xs ${r.state === 'ok' ? 'text-ok' : r.state === 'wrong' || r.state === 'nocell' ? 'text-danger' : 'text-muted'}`}>
        {r.state === 'ok' && <span className="break-words">✓ Çıktınızdaki değer doğru.</span>}
        {r.state === 'wrong' && <span className="break-words">✗ Çıktınızdaki değer beklenenle uyuşmuyor. İpucu: «{title}» çıktısında {where}; seçenekleri adımlardaki gibi ayarladığınızdan emin olun.</span>}
        {r.state === 'nocell' && <span className="break-words">✗ Çıktıda ilgili hücre bulunamadı ({where}). İpucu: adımlardaki seçenekleri kontrol edin.</span>}
        {r.state === 'pending' && <span className="break-words">Henüz «{title}» analizini çalıştırmadınız.</span>}
      </div>
      <div className="mt-1.5"><AnswerBox id={`chk-${index}`} label={c.label} expected={c.value} tol={c.tol ?? DEFAULT_TOL} /></div>
    </li>
  );
}

/** "Kontrol": otomatik denetlenen hücreler (check) ve hocanın beklenen değerleri (expected) için sayı kutusu. */
function CheckSection({ item }: { item: LessonItem }) {
  const exp = item.expected ?? [];
  const checks = item.check ?? [];
  if (!exp.length && !checks.length) return null;
  return (
    <section aria-label="Kontrol">
      <h3 className="m-0 mb-1 text-sm font-semibold">Kontrol</h3>
      {checks.length > 0 && <>
        <p className="m-0 mb-1.5 text-xs text-muted">Analizi çalıştırın: çıktınızdaki değer otomatik denetlenir. Sonucu kutuya da yazabilirsiniz (Enter).</p>
        <ul className="m-0 mb-2 flex list-none flex-col gap-1.5 p-0">{checks.map((c, i) => <CheckRow key={i} c={c} index={i} />)}</ul>
      </>}
      {exp.length > 0 && <>
        <p className="m-0 mb-1 text-xs text-muted">Sonuçlarınızı bu değerlerle karşılaştırın.</p>
        <table className="w-full border-collapse text-sm">
          <thead><tr><th scope="col" className="border-b border-line px-2 py-1 text-left font-medium">Değer</th><th scope="col" className="border-b border-line px-2 py-1 text-left font-medium">Beklenen</th><th scope="col" className="border-b border-line px-2 py-1 text-left font-medium">Cevabın</th></tr></thead>
          <tbody>{exp.map((e, i) => {
            const n = expectedNumber(e.value);
            return (
              <tr key={i}><td className="break-words border-b border-line/60 px-2 py-1 align-top">{e.label}</td><td className="break-words border-b border-line/60 px-2 py-1 align-top tnum">{e.value}</td>
                <td className="border-b border-line/60 px-2 py-1 align-top">{n ? <AnswerBox id={`exp-${i}`} label={e.label} expected={n.value} tol={n.tol} /> : <span className="text-xs text-muted">—</span>}</td></tr>
            );
          })}</tbody>
        </table>
      </>}
    </section>
  );
}

function ItemView({ item, index, total }: { item: LessonItem; index: number; total: number }) {
  const lesson = useStore((s) => s.lesson)!;
  const [showAnswer, setShowAnswer] = useState(false);
  const items = lesson.pack.items;
  const dsInfo = item.dataset ? lesson.pack.datasets[item.dataset] : undefined;

  // Alt+← / Alt+→: önceki / sonraki soru (tarayıcının "geri"sini engeller). Açık diyalog varken çalışmaz.
  useEffect(() => {
    const on = (e: KeyboardEvent) => {
      if (!e.altKey || e.ctrlKey || e.metaKey || e.shiftKey || (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight')) return;
      if (getState().dialog) return;
      const j = index + (e.key === 'ArrowRight' ? 1 : -1);
      if (j < 0 || j >= items.length) return;
      e.preventDefault();
      selectLessonItem(items[j].id);
    };
    window.addEventListener('keydown', on);
    return () => window.removeEventListener('keydown', on);
  }, [index, items]);
  return (
    <article className="mx-auto flex max-w-4xl flex-col gap-4 px-4 py-5 sm:px-9 sm:py-7" aria-labelledby="lesson-item-title">
      <div className="flex items-center gap-2 md:hidden">
        <Button variant="ghost" onClick={() => selectLessonItem(null)}><IconArrowLeft />Sorular</Button>
        <span className="flex-1" />
        <span className="text-xs text-muted tnum">{index + 1} / {total}</span>
      </div>
      <header>
        {item.section && <p className="m-0 mb-1 break-words text-sm text-muted">{item.section}</p>}
        <h2 id="lesson-item-title" className="m-0 break-words text-2xl font-semibold leading-tight">{item.title}</h2>
        {dsInfo && <p className="m-0 mt-0.5 break-words text-xs text-muted">Veri: {dsInfo.sourceFile ?? dsInfo.name} · {dsInfo.rows.length} gözlem</p>}
      </header>
      <div className="flex flex-col gap-2 text-[1.0625rem] leading-relaxed"><Paragraphs text={item.text} /></div>

      {(item.hypotheses || item.alpha !== undefined) && (
        <section aria-label="Hipotezler" className="grid gap-2 text-base" style={{ gridTemplateColumns: 'repeat(auto-fit, minmax(5rem, 1fr))' }}>
          {item.hypotheses && <>
            <div className="min-w-0 rounded-md bg-panel2 px-3 py-2"><div className="text-xs text-muted">H<sub>0</sub></div><div className="break-words">{item.hypotheses.h0}</div></div>
            <div className="min-w-0 rounded-md bg-panel2 px-3 py-2"><div className="text-xs text-muted">H<sub>1</sub></div><div className="break-words">{item.hypotheses.h1}</div></div>
          </>}
          {item.alpha !== undefined && <div className="min-w-0 rounded-md bg-panel2 px-3 py-2"><div className="text-xs text-muted">α</div><div className="tnum">{String(item.alpha).replace('.', ',')}</div></div>}
        </section>
      )}

      {item.steps.length > 0 && (
        <section aria-label="Adımlar">
          <h3 className="m-0 mb-2 text-base font-semibold">Adımlar</h3>
          <ol className="m-0 flex list-none flex-col gap-2.5 p-0 text-base">
            {item.steps.map((st, i) => <StepRow key={i} step={st} index={i} />)}
          </ol>
        </section>
      )}

      {item.notes && item.notes.length > 0 && (
        <section aria-label="Notlar" className="flex flex-col gap-2">
          {item.notes.map((n, i) => (
            <div key={i} className="rounded-md border border-warn bg-warnsoft p-2.5 text-sm"><b className="font-semibold">Dikkat: </b><span className="whitespace-pre-line break-words">{n}</span></div>
          ))}
        </section>
      )}

      {item.rCode && item.rCode.length > 0 && (
        <details className="rounded-md border border-line">
          <summary className="cursor-pointer px-2.5 py-1.5 text-sm font-semibold">Hocanın R kodu</summary>
          <div className="flex flex-col gap-3 border-t border-line p-2.5">
            {item.rCode.map((c, i) => (
              <div key={i} className="flex flex-col gap-1">
                <div className="flex items-center gap-2">
                  <span className="min-w-0 flex-1 break-words text-xs font-medium">{c.title}</span>
                  <Button onClick={() => { pasteCode(c.code); toast('Kod düzenleyiciye kopyalandı (çalıştırılmadı).', 'ok'); }}><IconCopy />Editöre kopyala</Button>
                </div>
                <pre tabIndex={0} aria-label={`R kodu: ${c.title}`} className="m-0 max-h-72 overflow-auto rounded border border-line bg-panel2 p-2 font-mono text-[0.75rem] leading-relaxed">{c.code}</pre>
              </div>
            ))}
          </div>
        </details>
      )}

      <CheckSection item={item} />

      {item.answer && (
        <section aria-label="Yorum">
          <Button aria-expanded={showAnswer} aria-controls="lesson-answer" onClick={() => setShowAnswer((v) => !v)}>{showAnswer ? 'Yorumu gizle' : 'Yorumu göster'}</Button>
          {showAnswer && <div id="lesson-answer" className="mt-2 flex flex-col gap-2 rounded-md border border-line bg-panel2 p-2.5 text-sm"><Paragraphs text={item.answer} /></div>}
        </section>
      )}

      <nav aria-label="Sorular arası" className="flex items-center justify-between border-t border-line pt-2">
        <Button disabled={index === 0} title="Alt+←" onClick={() => selectLessonItem(items[index - 1].id)}>← Önceki</Button>
        <Button disabled={index === total - 1} title="Alt+→" onClick={() => selectLessonItem(items[index + 1].id)}>Sonraki soru →</Button>
      </nav>
    </article>
  );
}

export function LessonPanel() {
  const lesson = useStore((s) => s.lesson);
  const cur = useStore((s) => s.lessonItem);
  if (!lesson) return null;
  const idx = cur ? lesson.pack.items.findIndex((i) => i.id === cur) : -1;
  return (
    <div className="lesson-workspace flex h-full w-full min-w-0" aria-label="Ders paketi">
      <aside className={`w-full shrink-0 overflow-auto border-r border-line bg-panel p-2 md:block md:w-72 lg:w-80 ${idx >= 0 ? 'hidden' : ''}`}>
        <ItemList />
      </aside>
      {idx >= 0 && (
        <div key={cur} className="min-w-0 flex-1 overflow-auto bg-panel">
          <ItemView item={lesson.pack.items[idx]} index={idx} total={lesson.pack.items.length} />
        </div>
      )}
    </div>
  );
}
