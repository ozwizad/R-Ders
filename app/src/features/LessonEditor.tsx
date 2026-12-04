// Hoca düzenleyicisi: ders paketi oluştur / düzenle (docs/ders-paketi.md "Arayüz (hoca)").
import { useMemo, useRef, useState } from 'react';
import type { Dataset, LessonCheck, LessonItem, LessonPack, LessonStep, TableBlock } from '../engine/types';
import { Button } from '../components/Button';
import { Modal } from '../components/Modal';
import { MAX_CELLS, MAX_FILE_BYTES } from '../data/limits';
import { checkFromCell, cellNumber, latestOutputFor, parseNumber } from '../data/lessonCheck';
import { LESSON_LIMITS } from '../data/lesson';
import { formatCell } from '../lib/apa';
import { dataApi } from '../lib/ext';
import { catalog, closeDialog, saveLessonPack, toast } from '../state/actions';
import { getState, useStore } from '../state/store';

interface DItem {
  id: string; kind: 'soru' | 'ornek'; title: string; section: string; text: string; h0: string; h1: string; alpha: string;
  dataset: string; steps: LessonStep[]; rCode: { title: string; code: string }[]; notesText: string;
  expected: { label: string; value: string }[]; check: DCheck[]; answer: string;
}
/** Form biçimi: sayılar metin olarak tutulur (yazarken geçersiz ara değerler olabilir). */
interface DCheck { analysis: string; table: string; row: string; column: string; value: string; tol: string; label: string }
interface Draft { title: string; course: string; author: string; description: string; datasets: Record<string, Dataset>; items: DItem[] }

const toDraftItem = (i: LessonItem): DItem => ({
  id: i.id, kind: i.kind, title: i.title, section: i.section ?? '', text: i.text, h0: i.hypotheses?.h0 ?? '', h1: i.hypotheses?.h1 ?? '',
  alpha: i.alpha === undefined ? '' : String(i.alpha), dataset: i.dataset ?? '', steps: i.steps.map((s) => ({ ...s })),
  rCode: (i.rCode ?? []).map((c) => ({ ...c })), notesText: (i.notes ?? []).join('\n\n'), expected: (i.expected ?? []).map((e) => ({ ...e })), answer: i.answer ?? '',
  check: (i.check ?? []).map((c) => ({ analysis: c.analysis, table: c.table ?? '', row: c.row ?? '', column: c.column, value: String(c.value), tol: c.tol === undefined ? '' : String(c.tol), label: c.label })),
});
const emptyItem = (id: string): DItem => ({ id, kind: 'soru', title: '', section: '', text: '', h0: '', h1: '', alpha: '', dataset: '', steps: [], rCode: [], notesText: '', expected: [], check: [], answer: '' });

function initialDraft(pack?: LessonPack): Draft {
  if (!pack) return { title: '', course: '', author: '', description: '', datasets: {}, items: [] };
  return { title: pack.title, course: pack.course ?? '', author: pack.author ?? '', description: pack.description ?? '', datasets: { ...pack.datasets }, items: pack.items.map(toDraftItem) };
}

function toPack(d: Draft): LessonPack {
  const used = new Set<string>();
  const items: LessonItem[] = d.items.map((i) => {
    const o: LessonItem = { id: i.id, kind: i.kind, title: i.title.trim(), text: i.text, steps: i.steps.filter((s) => s.text.trim() || s.action).map((s) => ({ ...s, text: s.text.trim() || (s.action ? 'Analizi çalıştırın.' : '') })) };
    if (i.section.trim()) o.section = i.section.trim();
    if (i.h0.trim() || i.h1.trim()) o.hypotheses = { h0: i.h0.trim(), h1: i.h1.trim() };
    if (i.alpha) o.alpha = Number(i.alpha);
    if (i.dataset && Object.hasOwn(d.datasets, i.dataset)) { o.dataset = i.dataset; used.add(i.dataset); }
    const rc = i.rCode.filter((c) => c.code.trim());
    if (rc.length) o.rCode = rc.map((c) => ({ title: c.title.trim() || 'R kodu', code: c.code }));
    const notes = i.notesText.split(/\n{2,}/).map((n) => n.trim()).filter(Boolean);
    if (notes.length) o.notes = notes;
    const ex = i.expected.filter((e) => e.label.trim() || e.value.trim());
    if (ex.length) o.expected = ex.map((e) => ({ label: e.label.trim(), value: e.value.trim() }));
    const ck: LessonCheck[] = [];
    for (const c of i.check) {
      const value = parseNumber(c.value); const tol = c.tol.trim() ? parseNumber(c.tol) : null;
      if (!c.analysis || !c.column.trim() || value === null) continue;
      const x: LessonCheck = { analysis: c.analysis, column: c.column.trim(), value, label: c.label.trim() || `${c.row.trim() ? c.row.trim() + ' · ' : ''}${c.column.trim()}` };
      if (c.table.trim()) x.table = c.table.trim();
      if (c.row.trim()) x.row = c.row.trim();
      if (tol !== null && tol >= 0) x.tol = tol;
      ck.push(x);
    }
    if (ck.length) o.check = ck;
    if (i.answer.trim()) o.answer = i.answer;
    return o;
  });
  const datasets: Record<string, Dataset> = {};
  for (const k of used) datasets[k] = d.datasets[k];
  const p: LessonPack = { format: 'rders-ders', version: 1, title: d.title.trim(), datasets, items };
  if (d.course.trim()) p.course = d.course.trim();
  if (d.author.trim()) p.author = d.author.trim();
  if (d.description.trim()) p.description = d.description.trim();
  return p;
}

const fold = (s: string) => s.replace(/ç/gi, 'c').replace(/ğ/gi, 'g').replace(/ı/g, 'i').replace(/İ/g, 'i').replace(/ö/gi, 'o').replace(/ş/gi, 's').replace(/ü/gi, 'u');
function slug(s: string, taken: (k: string) => boolean): string {
  let b = fold(s).toLowerCase().replace(/\.[a-z0-9]{2,5}$/, '').replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '').slice(0, 30) || 'veri';
  let k = b; let n = 2;
  while (taken(k)) k = `${b.slice(0, 36)}_${n++}`;
  return k;
}

const inp = 'w-full rounded border border-line bg-panel px-2 py-1 text-sm';
function Field({ label, children, hint }: { label: string; children: React.ReactNode; hint?: string }) {
  return <label className="flex flex-col gap-1 text-sm"><span className="font-medium">{label}</span>{children}{hint && <span className="text-xs text-muted">{hint}</span>}</label>;
}
function Mini({ label, onClick, disabled }: { label: string; onClick: () => void; disabled?: boolean }) {
  const sym = label.startsWith('Yukarı') ? '↑' : label.startsWith('Aşağı') ? '↓' : '✕';
  return <button type="button" aria-label={label} title={label} disabled={disabled} onClick={onClick} className="grid h-7 w-7 shrink-0 place-items-center rounded border border-line bg-panel text-sm hover:bg-panel2 disabled:opacity-40">{sym}</button>;
}
function move<T>(a: T[], i: number, d: -1 | 1): T[] { const j = i + d; if (j < 0 || j >= a.length) return a; const c = a.slice(); [c[i], c[j]] = [c[j], c[i]]; return c; }

/** Son çıktıdaki tablo hücrelerini tıklanabilir gösterir; tıklanan hücre kontrol değeri olur. */
function CellPicker({ outputs, analysis, onPick }: { outputs: ReturnType<typeof getState>['outputs']; analysis?: string; onPick: (c: LessonCheck) => void }) {
  const out = (analysis ? latestOutputFor(outputs, analysis) : undefined) ?? [...outputs].reverse().find((o) => !o.hidden && !o.result.error && Object.hasOwn(catalog.analyses, o.analysisId));
  const tables = (out?.result.blocks.filter((b): b is TableBlock => b.type === 'table') ?? []).slice(0, 8);
  if (!out || !tables.length) return <p className="m-0 text-sm text-muted" role="status">Önce bir analiz çalıştırın; çıktısındaki tablolar burada görünür.</p>;
  return (
    <div className="flex max-h-72 flex-col gap-3 overflow-auto rounded border border-line bg-panel2 p-2" data-cell-picker>
      <p className="m-0 text-xs text-muted">Çıktı: <b>{out.title}</b>. Doğru değer yapmak istediğiniz hücreye tıklayın.</p>
      {tables.map((t) => (
        <div key={t.id}>
          <p className="m-0 mb-0.5 break-words text-xs font-medium">{t.title}</p>
          <table className="border-collapse text-xs">
            <thead><tr>{t.columns.map((c) => <th key={c.key} scope="col" className="border border-line px-1.5 py-0.5 text-left font-medium">{c.label}</th>)}</tr></thead>
            <tbody>{t.rows.slice(0, 40).map((r, ri) => (
              <tr key={ri}>{t.columns.map((c) => {
                const n = cellNumber(r[c.key] as never);
                const txt = formatCell(r[c.key] as never, c).text;
                return <td key={c.key} className="border border-line px-1.5 py-0.5">
                  {n !== null && c.type !== 'text'
                    ? <button type="button" data-pick-cell={`${ri}:${c.key}`} title="Kontrol değeri yap" className="w-full rounded px-1 text-right tnum underline decoration-dotted hover:bg-accentsoft" onClick={() => { const ck = checkFromCell(out.analysisId, t, ri, c.key); if (ck) onPick(ck); }}>{txt}</button>
                    : <span>{txt}</span>}
                </td>;
              })}</tr>
            ))}</tbody>
          </table>
        </div>
      ))}
    </div>
  );
}

export function LessonEditorDialog() {
  const open = useStore((s) => s.lesson);
  const curDs = useStore((s) => s.dataset);
  const [d, setD] = useState<Draft>(() => initialDraft(getState().lesson?.pack));
  const [sel, setSel] = useState<number>(-1); // -1: paket bilgileri
  const [err, setErr] = useState<string | null>(null);
  const [info, setInfo] = useState<string | null>(null);
  const [picker, setPicker] = useState(false);
  const fileRef = useRef<HTMLInputElement>(null);
  const dRef = useRef(d);
  dRef.current = d;
  const item = sel >= 0 ? d.items[sel] : undefined;
  const editing = !!open;

  const setItem = (patch: Partial<DItem>) => setD((c) => ({ ...c, items: c.items.map((x, i) => (i === sel ? { ...x, ...patch } : x)) }));
  const addItem = () => setD((c) => {
    let n = c.items.length + 1; const ids = new Set(c.items.map((i) => i.id));
    while (ids.has(`soru_${n}`)) n++;
    const it = emptyItem(`soru_${n}`); it.title = `Soru ${c.items.length + 1}`;
    return { ...c, items: [...c.items, it] };
  });
  const attachCurrent = (c: Draft): { draft: Draft; key: string } | null => {
    const ds = getState().dataset; if (!ds) return null;
    const ex = Object.entries(c.datasets).find(([, v]) => v === ds);
    if (ex) return { draft: c, key: ex[0] };
    const key = slug(ds.sourceFile ?? ds.name, (k) => Object.hasOwn(c.datasets, k));
    return { draft: { ...c, datasets: { ...c.datasets, [key]: ds } }, key };
  };
  const pickDataset = (v: string) => {
    if (v !== '__current__') { setItem({ dataset: v }); return; }
    setD((c) => { const r = attachCurrent(c); if (!r) return c; return { ...r.draft, items: r.draft.items.map((x, i) => (i === sel ? { ...x, dataset: r.key } : x)) }; });
  };
  const addLastAnalysis = () => {
    const last = [...getState().outputs].reverse().find((o) => o.opts && Object.hasOwn(catalog.analyses, o.analysisId));
    if (!last) { toast('Önce bir analiz çalıştırın (çıktı panelinde son analiz kullanılır).', 'info'); return; }
    const opts = JSON.parse(JSON.stringify(last.opts)) as NonNullable<typeof last.opts>;
    const title = catalog.analyses[last.analysisId].title;
    setD((c) => {
      let dd = c; let key = c.items[sel].dataset;
      if (!key) { const r = attachCurrent(c); if (r) { dd = r.draft; key = r.key; } }
      return { ...dd, items: dd.items.map((x, i) => (i === sel ? { ...x, dataset: key, steps: [...x.steps, { text: `${title} analizini çalıştırın.`, action: { analysis: last.analysisId, opts } }] } : x)) };
    });
  };

  const addFromFile = async (file: File) => {
    setErr(null); setInfo(null);
    if (file.size > MAX_FILE_BYTES) { setErr(`Dosya çok büyük (${MAX_FILE_BYTES / 1048576} MB üzeri).`); return; }
    try {
      const { dataset, warnings } = await dataApi.importFile(file);
      const ds: Dataset = { ...dataset, sourceFile: file.name };
      const c = dRef.current;
      const cells = Object.values(c.datasets).reduce((acc, v) => acc + v.rows.length * Math.max(1, v.variables.length), 0) + ds.rows.length * Math.max(1, ds.variables.length);
      if (Object.keys(c.datasets).length >= LESSON_LIMITS.datasets) { setErr(`Pakette en fazla ${LESSON_LIMITS.datasets} veri kümesi olabilir.`); return; }
      if (cells > MAX_CELLS) { setErr(`Paketteki toplam veri çok büyük (en fazla ${MAX_CELLS} hücre).`); return; }
      const key = slug(file.name, (k) => Object.hasOwn(c.datasets, k));
      setD({ ...c, datasets: { ...c.datasets, [key]: ds }, items: sel >= 0 ? c.items.map((x, i) => (i === sel ? { ...x, dataset: key } : x)) : c.items });
      setInfo(`"${file.name}" pakete eklendi (${ds.rows.length} gözlem, ${ds.variables.length} değişken)${sel >= 0 ? ' ve bu soruya atandı' : ''}.${warnings[0] ? ' ' + warnings[0] : ''}`);
    } catch (e) { setErr(`Dosya eklenemedi: ${e instanceof Error ? e.message : String(e)}`); }
  };
  const addCheck = (c: LessonCheck) => setItem({ check: [...(item?.check ?? []), { analysis: c.analysis, table: c.table ?? '', row: c.row ?? '', column: c.column, value: String(c.value), tol: c.tol === undefined ? '' : String(c.tol), label: c.label }] });
  const setCheck = (i: number, patch: Partial<DCheck>) => item && setItem({ check: item.check.map((x, k) => (k === i ? { ...x, ...patch } : x)) });
  const lastOut = useStore((s) => s.outputs);

  const dsEntries = useMemo(() => Object.entries(d.datasets), [d.datasets]);
  const curInPack = curDs ? dsEntries.some(([, v]) => v === curDs) : false;

  const save = () => {
    setErr(null);
    if (!d.title.trim()) { setErr('Paket başlığı boş olamaz.'); setSel(-1); return; }
    const bad = d.items.findIndex((i) => !i.title.trim());
    if (bad >= 0) { setErr(`${bad + 1}. sorunun başlığı boş olamaz.`); setSel(bad); return; }
    const e = saveLessonPack(toPack(d));
    if (e) setErr(e); else closeDialog();
  };

  return (
    <Modal open onClose={closeDialog} title={editing ? 'Ders paketini düzenle' : 'Ders paketi oluştur'} width={1080} tall
      footer={<>
        <span className="mr-auto min-w-0 flex-1 break-words text-sm text-danger" role="alert">{err}</span>
        {!err && info && <span className="mr-auto min-w-0 flex-1 break-words text-sm text-ok" role="status" data-editor-info>{info}</span>}
        <Button variant="primary" onClick={save}>Kaydet (.rders)</Button>
        <Button onClick={closeDialog}>İptal</Button>
      </>}>
      <div className="flex h-full min-h-0 flex-wrap gap-4 lg:flex-nowrap">
        <nav aria-label="Paket öğeleri" className="flex w-full flex-col gap-1.5 lg:w-[16rem] lg:shrink-0">
          <button type="button" aria-current={sel === -1} onClick={() => setSel(-1)} className={`rounded border px-2 py-1.5 text-left text-sm ${sel === -1 ? 'border-accent bg-accentsoft font-medium' : 'border-line bg-panel hover:bg-panel2'}`}>Paket bilgileri</button>
          <ul className="m-0 flex min-h-0 list-none flex-col gap-1 overflow-auto p-0">
            {d.items.map((it, i) => (
              <li key={it.id} className="flex items-center gap-1">
                <button type="button" aria-current={sel === i} onClick={() => setSel(i)} className={`min-w-0 flex-1 truncate rounded border px-2 py-1.5 text-left text-sm ${sel === i ? 'border-accent bg-accentsoft font-medium' : 'border-line bg-panel hover:bg-panel2'}`} title={it.title}>{i + 1}. {it.title || '(başlıksız)'}</button>
                <Mini label={`Yukarı taşı: ${it.title}`} disabled={i === 0} onClick={() => { setD((c) => ({ ...c, items: move(c.items, i, -1) })); setSel(i - 1); }} />
                <Mini label={`Aşağı taşı: ${it.title}`} disabled={i === d.items.length - 1} onClick={() => { setD((c) => ({ ...c, items: move(c.items, i, 1) })); setSel(i + 1); }} />
                <Mini label={`Sil: ${it.title}`} onClick={() => { if (!window.confirm(`"${it.title}" silinsin mi?`)) return; setD((c) => ({ ...c, items: c.items.filter((_, k) => k !== i) })); setSel(-1); }} />
              </li>
            ))}
          </ul>
          <Button onClick={() => { addItem(); setSel(d.items.length); }}>+ Soru ekle</Button>
          {d.items.length >= 200 && <p className="m-0 text-xs text-warn">En fazla 200 öğe.</p>}
        </nav>

        <div className="min-h-0 min-w-0 flex-1 overflow-auto pr-1">
          {sel === -1 && (
            <div className="flex flex-col gap-3">
              <Field label="Paket başlığı"><input className={inp} maxLength={300} value={d.title} onChange={(e) => setD({ ...d, title: e.target.value })} placeholder="İST377 · Uygulama 3 — k Örneklem Testleri" /></Field>
              <Field label="Ders"><input className={inp} maxLength={300} value={d.course} onChange={(e) => setD({ ...d, course: e.target.value })} /></Field>
              <Field label="Hazırlayan"><input className={inp} maxLength={300} value={d.author} onChange={(e) => setD({ ...d, author: e.target.value })} /></Field>
              <Field label="Açıklama (1–3 cümle)"><textarea className={inp} rows={3} maxLength={3000} value={d.description} onChange={(e) => setD({ ...d, description: e.target.value })} /></Field>
              <p className="m-0 text-xs text-muted">Soru eklemek için soldan "+ Soru ekle"yi kullanın. Veri, sorunun veri seçiminden gelir; paketle birlikte kaydedilir.</p>
            </div>
          )}
          {item && (
            <div className="flex flex-col gap-3">
              <div className="grid gap-3 sm:grid-cols-[1fr_12rem]">
                <Field label="Başlık"><input className={inp} maxLength={300} value={item.title} onChange={(e) => setItem({ title: e.target.value })} placeholder="Soru 1 · Kruskal-Wallis" /></Field>
                <Field label="Tür"><select className={inp} value={item.kind} onChange={(e) => setItem({ kind: e.target.value as 'soru' | 'ornek' })}><option value="soru">Soru</option><option value="ornek">Çözümlü örnek</option></select></Field>
              </div>
              <Field label="Bölüm (kenar çubuğunda gruplama)"><input className={inp} maxLength={200} value={item.section} onChange={(e) => setItem({ section: e.target.value })} placeholder="k Bağımsız Örneklem" /></Field>
              <Field label="Soru metni" hint="Düz metin; boş satır yeni paragraf başlatır."><textarea className={inp} rows={5} maxLength={20000} value={item.text} onChange={(e) => setItem({ text: e.target.value })} /></Field>
              <div className="grid gap-3 sm:grid-cols-[1fr_1fr_8rem]">
                <Field label="H0"><input className={inp} maxLength={2000} value={item.h0} onChange={(e) => setItem({ h0: e.target.value })} /></Field>
                <Field label="H1"><input className={inp} maxLength={2000} value={item.h1} onChange={(e) => setItem({ h1: e.target.value })} /></Field>
                <Field label="α"><select className={inp} value={item.alpha} onChange={(e) => setItem({ alpha: e.target.value })}><option value="">—</option><option value="0.001">0,001</option><option value="0.01">0,01</option><option value="0.05">0,05</option><option value="0.1">0,10</option></select></Field>
              </div>
              <Field label="Veri" hint="Soru açılınca bu veri yüklenir.">
                <select className={inp} value={item.dataset} onChange={(e) => pickDataset(e.target.value)}>
                  <option value="">Veri yok (açık veri kalır)</option>
                  {dsEntries.map(([k, v]) => <option key={k} value={k}>{v.sourceFile ?? v.name} ({v.rows.length} gözlem)</option>)}
                  {curDs && !curInPack && <option value="__current__">Şu anki veri: {curDs.sourceFile ?? curDs.name} (pakete ekle)</option>}
                </select>
              </Field>
              <div className="-mt-1 flex flex-wrap items-center gap-2">
                <Button onClick={() => fileRef.current?.click()}>Dosyadan veri ekle (.sav / .xlsx / .csv)…</Button>
                <input ref={fileRef} type="file" accept=".csv,.tsv,.txt,.xlsx,.sav" className="sr-only" tabIndex={-1} aria-label="Veri dosyası seç" data-editor-file
                  onChange={(e) => { const f = e.target.files?.[0]; e.target.value = ''; if (f) void addFromFile(f); }} />
                <span className="text-xs text-muted">Dosya pakete eklenir ve bu soruya atanır.</span>
              </div>

              <fieldset className="flex flex-col gap-2 rounded-md border border-line p-3">
                <legend className="px-1 text-sm font-medium">Adımlar</legend>
                <ol className="m-0 flex list-none flex-col gap-2 p-0">
                  {item.steps.map((st, i) => (
                    <li key={i} className="flex flex-col gap-1 rounded border border-line/70 p-2">
                      <div className="flex items-start gap-1.5">
                        <span className="mt-1 w-5 shrink-0 text-sm text-muted tnum">{i + 1}.</span>
                        <textarea className={inp} rows={2} maxLength={2000} aria-label={`${i + 1}. adım metni`} value={st.text} onChange={(e) => setItem({ steps: item.steps.map((s, k) => (k === i ? { ...s, text: e.target.value } : s)) })} />
                        <Mini label={`Yukarı taşı: ${i + 1}. adım`} disabled={i === 0} onClick={() => setItem({ steps: move(item.steps, i, -1) })} />
                        <Mini label={`Aşağı taşı: ${i + 1}. adım`} disabled={i === item.steps.length - 1} onClick={() => setItem({ steps: move(item.steps, i, 1) })} />
                        <Mini label={`Sil: ${i + 1}. adım`} onClick={() => setItem({ steps: item.steps.filter((_, k) => k !== i) })} />
                      </div>
                      {st.action && (
                        <div className="ml-6 flex flex-wrap items-center gap-2 text-xs text-muted">
                          <span className="break-words">Analiz düğmesi: <b className="font-medium text-fg">{catalog.analyses[st.action.analysis]?.title ?? st.action.analysis}</b> — {Object.entries(st.action.opts).filter(([, v]) => Array.isArray(v) && v.length).map(([k, v]) => `${k}: ${(v as string[]).join(', ')}`).join(' · ')}</span>
                          <button type="button" className="text-accent underline" onClick={() => setItem({ steps: item.steps.map((s, k) => (k === i ? { text: s.text } : s)) })}>Düğmeyi kaldır</button>
                        </div>
                      )}
                    </li>
                  ))}
                </ol>
                <div className="flex flex-wrap gap-2">
                  <Button onClick={addLastAnalysis}>Son çalıştırılan analizi adım olarak ekle</Button>
                  <Button onClick={() => setItem({ steps: [...item.steps, { text: '' }] })} disabled={item.steps.length >= 30}>Metin adımı ekle</Button>
                </div>
              </fieldset>

              <fieldset className="flex flex-col gap-2 rounded-md border border-line p-3">
                <legend className="px-1 text-sm font-medium">Alıştırma kontrolleri (öğrencinin çıktısı otomatik denetlenir)</legend>
                <p className="m-0 text-xs text-muted">En kolay yol: analizi çalıştırın, "Son çıktıdan hücre seç"e basın ve değeri tıklayın. Öğrenci aynı analizi çalıştırınca o hücre okunur ve ✓ / ✗ gösterilir.</p>
                {item.check.map((c, i) => (
                  <div key={i} className="flex flex-col gap-1.5 rounded border border-line/70 p-2" data-editor-check={i}>
                    <div className="flex items-center gap-1.5">
                      <input className={inp} aria-label={`${i + 1}. kontrol adı`} placeholder="Ad (öğrenci görür), ör. p değeri" maxLength={300} value={c.label} onChange={(e) => setCheck(i, { label: e.target.value })} />
                      <Mini label={`Sil: ${i + 1}. kontrol`} onClick={() => item && setItem({ check: item.check.filter((_, k) => k !== i) })} />
                    </div>
                    <div className="grid gap-1.5 sm:grid-cols-2">
                      <label className="flex flex-col gap-0.5 text-xs"><span>Analiz</span>
                        <select className={inp} aria-label={`${i + 1}. kontrol analizi`} value={c.analysis} onChange={(e) => setCheck(i, { analysis: e.target.value })}>
                          {Object.entries(catalog.analyses).map(([id, a]) => <option key={id} value={id}>{a.title}</option>)}
                        </select></label>
                      <label className="flex flex-col gap-0.5 text-xs"><span>Tablo (boş = ilk tablo)</span><input className={inp} maxLength={200} value={c.table} onChange={(e) => setCheck(i, { table: e.target.value })} /></label>
                      <label className="flex flex-col gap-0.5 text-xs"><span>Satır (boş = ilk satır)</span><input className={inp} maxLength={200} value={c.row} onChange={(e) => setCheck(i, { row: e.target.value })} /></label>
                      <label className="flex flex-col gap-0.5 text-xs"><span>Sütun</span><input className={inp} maxLength={200} value={c.column} onChange={(e) => setCheck(i, { column: e.target.value })} /></label>
                      <label className="flex flex-col gap-0.5 text-xs"><span>Doğru değer</span><input className={inp} inputMode="decimal" value={c.value} aria-invalid={parseNumber(c.value) === null} onChange={(e) => setCheck(i, { value: e.target.value })} /></label>
                      <label className="flex flex-col gap-0.5 text-xs"><span>Tolerans (boş = 0,01)</span><input className={inp} inputMode="decimal" value={c.tol} onChange={(e) => setCheck(i, { tol: e.target.value })} /></label>
                    </div>
                  </div>
                ))}
                <div className="flex flex-wrap gap-2">
                  <Button onClick={() => setPicker((v) => !v)} aria-expanded={picker}>{picker ? 'Hücre seçiciyi kapat' : 'Son çıktıdan hücre seç'}</Button>
                  <Button onClick={() => addCheck({ analysis: item.steps.find((s) => s.action)?.action?.analysis ?? Object.keys(catalog.analyses)[0], column: '', value: 0, label: '' })} disabled={item.check.length >= LESSON_LIMITS.check}>Elle kontrol ekle</Button>
                </div>
                {picker && <CellPicker outputs={lastOut} analysis={item.steps.find((s) => s.action)?.action?.analysis} onPick={(c) => { addCheck(c); setPicker(false); }} />}
              </fieldset>

              <Field label="Notlar (Dikkat kutuları)" hint="Her not arasında boş satır bırakın."><textarea className={inp} rows={3} value={item.notesText} onChange={(e) => setItem({ notesText: e.target.value })} /></Field>

              <fieldset className="flex flex-col gap-2 rounded-md border border-line p-3">
                <legend className="px-1 text-sm font-medium">Hocanın R kodu (yalnızca gösterilir, otomatik çalışmaz)</legend>
                {item.rCode.map((c, i) => (
                  <div key={i} className="flex flex-col gap-1">
                    <div className="flex items-center gap-1.5">
                      <input className={inp} maxLength={200} aria-label={`${i + 1}. kod başlığı`} placeholder="Kod başlığı" value={c.title} onChange={(e) => setItem({ rCode: item.rCode.map((x, k) => (k === i ? { ...x, title: e.target.value } : x)) })} />
                      <Mini label={`Sil: ${i + 1}. kod`} onClick={() => setItem({ rCode: item.rCode.filter((_, k) => k !== i) })} />
                    </div>
                    <textarea className={`${inp} font-mono text-xs`} rows={5} spellCheck={false} aria-label={`${i + 1}. kod`} value={c.code} onChange={(e) => setItem({ rCode: item.rCode.map((x, k) => (k === i ? { ...x, code: e.target.value } : x)) })} />
                  </div>
                ))}
                <div><Button onClick={() => setItem({ rCode: [...item.rCode, { title: '', code: '' }] })} disabled={item.rCode.length >= 30}>R kodu ekle</Button></div>
              </fieldset>

              <fieldset className="flex flex-col gap-2 rounded-md border border-line p-3">
                <legend className="px-1 text-sm font-medium">Kontrol değerleri (beklenen sonuçlar)</legend>
                {item.expected.map((e, i) => (
                  <div key={i} className="flex items-center gap-1.5">
                    <input className={inp} aria-label={`${i + 1}. değer adı`} placeholder="Ör. H istatistiği" maxLength={300} value={e.label} onChange={(ev) => setItem({ expected: item.expected.map((x, k) => (k === i ? { ...x, label: ev.target.value } : x)) })} />
                    <input className={inp} aria-label={`${i + 1}. beklenen değer`} placeholder="Ör. 12,34" maxLength={1000} value={e.value} onChange={(ev) => setItem({ expected: item.expected.map((x, k) => (k === i ? { ...x, value: ev.target.value } : x)) })} />
                    <Mini label={`Sil: ${i + 1}. kontrol değeri`} onClick={() => setItem({ expected: item.expected.filter((_, k) => k !== i) })} />
                  </div>
                ))}
                <div><Button onClick={() => setItem({ expected: [...item.expected, { label: '', value: '' }] })} disabled={item.expected.length >= 100}>Kontrol değeri ekle</Button></div>
              </fieldset>

              <Field label="Yorum (öğrenci Yorumu göster düğmesiyle açar)"><textarea className={inp} rows={4} maxLength={20000} value={item.answer} onChange={(e) => setItem({ answer: e.target.value })} /></Field>
            </div>
          )}
        </div>
      </div>
    </Modal>
  );
}
