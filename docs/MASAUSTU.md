# R-Ders masaüstü sürümü (Windows x64)

Masaüstü sürümü, web uygulamasının aynısını **Tauri v2** kabuğu içinde çalıştırır (K6). R motoru yine **WebR**'dır (K21): bilgisayarda R kurulu olması gerekmez, yerel `Rscript` çalıştırılmaz. Tüm WebR dosyaları uygulamanın içindedir, internet gerekmez.

## 1. Kendi Windows bilgisayarınızda derleme

1. Node.js 22 kurun (https://nodejs.org).
2. Rust kurun: https://rustup.rs adresinden `rustup-init.exe` (varsayılan MSVC seçeneği). Visual Studio Build Tools "C++ ile masaüstü geliştirme" bileşeni gerekir; rustup-init bunu sorar.
3. Depoda `app` klasöründe:

```powershell
cd app
npm install
npm run tauri build -- --bundles nsis
```

Çıktılar:

| Dosya | Yer |
|---|---|
| Çalıştırılabilir (çift tıkla) | `app\src-tauri\target\release\rders.exe` |
| Kurulum paketi (NSIS) | `app\src-tauri\target\release\bundle\nsis\R-Ders_1.6.0_x64-setup.exe` |

**Taşınabilir sürüm:** `rders.exe` dosyasını `R-Ders.exe` diye kopyalayıp zip'leyin. Kurulum gerekmez; tek şart WebView2'dir (aşağıda).

Geliştirme modu: `npm run tauri dev` (Vite sunucusunu 5173 portunda başlatır).

## 2. Linux'tan çapraz derleme

`app/src-tauri/build-windows.sh` tek komutla `dist/` derler, `x86_64-pc-windows-gnu` hedefi için `rders.exe`, taşınabilir zip ve (nsis kuruluysa) kurulum paketi üretir:

```bash
bash app/src-tauri/build-windows.sh
```

Ön koşullar: `rustup target add x86_64-pc-windows-gnu`, `apt-get install -y mingw-w64 nsis zip`. Çıktı: `app/src-tauri/target/x86_64-pc-windows-gnu/release/rders.exe` ve `app/src-tauri/target/release-out/R-Ders-portable.zip`.

Not: Çapraz derleme, hedef std'sinin indirilebildiği bir ağ gerektirir (`static.rust-lang.org`). Kısıtlı ağda bu indirme engellenebilir; o durumda GitHub Actions (bölüm 6) kullanın. Resmî ve en güvenilir yol Windows'ta (MSVC) derlemektir; gnu çıktısı da çalışır ancak Tauri'nin birincil hedefi MSVC'dir.

## 3. Boyut

GitHub Actions (windows-latest, v1.6.0) ölçümü; her koşunun özetinde ("Paket boyutları") güncel değerler yazılır:

| Dosya | Boyut |
|---|---|
| `R-Ders_1.6.0_x64-setup.exe` (NSIS kurulum paketi) | ~16 MB |
| `rders.exe` (ham, kurulumsuz çalışır) | ~16,5 MB |
| `R-Ders-portable.zip` | bkz. koşu özeti (exe zaten sıkıştırılmış varlık içerir) |
| Kurulu klasör (`%LOCALAPPDATA%\R-Ders`) | ~16 MB (`rders.exe` + `uninstall.exe`) |

Pakete yalnızca `app/dist` girer: sourcemap, test fikstürü, `.md` ve `Rplots` yoktur (Vite varsayılanı sourcemap üretmez; testler `app/tests` altındadır, `frontendDist` dışındadır). `dist/_headers` (Cloudflare) birkaç yüz bayttır, zararsızdır.

## 4. WebView2 ve pencere

- Windows 11 ve güncel Windows 10'da WebView2 Runtime hazır gelir. Kurulum paketi (NSIS) `embedBootstrapper` kullanır: WebView2 yoksa küçük bootstrapper (~1,8 MB pakete gömülü) çalışır ve çalışma zamanını **indirir** (bu adım için internet gerekir; tam çevrimdışı kurulum için `offlineInstaller` ~130 MB ekler, bilerek seçilmedi). Uygulamanın kendisi kurulduktan sonra internetsiz çalışır.
- **Taşınabilir zip:** WebView2 yoksa uygulama açılmaz; Microsoft "Evergreen Bootstrapper"ı (https://go.microsoft.com/fwlink/p/?LinkId=2124703) bir kez çalıştırılmalıdır. Windows 10 21H2 sonrası ve Windows 11'de bu gerekmez.
- **Kimlik / pencere:** ürün adı R-Ders, sürüm 1.6.0 (`tauri.conf.json`, `Cargo.toml`, `package.json` birlikte), kimlik `com.rders.app`, başlık "R-Ders", 1400x900, en az 1024x680, ekranın ortasında açılır. Simge `icons/` (kaynak `icon-source.svg`).
- **Tek örnek:** `tauri-plugin-single-instance`. İkinci kez başlatma (ör. `.rders` çift tıklama) yeni pencere açmaz; dosya çalışan pencereye iletilir ve pencere öne gelir.
- **Dosya ilişkilendirmesi:** NSIS kurulumu `.rders` uzantısını "R-Ders Projesi" olarak kaydeder (`bundle.fileAssociations`; HKCU, yönetici gerekmez). Çift tıklanan dosya komut satırı argümanı olarak gelir; Rust yalnızca izinli uzantıları (`rders csv tsv txt xlsx sav`, en çok 100 MB) bekleyen dosya olarak tutar, arayüz açılışta/olayla (`rders://open`) alıp `openFile` ile yükler. Taşınabilir sürümde ilişkilendirme yoktur ama `R-Ders.exe dosya.rders` komutu ve sürükle-bırak çalışır.
- **Sürükle-bırak:** Tauri varsayılanı (`dragDropEnabled: true`) HTML5 `drop` olaylarını engeller; `false` yapıldı, böylece `App.tsx` içindeki dosya bırakma ve değişken listesi sürüklemeleri çalışır.
- **Özel protokol:** `useHttpsScheme: true` -> uygulama `https://tauri.localhost` kaynağında çalışır (güvenli bağlam; `SharedArrayBuffer`/`crossOriginIsolated` için gerekir). COOP/COEP başlıkları `app.security.headers` ile verilir. **WebView2'de doğrulandı:** `crossOriginIsolated=true`, `SharedArrayBuffer` var.
- **Service worker** masaüstünde kaydedilmez (`main.tsx`): varlıklar zaten pakette.
- **İç içe işçi yaması (önemli):** WebView2, bir işçinin oluşturduğu `new Worker(url)` betik isteğini Tauri protokol işleyicisine iletmiyor; WebR'ın ana R işçisi açılmıyor ve "R hatası: ... SharedBufferChannel worker" görünüyordu (Windows CI'da yakalandı). `engine/webr/webr.worker.ts` içindeki `patchNestedWorkerForDesktop` yalnızca `tauri.localhost` kaynağında betiği senkron XHR ile alıp blob işçi olarak başlatır; web sürümü etkilenmez.
- **Ana pencere elle oluşturulur** (`main.rs > create_main_window`, `tauri.conf.json` içinde `"create": false`): wry, WebView2'ye her zaman kendi `AdditionalBrowserArguments` değerini verir ve bu, `WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS` ortam değişkenini geçersiz kılar; tauri-driver'ın istediği `--remote-debugging-port` hiç uygulanmıyor ("DevToolsActivePort file doesn't exist"). Pencere kodu ortam değişkeninden **yalnızca** `--remote-debugging-port=<sayı>` belirtecini alır.

## 5. Güvenlik modeli (K25)

- **Yetenekler** (`capabilities/default.json`): yalnızca `core:default`. Shell, fs, http eklentisi ve dialog'un JS izinleri YOK. Rust'ta dört dar özel komut vardır (hiçbiri rastgele yol kabul etmez): `save_file`, `pending_open_name`, `take_pending_open`, `print_page` (aşağıda).
- **CSP:** `default-src 'self'; script-src 'self' 'wasm-unsafe-eval' 'unsafe-eval'; worker-src 'self'; connect-src 'self' ipc: http://ipc.localhost; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; font-src 'self' data:; object-src 'none'; base-uri 'none'; form-action 'none'`.
  - **Neden `'unsafe-eval'`?** Tauri tek bir CSP uygular (web sürümündeki gibi yalnızca `/webr/*` için ayrı başlık verilemez). WebR/Emscripten çalışma zamanı (`R.js`) `eval`/`new Function` kullanır; `wasm-unsafe-eval` yetmez, olmazsa R açılmaz. Bu, web sürümünde de `/webr/*` için gerekli olan aynı ödünleşimdir.
  - **Dengeleyici önlemler:** (1) WebR işçisindeki JS ağ kilidi (`eval` süzgeci dahil, GUVENLIK.md "WebR ağ kilidi") CSP'den bağımsız çalışır; (2) `connect-src` yalnızca kendi origin'i ve Tauri IPC'sine izin verir; (3) yetenekler yalnızca `core:default` (shell/fs/http/dialog yok), özel `invoke` komutu yok; (4) `blob:` işçi kaynağı yok.
- **WebR sandbox'ı:** `.rders` dosyasından gelen R kodu WebR'ın WASM sanal dosya sisteminde çalışır; Windows dosyalarına ve sürece erişemez; ağa çıkışı JS ağ kilidi engeller (yalnızca CSP'ye güvenilmez; kilit Tauri WebView2'de de aynı kodla çalışır, ancak Windows'ta henüz denenmedi). Bu yüzden yerel Rscript yolu iptal edildi.
- **Kaydetme köprüsü (`save_file`):** WebView2'de Blob + `a[download]` yerine, JS `invoke('save_file', baytlar, {headers:{'x-rders-name': ad}})` çağırır (`app/src/platform/tauri.ts`, `lib/download.ts`). Rust sistem "Kaydet" iletişim kutusunu (`tauri-plugin-dialog`, yalnızca Rust tarafında) gösterir ve **yalnızca kullanıcının seçtiği yola** yazar; iptalde `null` döner (arayüz "Kaydedildi" demez). fs eklentisi/kapsamı hiç verilmediği için sayfa içeriği (XSS, kötü `.rders`) isteğe bağlı yola yazamaz; önerilen "fs kapsamı yalnızca dialog yolu" tasarımından daha dar. Web sürümü aynen Blob indirmesini kullanır (`window.__TAURI_INTERNALS__` yoksa).
- **Test kipi:** `RDERS_TEST_SAVE_DIR` ortam değişkeni doluysa iletişim kutusu atlanır, dosya o klasöre yazılır (yalnızca dosya adı kullanılır, yol ayırıcılar temizlenir). Yalnızca CI testi içindir; saldırgan yerel ortam değişkeni kontrol edebiliyorsa zaten kullanıcı hesabında kod çalıştırabilir.
- **Dosya açma:** `<input type="file">` ve sürükle-bırak olduğu gibi çalışır (izin gerekmez). Komut satırı/çift tıklama dosyası için `pending_open_name` / `take_pending_open`: yalnızca başlatma argümanından veya ikinci örnekten gelen yol saklanır; arayüz keyfi yol veremez.
- **Yazdır / PDF:** `print_page` -> `WebviewWindow::print()` (WebView2 sistem yazdırma + "PDF olarak kaydet"); hata olursa `window.print()`. Ders paketi yazdırma (gizli iframe) `contentWindow.print()` kullanır. Yazdırma iletişim kutusu CI'da otomatik denenmez (sistem iletişim kutusu testi bloke eder).
- Frontend `dangerouslySetInnerHTML` kullanmaz; `removeUnusedCommands: true` kullanılmayan komutları ikiliden çıkarır.

## 6. GitHub Actions ve uçtan uca test

`.github/workflows/build.yml` iki iş içerir:

**`windows` (derleme):** `npm ci` -> `tauri-action` (`--bundles nsis`; `beforeBuildCommand` tsc + vite derler) -> `pkg/` klasörü: `R-Ders-setup`, `R-Ders-portable.zip`, `rders.exe`; boyutlar iş özetine yazılır -> artifact **`R-Ders-windows-x64`**.

**`e2e` (Windows'ta gerçek WebView2):** `tauri-driver` (`cargo install --locked`, önbellekli) + WebView2 sürümüyle eşleşen `msedgedriver` (kayıt defterindeki WebView2 sürümünden indirilir). `app/tests/desktop/e2e_desktop.py` (yalnızca Python standart kütüphanesi) W3C WebDriver'ı doğrudan konuşur ve şu adımları koşar:

1. Açılış (Tauri köprüsü var, `crossOriginIsolated` bilgisi günlüğe yazılır)
2. "R hazır" (en çok 120 sn; yükleme durumu günlüğe yazılır, R hatasında işçi tanılaması basılır)
3. Örnek veri
4. Bağımsız örneklemler t testi (menü -> diyalog -> Tamam -> çıktı)
5. Histogram (SVG çıktısı)
6. `.rders` kaydet (JSON doğrulanır, "Kaydedildi" çipi)
7. Word (.docx: `word/document.xml` ve `word/media/` var mı)
8. HTML, CSV, SAV dışa aktar
9. Ders paketi açma (Dosya > Ders Paketleri)
10. Soğuk başlatma argümanı: exe `.rders` dosyasıyla başlatılır (çift tıklamanın yolu); WebView2 uzaktan hata ayıklama portuna `msedgedriver` `debuggerAddress` ile bağlanılır (tauri-driver/msedgedriver `args` değerini uygulamaya iletmez); veri ve çıktılar yüklenmeli
11. Uygulama açıkken ikinci başlatma: ikinci süreç 30 sn içinde 0 koduyla çıkmalı ve dosya çalışan pencerede açılmalı ("... açıldı" bildirimi) — tek örnek eklentisi

Bu paket **iki kez** denenir: (1) portable zip'ten açılan exe, (2) NSIS `/S` sessiz kurulumu sonrası `%LOCALAPPDATA%\R-Ders\rders.exe` (kayıt defterinde `.rders` ilişkilendirmesi ve kurulum çıktısı günlüğe yazılır); ardından `uninstall.exe /S` ile sessiz kaldırma doğrulanır. Ekran görüntüleri ve `.rders` örneği artifact **`R-Ders-e2e-ekran-goruntuleri`** olarak yüklenir (hata durumunda da).

Hızlı yeniden deneme: Actions > "Run workflow" > `build_run_id` alanına önceki bir koşunun numarasını yazın; derleme atlanır, o koşunun paketiyle yalnızca e2e çalışır (test betiğini/iş akışını değiştirirken ~5 dk).

Yerelde (Windows, WebView2 + `msedgedriver` + `tauri-driver` kurulu):

```powershell
python app/tests/desktop/e2e_desktop.py --exe app\src-tauri\target\release\rders.exe --shots .\shots --label yerel --driver-bin C:\yol\msedgedriver.exe
```

Cloudflare Pages dağıtımı iş akışında yorum satırı olarak durur (`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` sırları gerekir). Depoda sır yoktur.

## 7. Notlar

- Simge kaynağı: `app/src-tauri/icons/icon-source.svg` (özgün). Yenilemek için PNG'ye çevirip `npx tauri icon kaynak.png` çalıştırın.
- İmzalama yoktur; Windows SmartScreen ilk açılışta uyarı verebilir ("Yine de çalıştır").

Not: ağ kilidi (`leak_nocsp.py`) yalnızca Chromium'da (web) sınandı; WebView2'de aynı sızıntı denemesinin elle tekrarlanması önerilir (e2e testi kilidin etkin olduğunu, R'ın kilitle birlikte çalıştığını dolaylı olarak gösterir: R hazır + analiz).

## Windows geliştirme ortamında doğrulama (2026-12-12)

- **WebR 0.6.1 Node'da yüklenemiyor:** `webr-worker.js`/`webr.mjs` betik yükleyicisi `import(path.resolve(e))` çağırıyor; Node sürücü harfli yolu reddediyor (`Received protocol c:`). Çözüm `app/scripts/webr-node.mjs` içinde: `webr` dist'i geçici dizine kopyalanır, bu çağrı `pathToFileURL` kullanacak şekilde yeniden yazılır ve geçici dizin `baseUrl` olarak verilir; dizin çıkışta silinir. `smoke-webr.mjs` ve `run-lessons.mjs` bunu kullanır. Yalnızca Node test betiklerini ilgilendirir; tarayıcı/Tauri etkilenmez.
- **`fs.cpSync(recursive)` çökmesi:** Geliştirme makinesinde Node'u sessizce 127 kodlu çıkışla düşürüyor (proje yolunda ASCII dışı karakterler var). Betikler el yazımı `copyDir` kullanır.
- **Doğrulanan (Windows 10 / Node 24):** `tsc` temiz; vitest 359 geçti + 26 atlandı (26'sı `Rscript` istiyor, kurulu değil); `smoke-webr` 54/54; `run-lessons` 10 paketin tamamında: 117 analiz adımı, 0 hata.
- **Burada doğrulanmayan:** `r/tests` R test dosyaları (`Rscript` + jsonlite ve referans paketleri gerekir), Playwright e2e (`e2e` betiği `python3` çağırıyor), Bu makinede Tauri `.exe` derlemesi (CI'da yapılıyor), WebView2 COOP/COEP ve blob indirme davranışı.
