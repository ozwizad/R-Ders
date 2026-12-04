# R-Ders — Rakip ve Teknoloji Araştırması (2026-12-03)

> Kaynak güvenilirliği notu: Her madde web kaynağından doğrulandıysa "(doğrulandı)", sadece genel bilgiye dayanıyorsa "(doğrulanmadı)" etiketlenmiştir. Doğrulanmayanlar Hf 3 duman testinde denenmelidir.

## 1. jamovi

**Arayüz.** Solda elektronik tablo (veri editörü, değişken başlığına çift tıkla → ad, ölçek tipi, etiket, düzey tanımı), üstte "Analyses" şeridi (Exploration, T-Tests, ANOVA, Regression, Frequencies, Factor + modüller), seçilen analizin **seçenekler paneli** tablonun yanında açılır, sağda **sonuç paneli** canlı güncellenir. Seçenek paneli: sol/üstte tüm değişkenler listesi, sağda "Dependent Variable", "Covariates", "Factors" gibi hedef kutular; değişken sürükle-bırak veya ok düğmesiyle taşınır. Altında katlanabilir bölümler (Model, Assumption Checks, Post Hoc, Plots) ve onay kutuları vardır. Seçenek değiştikçe sonuç anında yenilenir, "Tamam" düğmesi yoktur (doğrulandı: jamovi belgeleri ve repo README; ayrıntı düzeyi kısmen genel bilgi).

**Sonuçlar.** Tablolar APA'ya yakın biçimli (üst/alt çizgi, dikey çizgi yok); sağ tık ile tablo veya tüm analiz Word/LaTeX/HTML'e kopyalanır, "Export" ile PDF/HTML alınır (doğrulanmadı: ayrıntı).

**Syntax modu (doğrulandı).** Sağ üst menüden (⋮) "Syntax mode" işaretlenir. Analizler yine menüden çalışır, ama sonuçta eşdeğer R kodu ve R oturumu benzeri ASCII çıktı da görünür. Sağ tıkla kopyalanır. Sınırlamalar: üretilen kodda **veri içe aktarma adımı yoktur**; kod `jmv::` işlevlerini çağırır. Ayrıca "Rj Editor" modülü ile ayrı olarak R kodu yazılabilir. Bizim farkımız: kodu varsayılan olarak editörde, yorumlu ve veri okuma adımı dahil göstermek.

**Mimari (doğrulandı).** Depo: `client` (arayüz), `server`, `engine` (R işlemi), `jmvcore`, `jmv` (analizler), `electron` (masaüstü kabuğu). Çalışırken gömülü bir web sunucusu başlar ve arayüz tarayıcı penceresinde açılır. Analiz modülü: `.a.yaml` (seçenek tanımı), `.u.yaml` (arayüz), `.r.yaml` (sonuç şeması), `.b.R` (R6 sınıfı, `self$options`, `self$results`). Yani jamovi de bizim JSON sözleşmesine benzer bir "bildirimsel seçenek + bildirimsel sonuç" yaklaşımı kullanıyor; K11 bu açıdan doğru yönde.

**jamovi Cloud (doğrulandı).** Tarayıcıda çalışır ama hesaplama **sunucuda**; "Guest" katmanı ücretsiz, ancak kuyruk beklemesi, oturum süresi/boşta kalma sınırı ve büyük veri kısıtı var; "Priority" ve "Teams" ücretli. Sayısal limitler sayfada verilmemiş. Fark: bizim web sürümümüz istemci tarafında (WebR) çalışacağı için kuyruk/sunucu maliyeti yok, ilk indirme ise bizim bedelimiz.

**Lisans (doğrulandı).** Çoğu kaynak (client, server, electron) **AGPL-3.0**; engine ve `jmv` analizleri **GPL-2.0+**. JASP da **AGPL-3.0**. Sonuç: bu projelerden **kod kopyalanmamalı**, yalnızca arayüz fikirleri alınmalıdır; aksi halde bizim kod tabanımız da AGPL'e bağlanır.

## 2. JASP (kısa)

- Sol: veri/analiz seçenekleri, sağ: sonuç paneli; sonuçlar canlı güncellenir (doğrulandı: öne çıkan özellikler sayfası).
- Regresyonda değişken kutuları "Dependent Variable" ve "Covariates"; seçenekler "Statistics" (güven aralığı, kalıntı istatistikleri, Durbin-Watson, eşdoğrusallık tanıları: VIF/Tolerance) ve "Plots" gruplarında (doğrulandı: ders kılavuzu).
- "Assumption Checks" onay kutuları analiz içinde açılır ve ilgili tablo/grafik hemen altta çıkar; yani varsayım kontrolü ayrı bir araç değil analizin parçasıdır.
- Çıktı genel olarak APA stili tablolar ve grafikler üretir; PDF/HTML dışa aktarım ve LaTeX biçiminde tablo yapıştırma var (doğrulandı: Wikipedia).
- Eşik yorumu: kılavuzlar VIF < 5 / Tolerance > 0.2, bazıları VIF < 10 diyor; öğretimde eşiği kullanıcıya göstermek gerekir (sabit bir eşik sürümünü seçmeyin).

## 3. SPSS

**Variable View sütunları:** Name, Type, Width, Decimals, Label, Values, Missing, Columns, Align, Measure, Role (ilk altısı ve Measure doğrulandı; Columns = hücre gösterim genişliği, Align = sol/sağ/orta, Role = Input/Target/Both/None/Partition/Split (doğrulanmadı)). Data View ve Variable View sekme olarak alt çubukta değişir.

**Linear Regression diyaloğu (doğrulandı):** Analyze > Regression > Linear. Alanlar: Dependent, Independent(s) (Block'lara bölünebilir, Method: Enter/Stepwise vb.), Selection Variable, Case Labels, WLS Weight. Düğmeler:
- **Statistics:** Estimates, Confidence intervals, Model fit, R squared change, Descriptives, Part/partial correlations, Collinearity diagnostics, Durbin-Watson, Casewise diagnostics.
- **Plots:** ZPRED/ZRESID vb. dağılım grafikleri, histogram, normal olasılık grafiği.
- **Save:** tahmin, kalıntı, Cook uzaklığı, leverage vb. veri setine yeni sütun olarak yazılır.
- **Options:** F için giriş/çıkış ölçütleri, sabiti dahil etme, eksik veri işleme.

**Çıktı (doğrulandı):** Regresyon çıktısı sırayla Variables Entered/Removed, Model Summary, ANOVA, Coefficients tablolarından oluşur. **Output Viewer** soldaki ağaç (outline: Log, Title, Notes, tablolar) + sağdaki içerik şeklindedir; ağaçtan öğe seçilir/gizlenir/silinir. **Paste** düğmesi (diyalogdaki "Yapıştır") SYNTAX penceresine komut yazar: öğretim aracımızdaki "Kodu Yapıştır" tam bu kavramın karşılığı (doğrulanmadı: Paste/Output Viewer ağaç ayrıntıları genel bilgi).

## 4. R Commander ve BlueSky

- **R Commander (Rcmdr, tcltk):** Menü seçimi → R komutu "Script" penceresine yazılır → "Submit" ile çalıştırılır → komut ve çıktı "Output" penceresinde görünür. Böylece menüden öğrenen kullanıcı kodu adım adım görür. Arayüzü eski/yoğun; tablolar APA değil (doğrulanmadı, genel bilgi; resmi sayfa ayrıntı vermiyor).
- **BlueSky Statistics:** Diyalog tabanlı R GUI; analizler R'a (ve Python'a) dayanır, sonuç Office/R Markdown/HTML/LaTeX'e aktarılabilir, genişletme pazarı ve ücretli "Pro" sürümü var (doğrulandı). Diyalog → R sözdizimi editörü ilişkisi resmi sayfada ayrıntılı değil.
- Ortak ders: iyi öğretim aracı = **menü eylemi görünür kod olur**. Biz bunu ürünün merkezine koyuyoruz.

## 5. WebR

**Sürüm (doğrulandı):** Güncel **0.6.0** (R 4.6.0). Kritik: bu sürümde **ikili uyumluluk kırıldı**; eski webR için derlenmiş paketler çalışmaz, yani paket deposu ile webR sürümü eşleşmeli. 0.5.5'te **ServiceWorker kanalı kaldırıldı**.

**WebWorker:** WebR zaten kendi işçi iş parçacığında çalışır; `new WebR({baseUrl, channelType})` → `await webR.init()`. Arayüz mesajlarla konuşur (doğrulandı: bu ayrıntı genel bilgi, dokümanda "Worker Communication" bölümü var).

**İletişim kanalı (doğrulandı):**
- **SharedArrayBuffer:** sayfa "cross-origin isolated" ise varsayılan. Gerekli başlıklar: `Cross-Origin-Opener-Policy: same-origin` ve `Cross-Origin-Embedder-Policy: require-corp`. Doğrulama: `crossOriginIsolated === true`.
- **PostMessage:** başlık yoksa varsayılan geri düşüş. **R kodu kesilemez** (interrupt yok); `readline()`, `menu()`, `browser()` gibi etkileşimli girdiler çalışmaz. Performansı iyi, sıfır kopya aktarım yapabiliyor. `IDBFS` (kalıcı depolama) PostMessage gerektirir.
- Interrupt gerekiyorsa SAB şart. Alternatif: worker'ı `terminate()` edip yeniden başlatmak (başlatma maliyeti!).

**Cloudflare Pages (doğrulandı):** Statik çıktıya `_headers` dosyası konur (örn. `/*` altında iki COOP/COEP satırı); en fazla 100 kural, satır başına 2000 karakter. Başlıklar statik varlıklara uygulanır. COEP `require-corp` iken **tüm üçüncü taraf kaynaklar (CDN yazı tipi, harici betik) CORP/CORS başlığı göndermelidir**, yoksa engellenir. Bu nedenle webR dosyalarını CDN'den değil **kendi alan adımızdan** sunmak şart.

**Boyut (doğrulandı, jsDelivr dosya listesi, v0.6.0 npm paketi):** `R.wasm` yaklaşık **18,1 MB** (sıkıştırılmamış); çekirdek (R.wasm, R.js, BLAS/LAPACK) yaklaşık 20,8 MB; `dist/vfs/*` (R kütüphaneleri, yazı tipleri, GDAL/PROJ/UDUNITS verileri, sertifikalar) yaklaşık **26,7 MB**; toplam paket yaklaşık **48,6 MB**. Ağ üzerinde gzip/brotli ile küçülür (doğrulanmadı, ölçülmeli). `R.bin.data` ilk listede görünmedi (doğrulanmadı).

**Başlangıç süresi / bellek:** Resmî kaynaklarda sabit bir başlangıç süresi yok. Topluluk ölçümlerinde: ggplot2 çizimi ilk yüklemede "10+ sn" sürdü ve ggplot2 toplam **28 paket** çekiyor (ortanca paket ~481 KB, en büyüğü ~5,4 MB); Matrix, mgcv, farver `library()` aşamasında en yavaşlar (doğrulandı: rud.is karşılaştırması, 2023, eski sürüm). Bellek: bazı tarayıcılar WASM belleğini sınırlıyor (iPad ~250-500 MB, Mac ~1 GB); masaüstünde sorun değil, 4 GB cihazda ise worker belleği ölçülmeli.

**Paket durumu (depo `repo.r-wasm.org`):** `webr::install()` / `webR.installPackages()` ile yüklenir; paketler **WASM için önceden derlenmiş** olmalı, kaynaktan kurulamaz. Doğrulama sonucu:
- haven **2.5.5** var (doğrulandı), lmtest **0.9-40** var (doğrulandı).
- ggplot2, jsonlite, broom, car, readxl: listede ayrı girdi bulamadım (liste büyük, parçalı okundu; doğrulanmadı). Genel bilgi: bunların çoğu CRAN'dan WASM'a derlenir, ama **sistem kitaplığı gerektiren** paketler ve onlara bağlı olanlar derlenemez (R-universe: CRAN paketlerinin yaklaşık yarısı kullanılabilir). **Hf 3 duman testi: yedi paketin yedisini de `webr::install` ile dene.**
- Önemli: `car` ağır bağımlılık ağacına sahip olabilir (MASS, mgcv, nlme, lme4, quantreg vb.; doğrulanmadı). VIF için `car` yerine kendi 1/(1−R²) hesabımız ve Breusch-Pagan için basit formül daha hafif olabilir.

**Çevrimdışı paketleme (doğrulandı):** Üç yol: (1) `baseUrl` ile webR çalışma dosyalarını (release paketi veya kendi derlemeniz) kendi sunucunuzdan/Tauri varlıklarından vermek; (2) paketleri `rwasm::file_packager()` ile `.data` + `.js.metadata` imajına çevirip `webr::mount("/lib", kaynak)` ile WORKERFS olarak bağlamak ve `.libPaths()`'e eklemek (`.data.gz` + `gzip: true` ile sıkıştırılabilir); (3) kendi statik WASM deposunu barındırıp `repos` ayarlamak. Çevrimdışı için (2) önerilir: tek dosya, sürüm kilitli, lazy yükleme ile uyumlu.

## 6. Tauri v2

- **Boyut:** Tauri "asgari uygulama < 600 KB" diyor (doğrulandı, resmî ama pazarlama iddiası); gerçek boyut frontend + Rust bağımlılıklarına göre birkaç MB. Küçültme: `lto`, `opt-level="s"`, `strip`, `panic="abort"`, `removeUnusedCommands: true` (doğrulandı). Bizim durumda asıl yük **webR (≥ 20-50 MB ham)** olacak; ".exe birkaç MB" beklentisi webR gömülürse geçerli değil (aşağıda Riskler).
- **WebView2 (doğrulandı):** Windows 10 (Nisan 2018 ve sonrası) ve Windows 11'de çalışma zamanı işletim sistemiyle birlikte gelir. Kurulum modları: `downloadBootstrapper` (varsayılan, +0 MB, internet gerekir), `embedBootstrapper` (+~1,8 MB), `offlineInstaller` (+~127 MB), `fixedVersion` (+~180 MB). Çok eski/stripped Windows'ta WebView2 yoksa uygulama açılmaz.
- **COOP/COEP (doğrulandı):** `app.security.headers` altında iki başlık tanımlanır; **Tauri ≥ 2.1.0** gerekir; **yalnızca üretim derlemesinde** eklenir (geliştirmede Vite `server.headers` gerekir); IPC'ye uygulanmaz. WebView2 üzerinde gerçekten `crossOriginIsolated` olup olmadığı bu kaynaklarda doğrulanmadı, test edilmeli.
- **Sidecar (doğrulandı):** `bundle.externalBin` ile ikili dosya eklenir; dosya adı hedef üçlüsüyle biter (`rscript-x86_64-pc-windows-msvc.exe`); `shell:allow-execute/spawn` izni; JS'de `Command.sidecar()`, Rust'ta `app.shell().sidecar()`; `spawn()` ile stdout olayları okunur, `child.write()` ile stdin'e yazılır. Tek bir exe için iyi; ancak **Portable R bir klasör** (kütüphaneler, DLL'ler), bu sidecar sayfasında kapsanmıyor, "Embedding Additional Files" (resources) ile eklenmeli (doğrulanmadı). Çıktı: Rscript + stdin/stdout JSON akışı, K7 yedeği için uygun.
- Düz "portable exe" (kurulumsuz) için resmî belge bulunamadı (doğrulanmadı); varsayılan çıktı kurucu paketlerdir (NSIS/MSI).

## 7. Hafif kütüphaneler

- **CodeMirror 6 R modu (doğrulandı):** `@codemirror/legacy-modes/mode/r` içinden `r`; `StreamLanguage.define(r)` ile kullanılır (`@codemirror/language` gerekir). Not: legacy-modes deposu arşivlendi/taşındı; paket çalışıyor ama uzun vadeli bakım için kopyalamak mantıklı. `basicSetup` yerine minimal kurulum (satır numarası, geçmiş, vurgulama) seçilmeli; topluluk raporunda `basicSetup` yerine minimal kurulum yaklaşık 25 KB kazandırdı. Monaco tek başına ~2,4 MB indirme (Sourcegraph ölçümü).
- **uPlot (doğrulandı):** ~48 KB min (gzip değeri verilmemiş), MIT, Canvas 2D, WebGL/WASM yok. Çizgi, alan, basamak, bar yolları destekler; **animasyon, istatistik işleme, yığılmış seri, yerleşik sürükleyerek kaydırma yok**. Dağılım (artık-tahmin), Q-Q ve histogram (bar) çizilebilir; kutu grafiği için elle SVG daha uygun olabilir (doğrulanmadı).
- **TanStack Virtual (doğrulandı kısmen):** sadece görünen satırları + "overscan" çizer, dinamik satır yüksekliği destekler, framework bağımsız çekirdek. Boyut resmî sayfada yok (genelde birkaç KB gzip; doğrulanmadı). Sabit satır yüksekliği (veri tablosu) kullanıp ölçüm maliyetinden kaçının.

---

## Tasarım için çıkarımlar

1. **Canlı mod yerine "Tamam / Kodu Yapıştır"** (SPSS gibi): jamovi/JASP canlı güncelleme, zayıf cihazda her seçenek tıklamasında R çalıştırır. Seçenek panelinde kod önizlemesi canlı olsun (ucuz, JS ile üretilir), R ise yalnızca Tamam'da çalışsın.
2. **Değişken listesi + hedef kutular + ok düğmesi** (SPSS/jamovi ortak deseni); çift tıklama ve sürükle-bırak da çalışsın; kutuda tip uyarısı (nominal değişken Bağımlı'ya konamaz).
3. **Seçenekleri katlanabilir gruplara böl** (jamovi: Model / Varsayım Kontrolleri / Grafikler); SPSS'in 4 alt diyaloğu yerine tek panel içinde akordeon, daha az pencere.
4. **Varsayım kontrolü analizin içinde** (JASP): Shapiro-Wilk, VIF, Breusch-Pagan sonuçları aynı çıktıda "Geçti/Uyarı" rozetiyle, eşik değeri ve tek cümlelik Türkçe yorumla.
5. **Eşikleri açıkça yaz** (VIF 5 mi 10 mu): kaynaklar çelişiyor; ders paketi (.json) ile hoca eşiği seçebilsin.
6. **Syntax modu = ana özellik**: jamovi'nin eksiği (veri içe aktarma yok) bizde olmasın; üretilen kod, veriyi okuma + etiket/eksik değer dönüşümü + analiz adımlarını yorumlu ve **kendi başına çalışır** biçimde içersin.
7. **Output Viewer ağacı** (SPSS): çıktı panelinin üstünde küçük içindekiler/ağaç, öğeyi gizle/sil/kopyala. Karmaşık sürükle-bırak yok.
8. **Tabloyu APA'ya kopyalama**: sağ tık "Word'e kopyala / CSV". jamovi/JASP gibi çizgisiz APA stili; HTML tablo panoya hem `text/html` hem düz metin olarak yazılsın.
9. **Variable View'ı sadeleştir**: Ad, Etiket, Tür, Ölçek, Değerler, Eksik, Rol (SPSS'in Width/Decimals/Columns/Align sütunlarını MVP'de gizle; gelişmiş sekmede tut). Ölçek→R tipi eşlemesi sütun başlığında görünsün.
10. **Eksik değer tanımını tek tıkla yaz ve kodda göster** (SPSS "Missing" sütunu → `NA` dönüşümü kodda açık).
11. **Grafik = ham veri → uPlot/SVG** (K8 doğru); uPlot'ta animasyon/yığılma yok, zaten bize gerekmez.
12. **R Commander dersi:** komut + çıktı sırası; her çalıştırmada kod bloğu çıktının başlığına bağlansın (hangi kod hangi tabloyu üretti).
13. **Kaçın:** canlı yeniden hesaplama, modül mağazası (jamovi/BlueSky), Bayes/ileri seçenek yığını, sürüklenebilir kayan pencereler, blur/gölge (K12).
14. **jamovi Cloud farkı:** "kuyruk yok, sunucu yok, veri tarayıcıdan çıkmaz" mesajını öne çıkar (öğrenci veri gizliliği için de değerli).
15. **Hata yüzeyi:** SPSS'in "uyarı + devam" tarzı çıktı uyarıları kadar dostane; Türkçe hata çevirmeni `warnings[]` ile uyumlu.

## Riskler

**K ile çelişen / K'yı zorlayan bulgular**

- **K6/K7 (Tauri ".exe birkaç MB" + çevrimdışı WebR) — ÇELİŞKİ:** webR çekirdeği tek başına ~20 MB, tam paket ~48,6 MB ham (VFS ~26,7 MB, içinde GDAL/PROJ verileri). Tauri frontend varlıkları ikiliye gömülür; sonuç **onlarca MB** olacak, "birkaç MB" değil. Çözüm seçenekleri: VFS'yi yalnız gerekli kısımlarla küçült (doğrulanmadı), paketleri WORKERFS imajı olarak ayrı dosyaya koy, sıkıştır. CLAUDE.md'deki ".exe birkaç MB" ifadesi "Tauri kabuğu birkaç MB, WebR varlıkları ayrı" şeklinde düzeltilmeli.
- **K5/K10 (WebWorker + Service Worker önbelleği) — kısmi gerilim:** webR'ın **ServiceWorker iletişim kanalı 0.5.5'te kaldırıldı**. K10'daki service worker yalnızca **varlık önbelleği** için olmalı; kanal olarak kullanılamaz. Cloudflare Pages `_headers` ile COOP/COEP zaten verilebildiği için `coi-serviceworker` hilesine gerek yok, ama eklenirse ilk yüklemede yeniden yükleme yaratır.
- **K5 (UI asla donmaz) — kısmi:** PostMessage kanalında R kodu **kesilemez**; sonsuz döngü veya ağır analiz iptal edilemez. SAB varsa kesilebilir. Tauri'de COOP/COEP işe yaramazsa iptal = worker'ı öldürüp webR'ı yeniden başlatmak (yavaş). Hf 3'te "iptal düğmesi" senaryosu ölçülmeli.
- **K9 (tembel yükleme) — doğru ama maliyetli:** `library()` bazı paketlerde yavaş (Matrix, mgcv); `car` ağır bağımlılık getirebilir. Öneri: VIF ve Breusch-Pagan'ı kendi R kodumuzla yaz, `car`/`lmtest` bağımlılığını MVP'den çıkar (yalnızca doğrulama testinde karşılaştır). Böylece K9 bile gerekmeyebilir.
- **K8 (ggplot2 yalnızca dışa aktarımda) — doğrulandı:** ggplot2 28 paket çekiyor, ilk çizim 10+ sn raporlanmış; karar doğru.
- **K7 (Rscript yan süreç):** Sidecar mekanizması stdout/stdin için uygun; ama Portable R **klasör** olduğundan `externalBin` yetmez, `resources` ile gömülmeli (doğrulanmadı) ve boyutu yüzlerce MB olur; ".exe kurulumsuz" iddiasını zayıflatır.

**Diğer riskler**
- **Bellek hedefi (<300 MB):** webR worker + WebView2 birlikte hedef cihazda ölçülmedi; tarayıcılar WASM belleğini sınırlayabiliyor.
- **WebView2 bağımlılığı:** Eski Windows'ta kurulu değilse uygulama açılmaz; çevrimdışı kurucu +~127 MB. Lab bilgisayarlarında önceden kontrol gerekli.
- **Tauri COOP/COEP:** yalnızca üretim derlemesinde ve ≥ 2.1.0'da; dev ortamında farklı davranış. COEP `require-corp` tüm harici kaynakları (Google Fonts vb.) kırar → yazı tipleri yerel olmalı.
- **Paket eşleşmesi:** webR 0.6.0 ikili uyumluluğu kırdı; webR sürümünü ve paket imajını birlikte kilitle, otomatik güncelleme yok.
- **Lisans (AGPL/GPL):** jamovi/JASP kodu kopyalanırsa kod tabanımız AGPL olur. Yalnızca arayüz fikirleri; R Commander (GPL) için de dikkat.
- **WebR paket listesi doğrulaması eksik:** readxl, ggplot2, jsonlite, broom, car için bu araştırmada kesin kanıt yok; Hf 3 duman testinde zorunlu.
- **CodeMirror legacy-modes** arşivlendi; R modu çalışıyor ama uzun vadede kendi kopyamızda tutmak gerekebilir.
- **Başlangıç süresi hedefi (<5 sn ilk açılış):** 18 MB wasm + VFS ilk açılışta zor; hedef "önbellekten <1 sn" ile "ilk açılış yükleme ekranı + ilerleme çubuğu" olarak yeniden tanımlanabilir. Ölçüm yok.

## Kaynaklar

- https://opensource.posit.co/blog/2026-06-18_webr-0-6-0/
- https://github.com/r-wasm/webr/releases
- https://docs.r-wasm.org/webr/latest/serving.html
- https://docs.r-wasm.org/webr/latest/communication.html
- https://docs.r-wasm.org/webr/latest/packages.html
- https://docs.r-wasm.org/webr/latest/mounting.html
- https://docs.r-wasm.org/webr/latest/downloading.html
- https://docs.r-wasm.org/webr/latest/
- https://www.tidyverse.org/blog/2024/10/webr-0-4-2
- https://data.jsdelivr.com/v1/packages/npm/webr@0.6.0?structure=flat
- https://github.com/r-wasm/webr/issues/346
- https://rud.is/data/webr-packages.json
- https://ropensci.org/blog/2023/11/17/runiverse-wasm/
- https://www.r-bloggers.com/2023/03/webr-wasm-r-package-load-library-benchmarking-rabbit-hole/
- https://r-wasm.github.io/rwasm/
- https://developers.cloudflare.com/pages/configuration/headers/
- https://v2.tauri.app/security/http-headers/
- https://playbooks.com/skills/dchuk/claude-code-tauri-skills/tauri-http-headers
- https://v2.tauri.app/distribute/windows-installer/
- https://v2.tauri.app/develop/sidecar/
- https://v2.tauri.app/concept/size/
- https://tauri.app/start/
- https://docs.jamovi.org/_pages/um_6_syntax_mode.html
- https://docs.jamovi.org/_pages/tut_0104-implementing-an-analysis.html
- https://docs.jamovi.org/_pages/jmv_overview.html
- https://www.jamovi.org/cloud.html
- https://github.com/jamovi/jamovi
- https://raw.githubusercontent.com/jamovi/jamovi/master/LICENSE.md
- https://github.com/jasp-stats/jasp-desktop
- https://jasp-stats.org/features/
- https://utc.pressbooks.pub/step-by-step-JASP-guides/?p=215
- https://en.wikipedia.org/wiki/JASP
- https://www.ibm.com/support/knowledgecenter/SSLVMB_subs/statistics_mainhelp_ddita/spss/base/dataedit_auto_1.html
- https://www.ibm.com/support/knowledgecenter/SSLVMB_24.0.0/spss/base/idh_regs.html
- https://www.ibm.com/support/knowledgecenter/SSLVMB_24.0.0/spss/base/idh_regr_sta.html
- https://stats.oarc.ucla.edu/spss/output/regression-analysis/
- https://socialsciences.mcmaster.ca/jfox/Misc/Rcmdr/
- https://www.blueskystatistics.com/
- https://github.com/codemirror/legacy-modes
- https://github.com/leeoniya/uPlot
- https://tanstack.com/virtual/latest
- https://discuss.codemirror.net/t/minimal-setup-because-by-default-v6-is-50kb-compared-to-v5/4514
- https://sourcegraph.com/blog/migrating-monaco-codemirror
