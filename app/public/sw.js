// K10: yalnızca VARLIK önbelleği. Sürümlü önbellek adı; eski sürümler etkinleşmede silinir.
// Yalnızca kendi origin'imizdeki <base>/webr/ ve <base>/r/ GET istekleri cache-first. Çapraz origin ASLA önbelleğe alınmaz.
const BUILD_ID = '__BUILD_ID__'; // vite eklentisi derlemede gerçek değerle değiştirir (R dosyaları + WebR sürümü özeti)
const scope = new URL(self.registration.scope).pathname; // ör. "/" ya da "/rders/"
const PREFIX = 'rders-assets-' + encodeURIComponent(scope) + '-';
const CACHE = PREFIX + BUILD_ID;
const CACHED_DIRS = [scope + 'webr/', scope + 'r/'];

// Y1: /webr/* yanıtlarına CSP başlığı ekle (public/_headers ile AYNI metin). Başlık veremeyen barındırmada (GitHub Pages,
// python -m http.server, okul sunucusu) ikinci açılıştan itibaren WebR işçisi yine `connect-src 'self'` altında çalışır.
// (Asıl koruma işçi içindeki JS ağ kilididir: src/engine/webr/lockdown.ts; bu ek bir katmandır.)
const WEBR_CSP = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval' 'unsafe-eval'; worker-src 'self'; connect-src 'self'; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; object-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";
const WEBR_DIR = scope + 'webr/';
function withCsp(res, url) {
  if (!url.pathname.startsWith(WEBR_DIR) || res.type === 'opaque' || res.status === 0) return res;
  const h = new Headers(res.headers);
  h.set('Content-Security-Policy', WEBR_CSP);
  return new Response(res.body, { status: res.status, statusText: res.statusText, headers: h });
}

self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const keys = await caches.keys();
      await Promise.all(keys.filter((k) => k.startsWith(PREFIX) && k !== CACHE).map((k) => caches.delete(k)));
      await self.clients.claim();
    })(),
  );
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return; // çapraz origin: dokunma
  if (!CACHED_DIRS.some((d) => url.pathname.startsWith(d))) return;
  if (req.headers.has('range')) return; // kısmi içerik önbelleğe alınmaz
  event.respondWith(
    (async () => {
      let cache, hit;
      try {
        cache = await caches.open(CACHE);
        hit = await cache.match(req);
      } catch {
        return withCsp(await fetch(req), url);
      }
      if (hit) return withCsp(hit, url);
      const res = await fetch(req);
      if (res.ok && res.type === 'basic' && res.status === 200) {
        try { await cache.put(req, res.clone()); } catch { /* kota dolu: önbelleksiz devam */ }
      }
      return withCsp(res, url);
    })(),
  );
});
