import type { AnalysisOptions, AnalysisResult, Dataset, EngineStatus, RResult, StatusCallback } from '../types';
import type { REngine } from '../REngine';
import { StatusBus } from '../statusBus';
import type { WorkerRequest, WorkerResponse, WorkerValue } from './protocol';

type Pending = { resolve: (v: WorkerValue) => void; reject: (e: Error) => void };
type DistributiveOmit<T, K extends keyof never> = T extends unknown ? Omit<T, K> : never;

const BASE_RAW = (import.meta as unknown as { env: { BASE_URL: string } }).env.BASE_URL;
// Göreli taban ('./') ile derlenince worker kendi klasörüne göre çözmesin: sayfanın adresine göre mutlak yap
const BASE = typeof location !== 'undefined' ? new URL(BASE_RAW, location.href).href : BASE_RAW;

class CancelledError extends Error {}

/** WebR adaptörü: tüm iş webr.worker.ts içinde (K5). Hata fırlatmaz (init hariç): sonuç nesnesine yazar. */
export class WebREngine implements REngine {
  readonly kind = 'webr' as const;
  private worker: Worker | null = null;
  private seq = 0;
  private pending = new Map<number, Pending>();
  private bus = new StatusBus();
  private lastData: Dataset | null = null;
  private initPromise: Promise<void> | null = null;
  private busyCount = 0;

  onStatus(cb: StatusCallback) {
    return this.bus.on(cb);
  }

  private spawn() {
    const w = new Worker(new URL('./webr.worker.ts', import.meta.url), { type: 'module' });
    w.onmessage = (ev: MessageEvent<WorkerResponse>) => this.onMessage(ev.data);
    w.onerror = (e) => {
      const msg = e.message || 'R işçisi beklenmedik şekilde durdu.';
      this.bus.emit({ state: 'error', message: msg });
      this.failAll(new Error(msg));
    };
    this.worker = w;
  }

  private failAll(err: Error) {
    this.pending.forEach((p) => p.reject(err));
    this.pending.clear();
  }

  private call(req: DistributiveOmit<WorkerRequest, 'id'>): Promise<WorkerValue> {
    if (!this.worker) this.spawn();
    const id = ++this.seq;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.worker!.postMessage({ ...req, id });
    });
  }

  private onMessage(m: WorkerResponse) {
    if (m.kind === 'status') {
      // Çalışırken gelen 'ready' durumunu busy üzerine yazma
      if (m.status.state === 'ready' && this.busyCount > 0) return;
      return this.bus.emit(m.status as EngineStatus);
    }
    const p = this.pending.get(m.id);
    if (!p) return;
    this.pending.delete(m.id);
    if (m.ok) p.resolve(m.value);
    else p.reject(new Error(m.message));
  }

  init(): Promise<void> {
    this.initPromise ??= this.call({ type: 'init', base: BASE }).then(
      () => undefined,
      (e) => {
        this.initPromise = null;
        if (e instanceof CancelledError) throw e;
        this.bus.emit({ state: 'error', message: e instanceof Error ? e.message : String(e) });
        throw e;
      },
    );
    return this.initPromise;
  }

  async setData(ds: Dataset): Promise<void> {
    this.lastData = ds;
    await this.init();
    await this.call({ type: 'setData', ds });
  }

  private async busy<T>(message: string, fn: () => Promise<T>): Promise<T> {
    this.busyCount++;
    this.bus.emit({ state: 'busy', message });
    try {
      return await fn();
    } finally {
      this.busyCount = Math.max(0, this.busyCount - 1);
      if (this.busyCount === 0 && this.bus.current.state === 'busy') this.bus.emit({ state: 'ready' });
    }
  }

  async runAnalysis(id: string, opts: AnalysisOptions): Promise<AnalysisResult> {
    try {
      await this.init();
      return await this.busy('Analiz çalışıyor…', async () => (await this.call({ type: 'runAnalysis', analysisId: id, opts })) as AnalysisResult);
    } catch (e) {
      const cancelled = e instanceof CancelledError;
      return {
        analysis: id,
        title: id,
        blocks: [],
        error: cancelled
          ? { code: 'CANCELLED', message: 'cancelled', trMessage: 'İşlem iptal edildi.' }
          : { code: 'ENGINE', message: String(e instanceof Error ? e.message : e), trMessage: 'R motoru yanıt vermedi.' },
      };
    }
  }

  async run(code: string): Promise<RResult> {
    try {
      await this.init();
      return await this.busy('Kod çalışıyor…', async () => (await this.call({ type: 'run', code })) as RResult);
    } catch (e) {
      const cancelled = e instanceof CancelledError;
      return {
        stdout: '', stderr: cancelled ? 'İşlem iptal edildi.' : String(e instanceof Error ? e.message : e),
        error: cancelled ? { code: 'CANCELLED', message: 'cancelled', trMessage: 'İşlem iptal edildi.' } : { code: 'ENGINE', message: 'engine', trMessage: 'R motoru yanıt vermedi.' },
      };
    }
  }

  /** İptal: PostMessage kanalında R kesilemez -> worker'ı öldür, yeni worker başlat, son veriyi geri yükle (K5 notu). */
  async cancel(): Promise<void> {
    this.worker?.terminate();
    this.worker = null;
    this.initPromise = null;
    this.failAll(new CancelledError('iptal'));
    this.busyCount = 0;
    this.bus.emit({ state: 'loading', message: 'R motoru yeniden başlatılıyor…' });
    await this.init();
    if (this.lastData) await this.call({ type: 'setData', ds: this.lastData });
    this.bus.emit({ state: 'ready' });
  }

  dispose(): void {
    if (this.worker) {
      this.worker.postMessage({ id: ++this.seq, type: 'dispose' } satisfies WorkerRequest);
      const w = this.worker;
      setTimeout(() => w.terminate(), 500);
      this.worker = null;
    }
    this.failAll(new CancelledError('kapatıldı'));
    this.initPromise = null;
  }
}
