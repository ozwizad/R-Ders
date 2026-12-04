// COOP/COEP: WebR SharedArrayBuffer kanalı (iptal edilebilir); üretimde public/_headers aynısını verir.
export const isoHeaders = { 'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'require-corp' };

const CSP_BASE = "worker-src 'self'; connect-src 'self'; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; object-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";
/** Sayfa ve uygulama betikleri: eval YOK. */
export const appCsp = `default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; ${CSP_BASE}`;
/** YALNIZCA /webr/ (WebR/Emscripten çalışma zamanı işçisi): Emscripten 'unsafe-eval' ister (denendi: onsuz R başlamaz).
 *  Worker'ın CSP'si kendi betik yanıtının başlığından gelir; ana sayfaya eval İZNİ GEÇMEZ. */
export const webrCsp = `default-src 'self'; script-src 'self' 'wasm-unsafe-eval' 'unsafe-eval'; ${CSP_BASE}`;

// preview (üretim benzeri): _headers ile aynı güvenlik başlıkları
export const prodHeaders = {
  ...isoHeaders,
  'Cross-Origin-Resource-Policy': 'same-origin',
  'Content-Security-Policy': appCsp,
  'X-Content-Type-Options': 'nosniff',
  'Referrer-Policy': 'no-referrer',
  'Permissions-Policy': 'accelerometer=(), camera=(), geolocation=(), gyroscope=(), microphone=(), payment=(), usb=(), interest-cohort=()',
};

/** /webr/ yanıtlarında CSP'yi webrCsp ile değiştirir (vite preview). Başlıklar writeHead anında ezilir. */
export function webrCspPlugin() {
  type Res = { setHeader(k: string, v: string): void; writeHead: (...a: unknown[]) => unknown };
  const mw = (req: { url?: string }, res: Res, next: () => void) => {
    if (req.url && req.url.startsWith('/webr/')) {
      const orig = res.writeHead.bind(res);
      res.writeHead = (...a: unknown[]) => { res.setHeader('Content-Security-Policy', webrCsp); return orig(...a); };
    }
    next();
  };
  return {
    name: 'rders-webr-csp',
    configurePreviewServer(server: { middlewares: { use(fn: typeof mw): void } }) { server.middlewares.use(mw); },
  };
}
