import { useSyncExternalStore } from 'react';
import { asOutputStyle, type OutputStyle } from '../lib/apa';
import type { AnalysisOptions, Dataset, EngineStatus, LessonPack, OutputItem } from '../engine/types';

/** cell: (row, col) = etkin hücre (bağ noktası); endRow/endCol varsa dikdörtgen seçimin karşı köşesi. */
export type Sel = { kind: 'cell'; row: number; col: number; endRow?: number; endCol?: number } | { kind: 'row'; row: number } | { kind: 'col'; col: number } | null;
export type DialogState =
  | { kind: 'analysis'; id: string; init?: AnalysisOptions }
  | { kind: 'chartbuilder' }
  | { kind: 'lessonlist' } | { kind: 'lessoneditor' } | { kind: 'lessonprint' }
  | { kind: 'compute' } | { kind: 'recode'; same: boolean } | { kind: 'filter' } | { kind: 'sort' } | { kind: 'random' }
  | { kind: 'sheet'; file: File; sheets: string[]; current: string }
  | { kind: 'wizard' } | { kind: 'shortcuts' } | { kind: 'about' } | { kind: 'help'; id: string }
  | { kind: 'valuelabels'; col: number } | { kind: 'missing'; col: number }
  | { kind: 'weight' } | { kind: 'split' } | { kind: 'restructure' } | { kind: 'aggregate' } | { kind: 'transpose' } | { kind: 'duplicates' }
  | { kind: 'defprops' } | { kind: 'tableentry' } | { kind: 'rank' } | { kind: 'binning' }
  | { kind: 'find'; replace: boolean } | { kind: 'gotocase' } | { kind: 'gotovar' }
  | null;
export interface Toast { id: number; text: string; tone: 'info' | 'ok' | 'warn' | 'error'; /** aynı ileti tekrarlandığında sayaç */ count?: number }
export interface DialogMemory { slots: Record<string, string[]>; opts: AnalysisOptions }
export type ThemePref = 'system' | 'light' | 'dark';
export type FontPref = 'small' | 'medium' | 'large';

export interface State {
  dataset: Dataset | null;
  undo: Dataset[];
  redo: Dataset[];
  dirty: boolean;
  outputs: OutputItem[];
  editorCode: string;
  consoleOut: { text: string; error?: boolean } | null;
  engineStatus: EngineStatus;
  busy: { label: string } | null;
  loadingFile: boolean;
  showCode: boolean;
  showLabels: boolean;
  dataTab: 'data' | 'vars' | 'lesson';
  lesson: { pack: LessonPack; warnings: string[]; fileName?: string } | null;
  /** Ders panelinde açık soru (null = soru listesi) */
  lessonItem: string | null;
  lessonDone: Record<string, true>;
  /** Ders paketinden yüklenen veri kümesinin anahtarı */
  lessonDs: string | null;
  sel: Sel;
  theme: ThemePref;
  font: FontPref;
  /** Çıktı stili: SPSS (varsayılan) ya da APA; tablolar, grafikler ve dışa aktarma bunu izler. */
  outputStyle: OutputStyle;
  /** Son başarılı proje kaydı (ms); durum çubuğunda "Kaydedildi" için */
  savedAt: number | null;
  toasts: Toast[];
  memory: Record<string, DialogMemory>;
  sizes: { left: number; mid: number };
  dialog: DialogState;
  selectedOutput: string | null;
}

function ls<T>(k: string, d: T): T {
  try { const v = localStorage.getItem(k); return v === null ? d : (JSON.parse(v) as T); } catch { return d; }
}
export function lsSet(k: string, v: unknown) { try { localStorage.setItem(k, JSON.stringify(v)); } catch { /* özel mod */ } }

const initial: State = {
  dataset: null, undo: [], redo: [], dirty: false,
  outputs: [], editorCode: '# R kodunuzu buraya yazın. Çalıştırmak için Ctrl+Enter.\n',
  consoleOut: null,
  engineStatus: { state: 'idle' },
  busy: null, loadingFile: false,
  showCode: ls('rders-showcode', false),
  showLabels: ls('rders-labels', false),
  dataTab: 'data', sel: null,
  lesson: null, lessonItem: null, lessonDone: {}, lessonDs: null,
  theme: ls<ThemePref>('rders-theme-pref', 'system'),
  font: ls<FontPref>('rders-font', 'medium'),
  outputStyle: asOutputStyle(ls<string>('rders-outputstyle', 'spss')),
  savedAt: null,
  toasts: [],
  memory: ls('rders-memory', {}),
  sizes: ls('rders-sizes', { left: 34, mid: 26 }),
  dialog: null,
  selectedOutput: null,
};

let state = initial;
const subs = new Set<() => void>();
export const getState = () => state;
export function setState(patch: Partial<State> | ((s: State) => Partial<State>)) {
  const p = typeof patch === 'function' ? patch(state) : patch;
  state = { ...state, ...p };
  subs.forEach((f) => f());
}
function subscribe(f: () => void) { subs.add(f); return () => { subs.delete(f); }; }
export function useStore<T>(sel: (s: State) => T): T {
  return useSyncExternalStore(subscribe, () => sel(state), () => sel(initial));
}
