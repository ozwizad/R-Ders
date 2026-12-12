/**
 * Veri/motor/kod-üreteci ajanlarının sağladığı API'lere TEK geçiş noktası.
 * Tüm arayüz bu dosyadan içe aktarır; imzalar değişirse yalnızca burası uyarlanır.
 */
import type { AnalysisOptions, Dataset, ProjectFile, SavedColumn, Variable, CellValue } from '../engine/types';
import type { REngine } from '../engine/REngine';
import * as real from '../data/api';
import { generateRunCode as realGenerateRunCode } from '../codegen/index';
import { createEngine } from '../engine/factory';

export type SortKey = { name: string; order: 'asc' | 'desc' };
/** Yeniden kodlama kuralı (arayüz biçimi). to === null: sistem eksik. Veri katmanı biçimine aşağıda çevrilir. */
export type RecodeRule =
  | { kind: 'value'; value: number | string; to: number | string | null }
  | { kind: 'range'; lo: number | null; hi: number | null; to: number | string | null }
  | { kind: 'missing'; to: number | string | null }
  | { kind: 'else'; to: number | string | null | 'copy' };

export interface DataApi {
  importFile(file: File, opts?: { sheet?: string }): Promise<{ dataset: Dataset; warnings: string[]; sheets?: string[]; sheet?: string }>;
  exportCsv(ds: Dataset, opts?: { labels?: boolean; semicolon?: boolean }): Blob;
  saveProject(p: ProjectFile): Blob;
  loadProject(file: File): Promise<ProjectFile>;
  exportSav(ds: Dataset): { blob: Blob; warnings: string[] };
  computeVariable(ds: Dataset, target: string, expr: string, label?: string): Dataset;
  recodeVariable(ds: Dataset, source: string, target: string | null, rules: RecodeRule[]): Dataset;
  filterCases(ds: Dataset, expr: string): { dataset: Dataset; note: string };
  selectRandom(ds: Dataset, pct: number, seed?: number): { dataset: Dataset; note: string };
  sortCases(ds: Dataset, keys: SortKey[]): Dataset;
  applySaved(ds: Dataset, saved: { columns: SavedColumn[] }): Dataset;
  validateVarName(name: string, existing: string[]): string | null;
  insertVariable(ds: Dataset, index: number, v?: Partial<Variable>): Dataset;
  deleteVariable(ds: Dataset, index: number): Dataset;
  updateVariable(ds: Dataset, index: number, patch: Partial<Variable>): Dataset;
  insertCase(ds: Dataset, index: number): Dataset;
  deleteCase(ds: Dataset, index: number): Dataset;
  setCell(ds: Dataset, row: number, col: number, value: CellValue): Dataset;
  sampleDataset(): Promise<Dataset>;
}

const BIG = 1e300; // açık uçlu aralık için (veri katmanı sonlu sayı ister)
function mapRule(r: RecodeRule): real.RecodeRule {
  const to = (t: number | string | null | 'copy'): real.RecodeTo => (t === null ? 'missing' : t);
  switch (r.kind) {
    case 'value': return { from: r.value, to: to(r.to) };
    case 'range': return { from: [r.lo ?? -BIG, r.hi ?? BIG], to: to(r.to) };
    case 'missing': return { from: 'missing', to: to(r.to) };
    default: return { from: 'else', to: to(r.to) };
  }
}

export const dataApi: DataApi = {
  importFile: (f, o) => real.importFile(f, o),
  exportCsv: (ds, o) => real.exportCsv(ds, o),
  saveProject: (p) => real.saveProject(p),
  loadProject: (f) => real.loadProject(f),
  exportSav: (ds) => real.exportSav(ds),
  computeVariable: (ds, t, e, l) => real.computeVariable(ds, t, e, l),
  recodeVariable: (ds, s, t, rules) => real.recodeVariable(ds, s, t, rules.map(mapRule)),
  filterCases: (ds, e) => real.filterCases(ds, e),
  selectRandom: (ds, p, seed) => real.selectRandom(ds, p, seed),
  sortCases: (ds, keys) => real.sortCases(ds, keys.map((k) => ({ name: k.name, desc: k.order === 'desc' }))),
  applySaved: (ds, s) => real.applySaved(ds, s),
  validateVarName: (n, ex) => real.validateVarName(n, ex),
  insertVariable: (ds, i, v) => real.insertVariable(ds, i, v),
  deleteVariable: (ds, i) => real.deleteVariable(ds, i),
  updateVariable: (ds, i, p) => real.updateVariable(ds, i, p),
  insertCase: (ds, i) => real.insertCase(ds, i),
  deleteCase: (ds, i) => real.deleteCase(ds, i),
  setCell: (ds, r, c, v) => real.setCell(ds, r, c, v),
  sampleDataset: () => real.sampleDataset(),
};

export const generateRunCode: (id: string, opts: AnalysisOptions, ds: Dataset) => string = (id, opts, ds) => realGenerateRunCode(id, opts, ds);
export const makeEngine: () => Promise<REngine> = async () => {
  return createEngine();
};

/** SPSS'in filtre değişkeni: 0 = süzülmüş. Veri katmanı süzülen gözlemleri çıkardığı için normalde yoktur; varsa (ör. eski proje) gri/üstü çizili gösterilir. */
export const FILTER_VAR = 'filter_$';
