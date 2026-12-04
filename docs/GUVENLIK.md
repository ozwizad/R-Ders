# Güvenlik (K25)

## Tehdit modeli
Uygulama tamamen tarayıcıda çalışır; sunucu tarafı yok, hesap yok. Uygulamanın kendisi kendi origin'inden statik varlık dışında ağ isteği YAPMAZ; kötü niyetli R kodunun ağa çıkamaması ise yalnızca başlıklara bırakılmaz, WebR işçisi içindeki JS ağ kilidiyle (aşağıda, Y1) sağlanır.
Saldırgan, kullanıcıyı **kötü niyetli bir dosyayı açmaya** ikna eder:

| Girdi | Tehdit | Önlem |
|---|---|---|
| `.sav` | Bozuk başlık/sayaçlarla çökertme, bellek/zaman tüketme | Kendi TS ayrıştırıcımız; her okuma sınır denetimli, sayaçlar üst sınırlı, dosya ≤ 100 MB (`MAX_FILE_BYTES`, tek kaynak: `data/limits.ts`), ≤ 2.000.000 hücre; değer etiketi tavanı: toplam 100.000, değişken başına 10.000 (Y3); yinelenen indeks kümeleri tekilleştirilir; ayrıştırma Worker'da, 30 sn zaman aşımı; bozuk girdide yalnızca `ImportError` (Türkçe). Fuzz testleri: rastgele bayt, her uzunlukta kesme, bayt bozma, uç başlık değerleri (tests/fuzz.test.ts) |
| `.csv/.tsv/.txt` | Dev dosya, formül enjeksiyonu | Boyut/hücre sınırı; ayrıştırma sırasında erken ret; ayrıştırma Worker'da (30 sn zaman aşımı). CSV dışa aktarımda `=,+,-,@`, sekme veya CR ile başlayan METİN hücrelerin başına tek tırnak konur (OWASP; `data/exporters.ts`), sayısal hücreler etkilenmez |
| `.xlsx` | Zip bombası, XML saldırıları | `fflate` (bilinen zafiyet yok) + süzgeç: akış (streaming) açma: girdi başına ≤ 50 MB, toplam ≤ 100 MB GERÇEK açılmış bayt ve sıkıştırma oranı ≤ 200 (zip başlığındaki beyana güvenilmez); yalnızca ihtiyaç duyulan dosyalar açılır; ayrıştırma doğrusal taramadır (`indexOf`; ReDoS'a açık `[\s\S]*?` yok, 4 KB'lık kötü zip < 200 ms testli; Y4); DOM/XML ayrıştırıcı YOK (kendi tarayıcımız, varlık/DTD çözümlemez); formül çalıştırılmaz, yalnızca önbellekteki değerler okunur. Eski `xlsx` (SheetJS 0.18) paketi bilinen CVE'ler nedeniyle KULLANILMADI |
| `.rders` proje | Gömülü R kodu/HTML, prototip kirletme, dev/derin JSON | Elle yazılmış katı şema (`src/data/project.ts`): bilinmeyen alan reddi, TÜM değişken adları `validateVarName` ile doğrulanır (geçersiz ad = dosya açılmaz; Y2), tür/uzunluk/derinlik/düğüm sınırları, `__proto__/constructor/prototype` anahtarları yasak, blok türleri beyaz liste. `editorCode` yalnızca editöre konur, **otomatik çalıştırılmaz**. Çıktı HTML olarak enjekte edilmez (`dangerouslySetInnerHTML` yok) |
| Menü seçimleri → R | R kod enjeksiyonu (değişken adı `a"); system("x`, ya da ters tırnaklı ``a`+{...}+`c``) | Savunma derinliği: (1) tüm içe aktarma yolları ve `updateVariable` adı doğrular; (2) R'da model formülleri değişken adlarıyla DEĞİL iç adlarla (`.v1`, `.v2`) kurulur; (3) `rders_bt` ters tırnak içeriğini `encodeString` ile kaçışlar ve yalnızca gösterim içindir. Test: `r/tests/test_inject.R` PoC adıyla katalogdaki HER analiz (396 denetim); `tests/security.test.ts`. Veri R'a kod metniyle değil yapılandırılmış nesneyle gider (K24); `runAnalysis` id'yi katalog anahtarlarına, seçenekleri katalog tip/aralıklarına karşı JS'te doğrular (R çağrılmadan önce); üretilen kod gösterimi `rString` ile kaçışlanır (testli: tırnak, ters bölü, satır sonu, Unicode, NUL, vekil çiftler) |
| Dönüştür/Filtre ifadeleri | `eval` ile kod çalıştırma | `eval`/`Function` YOK; kendi tokenizer + ayrıştırıcı + yorumlayıcı, beyaz listeli işlevler, derinlik/uzunluk sınırı; prototip anahtarlarına karşı `Object.hasOwn` |
| Paylaşılan projedeki R kodu | Kullanıcı bilgisayarına erişim | R yalnızca WebR (Emscripten sanal makinesi) içinde çalışır: dosya sistemi sanal, süreç/sistem çağrısı yok. Ağ: WebR'ın `url()`, `download.file` ve `webr::eval_js` yolları HTTP başlıklarından bağımsız olarak JS ağ kilidiyle kapatılır (aşağıda). Masaüstünde de WebR kullanılır (K21), Rscript YOK |
| Paket deposu / tedarik zinciri | Çalışma anında kötü paket | R tarafında SIFIR paket (K20), `install.packages` yok; WebR sürümü kilitli (K15); `npm audit`: 0 zafiyet |

## CSP ve başlıklar
Sayfa/uygulama: `default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self'; connect-src 'self'; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; object-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`.
`index.html` içinde meta olarak (frame-ancestors metada çalışmaz; `_headers`/preview başlığında), ayrıca `public/_headers` (Cloudflare Pages) ve `vite preview` başlıklarında. Dev sunucusunda meta kaldırılır (HMR satır içi betik).
Ek: COOP `same-origin`, COEP `require-corp`, CORP `same-origin`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`, asgari `Permissions-Policy`.

### Gerçek tarayıcı bulgusu (Playwright, Chromium 158)
- `wasm-unsafe-eval` WebR için **yetmez**: Emscripten çalışma zamanı (`R.js`, `ASM_CONSTS`) `eval`/`new Function` kullanır; `'unsafe-eval'` olmadan R başlamaz (`Exception`).
- Asgari çözüm: `'unsafe-eval'` YALNIZCA `/webr/*` yanıtlarının CSP başlığında (WebR işçisi). Dedicated worker'ın CSP'si kendi betik yanıtından gelir; ana sayfa ve uygulama betikleri `unsafe-eval` almaz (doğrulandı: sayfa CSP'si katı, R çalışıyor, konsolda CSP ihlali yok).
- Cloudflare Pages `_headers` aynı başlığı birden çok kuraldan BİRLEŞTİRİR; bu yüzden CSP `/*` altında değil, `/`, `/index.html`, `/assets/*` (katı) ve `/webr/*` (eval'li) olarak ayrı verilir.
- `blob:` artık `worker-src` içinde de YOK (D1): işçiler yalnızca `'self'` betiklerinden başlar.
- Servis çalışanı yalnızca same-origin `/webr/` ve `/r/` GET isteklerini cache-first önbelleğe alır; çapraz origin hiçbir zaman. `/webr/*` yanıtlarına (önbellekten de olsa) CSP başlığını servis çalışanı da ekler; başlık sunucuda eksik olsa bile işçi kısıtlı kalır. `BUILD_ID`, `dist/webr` altındaki tüm dosyaların (R.wasm, R.js...) içerik özetini de içerir (D3), böylece WebR değişince eski önbellek kalmaz.
- Meta CSP ile `/webr/` başlık CSP'si kesişimdir (her ikisi uygulanır): meta yalnızca `index.html` için geçerlidir, işçi betikleri etkilenmez.

## WebR ağ kilidi (Y1)
Sorun: CSP başlıkları tek başına yeterli değildir (başlık eksik/yanlış yapılandırılırsa, servis çalışanı atlanırsa, Tauri'de...). WebR'da R kodu `url("http://...")`, `download.file`, `webr::eval_js("fetch(...)")` ile ağa çıkabilir; `webr` R paketi paketle birlikte GELİYOR ve `eval_js` işçide rastgele JS çalıştırır.
Çözüm (`src/engine/webr/lockdown.ts`, `webr.worker.ts`, `core.ts`), başlıklardan bağımsız:
- İki kapsamda uygulanır: uygulama işçisi (`await=TRUE` yolu) ve iç içe WebR/R işçisi (`webr::eval_js(..., FALSE)` ile bir kez gönderilen kendi kendine yeten kilit kodu).
- `fetch`, `XMLHttpRequest`, `WebSocket`, `EventSource`, `importScripts`, `Worker`, `SharedWorker`, `WebTransport`, `RTCPeerConnection`, `caches`, `fetchLater`, `navigator.sendBeacon/serviceWorker` hata fırlatan, yapılandırılamaz/yazılamaz saplamalarla değiştirilir (dinamik `import()` yolu `eval` süzgeciyle kapanır).
- `eval` bir süzgeçle değiştirilir: R işçisinde yalnızca WebR'ın kendi `evalJs` dağıtım dizgisine izin verilir, `url()`/`download.file`'ın `Module.downloadFileContent` betiği 0 döndürür (ağa gitmeden başarısız), başka her şey hata fırlatır. (`eval`in tamamen kapatılması R'ın açılışını bozuyordu; süzgeç bu yüzden.) Özgün `eval` yalnızca bir kapanışta yaşar.
- Kilit sonrası doğrulama: `webr::eval_js("1", FALSE)` hata vermelidir; vermezse başlatma BAŞARISIZ olur (fail-closed).
- İptal/yeniden başlatma yeni işçi açtığı için her açılışta yeniden uygulanır (testte iki tur, arada sonsuz döngü + İptal).
- Açılış öz denetimi konsola yazılır: `[R-Ders] ağ kilidi aktif; crossOriginIsolated=...` ve `/webr/` yanıtında CSP başlığı var/yok.
- Test: `app/tests/security/leak_nocsp.py` (Playwright), `dist`'i CSP başlıkları OLMADAN sunar (iki kip: normal ve COOP/COEP), 127.0.0.1'de dinleyici açar; R'dan `readLines(url)`, `download.file`, `eval_js` ile fetch/import()/XHR ve `socketConnection` dener; dinleyici HİÇBİR şey almamalı. Kilitsiz derlemede test KALIR (negatif kontrol yapıldı). Çalıştırma: `python3 tests/security/leak_nocsp.py` (`RDERS_DIST=<dizin>` ile başka derleme). Birim testleri: `tests/security.test.ts`.

## Kalan riskler
1. `/webr/*` içindeki `unsafe-eval`: WebR/Emscripten sıkıntısı. Etki alanı yalnızca WebR işçisi; XSS ile uygulama betiğine eval verilmez. WebR ileride eval'siz derlenirse kaldırılmalı.
2. Kötü niyetli R kodu WebR içinde CPU/bellek tüketebilir (sonsuz döngü): "İptal" işçiyi öldürür. Bellek sınırı tarayıcıya bağlıdır.
3. Ayrıştırıcılar Worker'da çalışır (30 sn zaman aşımı); Worker bulunmayan ortamda (Node testleri) satır içi çalışır. Kilit, tarayıcı/WebR iç yapısına bağlıdır (WebR sürümü kilitli; yükseltmede `leak_nocsp.py` ve smoke testi yeniden çalıştırılmalı). Spectre sınıfı yan kanallar ve R'ın bellek tüketimi kapsam dışı.
4. SAV: tarih biçimleri ve çok uzun metin parça boyutu (ReadStat 255 / SPSS 252) üreticiye göre sezgisel; gerçek SPSS dosyası ile ek doğrulama önerilir. Ağırlık değişkeni yok sayılır (uyarı verilir). `.zsav` reddedilir.
5. CSV dışa aktarımda metin hücrelerin başına konan tek tırnak, Excel dışı araçlarda görünür bir değişikliktir (kabul edilen ödünleşim).
6. Tauri sarmalayıcı: CSP/izinler `tauri.conf.json` içinde en az yetkiyle ayarlıdır (yalnızca `core:default`, shell yok); Windows'ta derlenip denenmedi.
7. GitHub Actions adımları sürüm etiketiyle (`@v4` gibi) kullanılıyor; commit SHA'sına sabitleme (D6) isteğe bağlı olarak yapılmadı.
8. Tauri sarmalayıcıda `script-src` içinde `'unsafe-eval'` vardır (bkz. MASAUSTU.md); web sürümünde yalnızca `/webr/*` içindedir.
