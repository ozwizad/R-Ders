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
| Kurulum paketi (NSIS) | `app\src-tauri\target\release\bundle\nsis\R-Ders_0.1.0_x64-setup.exe` |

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

Aşağıdaki değerler **tahmindir**, gerçek derleme sonrası ölçülmelidir.

| Bileşen | Ham | Not |
|---|---|---|
| Tauri kabuğu (Rust, `opt-level="s"`, LTO, strip) | ~3-6 MB | WebView2 sistemden gelir, pakete girmez |
| WebR çalışma dosyaları (`dist/webr`: R.wasm, vfs, worker) | ~47 MB ham | Tauri gömülü varlıkları brotli ile sıkıştırır; wasm/vfs için belirgin küçülme beklenir |
| Uygulama kodu (`dist/assets`, `r/`) | ~1 MB | |

Beklenen .exe: onlarca MB (CLAUDE.md K6 düzeltmesi: "birkaç MB" yalnızca kabuk için geçerlidir). NSIS paketi lzma ile ayrıca sıkıştırır; WebView2 `embedBootstrapper` modunda kurulum paketine ~1.8 MB'lık bootstrapper eklenir.

## 4. WebView2

- Windows 11 ve güncel Windows 10'da WebView2 Runtime hazır gelir.
- Eski Windows 10'da kurulum paketi (NSIS) bootstrapper'ı içinden WebView2'yi **çevrimdışı** kurar (`embedBootstrapper`; Not: bootstrapper'ın gerçek kurulumu için internet gerekebilir, tam çevrimdışı için `offlineInstaller` modu ~130 MB ekler).
- Taşınabilir `rders.exe` WebView2 yoksa açılmaz; Microsoft'un "Evergreen Bootstrapper"ını bir kez çalıştırın.
- `SharedArrayBuffer`: COOP `same-origin` + COEP `require-corp` başlıkları `tauri.conf.json > app.security.headers` ile verilir (yalnızca üretim derlemesinde; Tauri >= 2.1). WebView2'de gerçekten `crossOriginIsolated` olup olmadığı **test edilmeli** (konsolda `crossOriginIsolated`). Olmazsa WebR PostMessage kanalına düşer (iptal düğmesi worker'ı yeniden başlatır, K5).
- COEP nedeniyle tüm yazı tipleri/varlıklar uygulama içinde olmalıdır (dış kaynak yok).

## 5. Güvenlik modeli (K25)

- **Yetenekler** (`capabilities/default.json`): yalnızca `core:default`. Shell, fs, http, dialog eklentisi yok. Rust tarafında özel komut (`invoke`) yok; eski `r_run` taslağı silindi (K21).
- **CSP:** `default-src 'self'; script-src 'self' 'wasm-unsafe-eval' 'unsafe-eval'; worker-src 'self'; connect-src 'self' ipc: http://ipc.localhost; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; font-src 'self' data:; object-src 'none'; base-uri 'none'; form-action 'none'`.
  - **Neden `'unsafe-eval'`?** Tauri tek bir CSP uygular (web sürümündeki gibi yalnızca `/webr/*` için ayrı başlık verilemez). WebR/Emscripten çalışma zamanı (`R.js`) `eval`/`new Function` kullanır; `wasm-unsafe-eval` yetmez, olmazsa R açılmaz. Bu, web sürümünde de `/webr/*` için gerekli olan aynı ödünleşimdir.
  - **Dengeleyici önlemler:** (1) WebR işçisindeki JS ağ kilidi (`eval` süzgeci dahil, GUVENLIK.md "WebR ağ kilidi") CSP'den bağımsız çalışır; (2) `connect-src` yalnızca kendi origin'i ve Tauri IPC'sine izin verir; (3) yetenekler yalnızca `core:default` (shell/fs/http/dialog yok), özel `invoke` komutu yok; (4) `blob:` işçi kaynağı yok.
- **WebR sandbox'ı:** `.rders` dosyasından gelen R kodu WebR'ın WASM sanal dosya sisteminde çalışır; Windows dosyalarına ve sürece erişemez; ağa çıkışı JS ağ kilidi engeller (yalnızca CSP'ye güvenilmez; kilit Tauri WebView2'de de aynı kodla çalışır, ancak Windows'ta henüz denenmedi). Bu yüzden yerel Rscript yolu iptal edildi.
- **Dosya açma/kaydetme:** `<input type="file">` ve Blob + `a[download]` ile, eklenti izni gerektirmeden. WebView2, blob indirmelerini kendi "Kaydet" iletişim kutusuyla yönetir. Bu akış burada (Linux) denenemedi; Windows'ta ilk derlemede CSV/.rders dışa aktarmayı deneyin. Çalışmazsa: `tauri-plugin-dialog` + `tauri-plugin-fs` eklenir, fs kapsamı yalnızca kullanıcının seçtiği yollarla (dialog'un otomatik eklediği kapsam) sınırlanır, `capabilities` içine `dialog:default` ve `fs:allow-write-file`/`fs:allow-read-file` (sabit kapsamsız) yazılır.
- Frontend `dangerouslySetInnerHTML` kullanmaz; `removeUnusedCommands: true` kullanılmayan komutları ikiliden çıkarır.

## 6. GitHub Actions

`.github/workflows/build.yml`:

1. GitHub'da depo > **Actions** > "R-Ders Windows derlemesi" > **Run workflow** (veya `git tag v0.1.0 && git push --tags`).
2. İş bitince **Artifacts** altından `R-Ders-windows-x64` indirilir: `R-Ders-portable.zip`, `rders.exe`, NSIS kurulum `.exe`.
3. Cloudflare Pages'e web dağıtımı iş akışında yorum satırı olarak durur; açmak için `CLOUDFLARE_API_TOKEN` ve `CLOUDFLARE_ACCOUNT_ID` sırlarını depo ayarlarından girip yorumu kaldırın. Depoda hiçbir sır yoktur.

## 7. Notlar

- Kimlik: `com.rders.app`; pencere 1400x900, en az 1024x680.
- Simge kaynağı: `app/src-tauri/icons/icon-source.svg` (özgün). Yenilemek için PNG'ye çevirip `npx tauri icon kaynak.png` çalıştırın.
- İmzalama yoktur; Windows SmartScreen ilk açılışta uyarı verebilir ("Yine de çalıştır").

Not: Tauri/Windows derlemesi bu ortamda doğrulanmadı; `leak_nocsp.py` yalnızca Chromium (web derlemesi) üzerinde çalıştırıldı. Windows'ta ilk derlemeden sonra WebView2'de aynı sızıntı denemesinin elle tekrarlanması önerilir.
