import { lazy, Suspense, useEffect, useRef, useState } from 'react';
import { MenuBar, openFilePicker } from './components/MenuBar';
import { Splitter } from './components/Splitter';
import { StatusChip } from './components/StatusChip';
import { Toasts } from './components/Toasts';
import { IconCode, IconMoon, IconSun } from './components/Icons';
import { Button } from './components/Button';
import { Welcome } from './features/Welcome';
import { FILTER_VAR } from './lib/ext';
import { watchLaunchFiles } from './platform/tauri';
import { applyTheme, cancelRun, doFilter, doSplit, doWeight, getEngine, isDarkNow, openFile, redo, runEditor, saveProject, setFont, setOutputStyle, setShowCode, setShowLabels, setSizes, setTheme, undo, toast } from './state/actions';
import { getState, setState, useStore } from './state/store';

// Ağır ve ilk açılışta gerekmeyen bölümler ayrı parçalarda, ihtiyaç olunca yüklenir.
const ChartBuilderDialog = lazy(() => import('./features/ChartBuilder').then((m) => ({ default: m.ChartBuilderDialog })));
const AnalysisDialog = lazy(() => import('./features/AnalysisDialog').then((m) => ({ default: m.AnalysisDialog })));
const WizardDialog = lazy(() => import('./features/InfoDialogs').then((m) => ({ default: m.WizardDialog })));
const ShortcutsDialog = lazy(() => import('./features/InfoDialogs').then((m) => ({ default: m.ShortcutsDialog })));
const AboutDialog = lazy(() => import('./features/InfoDialogs').then((m) => ({ default: m.AboutDialog })));
const ComputeDialog = lazy(() => import('./features/TransformDialogs').then((m) => ({ default: m.ComputeDialog })));
const RecodeDialog = lazy(() => import('./features/TransformDialogs').then((m) => ({ default: m.RecodeDialog })));
const FilterDialog = lazy(() => import('./features/TransformDialogs').then((m) => ({ default: m.FilterDialog })));
const SortDialog = lazy(() => import('./features/TransformDialogs').then((m) => ({ default: m.SortDialog })));
const RandomDialog = lazy(() => import('./features/TransformDialogs').then((m) => ({ default: m.RandomDialog })));
const WeightDialog = lazy(() => import('./features/DataDialogs').then((m) => ({ default: m.WeightDialog })));
const SplitDialog = lazy(() => import('./features/DataDialogs').then((m) => ({ default: m.SplitDialog })));
const RestructureDialog = lazy(() => import('./features/DataDialogs').then((m) => ({ default: m.RestructureDialog })));
const AggregateDialog = lazy(() => import('./features/DataDialogs').then((m) => ({ default: m.AggregateDialog })));
const TransposeDialog = lazy(() => import('./features/DataDialogs').then((m) => ({ default: m.TransposeDialog })));
const DuplicatesDialog = lazy(() => import('./features/DataDialogs').then((m) => ({ default: m.DuplicatesDialog })));
const DefPropsDialog = lazy(() => import('./features/DataDialogsB').then((m) => ({ default: m.DefPropsDialog })));
const TableEntryDialog = lazy(() => import('./features/DataDialogsB').then((m) => ({ default: m.TableEntryDialog })));
const RankDialog = lazy(() => import('./features/DataDialogsB').then((m) => ({ default: m.RankDialog })));
const BinningDialog = lazy(() => import('./features/DataDialogsB').then((m) => ({ default: m.BinningDialog })));
const MissingDialog = lazy(() => import('./features/VariableView').then((m) => ({ default: m.MissingDialog })));
const ValueLabelsDialog = lazy(() => import('./features/VariableView').then((m) => ({ default: m.ValueLabelsDialog })));
const LessonListDialog = lazy(() => import('./features/LessonDialogs').then((m) => ({ default: m.LessonListDialog })));
const LessonEditorDialog = lazy(() => import('./features/LessonEditor').then((m) => ({ default: m.LessonEditorDialog })));
const LessonPrintDialog = lazy(() => import('./features/LessonPrint').then((m) => ({ default: m.LessonPrintDialog })));
const LessonPanel = lazy(() => import('./features/LessonPanel').then((m) => ({ default: m.LessonPanel })));
const GotoCaseDialog = lazy(() => import('./features/GridDialogs').then((m) => ({ default: m.GotoCaseDialog })));
const GotoVarDialog = lazy(() => import('./features/GridDialogs').then((m) => ({ default: m.GotoVarDialog })));
const FindBar = lazy(() => import('./features/GridDialogs').then((m) => ({ default: m.FindBar })));
const VariableView = lazy(() => import('./features/VariableView').then((m) => ({ default: m.VariableView })));
const DataGrid = lazy(() => import('./features/DataGrid').then((m) => ({ default: m.DataGrid })));
const CodePanel = lazy(() => import('./features/CodePanel').then((m) => ({ default: m.CodePanel })));
const OutputViewer = lazy(() => import('./output/OutputViewer').then((m) => ({ default: m.OutputViewer })));
const Loading = () => <p className="p-3 text-sm text-muted" role="status">Yükleniyor…</p>;

function Dialogs() {
  return <Suspense fallback={null}><DialogsInner /></Suspense>;
}
function DialogsInner() {
  const d = useStore((s) => s.dialog);
  const ds = useStore((s) => s.dataset);
  if (!d) return null;
  switch (d.kind) {
    case 'wizard': return <WizardDialog />;
    case 'shortcuts': return <ShortcutsDialog />;
    case 'about': return <AboutDialog />;
    case 'lessonlist': return <LessonListDialog />;
    case 'lessoneditor': return <LessonEditorDialog />;
    case 'tableentry': return <TableEntryDialog />;
    case 'lessonprint': return <LessonPrintDialog />;
    default: break;
  }
  if (!ds) return null;
  switch (d.kind) {
    case 'chartbuilder': return <ChartBuilderDialog />;
    case 'analysis': return <AnalysisDialog key={d.id} id={d.id} init={d.init} />;
    case 'compute': return <ComputeDialog />;
    case 'recode': return <RecodeDialog same={d.same} key={String(d.same)} />;
    case 'filter': return <FilterDialog />;
    case 'sort': return <SortDialog />;
    case 'random': return <RandomDialog />;
    case 'weight': return <WeightDialog />;
    case 'split': return <SplitDialog />;
    case 'restructure': return <RestructureDialog />;
    case 'aggregate': return <AggregateDialog />;
    case 'transpose': return <TransposeDialog />;
    case 'duplicates': return <DuplicatesDialog />;
    case 'defprops': return <DefPropsDialog />;
    case 'rank': return <RankDialog />;
    case 'binning': return <BinningDialog />;
    case 'gotocase': return <GotoCaseDialog />;
    case 'gotovar': return <GotoVarDialog />;
    case 'valuelabels': return <ValueLabelsDialog col={d.col} key={d.col} />;
    case 'missing': return <MissingDialog col={d.col} key={d.col} />;
    default: return null;
  }
}

function DataPanel() {
  const ds = useStore((s) => s.dataset)!;
  const tab = useStore((s) => s.dataTab);
  const labels = useStore((s) => s.showLabels);
  const hasLesson = useStore((s) => !!s.lesson);
  const findOpen = useStore((s) => s.dialog?.kind === 'find');
  const filterIdx = ds.variables.findIndex((v) => v.name === FILTER_VAR);
  const kept = filterIdx >= 0 ? ds.rows.filter((r) => r[filterIdx] !== 0).length : null;
  const tabBtn = (id: 'data' | 'vars' | 'lesson', label: string) => (
    <button role="tab" aria-selected={tab === id} onClick={() => setState({ dataTab: id })}
      className={`border-b-2 px-3 py-2 text-sm ${tab === id ? 'border-accent font-semibold' : 'border-transparent text-muted hover:text-fg'}`}>{label}</button>
  );
  return (
    <section className="panel-data flex h-full min-h-0 min-w-0 flex-col bg-panel" aria-label="Veri">
      <div role="tablist" className="flex flex-wrap items-center gap-x-1 border-b border-line px-2">
        {tabBtn('data', 'Veri Görünümü')}{tabBtn('vars', 'Değişken Görünümü')}{hasLesson && tabBtn('lesson', 'Ders')}
        <div className="flex-1" />
        {tab === 'data' && <label className="flex items-center gap-1.5 px-2 text-xs"><input type="checkbox" className="accent-[var(--accent)]" checked={labels} onChange={(e) => setShowLabels(e.target.checked)} />Değer etiketlerini göster</label>}
        <span className="truncate px-2 text-xs text-muted tnum" title={ds.sourceFile ?? ds.name}>{ds.sourceFile ?? ds.name} · {ds.rows.length} × {ds.variables.filter((v) => v.name !== FILTER_VAR).length}</span>
      </div>
      {kept !== null && (
        <div className="flex items-center gap-2 border-b border-line bg-warnsoft px-3 py-1 text-xs" role="status">
          <span>Filtre açık: {kept} / {ds.rows.length} gözlem analize girer (üstü çizili gözlemler dışarıda).</span>
          <button className="text-accent underline" onClick={() => doFilter(null)}>Kaldır</button>
        </div>
      )}
      {(ds.weightVar || ds.splitBy) && (
        <div className="flex flex-wrap items-center gap-x-4 gap-y-1 border-b border-line bg-accentsoft px-3 py-1 text-xs" role="status" aria-label="Ağırlık ve bölme durumu">
          {ds.weightVar && <span data-testid="weight-status">Ağırlık: <b>{ds.weightVar}</b> <button className="text-accent underline" onClick={() => doWeight(null)}>Kaldır</button></span>}
          {ds.splitBy && <span data-testid="split-status">Bölünmüş: <b>{ds.splitBy.vars.join(', ')}</b> ({ds.splitBy.mode === 'compare' ? 'grupları karşılaştır' : 'çıktıyı gruplara göre düzenle'}) <button className="text-accent underline" onClick={() => doSplit(null)}>Kaldır</button></span>}
        </div>
      )}
      <div className="relative min-h-0 flex-1" role="tabpanel"><Suspense fallback={<Loading />}>{tab === 'lesson' && hasLesson ? <LessonPanel /> : tab === 'vars' ? <VariableView /> : <DataGrid />}{findOpen && tab === 'data' && <FindBar />}</Suspense></div>
    </section>
  );
}

export default function App() {
  const ds = useStore((s) => s.dataset);
  const showCode = useStore((s) => s.showCode);
  const theme = useStore((s) => s.theme);
  const font = useStore((s) => s.font);
  const sizes = useStore((s) => s.sizes);
  const dataTab = useStore((s) => s.dataTab); // Değişken Görünümü'nde Etiket/Ölçü sütunları görünsün diye panel geçici genişler
  const dirty = useStore((s) => s.dirty);
  const savedAt = useStore((s) => s.savedAt);
  const outputStyle = useStore((s) => s.outputStyle);
  const wrap = useRef<HTMLDivElement>(null);
  const [dragging, setDragging] = useState(false);
  // Dar ekran (telefon): paneller yan yana değil, alttaki sekme çubuğuyla tek tek gösterilir
  const [narrow, setNarrow] = useState(() => typeof window !== 'undefined' && window.matchMedia('(max-width: 760px)').matches);
  const [mobTab, setMobTab] = useState<'data' | 'code' | 'out'>('data');
  const nOut = useStore((st) => st.outputs.length);
  const lastOut = useRef(nOut);
  useEffect(() => {
    const mq = window.matchMedia('(max-width: 760px)');
    const on = () => setNarrow(mq.matches);
    mq.addEventListener('change', on); return () => mq.removeEventListener('change', on);
  }, []);
  useEffect(() => { if (nOut > lastOut.current && narrow) setMobTab('out'); lastOut.current = nOut; }, [nOut, narrow]);

  useEffect(() => { applyTheme(); }, [theme, font]);
  useEffect(() => watchLaunchFiles((f) => void openFile(f)), []); // masaüstü: çift tıklanan/komut satırı dosyası
  useEffect(() => {
    const mq = window.matchMedia('(prefers-color-scheme: dark)');
    const f = () => { if (getState().theme === 'system') applyTheme(); };
    mq.addEventListener('change', f);
    void getEngine(); // R arka planda yüklenir; arayüz beklemez
    return () => mq.removeEventListener('change', f);
  }, []);
  useEffect(() => {
    const h = (e: BeforeUnloadEvent) => { if (getState().dirty) { e.preventDefault(); } };
    window.addEventListener('beforeunload', h);
    return () => window.removeEventListener('beforeunload', h);
  }, [dirty]);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const mod = e.ctrlKey || e.metaKey;
      const t = e.target as HTMLElement;
      const inText = t.closest('input, textarea, select, .cm-editor, [contenteditable="true"]');
      if (mod && e.key.toLowerCase() === 'o') { e.preventDefault(); openFilePicker(); }
      else if (mod && e.key.toLowerCase() === 's') { e.preventDefault(); void saveProject(); }
      else if (mod && e.key.toLowerCase() === 'z' && !inText) { e.preventDefault(); undo(); }
      else if (mod && (e.key.toLowerCase() === 'y' || (e.shiftKey && e.key.toLowerCase() === 'z')) && !inText) { e.preventDefault(); redo(); }
      else if (mod && e.key === 'Enter' && !t.closest('.cm-editor') && getState().showCode) { e.preventDefault(); void runEditor(); }
    };
    const over = (e: DragEvent) => { if (e.dataTransfer?.types.includes('Files')) { e.preventDefault(); setDragging(true); } };
    const leave = (e: DragEvent) => { if (e.relatedTarget === null) setDragging(false); };
    const drop = (e: DragEvent) => { if (e.dataTransfer?.files?.length) { e.preventDefault(); setDragging(false); void openFile(e.dataTransfer.files[0]); } };
    window.addEventListener('keydown', onKey); window.addEventListener('dragover', over); window.addEventListener('dragleave', leave); window.addEventListener('drop', drop);
    return () => { window.removeEventListener('keydown', onKey); window.removeEventListener('dragover', over); window.removeEventListener('dragleave', leave); window.removeEventListener('drop', drop); };
  }, []);

  const dragSplit = (which: 'left' | 'mid') => (dx: number) => {
    const w = wrap.current?.clientWidth ?? 1200; const p = (dx / w) * 100;
    const s = getState().sizes;
    if (which === 'left') setSizes({ ...s, left: Math.max(14, Math.min(70, s.left + p)) });
    else setSizes({ ...s, mid: Math.max(14, Math.min(60, s.mid + p)) });
  };
  const dark = isDarkNow() || theme === 'dark';

  return (
    <div className="app-shell flex h-full flex-col bg-bg text-fg">
      <header className="app-menubar flex flex-wrap items-center gap-x-3 gap-y-1 border-b border-line bg-panel px-3 py-1">
        <span className="mr-1 text-base font-semibold text-accent">R-Ders</span>
        <MenuBar />
        <div className="flex-1" />
        <Button variant={showCode ? 'secondary' : 'ghost'} aria-pressed={showCode} title="R kodu panelini göster/gizle" onClick={() => setShowCode(!showCode)}><IconCode />{showCode ? 'Kodu gizle' : 'Kodu göster'}</Button>
        <label className="flex items-center gap-1 text-xs text-muted">Yazı
          <select aria-label="Yazı boyutu" value={font} onChange={(e) => setFont(e.target.value as 'small' | 'medium' | 'large')} className="rounded border border-line bg-panel px-1 py-1 text-sm text-fg">
            <option value="small">Küçük</option><option value="medium">Orta</option><option value="large">Büyük</option></select></label>
        <label className="flex items-center gap-1 text-xs text-muted">Çıktı stili
          <select aria-label="Çıktı stili" value={outputStyle} onChange={(e) => setOutputStyle(e.target.value === 'apa' ? 'apa' : 'spss')} className="rounded border border-line bg-panel px-1 py-1 text-sm text-fg">
            <option value="spss">SPSS</option><option value="apa">APA</option></select></label>
        <button type="button" aria-label={dark ? 'Açık temaya geç' : 'Koyu temaya geç'} title={dark ? 'Açık tema' : 'Koyu tema'} onClick={() => setTheme(dark ? 'light' : 'dark')}
          className="grid h-8 w-8 place-items-center rounded-md border border-line bg-panel hover:bg-panel2">{dark ? <IconSun /> : <IconMoon />}</button>
        {savedAt !== null && !dirty && <span className="text-xs text-muted" role="status" data-testid="saved-chip">Kaydedildi ✓</span>}
        <StatusChip />
      </header>
      <main ref={wrap} className="app-panels flex min-h-0 flex-1">
        {!ds ? (
          <div className="min-w-0 flex-1"><Welcome /></div>
        ) : narrow ? (
          <div className="flex min-h-0 min-w-0 flex-1 flex-col">
            <div className="min-h-0 flex-1">
              {mobTab === 'data' && <DataPanel />}
              {mobTab === 'code' && <Suspense fallback={<Loading />}><CodePanel /></Suspense>}
              {mobTab === 'out' && <Suspense fallback={<Loading />}><OutputViewer /></Suspense>}
            </div>
            <nav className="mob-tabs flex border-t border-line bg-panel" aria-label="Paneller">
              {([['data', dataTab === 'lesson' ? 'Ders / Veri' : 'Veri'], ['code', 'R kodu'], ['out', nOut ? `Çıktı (${nOut})` : 'Çıktı']] as const).map(([k, label]) => (
                <button key={k} type="button" aria-pressed={mobTab === k} onClick={() => setMobTab(k)}
                  className={`min-h-11 flex-1 text-sm ${mobTab === k ? 'border-t-2 border-accent font-semibold text-accent' : 'text-muted'}`}>{label}</button>
              ))}
            </nav>
          </div>
        ) : (
          <>
            <div style={{ width: `${dataTab === 'vars' ? Math.max(sizes.left, 62) : sizes.left}%` }} className="min-w-0 shrink-0"><DataPanel /></div>
            <Splitter label="Veri ve sonraki panel arası boyut" onDelta={dragSplit('left')} />
            {showCode && (<><div style={{ width: `${sizes.mid}%` }} className="min-w-0 shrink-0"><Suspense fallback={<Loading />}><CodePanel /></Suspense></div><Splitter label="Kod ve çıktı paneli arası boyut" onDelta={dragSplit('mid')} /></>)}
            <div className="min-w-0 flex-1"><Suspense fallback={<Loading />}><OutputViewer /></Suspense></div>
          </>
        )}
      </main>
      <input id="rders-file-input" type="file" hidden accept=".csv,.tsv,.txt,.xlsx,.sav,.rders" aria-label="Dosya seç"
        onChange={(e) => { const f = e.target.files?.[0]; e.target.value = ''; if (f) void openFile(f); }} />
      <Dialogs />
      <Toasts />
      {dragging && <div className="no-print pointer-events-none fixed inset-2 z-[70] grid place-items-center rounded-xl border-2 border-dashed border-accent bg-accentsoft/80 text-lg font-medium">Dosyayı bırakın</div>}
      <BusyBar />
    </div>
  );
}

function BusyBar() {
  const busy = useStore((s) => s.busy);
  const loading = useStore((s) => s.loadingFile);
  if (!busy && !loading) return null;
  return (
    <div className="no-print fixed bottom-3 right-3 z-[65] flex items-center gap-3 rounded-md border border-line bg-panel px-3 py-2 text-sm" role="status">
      <span className="h-2 w-2 rounded-full bg-warn" />{busy?.label ?? 'Dosya okunuyor…'}
      {busy && <Button onClick={() => { void cancelRun(); toast('İptal ediliyor…', 'info', 1500); }}>İptal</Button>}
    </div>
  );
}

