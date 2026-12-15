// R <-> UI JSON sözleşmesi v0.2 (docs/json-sozlesmesi.md) ve veri modeli.
// SAHİPLİK: bu dosya ortak sözleşmedir. Değişiklik gerekiyorsa yalnızca EKLEME yapın.

// ---------- Çıktı blokları ----------
export type ColumnType = 'text' | 'number' | 'integer' | 'pvalue' | 'percent' | 'ci';

export interface Column {
  key: string;
  label: string;
  type: ColumnType;
  digits?: number;
  italic?: boolean;
  /** true: baştaki sıfır yazılmaz (r, β, p, η²) */
  bounded?: boolean;
}

export interface FlaggedCell { v: number | null; flag?: string }
export type Cell = string | number | null | [number | null, number | null] | FlaggedCell;

export interface TableRow {
  [key: string]: Cell | boolean | number | string | undefined;
  _group?: string;
  _indent?: number;
  _bold?: boolean;
  /** Bu satırda sayısal hücreler için sütun digits değerini ezer (ör. N/sd satırı için 0). */
  _digits?: number;
}

export interface TableBlock {
  type: 'table';
  id: string;
  title: string;
  apaNumber?: number;
  columnGroups?: { label: string; span: number }[];
  /** İsteğe bağlı İKİNCİ (üstteki) başlık satırı: columnGroups'un ÜSTÜNDE çizilir (iç içe sütun düzeyleri). Açıklıklar toplamı = sütun sayısı. */
  columnGroups2?: { label: string; span: number }[];
  columns: Column[];
  rows: TableRow[];
  footnotes?: string[];
  note?: string;
}

export type PlotKind = 'histogram' | 'bar' | 'pie' | 'box' | 'scatter' | 'line' | 'qq' | 'scree' | 'errorbar' | 'xy' | 'acf' | 'dendrogram' | 'scattermatrix';

export interface HistogramData { breaks: number[]; counts: number[]; normal?: { x: number[]; y: number[] } | null; mean?: number; sd?: number; n?: number }
export interface BarData { legendTitle?: string; categories: string[]; series: { name: string; values: (number | null)[]; lower?: (number | null)[]; upper?: (number | null)[] }[] }
export interface PieData { categories: string[]; values: number[] }
export interface BoxData { groups: { name: string; min: number; q1: number; median: number; q3: number; max: number; outliers: { value: number; row: number; extreme?: boolean }[] }[] }
export interface ScatterData { legendTitle?: string; series: { name: string; x: number[]; y: number[] }[]; fit?: { x: number[]; y: number[]; label?: string } | null }
export interface LineData { legendTitle?: string; categories: string[]; series: { name: string; values: (number | null)[] }[] }
export interface QQData { theoretical: number[]; sample: number[]; line?: { x: number[]; y: number[] } }
export interface ScreeData { x: number[]; y: number[] }
export interface ErrorBarData { legendTitle?: string; categories: string[]; series: { name: string; mean: (number | null)[]; lower: (number | null)[]; upper: (number | null)[] }[]; note?: string }
export interface XYSeries { name: string; x: (number | null)[]; y: (number | null)[]; mode?: 'line' | 'step' | 'points' | 'linepoints'; dash?: boolean; thin?: boolean; censor?: { x: number[]; y: number[] } }
export interface XYBand { name: string; x: (number | null)[]; lower: (number | null)[]; upper: (number | null)[] }
export interface XYData { series: XYSeries[]; bands?: XYBand[]; hlines?: { y: number; label?: string; dash?: boolean }[]; vlines?: { x: number; label?: string }[]; xCategories?: string[] }
export interface ACFData { lags: number[]; values: (number | null)[]; bound?: number | null }
export interface DendrogramData { labels: string[]; merge: [number, number][]; height: number[]; order: number[] }
export interface ScatterMatrixData { vars: string[]; data: (number | null)[][] }

export interface PlotBlock {
  type: 'plot';
  id: string;
  title: string;
  kind: PlotKind;
  xLabel?: string;
  yLabel?: string;
  data: HistogramData | BarData | PieData | BoxData | ScatterData | LineData | QQData | ScreeData | ErrorBarData | XYData | ACFData | DendrogramData | ScatterMatrixData;
}

export interface HeadingBlock { type: 'heading'; text: string }
export interface TextBlock { type: 'text'; style: 'apa' | 'interpretation' | 'note' | 'console'; text: string }

export interface Assumption { name: string; statistic?: number | null; p?: number | null; passed: boolean; message: string }
export interface AssumptionsBlock { type: 'assumptions'; items: Assumption[] }

export type Block = HeadingBlock | TableBlock | PlotBlock | TextBlock | AssumptionsBlock;

export interface Warning { code: string; message: string }

export type RErrorCode =
  | 'MISSING_PACKAGE' | 'NON_NUMERIC' | 'ALL_NA' | 'TOO_FEW_OBS' | 'SINGULAR_FIT'
  | 'BAD_OPTION' | 'NOT_TWO_LEVELS' | 'CONSTANT' | 'UNKNOWN' | 'CANCELLED' | 'ENGINE';

export interface RError { code: RErrorCode | string; message: string; trMessage?: string; fix?: string }

export interface SavedColumn { name: string; label?: string; measure?: Measure; values: (number | string | null)[] }

export interface AnalysisResult {
  analysis: string;
  title: string;
  /** R'ın ürettiği kendi başına çalışan düz R kodu (öğretim). */
  code?: string;
  blocks: Block[];
  warnings?: Warning[];
  saved?: { columns: SavedColumn[] };
  error?: RError;
}

/** Editörde serbest R kodu çalıştırma sonucu. */
export interface RResult {
  stdout: string;
  stderr: string;
  /** Son değer sözleşmeye uyan bir JSON ise ayrıştırılmış analiz. */
  analysis?: AnalysisResult;
  error?: RError;
}

// ---------- Motor durumu ----------
export type EngineStatus =
  | { state: 'idle' }
  | { state: 'loading'; message: string; progress?: number }
  | { state: 'ready' }
  | { state: 'busy'; message?: string }
  | { state: 'error'; message: string };
export type StatusCallback = (s: EngineStatus) => void;

// ---------- Veri modeli (SPSS Veri / Değişken Görünümü) ----------
export type Measure = 'nominal' | 'ordinal' | 'scale';
export type VarType = 'numeric' | 'string';
export type Role = 'input' | 'target' | 'both' | 'none';

export interface ValueLabel { value: number | string; label: string }

export interface Variable {
  name: string;          // SPSS kuralları: harfle başlar, boşluk yok, ≤64 karakter, benzersiz
  type: VarType;
  label: string;
  valueLabels: ValueLabel[];
  /** Kullanıcı tanımlı eksik değerler (ör. 99, -1) */
  missing: (number | string)[];
  measure: Measure;
  decimals: number;
  width: number;
  role: Role;
}

export type CellValue = string | number | null;

/** Dosyayı Böl (SPLIT FILE): organize = çıktıyı gruplara göre düzenle, compare = grupları karşılaştır. */
export interface SplitSpec { vars: string[]; mode: 'organize' | 'compare' }

export interface Dataset {
  name: string;
  /** İçe aktarılan dosyanın adı (bilgi amaçlı). */
  sourceFile?: string;
  /** Olguları Ağırlıklandır: ağırlık değişkeninin adı (sayısal). Motor her analizde opts[".weight"] olarak geçirir. */
  weightVar?: string;
  /** Dosyayı Böl: 1-3 değişken. Motor her analizi alt grup başına ayrı çalıştırır (r/R/blocks.R). */
  splitBy?: SplitSpec;
  variables: Variable[];
  /** rows[i][j] = i. gözlem, j. değişken. null = sistem eksik değeri. */
  rows: CellValue[][];
}

/** Katalog (shared/katalog.json) tipleri */
export type MeasureSpec = 'any' | Measure | Measure[];
export interface CatalogSlot { id: string; label: string; min: number; max: number; measure: MeasureSpec; paired?: boolean }
export interface CatalogOption {
  id: string; label: string; group: string;
  type: 'bool' | 'enum' | 'multi' | 'number' | 'text';
  default: unknown; choices?: [string, string][]; min?: number; max?: number;
}
export interface CatalogAnalysis { title: string; help: string; slots: CatalogSlot[]; options: CatalogOption[] }
export interface CatalogMenu { id: string; label: string; items: string[] }
export interface Catalog { version: string; menus: CatalogMenu[]; analyses: Record<string, CatalogAnalysis> }

/** Analiz seçenekleri: slot id -> değişken adları, option id -> değer */
export type AnalysisOptions = Record<string, string[] | string | number | boolean | string[]>;

// ---------- Çıktı penceresi ve proje dosyası ----------
export interface OutputItem {
  lessonItemId?: string;
  lessonStep?: number;
  id: string;
  analysisId: string;            // katalog id'si veya 'console'
  title: string;
  opts?: AnalysisOptions;
  /** Kullanıcıya gösterilen rders_run çağrısı */
  callCode?: string;
  result: AnalysisResult;
  createdAt: string;             // ISO
  hidden?: boolean;
  /** Tablo düzenlemeleri (SPSS pivot tablo düzenleyicisi karşılığı): anahtar = result.blocks dizinindeki tablo. Yalnızca görünümü değiştirir; özgün R değerleri result'ta kalır. */
  edits?: Record<string, TableEdit>;
}

/** Bir tablo bloğunun elle düzenlemeleri (docs/cikti-gorunumu.md §6). Koordinatlar ÖZGÜN modeldedir (gizleme/yer değiştirme öncesi). */
export interface TableEdit {
  title?: string;
  /** model sütun dizini -> başlık metni */
  headers?: Record<string, string>;
  /** "<düzey 1|2>:<sıra>" -> üst başlık metni */
  groups?: Record<string, string>;
  /** "<satır>,<sütun>" -> hücre metni (yalnızca görünüm) */
  cells?: Record<string, string>;
  /** sütun anahtarı -> ondalık sayısı (0-10) */
  colDigits?: Record<string, number>;
  /** satır dizini -> ondalık sayısı (0-10) */
  rowDigits?: Record<string, number>;
  hiddenRows?: number[];
  hiddenCols?: number[];
  /** tanımlıysa dipnotların TAMAMININ yerini alır */
  footnotes?: string[];
  /** satırlar ve sütunlar yer değiştirdi */
  pivot?: boolean;
}

export interface ProjectFile {
  format: 'rders';
  version: 1;
  dataset: Dataset;
  outputs: OutputItem[];
  editorCode: string;
  savedAt: string;
}

// ---------- Ders paketi (docs/ders-paketi.md) ----------
export interface LessonStep {
  text: string;
  action?: {
    /** katalog id'si */
    analysis: string;
    /** slot id -> değişken adları, option id -> değer (AnalysisDialog'un kullandığı nesne) */
    opts: AnalysisOptions;
    /** düğme metni, varsayılan "Analizi başlat" */
    label?: string;
  };
}

export interface LessonItem {
  id: string;
  kind: 'soru' | 'ornek';
  title: string;
  section?: string;
  text: string;
  hypotheses?: { h0: string; h1: string };
  alpha?: number;
  /** LessonPack.datasets anahtarı; soru açılınca bu veri yüklenir */
  dataset?: string;
  steps: LessonStep[];
  /** hocanın R kodu: yalnızca gösterilir, asla otomatik çalıştırılmaz */
  rCode?: { title: string; code: string }[];
  notes?: string[];
  expected?: { label: string; value: string }[];
  /** Alıştırma modu: öğrencinin son çıktısındaki tablo hücresi okunup değerle karşılaştırılır (data/lessonCheck.ts). */
  check?: LessonCheck[];
  answer?: string;
}

/** Otomatik denetlenen sonuç hücresi. table/row boşsa: ilk tablo / ilk satır. column: sütun anahtarı ya da başlığı. */
export interface LessonCheck {
  analysis: string;
  table?: string;
  row?: string;
  column: string;
  value: number;
  /** mutlak tolerans, varsayılan 0,01 */
  tol?: number;
  label: string;
}

export interface LessonPack {
  format: 'rders-ders';
  version: 1;
  title: string;
  course?: string;
  author?: string;
  description?: string;
  datasets: Record<string, Dataset>;
  items: LessonItem[];
}

/** app/public/dersler/index.json öğesi */
export interface LessonIndexEntry { file: string; title: string; course: string; description: string; items: number }
