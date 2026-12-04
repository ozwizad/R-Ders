// Y1: Barındırmadan (HTTP başlıklarından) BAĞIMSIZ ağ kilidi.
//
// Neden: R kodu (.rders içindeki editör kodu, paylaşılan parçacık) WebR içinde `readLines(url("http://..."))`,
// `download.file`, `webr::eval_js(...)` ile ağa çıkabilir. Bunu engelleyen CSP `connect-src 'self'` yalnızca
// `/webr/*` yanıtında BAŞLIK olarak gelirse çalışır; başlıksız barındırmada (GitHub Pages, python -m http.server...)
// ya da Tauri'de işçiye uygulanmayabilir. Bu işlev, R açıldıktan ve R-Ders betikleri yüklendikten SONRA
// (yani meşru tüm indirmeler bittikten sonra) iki global kapsamda çağrılır:
//   1) uygulama işçisi (WebR istemcisi; `eval_js(await=TRUE)` ve WebSocket vekili burada çalışır),
//   2) R'ın çalıştığı iç işçi (Emscripten; `url()` buradaki XHR'yi, `eval_js(await=FALSE)` buradaki `eval`'i kullanır).
// İkincisi için işlev `toString()` ile metne çevrilip R üzerinden bir KEZ çalıştırılır; bu yüzden
// TAMAMEN KENDİNDEN YETERLİ olmalıdır (dış değişken/içe aktarma yok, tür bildirimleri dışında TS'e özgü çalışma zamanı yok).
//
// Kilit: ağa/yeni gerçekliğe (realm) çıkabilen her API, atma yapan bir saplamayla DEĞİŞTİRİLİR ve
// {configurable:false, writable:false} yapılır. Özgün işlevlere hiçbir yerde başvuru TUTULMAZ (kapanışta bile).
// `eval` de kilitlenir: R'ın JS'e uzanabildiği tek yol `eval_js` (= `(0,eval)(kod)`) olduğundan, JS yürütmesi kapanır;
// böylece `import('http://...')` gibi saplanamayan sözdizimsel yollar da erişilemez olur.
// Dönen değer: 'ok' ya da kilitlenemeyen ad listesi ("fail:a,b").
export function lockdownScope(g: any, rWorker = false): string {
  const fail: string[] = [];
  const MSG = 'Ağ erişimi bu ortamda kapalıdır (güvenlik).';
  const stub = function () { throw new Error(MSG); };
  const lock = (obj: any, name: string) => {
    try {
      Object.defineProperty(obj, name, { value: stub, configurable: false, writable: false, enumerable: false });
      if (obj[name] !== stub) fail.push(name);
    } catch {
      fail.push(name);
    }
  };
  // `eval`: R'ın iç işçisinde R'ın kendi çalışma zamanı eval'i iki dar kalıpta kullanır:
  //   a) `globalThis.Module.webr.evalJs(0x<işaretçi>, 0|1)` -> `eval_js` dağıtımı (iç `(0,eval)(kod)` yine bu süzgeçten geçer ve ATAR),
  //   b) `(() => {let resp = Module.downloadFileContent(...` -> url()/download.file (burada 0 = "başarısız" döner, ağa gidilmez).
  // Başka her dize ATAR. Bu yüzden R, JS çalıştıramaz (eval_js hata verir) ve `import()` gibi sözdizimsel yollara ulaşılamaz.
  // Özgün eval yalnızca bu kapanışta tutulur ve yalnızca (a) kalıbı için çağrılır; hiçbir global ya da R kodu ona erişemez.
  const realEval = rWorker ? g.eval : null;
  const evalFilter = function (code: unknown) {
    if (typeof code === 'string') {
      if (realEval && /^globalThis\.Module\.webr\.evalJs\(0x[0-9a-f]+, ?[01]\)$/.test(code)) return realEval(code);
      if (rWorker && code.indexOf('(() => {let resp = Module.downloadFileContent(') === 0) return 0;
    }
    throw new Error(MSG);
  };
  // 1) prototip yöntemlerini önce etkisizleştir (sınıf başka yoldan ele geçirilse bile çalışmaz)
  const protoMethods: [string, string[]][] = [
    ['XMLHttpRequest', ['open', 'send', 'setRequestHeader']],
    ['Cache', ['add', 'addAll', 'put', 'match', 'matchAll']],
    ['CacheStorage', ['open', 'match', 'has', 'keys']],
    ['WebSocket', ['send']],
    ['EventSource', ['close']],
  ];
  for (const [cls, methods] of protoMethods) {
    const C = g[cls];
    const proto = C && C.prototype;
    if (!proto) continue;
    for (const m of methods) {
      try { Object.defineProperty(proto, m, { value: stub, configurable: false, writable: false }); } catch { /* yok/kilitli */ }
    }
  }
  // 2) global kurucuları / işlevleri
  const names = [
    'fetch', 'XMLHttpRequest', 'WebSocket', 'WebSocketStream', 'EventSource', 'importScripts',
    'Worker', 'SharedWorker', 'WebTransport', 'RTCPeerConnection', 'webkitRTCPeerConnection',
    'caches', 'CacheStorage', 'Cache', 'fetchLater',
  ];
  for (const n of names) {
    let present = false;
    try { present = n in g; } catch { /* yoksay */ }
    if (present) lock(g, n);
  }
  try {
    Object.defineProperty(g, 'eval', { value: evalFilter, configurable: false, writable: false, enumerable: false });
    if (g.eval !== evalFilter) fail.push('eval');
  } catch {
    fail.push('eval');
  }
  // 3) navigator üzerindeki sızıntı yolları
  const nav = g.navigator;
  if (nav) {
    for (const n of ['sendBeacon', 'serviceWorker']) {
      let present = false;
      try { present = n in nav; } catch { /* yoksay */ }
      if (present) lock(nav, n);
    }
  }
  return fail.length ? 'fail:' + fail.join(',') : 'ok';
}

/** İç (R) işçisinde çalıştırılacak JS metni: `((işlev))(globalThis)`. */
export function lockdownSource(): string {
  return `(${lockdownScope.toString()})(globalThis, true)`;
}
