import type { AnalysisOptions, AnalysisResult, CellValue, Dataset, LessonItem, LessonPack, OutputItem, ProjectFile, RError, TableEdit, Variable } from '../engine/types';
import type { REngine } from '../engine/REngine';
import { dataApi, FILTER_VAR, generateRunCode, makeEngine, type RecodeRule, type SortKey } from '../lib/ext';
import { downloadBlob } from '../lib/download';
import { safeFileName, type OutputStyle } from '../lib/apa';
import { getState, lsSet, setState, type DialogState, type Toast } from './store';
import { MAX_FILE_BYTES } from '../data/limits';
import { fetchLessonPack, parseRdersFile, saveLesson } from '../data/lesson';
import { itemAnalyses } from '../data/lessonCheck';
import { clearProgress, loadProgress, saveProgress } from '../data/lessonProgress';
import { setSplit, setWeight, wrapRunCode } from '../data/prep';
import type { OpResult } from '../data/columns';
import katalog from '../generated/katalog.json';
import type { Catalog } from '../engine/types';

export const catalog = katalog as unknown as Catalog;
const MAX_UNDO = 30;

let toastId = 1;
const toastTimers = new Map<number, ReturnType<typeof setTimeout>>();
/** Bildirim: aynı ileti birikmez (sayaç artar, süre yenilenir). Varsayılan süre: bilgi/ok 3 sn, uyarı/hata 6 sn. */
export function toast(text: string, tone: Toast['tone'] = 'info', ms?: number) {
  const dur = ms ?? (tone === 'warn' || tone === 'error' ? 6000 : 3000);
  const same = getState().toasts.find((t) => t.text === text && t.tone === tone);
  const id = same ? same.id : toastId++;
  if (same) setState((s) => ({ toasts: s.toasts.map((t) => (t.id === id ? { ...t, count: (t.count ?? 1) + 1 } : t)) }));
  else setState((s) => ({ toasts: [...s.toasts.slice(-2), { id, text, tone }] }));
  const old = toastTimers.get(id); if (old) clearTimeout(old);
  if (dur > 0) toastTimers.set(id, setTimeout(() => dismissToast(id), dur)); else toastTimers.delete(id);
}
export function dismissToast(id: number) {
  const t = toastTimers.get(id); if (t) clearTimeout(t); toastTimers.delete(id);
  setState((s) => ({ toasts: s.toasts.filter((x) => x.id !== id) }));
}
const errMsg = (e: unknown) => (e instanceof Error ? e.message : String(e));
export function openDialog(d: DialogState) { setState({ dialog: d }); }
export const closeDialog = () => setState({ dialog: null });

// ---------- Motor ----------
let engine: REngine | null = null;
let enginePromise: Promise<REngine> | null = null;
let synced: Dataset | null = null;
let syncTimer: ReturnType<typeof setTimeout> | undefined;

export function getEngine(): Promise<REngine> {
  if (!enginePromise) {
    enginePromise = makeEngine().then(async (e) => {
      engine = e;
      e.onStatus((st) => setState({ engineStatus: st }));
      e.init().catch((err) => setState({ engineStatus: { state: 'error', message: errMsg(err) } }));
      return e;
    });
    enginePromise.catch((err) => setState({ engineStatus: { state: 'error', message: errMsg(err) } }));
  }
  return enginePromise;
}

async function ensureSynced() {
  const e = await getEngine();
  const ds = getState().dataset;
  if (ds && ds !== synced) { await e.setData(ds); synced = ds; }
}
function scheduleSync() {
  clearTimeout(syncTimer);
  syncTimer = setTimeout(() => { ensureSynced().catch(() => undefined); }, 400);
}

// ---------- Veri değişikliği (geri al / yinele) ----------
export function commit(ds: Dataset) {
  setState((s) => ({
    dataset: ds, undo: s.dataset ? [...s.undo.slice(-(MAX_UNDO - 1)), s.dataset] : s.undo, redo: [], dirty: true,
  }));
  scheduleSync();
}
export function replaceDataset(ds: Dataset | null, opts?: { keepOutputs?: boolean }) {
  setState((s) => ({ dataset: ds, undo: [], redo: [], dirty: false, sel: null, dataTab: 'data', lessonDs: null,
    ...(opts?.keepOutputs ? {} : { lesson: null, lessonItem: null, lessonDone: {} }),
    outputs: opts?.keepOutputs ? s.outputs : [] }));
  synced = null;
  if (ds) scheduleSync();
}
export function undo() {
  const s = getState();
  if (!s.undo.length || !s.dataset) return;
  const prev = s.undo[s.undo.length - 1];
  setState({ dataset: prev, undo: s.undo.slice(0, -1), redo: [...s.redo, s.dataset], dirty: true });
  scheduleSync();
}
export function redo() {
  const s = getState();
  if (!s.redo.length || !s.dataset) return;
  const nxt = s.redo[s.redo.length - 1];
  setState({ dataset: nxt, redo: s.redo.slice(0, -1), undo: [...s.undo, s.dataset], dirty: true });
  scheduleSync();
}

/** Hata fırlatabilecek veri işlemini sarar; Türkçe mesajı bildirim olarak gösterir. */
function guarded<T>(fn: () => T): T | undefined {
  try { return fn(); } catch (e) { toast(errMsg(e), 'error', 7000); return undefined; }
}

// ---------- Dosyalar ----------
const KINDS = /\.(csv|tsv|txt|xlsx|sav|rders)$/i;
export async function openFile(file: File) {
  if (!KINDS.test(file.name)) { toast('Desteklenmeyen dosya türü. .csv, .xlsx, .sav ya da .rders seçin.', 'error'); return; }
  if (file.size > MAX_FILE_BYTES) { toast(`Dosya çok büyük (${MAX_FILE_BYTES / 1048576} MB üzeri).`, 'error'); return; }
  setState({ loadingFile: true });
  try {
    if (/\.rders$/i.test(file.name)) {
      const r = await parseRdersFile(file);
      if (r.kind === 'lesson') { openLesson(r.pack, r.warnings, file.name); return; }
      const p = r.project;
      setState({ outputs: p.outputs ?? [], editorCode: p.editorCode ?? '', lesson: null, lessonItem: null, lessonDone: {} });
      replaceDataset(p.dataset, { keepOutputs: true });
      toast(`"${file.name}" açıldı.`, 'ok');
    } else {
      const res = await dataApi.importFile(file);
      const { dataset } = res;
      const multi = !!res.sheets && res.sheets.length > 1;
      const warnings = multi ? res.warnings.filter((w) => !w.includes('çalışma kitabında')) : res.warnings;
      replaceDataset({ ...dataset, sourceFile: file.name });
      toast(`"${file.name}" açıldı: ${dataset.rows.length} gözlem, ${dataset.variables.length} değişken.`, 'ok');
      warnings.slice(0, 3).forEach((w) => toast(w, 'warn', 8000));
      // Çok sayfalı Excel: ilk sayfa açıldı; hangi sayfanın kullanılacağını sor
      if (multi && res.sheets) openDialog({ kind: 'sheet', file, sheets: res.sheets, current: res.sheet ?? res.sheets[0] });
    }
  } catch (e) { toast(`Dosya açılamadı: ${errMsg(e)}`, 'error', 8000); }
  finally { setState({ loadingFile: false }); }
}

/** Çok sayfalı Excel dosyasında seçilen sayfayı açar (veri kümesinin yerine geçer). */
export async function openSheet(file: File, sheet: string) {
  setState({ loadingFile: true });
  try {
    const { dataset, warnings } = await dataApi.importFile(file, { sheet });
    replaceDataset({ ...dataset, sourceFile: `${file.name} › ${sheet}` });
    toast(`"${sheet}" sayfası açıldı: ${dataset.rows.length} gözlem, ${dataset.variables.length} değişken.`, 'ok');
    warnings.filter((w) => !w.includes('çalışma kitabında')).slice(0, 3).forEach((w) => toast(w, 'warn', 8000));
  } catch (e) { toast(`Sayfa açılamadı: ${errMsg(e)}`, 'error', 8000); }
  finally { setState({ loadingFile: false }); }
}

export async function openSample() {
  setState({ loadingFile: true });
  try { replaceDataset(await dataApi.sampleDataset()); toast('Örnek veri yüklendi.', 'ok'); }
  catch (e) { toast(`Örnek veri yüklenemedi: ${errMsg(e)}`, 'error'); }
  finally { setState({ loadingFile: false }); }
}

export function newDataset() {
  const variables: Variable[] = Array.from({ length: 5 }, (_, i) => ({
    name: `degisken${i + 1}`, type: 'numeric', label: '', valueLabels: [], missing: [], measure: 'scale', decimals: 2, width: 8, role: 'input',
  }));
  replaceDataset({ name: 'Adsız', variables, rows: Array.from({ length: 20 }, () => variables.map(() => null)) });
}

export function datasetBaseName(): string {
  const ds = getState().dataset;
  return safeFileName((ds?.sourceFile ?? ds?.name ?? 'rders').replace(/\.[^.]+$/, ''), 'rders');
}

export async function saveProject() {
  const s = getState();
  if (!s.dataset) return;
  try {
    const p: ProjectFile = { format: 'rders', version: 1, dataset: s.dataset, outputs: s.outputs, editorCode: s.editorCode, savedAt: new Date().toISOString() };
    if (await downloadBlob(dataApi.saveProject(p), `${datasetBaseName()}.rders`)) setState({ dirty: false, savedAt: Date.now() }); // sessiz: durum çubuğunda "Kaydedildi"
  } catch (e) { toast(errMsg(e), 'error', 7000); }
}
export async function exportData(kind: 'csv' | 'sav') {
  const ds = getState().dataset;
  if (!ds) return;
  try {
    if (kind === 'sav') {
      const r = dataApi.exportSav(ds); if (await downloadBlob(r.blob, `${datasetBaseName()}.sav`)) r.warnings.slice(0, 3).forEach((w) => toast(w, 'warn', 8000));
    } else await downloadBlob(dataApi.exportCsv(ds), `${datasetBaseName()}.csv`);
  } catch (e) { toast(errMsg(e), 'error', 7000); }
}

// ---------- Düzenleme ----------
export function coerceCell(v: Variable, raw: string): { ok: true; value: CellValue } | { ok: false; error: string } {
  const t = raw.trim();
  if (t === '') return { ok: true, value: null };
  if (v.type === 'string') return { ok: true, value: raw };
  const n = Number(t.replace(',', '.'));
  if (!Number.isFinite(n)) return { ok: false, error: `"${v.name}" sayısal bir değişken; "${t}" bir sayı değil.` };
  return { ok: true, value: n };
}

export function editCell(row: number, col: number, raw: string): boolean {
  const ds = getState().dataset;
  if (!ds) return false;
  const c = coerceCell(ds.variables[col], raw);
  if (!c.ok) { toast(c.error, 'warn'); return false; }
  if (ds.rows[row]?.[col] === c.value) return true;
  const out = guarded(() => dataApi.setCell(ds, row, col, c.value));
  if (out) commit(out);
  return !!out;
}
export function addVariable(index?: number) {
  const ds = getState().dataset; if (!ds) return;
  const i = index ?? ds.variables.length;
  const names = ds.variables.map((v) => v.name);
  let k = ds.variables.length + 1; while (names.includes(`degisken${k}`)) k++;
  const out = guarded(() => dataApi.insertVariable(ds, i, { name: `degisken${k}` }));
  if (out) { commit(out); setState({ sel: { kind: 'col', col: i } }); }
}
export function addCase(index?: number) {
  const ds = getState().dataset; if (!ds) return;
  const i = index ?? ds.rows.length;
  const out = guarded(() => dataApi.insertCase(ds, i));
  if (out) { commit(out); setState({ sel: { kind: 'row', row: i } }); }
}
export function deleteSelection() {
  const { dataset: ds, sel } = getState();
  if (!ds || !sel) { toast('Silmek için bir satır numarası ya da sütun başlığı seçin.', 'info'); return; }
  if (sel.kind === 'col') { const out = guarded(() => dataApi.deleteVariable(ds, sel.col)); if (out) { commit(out); setState({ sel: null }); } }
  else if (sel.kind === 'row') { const out = guarded(() => dataApi.deleteCase(ds, sel.row)); if (out) { commit(out); setState({ sel: null }); } }
  else toast('Hücre silinemez; satır numarasını ya da sütun başlığını seçin.', 'info');
}
export function updateVariable(col: number, patch: Partial<Variable>): string | null {
  const ds = getState().dataset; if (!ds) return null;
  try { commit(dataApi.updateVariable(ds, col, patch)); return null; } catch (e) { return errMsg(e); }
}

// ---------- Dönüştür / Veri ----------
export function doCompute(target: string, expr: string, label?: string): string | null {
  const ds = getState().dataset; if (!ds) return 'Veri yok.';
  try { commit(dataApi.computeVariable(ds, target, expr, label)); return null; } catch (e) { return errMsg(e); }
}
export function validateCompute(expr: string, target: string): string | null {
  const ds = getState().dataset; if (!ds) return null;
  if (!expr.trim()) return null;
  try { dataApi.computeVariable({ ...ds, rows: ds.rows.slice(0, 30) }, target || '__gecici', expr); return null; } catch (e) { return errMsg(e); }
}
export function doRecode(source: string, target: string | null, rules: RecodeRule[]): string | null {
  const ds = getState().dataset; if (!ds) return 'Veri yok.';
  try { commit(dataApi.recodeVariable(ds, source, target, rules)); return null; } catch (e) { return errMsg(e); }
}
export function doFilter(expr: string | null): string | null {
  const ds = getState().dataset; if (!ds) return 'Veri yok.';
  try {
    if (expr === null) {
      const i = ds.variables.findIndex((v) => v.name === FILTER_VAR);
      if (i >= 0) commit(dataApi.deleteVariable(ds, i));
      return null;
    }
    const r = dataApi.filterCases(ds, expr); commit(r.dataset); toast(r.note, 'ok', 7000); return null;
  } catch (e) { return errMsg(e); }
}
export function doRandom(pct: number, seed?: number): string | null {
  const ds = getState().dataset; if (!ds) return 'Veri yok.';
  try { const r = dataApi.selectRandom(ds, pct, seed); commit(r.dataset); toast(r.note, 'ok', 7000); return null; } catch (e) { return errMsg(e); }
}
export function doSort(keys: SortKey[]): string | null {
  const ds = getState().dataset; if (!ds) return 'Veri yok.';
  try { commit(dataApi.sortCases(ds, keys)); return null; } catch (e) { return errMsg(e); }
}

// ---------- Veri ajanı: ağırlık, bölme, yeniden yapılandırma vb. (hepsi geri alınabilir) ----------
/** Bir veri işleminin sonucunu uygular (tek geri al adımı). Hata iletisi ya da null döner. */
export function applyOp(label: string, run: (ds: Dataset) => OpResult): string | null {
  const ds = getState().dataset; if (!ds) return 'Veri yok.';
  try {
    const r = run(ds);
    commit(r.dataset);
    setState({ sel: null });
    toast(r.note ? `${label}: ${r.note}` : `${label} tamamlandı.`, 'ok', 6000);
    return null;
  } catch (e) { return errMsg(e); }
}
/** Üretilen R kodunu düzenleyiciye yapıştırır (çalıştırmaz). */
export function pasteOpCode(code: string) { pasteCode(code); toast('Kod düzenleyiciye yapıştırıldı.', 'ok'); }
export function doWeight(name: string | null): string | null {
  const ds = getState().dataset; if (!ds) return 'Veri yok.';
  try { commit(setWeight(ds, name)); toast(name === null ? 'Ağırlıklandırma kapatıldı.' : `Olgular "${name}" değişkenine göre ağırlıklandırıldı.`, 'ok'); return null; } catch (e) { return errMsg(e); }
}
export function doSplit(spec: { vars: string[]; mode: 'organize' | 'compare' } | null): string | null {
  const ds = getState().dataset; if (!ds) return 'Veri yok.';
  try { commit(setSplit(ds, spec)); toast(spec === null ? 'Dosya bölme kapatıldı.' : `Dosya bölündü: ${spec.vars.join(', ')}.`, 'ok'); return null; } catch (e) { return errMsg(e); }
}
/** Tablodan Veri Gir: veri yoksa yeni veri kümesi olur, varsa onun yerine geçer (geri alınabilir). */
export function adoptDataset(label: string, r: OpResult): void {
  if (getState().dataset) { commit(r.dataset); setState({ sel: null, dataTab: 'data' }); } else replaceDataset(r.dataset);
  toast(r.note ? `${label}: ${r.note}` : `${label} tamamlandı.`, 'ok', 6000);
}

// ---------- Analiz ----------
let runToken = 0;
function newItem(partial: Omit<OutputItem, 'id' | 'createdAt'>): OutputItem {
  return { ...partial, id: `o${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`, createdAt: new Date().toISOString() };
}
function pushOutput(item: OutputItem) {
  setState((s) => {
    const showAll = s.dataTab === 'lesson' && (item.lessonStep === undefined || item.lessonItemId !== s.lessonItem);
    return { outputs: [...s.outputs, item], selectedOutput: item.id, ...(showAll ? { dataTab: 'out' as const } : {}) };
  });
}
const errResult = (analysis: string, title: string, e: RError): AnalysisResult => ({ analysis, title, blocks: [], error: e });

export function previewCode(id: string, opts: AnalysisOptions): string {
  const ds = getState().dataset;
  if (!ds) return '';
  try { return wrapRunCode(generateRunCode(id, opts, ds), ds); } catch (e) { return `# Kod önizlemesi üretilemedi: ${errMsg(e)}`; }
}

export async function runAnalysis(id: string, opts: AnalysisOptions, lessonStep?: number) {
  const s = getState();
  if (!s.dataset) return;
  const lessonItemId = s.lesson ? s.lessonItem ?? undefined : undefined;
  const title = catalog.analyses[id]?.title ?? id;
  const my = ++runToken;
  setState({ busy: { label: `${title} çalışıyor…` } });
  const callCode = previewCode(id, opts);
  try {
    await ensureSynced();
    const e = await getEngine();
    const result = await e.runAnalysis(id, opts);
    if (my !== runToken) return; // iptal edildi
    if (result.saved?.columns?.length && !result.error) {
      const ds = getState().dataset;
      if (ds) { const out = guarded(() => dataApi.applySaved(ds, result.saved!)); if (out) commit(out); }
    }
    pushOutput(newItem({ lessonItemId, lessonStep, analysisId: id, title: result.error ? title : (result.title || title), opts, callCode, result }));
    if (!result.error && s.lesson === getState().lesson && lessonItemId === getState().lessonItem) markLessonDone(id);
  } catch (e) {
    if (my !== runToken) return;
    pushOutput(newItem({ lessonItemId, lessonStep, analysisId: id, title, opts, callCode, result: errResult(id, title, { code: 'ENGINE', message: errMsg(e), trMessage: 'Motor bir hata verdi.', fix: 'Sayfayı yenileyip tekrar deneyin.' }) }));
  } finally { if (my === runToken) setState({ busy: null }); }
}

export async function runEditor(code?: string) {
  const s = getState();
  const src = (code ?? s.editorCode).trim();
  if (!src) return;
  if (s.busy) { toast('Önce çalışan işin bitmesini bekleyin ya da İptal edin.', 'info'); return; }
  const my = ++runToken;
  setState({ busy: { label: 'R kodu çalışıyor…' } });
  try {
    await ensureSynced();
    const e = await getEngine();
    const r = await e.run(src);
    if (my !== runToken) return;
    if (r.analysis) {
      pushOutput(newItem({ analysisId: r.analysis.analysis, title: r.analysis.title, callCode: src, result: r.analysis }));
      setState({ consoleOut: { text: r.stdout || 'Tamamlandı.' } });
    } else if (r.error) {
      setState({ consoleOut: { text: r.error.trMessage || r.error.message, error: true } });
      pushOutput(newItem({ analysisId: 'console', title: 'R konsolu', callCode: src, result: errResult('console', 'R konsolu', r.error) }));
    } else {
      const text = [r.stdout, r.stderr].filter(Boolean).join('\n');
      setState({ consoleOut: { text: text || '(çıktı yok)' } });
      if (text.trim()) pushOutput(newItem({ analysisId: 'console', title: 'R konsolu', callCode: src, result: { analysis: 'console', title: 'R konsolu', blocks: [{ type: 'text', style: 'console', text }] } }));
    }
  } catch (e) {
    setState({ consoleOut: { text: errMsg(e), error: true } });
  } finally { if (my === runToken) setState({ busy: null }); }
}

export async function cancelRun() {
  runToken++;
  // Motor yeniden başlayana kadar "meşgul" kal: bu sırada gönderilen bir çalıştırma isteği kaybolup sonsuza dek beklerdi.
  setState({ busy: { label: 'R motoru yeniden başlatılıyor…' } });
  synced = null; // motor yeniden başlar: veri tekrar yüklenecek
  try { await (await getEngine()).cancel(); toast('İşlem iptal edildi.', 'info'); }
  catch (e) { toast(errMsg(e), 'error'); }
  finally { setState({ busy: null }); }
  scheduleSync();
}

export function pasteCode(code: string) {
  setState((s) => ({ editorCode: s.editorCode.trim() ? `${s.editorCode.replace(/\s+$/, '')}\n\n${code}\n` : `${code}\n`, dataTab: 'code' }));
}

// ---------- Çıktı ----------
export function removeOutput(id: string) { setState((s) => ({ outputs: s.outputs.filter((o) => o.id !== id) })); }
export function toggleOutputHidden(id: string) { setState((s) => ({ outputs: s.outputs.map((o) => (o.id === id ? { ...o, hidden: !o.hidden } : o)) })); }
export function moveOutput(id: string, dir: -1 | 1) {
  setState((s) => {
    const i = s.outputs.findIndex((o) => o.id === id); const j = i + dir;
    if (i < 0 || j < 0 || j >= s.outputs.length) return {};
    const a = s.outputs.slice(); [a[i], a[j]] = [a[j], a[i]]; return { outputs: a };
  });
}
export function clearOutputs() { setState({ outputs: [] }); }

// ---- Tablo düzenleme (SPSS pivot tablo düzenleyicisi karşılığı): her tablo için ayrı geri al / yinele geçmişi ----
const tableHist = new Map<string, { past: (TableEdit | undefined)[]; future: (TableEdit | undefined)[] }>();
const histKey = (itemId: string, blockIndex: number) => `${itemId}:${blockIndex}`;
function writeTableEdit(itemId: string, blockIndex: number, next: TableEdit | undefined) {
  setState((s) => ({
    dirty: true,
    outputs: s.outputs.map((o) => {
      if (o.id !== itemId) return o;
      const edits = { ...(o.edits ?? {}) };
      if (next) edits[String(blockIndex)] = next; else delete edits[String(blockIndex)];
      const { edits: _old, ...rest } = o; void _old;
      return Object.keys(edits).length ? { ...rest, edits } : rest;
    }),
  }));
}
export function getTableEdit(itemId: string, blockIndex: number): TableEdit | undefined {
  return getState().outputs.find((o) => o.id === itemId)?.edits?.[String(blockIndex)];
}
/** Tek geri alınabilir düzenleme adımı; next undefined = tüm düzenlemeler kaldırıldı (Özgün haline döndür). */
export function setTableEdit(itemId: string, blockIndex: number, next: TableEdit | undefined) {
  const cur = getTableEdit(itemId, blockIndex);
  if (JSON.stringify(cur) === JSON.stringify(next)) return;
  const k = histKey(itemId, blockIndex);
  const h = tableHist.get(k) ?? { past: [], future: [] };
  h.past = [...h.past.slice(-49), cur]; h.future = [];
  tableHist.set(k, h);
  writeTableEdit(itemId, blockIndex, next);
}
export function tableEditHistory(itemId: string, blockIndex: number) {
  const h = tableHist.get(histKey(itemId, blockIndex));
  return { canUndo: !!h?.past.length, canRedo: !!h?.future.length };
}
export function undoTableEdit(itemId: string, blockIndex: number) {
  const h = tableHist.get(histKey(itemId, blockIndex)); if (!h?.past.length) return;
  const cur = getTableEdit(itemId, blockIndex);
  const prev = h.past[h.past.length - 1]; h.past = h.past.slice(0, -1); h.future = [...h.future, cur];
  writeTableEdit(itemId, blockIndex, prev);
}
export function redoTableEdit(itemId: string, blockIndex: number) {
  const h = tableHist.get(histKey(itemId, blockIndex)); if (!h?.future.length) return;
  const cur = getTableEdit(itemId, blockIndex);
  const nxt = h.future[h.future.length - 1]; h.future = h.future.slice(0, -1); h.past = [...h.past, cur];
  writeTableEdit(itemId, blockIndex, nxt);
}

// ---------- Ayarlar ----------
export function setTheme(t: 'system' | 'light' | 'dark') { setState({ theme: t }); lsSet('rders-theme-pref', t); applyTheme(); }
export function setOutputStyle(v: OutputStyle) { setState({ outputStyle: v }); lsSet('rders-outputstyle', v); }
export function setFont(f: 'small' | 'medium' | 'large') { setState({ font: f }); lsSet('rders-font', f); applyTheme(); }
export function isDarkNow(): boolean {
  const t = getState().theme;
  return t === 'dark' || (t === 'system' && window.matchMedia('(prefers-color-scheme: dark)').matches);
}
export function applyTheme() {
  document.documentElement.classList.toggle('dark', isDarkNow());
  document.documentElement.dataset.font = getState().font;
  try { localStorage.setItem('rders-theme', isDarkNow() ? 'dark' : 'light'); } catch { /* */ }
}

export function setShowLabels(v: boolean) { setState({ showLabels: v }); lsSet('rders-labels', v); }
export function setSizes(sz: { left: number; mid: number }) { setState({ sizes: sz }); lsSet('rders-sizes', sz); }
export function saveMemory(id: string, m: { slots: Record<string, string[]>; opts: AnalysisOptions }) {
  setState((s) => { const memory = { ...s.memory, [id]: m }; lsSet('rders-memory', memory); return { memory }; });
}

// ---------- Ders paketi ----------
const errText = errMsg;

/** Paketi açar: ilk veri kümesini yükler, Ders sekmesini seçer. */
export function openLesson(pack: LessonPack, warnings: string[], fileName?: string) {
  const firstKey = pack.items.find((i) => i.dataset)?.dataset ?? Object.keys(pack.datasets)[0];
  if (firstKey) replaceDataset(pack.datasets[firstKey]);
  else if (!getState().dataset) newDataset();
  setState({
    lesson: { pack, warnings, fileName }, lessonItem: pack.items[0]?.id ?? null,
    outputs: [], lessonDone: loadProgress(pack.title, pack.items.map((i) => i.id)),
    dataTab: 'lesson', lessonDs: firstKey ?? null,
  });
  warnings.slice(0, 3).forEach((w) => toast(w, 'warn', 9000));
  if (warnings.length > 3) toast(`Ayrıca ${warnings.length - 3} uyarı daha var (Ders sekmesinde).`, 'warn', 9000);
}

export async function openBuiltinLesson(file: string) {
  setState({ loadingFile: true });
  try { const r = await fetchLessonPack(file); openLesson(r.pack, r.warnings, file); }
  catch (e) { toast(`Ders paketi açılamadı: ${errText(e)}`, 'error', 8000); }
  finally { setState({ loadingFile: false }); }
}

export function closeLesson() { setState({ lesson: null, lessonItem: null, lessonDone: {}, lessonDs: null, dataTab: 'data' }); }

/** Soruyu açar (null: listeye dön). Veri değiştirilmişse yükleme öncesi onay sorar; vazgeçilirse soru açılmaz. */
export function selectLessonItem(id: string | null): boolean {
  const { lesson, lessonDs, dirty } = getState();
  if (!lesson || getState().busy) return false;
  if (id === null) { setState({ lessonItem: null }); return true; }
  const item = lesson.pack.items.find((i) => i.id === id);
  if (!item) return false;
  if (item.dataset && item.dataset !== lessonDs) {
    if (dirty && !window.confirm('Veride kaydedilmemiş değişiklikler var. Bu soru kendi verisini yükleyecek; devam edilsin mi?')) return false;
    replaceDataset(lesson.pack.datasets[item.dataset], { keepOutputs: true });
    setState({ lessonDs: item.dataset, dataTab: 'lesson' });
  }
  setState({ lessonItem: id });
  return true;
}

export function markLessonDone(analysisId: string) {
  const { lesson, lessonItem } = getState();
  if (!lesson || !lessonItem) return;
  const item = lesson.pack.items.find((i) => i.id === lessonItem);
  if (item && itemAnalyses(item).has(analysisId)) {
    const outputs = getState().outputs.filter((o) => o.lessonItemId === lessonItem && !o.result.error);
    const complete = item.steps.every(({ action }, index) => {
      if (!action) return true;
      const unique = item.steps.filter((st) => st.action?.analysis === action.analysis).length === 1;
      return outputs.some((o) => o.analysisId === action.analysis &&
        (o.lessonStep === index || (unique && o.lessonStep === undefined)));
    });
    if (!complete) return;
    setState((s) => ({ lessonDone: { ...s.lessonDone, [lessonItem]: true } }));
    saveProgress(lesson.pack.title, getState().lessonDone);
  }
}

/** "İlerlemeyi sıfırla": tamamlanma işaretlerini (ve kalıcı kaydı) siler. */
export function resetLessonProgress() {
  const { lesson } = getState();
  if (!lesson) return;
  if (!window.confirm('Bu ders paketindeki tamamlanma işaretleri silinsin mi?')) return;
  clearProgress(lesson.pack.title);
  setState({ lessonDone: {} });
  toast('İlerleme sıfırlandı.', 'info');
}

export function lessonAction(analysis: string, opts: AnalysisOptions, step: number) {
  openDialog({ kind: 'analysis', id: analysis, init: opts, step });
}

export function lessonItemById(id: string | null): LessonItem | undefined {
  return id ? getState().lesson?.pack.items.find((i) => i.id === id) : undefined;
}

/** Hoca düzenleyicisinden: paketi doğrulayıp indirir, açık ders paketini günceller. */
export function saveLessonPack(pack: LessonPack): string | null {
  try {
    const blob = saveLesson(pack);
    void downloadBlob(blob, `${safeFileName(pack.title, 'ders-paketi')}.rders`).catch((e) => toast(errMsg(e), 'error', 7000));
    const copy = JSON.parse(JSON.stringify(pack)) as LessonPack;
    const valid = new Set(copy.items.map((i) => i.id));
    const done: Record<string, true> = {};
    for (const k of Object.keys(getState().lessonDone)) if (valid.has(k)) done[k] = true;
    saveProgress(copy.title, done);
    setState((s) => ({ lesson: { pack: copy, warnings: [], fileName: s.lesson?.fileName }, lessonItem: null, lessonDone: done, dataTab: s.dataset ? 'lesson' : s.dataTab }));
    toast('Ders paketi kaydedildi.', 'ok');
    return null;
  } catch (e) { return errText(e); }
}
