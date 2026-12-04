/**
 * VERİ KATMANI — arayüz ajanının kullanacağı TEK giriş noktası. Hepsi tarayıcıda çalışır (sunucu yok).
 *
 * İÇE AKTARMA
 *   importFile(file: File, opts?: ImportOptions): Promise<ImportResult>
 *       ImportResult = { dataset: Dataset; warnings: string[]; sheets?: string[]; sheet?: string }
 *       .csv/.tsv/.txt/.xlsx/.sav; ImportOptions = { sheet?: string | number; delimiter?: string; header?: boolean }
 *       Hata: ImportError (message = Türkçe, kullanıcıya gösterilebilir).
 *   listSheets(file: File): Promise<string[]>        // xlsx sayfa seçici için
 *   sampleDataset(): Promise<Dataset>                // public/ornek-veri.csv
 *
 * DIŞA AKTARMA
 *   exportCsv(ds: Dataset, opts?: { semicolon?: boolean; labels?: boolean; bom?: boolean }): Blob
 *   exportSav(ds: Dataset): { blob: Blob; warnings: string[] }
 *   saveProject(p: ProjectFile): Blob
 *   loadProject(file: File): Promise<ProjectFile>    // katı doğrulama; ProjectError fırlatır; hiçbir şey çalıştırılmaz
 *
 * DÖNÜŞÜMLER (hepsi saf: yeni Dataset döner; hata = DataError, Türkçe ileti)
 *   computeVariable(ds, target: string, expression: string, label?: string): Dataset
 *   recodeVariable(ds, source: string, target: string | null, rules: RecodeRule[]): Dataset
 *       RecodeRule = { from: number | string | [lo, hi] | 'missing' | 'else'; to: number | string | 'copy' | 'missing' }
 *   filterCases(ds, expression: string): { dataset; kept; removed; note }    // not: "filter_$: ifade — N gözlem seçildi…"
 *   selectRandom(ds, pct: number, seed?: number): { dataset; kept; removed; note }
 *   sortCases(ds, keys: { name: string; desc?: boolean }[]): Dataset
 *   applySaved(ds, saved: { columns: SavedColumn[] }): Dataset               // R'ın `saved` çıktısı; çakışmada ZRE_2
 *   validateVarName(name: string, existing?: string[]): string | null        // null = geçerli, aksi Türkçe ileti
 *   makeVarName(header: string, existing?: string[]): string
 *
 * DÜZENLEME YARDIMCILARI (değişmez)
 *   insertVariable(ds, index: number, spec?: Partial<Variable>): Dataset
 *   deleteVariable(ds, index): Dataset
 *   updateVariable(ds, index, patch: Partial<Variable>): Dataset
 *   insertCase(ds, index): Dataset
 *   deleteCase(ds, index): Dataset
 *   setCell(ds, row, col, value: CellValue): Dataset
 *
 * KOD ÜRETECİ (src/codegen): generateRunCode(id, opts, ds?) ve generateCallCode(id, opts)
 */
import type { Dataset } from '../engine/types.ts';
import { checkFileSize, ImportError } from './limits.ts';
import { importDelimitedBytes } from './text.ts';
import { importXlsxBytes } from './xlsx.ts';
import { importSavBytes } from './sav.ts';
import { parseImport, parseSheets, type ImportOptions, type ImportResult } from './importCore.ts';

export { ImportError, MAX_CELLS, MAX_FILE_BYTES } from './limits.ts';
export { exportCsv, exportSav, datasetToCsv, type CsvOptions } from './exporters.ts';
export { saveProject, loadProject, validateProject, ProjectError } from './project.ts';
export {
  computeVariable, recodeVariable, filterCases, selectRandom, sortCases, applySaved,
  insertVariable, deleteVariable, updateVariable, insertCase, deleteCase, setCell, DataError,
  type RecodeRule, type RecodeFrom, type RecodeTo, type RowSelection,
} from './transforms.ts';
export { validateVarName, makeVarName } from './names.ts';
export { importDelimitedBytes, importXlsxBytes, importSavBytes };

export type { ImportOptions, ImportResult } from './importCore.ts';

/** Ayrıştırma zaman aşımı: bu sürede bitmezse işçi öldürülür ve Türkçe hata verilir (O4). */
export const IMPORT_TIMEOUT_MS = 30_000;

type WorkerReply = { ok: true; value: unknown } | { ok: false; message: string };

/** Ağır ayrıştırmayı özel Web Worker'da yapar (arayüz donmaz); Worker yoksa (Node testleri) aynı çekirdeği eşzamanlı çalıştırır. */
function inWorker<T>(req: { op: 'import'; name: string; opts: ImportOptions } | { op: 'sheets' }, bytes: Uint8Array, inline: () => T, timeoutMs = IMPORT_TIMEOUT_MS): Promise<T> {
  if (typeof Worker === 'undefined') {
    try { return Promise.resolve(inline()); } catch (e) { return Promise.reject(e); }
  }
  return new Promise<T>((resolve, reject) => {
    let w: Worker;
    try {
      w = new Worker(new URL('./import.worker.ts', import.meta.url), { type: 'module' });
    } catch {
      try { resolve(inline()); } catch (e) { reject(e); }
      return;
    }
    const done = () => { clearTimeout(timer); w.terminate(); };
    const timer = setTimeout(() => {
      done();
      reject(new ImportError(`Dosya ${timeoutMs / 1000} saniyede işlenemedi (çok büyük ya da bozuk olabilir); işlem iptal edildi.`));
    }, timeoutMs);
    w.onmessage = (ev: MessageEvent<WorkerReply>) => {
      done();
      if (ev.data.ok) resolve(ev.data.value as T);
      else reject(new ImportError(ev.data.message));
    };
    w.onerror = (ev) => {
      ev.preventDefault();
      done();
      reject(new ImportError('Dosya okunamadı; bozuk ya da desteklenmeyen bir biçimde olabilir.'));
    };
    w.postMessage({ ...req, bytes }, [bytes.buffer]);
  });
}

async function readBytes(file: File): Promise<Uint8Array> {
  try {
    return new Uint8Array(await file.arrayBuffer());
  } catch {
    throw new ImportError('Dosya okunamadı.');
  }
}

export async function importFile(file: File, opts: ImportOptions = {}): Promise<ImportResult> {
  checkFileSize(file.size);
  const bytes = await readBytes(file);
  return inWorker({ op: 'import', name: file.name, opts }, bytes, () => parseImport(file.name, bytes, opts));
}

export async function listSheets(file: File): Promise<string[]> {
  checkFileSize(file.size);
  const bytes = await readBytes(file);
  return inWorker({ op: 'sheets' }, bytes, () => parseSheets(bytes));
}

interface SampleMeta { variables?: Record<string, { label?: string; measure?: 'scale' | 'ordinal' | 'nominal'; valueLabels?: { value: number | string; label: string }[] }> }

/** Örnek veri: CSV + üst veri (etiket, ölçek, değer etiketleri; r/inst/sample/ornek-veri.meta.json). Üst veri yoksa yalnızca CSV. */
export async function sampleDataset(): Promise<Dataset> {
  const base = (import.meta as unknown as { env?: { BASE_URL?: string } }).env?.BASE_URL ?? '/';
  const res = await fetch(`${base}ornek-veri.csv`);
  if (!res.ok) throw new ImportError('Örnek veri yüklenemedi.');
  const { dataset } = importDelimitedBytes(new Uint8Array(await res.arrayBuffer()), { fileName: 'ornek-veri.csv' });
  let meta: SampleMeta = {};
  try {
    const m = await fetch(`${base}ornek-veri.meta.json`);
    if (m.ok) meta = (await m.json()) as SampleMeta;
  } catch { /* üst veri isteğe bağlı */ }
  const variables = dataset.variables.map((v) => {
    const mv = meta.variables?.[v.name];
    if (!mv) return v;
    return { ...v, label: mv.label ?? v.label, measure: mv.measure ?? v.measure, valueLabels: mv.valueLabels ?? v.valueLabels };
  });
  return { ...dataset, variables, name: 'ornek-veri' };
}
