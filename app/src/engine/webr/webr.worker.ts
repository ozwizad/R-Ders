/// <reference lib="webworker" />
// K5: WebR bir WebWorker içinde çalışır; arayüz asla donmaz.
// Kanal: cross-origin isolated ise SharedArrayBuffer, değilse PostMessage.
// K20: HİÇBİR paket indirilmez; yalnızca same-origin /webr/ çalışma zamanı + /r/R/*.R dosyaları.
import { WebR, ChannelType } from 'webr';
import type { Catalog } from '../types';
import type { WorkerRequest, WorkerResponse } from './protocol';
import { RCore, type WebRFull } from './core.ts';
import { lockdownScope, lockdownSource } from './lockdown.ts';
import catalogJson from '../../generated/katalog.json';

let webR: WebR | null = null;
let core: RCore | null = null;

const post = (m: WorkerResponse) => (self as unknown as Worker).postMessage(m);
const loading = (message: string, progress?: number) => post({ kind: 'status', status: { state: 'loading', message, progress } });

/** Büyük çalışma zamanı dosyalarını akışla indirip ilerleme bildirir (HTTP/SW önbelleğini ısıtır). */
async function prefetch(base: string): Promise<void> {
  let list: { path: string; size: number }[] = [];
  try {
    const r = await fetch(`${base}webr/assets.json`, { cache: 'no-cache' });
    if (r.ok) list = ((await r.json()) as { files: { path: string; size: number }[] }).files;
  } catch { /* ilerleme çubuğu olmadan devam */ }
  const total = list.reduce((a, f) => a + f.size, 0);
  if (!total) return;
  let got = 0;
  let lastPct = -1;
  const report = () => {
    const pct = Math.min(99, Math.floor((got / total) * 100));
    if (pct === lastPct) return; // durum olaylarını yüzde başına en fazla bir kez gönder
    lastPct = pct;
    loading(`R motoru indiriliyor… %${pct}`, (got / total) * 0.85);
  };
  report();
  const queue = list.slice();
  const worker = async () => {
    for (let f = queue.shift(); f; f = queue.shift()) {
      try {
        const res = await fetch(`${base}webr/${f.path}`);
        if (!res.ok || !res.body) { got += f.size; continue; }
        const reader = res.body.getReader();
        for (;;) {
          const { done, value } = await reader.read();
          if (done) break;
          got += value.byteLength;
          report();
        }
      } catch { got += f.size; }
    }
  };
  await Promise.all([worker(), worker(), worker()]);
}

/** Masaüstü (Tauri/WebView2, https://tauri.localhost): WebView2 iç içe işçi BETİĞİ isteklerini (işçinin oluşturduğu
 *  `new Worker(url)`) uygulama protokolü işleyicisine iletmiyor; webR'ın ana R işçisi bu yüzden açılamıyordu
 *  ("SharedBufferChannel worker: [object Event]"). fetch/XHR istekleri ise iletiliyor: betik metni senkron XHR ile
 *  alınıp blob işçi olarak başlatılır. Yalnızca same-origin /webr/webr-worker.js için ve yalnızca masaüstünde. */
function patchNestedWorkerForDesktop(): void {
  if (self.location.hostname !== 'tauri.localhost' && self.location.protocol !== 'tauri:') return;
  const Orig = self.Worker;
  const Patched = class extends Orig {
    constructor(url: string | URL, opts?: WorkerOptions) {
      const u = new URL(String(url), self.location.href);
      let target: string | URL = url;
      if (u.origin === self.location.origin && u.pathname.endsWith('/webr/webr-worker.js')) {
        const x = new XMLHttpRequest();
        x.open('GET', u.href, false);
        x.send();
        if (x.status !== 200) throw new Error(`webr-worker.js okunamadı (HTTP ${x.status})`);
        target = URL.createObjectURL(new Blob([x.responseText], { type: 'text/javascript' }));
      }
      super(target, opts);
    }
  };
  (self as unknown as { Worker: typeof Worker }).Worker = Patched;
}

async function init(base: string) {
  loading('R motoru hazırlanıyor…', 0);
  await prefetch(base);
  // Başlangıç öz denetimi (yalnızca günlük): işçi yanıtında CSP başlığı var mı? Yoksa da güvenlidir: asıl kontrol ağ kilididir.
  try {
    const h = await fetch(`${base}webr/webr-worker.js`, { method: 'HEAD' });
    const csp = h.headers.get('content-security-policy');
    console.info(`[R-Ders] /webr işçi yanıtı CSP başlığı: ${csp ? 'var' : 'YOK (ağ kilidi yine de uygulanacak)'}; crossOriginIsolated=${String(self.crossOriginIsolated)}`);
  } catch { /* günlük amaçlı */ }
  loading('R motoru başlatılıyor…', 0.88);
  patchNestedWorkerForDesktop();
  webR = new WebR({
    // Mutlak adres: blob işçiden (yukarıdaki yama) R.js/R.wasm göreli yolla çözülemez
    baseUrl: new URL(`${base}webr/`, self.location.href).href,
    channelType: self.crossOriginIsolated ? ChannelType.SharedArrayBuffer : ChannelType.PostMessage,
  });
  // R dosyalarını WebR açılışıyla PARALEL indir (önceden: init bittikten sonra tek tek, art arda)
  const filesP = (async () => {
    const manifest = (await (await fetch(`${base}r/manifest.json`)).json()) as { files: string[] };
    return Promise.all(manifest.files.map(async (name) => {
      const res = await fetch(`${base}r/R/${name}`);
      if (!res.ok) throw new Error(`R dosyası indirilemedi: ${name}`);
      return { name, text: await res.text() };
    }));
  })();
  filesP.catch(() => undefined); // init sırasında reddedilirse işlenmemiş red uyarısı çıkmasın; aşağıda await edilir
  await webR.init();
  const files = await filesP;
  core = new RCore(webR as unknown as WebRFull, catalogJson as unknown as Catalog);
  await core.boot(files, (m) => loading(m, 0.95));
  // Y1: tüm meşru indirmeler bitti; ağ + eval kapılarını KAPAT (önce R işçisi, sonra bu işçi). Başarısızsa init başarısız olur.
  loading('Güvenlik kilidi uygulanıyor…', 0.98);
  await core.lockRWorker(lockdownSource());
  const res = lockdownScope(self);
  if (res !== 'ok') throw new Error(`Güvenlik kilidi uygulanamadı (uygulama işçisi): ${res}`);
  console.info(`[R-Ders] ağ kilidi aktif; crossOriginIsolated=${String(self.crossOriginIsolated)}`);
}

self.onmessage = async (ev: MessageEvent<WorkerRequest>) => {
  const req = ev.data;
  try {
    switch (req.type) {
      case 'init':
        await init(req.base);
        post({ kind: 'status', status: { state: 'ready' } });
        post({ kind: 'result', id: req.id, ok: true });
        break;
      case 'setData':
        if (!core) throw new Error('Motor başlatılmadı');
        await core.setData(req.ds);
        post({ kind: 'result', id: req.id, ok: true });
        break;
      case 'runAnalysis':
        if (!core) throw new Error('Motor başlatılmadı');
        post({ kind: 'result', id: req.id, ok: true, value: await core.runAnalysis(req.analysisId, req.opts) });
        break;
      case 'run':
        if (!core) throw new Error('Motor başlatılmadı');
        post({ kind: 'result', id: req.id, ok: true, value: await core.run(req.code) });
        break;
      case 'dispose':
        try { await webR?.close(); } catch { /* yoksay */ }
        webR = null;
        core = null;
        post({ kind: 'result', id: req.id, ok: true });
        break;
    }
  } catch (e) {
    console.error('[R-Ders] işçi hatası', req.type, e instanceof Error ? e.stack : e);
    post({ kind: 'result', id: req.id, ok: false, message: e instanceof Error ? e.message : String(e) });
  }
};
