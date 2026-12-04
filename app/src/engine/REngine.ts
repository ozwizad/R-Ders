import type { AnalysisOptions, AnalysisResult, Dataset, RResult, StatusCallback } from './types';

export * from './types';

/**
 * K1/K21: tek motor arayüzü. v1.0'da tek gerçek uygulama WebR (web + masaüstü).
 * SAHİPLİK: motor/veri ajanı uygular; arayüz ajanı yalnızca bu arayüzü kullanır.
 */
export interface REngine {
  readonly kind: 'webr';
  init(): Promise<void>;
  /** Veri kümesini WebR'a `veri` adlı data.frame olarak aktarır (kod metniyle DEĞİL, K24).
   *  Ölçek türü, değer etiketleri ve eksik kodlar uygulanmış olarak. */
  setData(ds: Dataset): Promise<void>;
  /** rders_run(id, veri, opts) çağırır. Hata asla fırlatmaz; result.error doldurur. */
  runAnalysis(id: string, opts: AnalysisOptions): Promise<AnalysisResult>;
  /** Editördeki serbest R kodu (WebR sanal alanında). */
  run(code: string): Promise<RResult>;
  /** Çalışan işi iptal eder (worker yeniden başlatılır, son veri yeniden yüklenir). */
  cancel(): Promise<void>;
  onStatus(cb: StatusCallback): () => void;
  dispose(): void;
}
