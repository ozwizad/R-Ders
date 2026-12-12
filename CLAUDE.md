# R-Ders — SPSS tarzı, R motorlu istatistik öğretim aracı

> **Durum (2026-12-12): v1.8.1 — açık QA maddeleri kapandı (K34), klavye düzeltmeleri v1.8.0'da.** v1.8: A+C arayüzü (K33). v1.7: veri düzenleme, SPSS özel tablolar, tablo düzenleyici, masaüstü doğrulama. v1.5: ROADMAP Faz A–D (docs/ROADMAP.md). v1.0 tamam. Ayrıntı ve doğrulama: FINAL.md. Klasör yapısında `shared/` (katalog) ve `docs/` (sözleşme, güvenlik, denetim, masaüstü) var.

> Çalışma adı: **R-Ders** (değiştirilebilir). Bu dosya projenin "beyni": her ajan/oturum işe başlamadan önce okur.

## Ürün tanımı
Türkçe, istatistik dersleri için **öğretim odaklı** analiz aracı. SPSS gibi menüyle analiz yapılır;
her menü seçimi **yorum satırlı, temiz R koduna** çevrilip editörde gösterilir; sonuç APA tablosu olarak çıkar.
Tek kod tabanından **web** (sıfır kurulum) ve **Windows .exe** (kurulumsuz/taşınabilir) sürüm.

### Rakipler ve farkımız
- jamovi (R tabanlı, SPSS benzeri, syntax modu, web sürümü), JASP, R Commander, BlueSky, SPSS.
- Farkımız: **tamamen Türkçe**, **Türkçe hata çevirmeni**, **hoca/ders paketleri (.json)**,
  **menü → canlı R kodu** (öğretim aracı), **ultra hafiflik** (en kötü laptopta akıcı).
- Konumlandırma: "SPSS alternatifi" değil, "istatistik dersi için Türkçe öğretim aracı".

## Kesinleşmiş mimari kararlar (2026-12-03)
| # | Karar | Gerekçe |
|---|---|---|
| K1 | Tek arayüz, motor soyutlaması (`REngine` arayüzü) | Bakım yükü yarıya iner; motor sonradan değişebilir |
| K2 | UI: React + TypeScript + Vite + Tailwind + shadcn/ui (Radix) | Web ve masaüstünde birebir aynı arayüz |
| K3 | Editör: **CodeMirror 6** (Monaco DEĞİL) | Monaco birkaç MB; CodeMirror çok daha hafif |
| K4 | Tablo: TanStack Table + **TanStack Virtual** (sanal kaydırma) | Büyük veride akıcılık |
| K5 | Web motoru: **WebR, WebWorker içinde** | Sıfır kurulum; UI asla donmaz |
| K6 | Masaüstü: **Tauri v2** (sistem WebView2, Electron değil) | .exe birkaç MB |
| K7 | Masaüstü motoru: başlangıçta WebR (çevrimdışı paketli). **3. haftada en kötü laptopta ölç**; yetmezse **Portable R + Rscript süreci (stdin/stdout JSON)** adaptörü. Rust'ta kalıcı gömülü R oturumu YOK | Native R zayıf makinede daha hızlı/az bellek; ama önce basit yol |
| K8 | Grafik: ekranda R'dan **sadece veri** → hafif JS (uPlot / SVG). ggplot2 yalnızca "yüksek çözünürlükte dışa aktar"da | ggplot2 WebR'da ağır |
| K9 | Paketler **tembel yükleme** (car/lmtest regresyon menüsü açılınca) | Açılış hızı |
| K10 | Service worker ile WebR varlık önbelleği | 2. açılış neredeyse anlık (lab PC'leri) |
| K11 | R ↔ UI sözleşmesi: tüm analizler **standart JSON** döndürür (bkz. `docs/json-sozlesmesi.md`) | Motordan bağımsız çıktı paneli |
| K12 | Görsel sadelik: blur/ağır gölge/ağır animasyon yok | Zayıf entegre GPU |
| K13 | Figma yok → doğrudan Design artifact + shadcn bileşenleri | 1 hafta kazanç |
| K14 | Kapsam dışı (MVP sonrası): Supabase canlı senkron, LaTeX dışa aktarım | Odak |

### Araştırma sonrası güncellemeler (2026-12-03, bkz. docs/arastirma.md)
- **K6 düzeltme:** Tauri kabuğu birkaç MB; WebR varlıkları (~20 MB çekirdek, ~48 MB tam) ayrı. Hedef: VFS'yi küçült, paketleri WORKERFS imajı olarak ayrı dosyada tut.
- **K5 not:** PostMessage kanalında R kodu kesilemez → "İptal" = worker'ı öldür + WebR yeniden başlat. COOP/COEP varsa SharedArrayBuffer kanalı (kesilebilir). Cloudflare Pages'te `_headers` ile COOP/COEP ver; tüm varlıklar (yazı tipleri dahil) kendi origin'imizden.
- **K9 güçlendirme:** car/lmtest/broom MVP bağımlılığı DEĞİL. VIF, Breusch-Pagan, Durbin-Watson kendi base-R kodumuzla (r/ klasöründe yapıldı, car/lmtest ile eşitliği test edildi). Zorunlu tek paket: jsonlite.
- **K10 not:** Service worker yalnızca varlık önbelleği (WebR'ın SW kanalı 0.5.5'te kaldırıldı).
- **K15 (yeni):** WebR sürümü ve paket imajı birlikte kilitlenir (0.6.0 ikili uyumluluğu kırdı). Otomatik güncelleme yok.
- **K16 (yeni):** Canlı yeniden hesaplama YOK. Diyalogda kod önizlemesi canlı (JS), R yalnızca "Tamam"da çalışır.
- **K17 (yeni):** jamovi/JASP AGPL → kod kopyalanmaz, yalnızca arayüz fikirleri.
- **K18 (yeni):** Üretilen kod kendi başına çalışır: veri okuma + eksik/etiket dönüşümü + analiz (jamovi syntax modunun eksiği).
- **K19 (yeni):** Seçenekler tek panelde akordeon (Model / İstatistikler / Varsayımlar / Grafikler); SPSS'in 4 alt penceresi yok.

### v1.0 kararları (2026-12-04, "hocaya sunulabilir tam sürüm")
- **K20:** R tarafında SIFIR paket. jsonlite da kaldırıldı (kendi JSON yazıcımız `rders_to_json`). WebR'da hiçbir paket indirilmez → tamamen çevrimdışı, paket deposu riski yok.
- **K21:** Masaüstü de WebR kullanır (K7'nin Rscript yolu iptal). Gerekçe: WebR tarayıcı sanal alanında çalışır; .rders dosyasından gelen R kodu bilgisayara erişemez (güvenlik) ve kullanıcı R kurmaz.
- **K22:** Tek doğruluk kaynağı `shared/katalog.json`: menüler, diyalog slotları, seçenekler. UI diyalogları katalogdan üretir; R `rders_run(id, veri, opts)`.
- **K23:** Çıktı sözleşmesi v0.2 (`blocks`: heading/table/plot/text/assumptions), bkz. docs/json-sozlesmesi.md.
- **K24:** Veri WebR'a kod metniyle değil yapılandırılmış nesneyle aktarılır; değişken adları üretilen koda yalnızca kaçışlanmış dizgi olarak girer (R kod enjeksiyonu yok).
- **K25 Güvenlik:** CSP (script-src 'self' 'wasm-unsafe-eval'; connect-src 'self'; object-src 'none'), dangerouslySetInnerHTML yok, dış ağ isteği yok, dosya boyutu sınırları, ayrıştırıcılar bozuk dosyaya dayanıklı, `npm audit` temiz, Tauri izinleri en az (shell yok). Dönüşüm ifadeleri (Değişken hesapla/Filtre) `eval` olmadan kendi ayrıştırıcımızla.
- **K26 Göz dostu arayüz:** kırık beyaz zemin (saf beyaz değil), yumuşak koyu tema (saf siyah değil), WCAG AA kontrast, yazı boyutu ayarı, ilk açılışta karşılama ekranı ve "Hangi testi seçmeliyim?" sihirbazı.
- **K27 (2026-12-10):** Veri Görünümü'nde Excel/Sheets yapıştırma (TSV), dikdörtgen seçim, Bul/Değiştir, Git; Özel Tablolar CTABLES çekirdeğine genişletildi (iç içe/alt alta, harfli testler, `columnGroups2`); çıktı tabloları düzenlenebilir (`OutputItem.edits`) ve pivot düğmeli. Ayrıntı: docs/json-sozlesmesi.md, docs/cikti-gorunumu.md §6.
- **K33 (2026-12-11) Arayüz yenilemesi "A + C":** kullanıcı üç taslaktan (A sade çalışma alanı, B defter, C tanıdık SPSS) A'yı seçti, C'nin ciddiyetini istedi. Uygulama: koyu lacivert üst çubuk (R-Ders, **Analiz ara** kutusu Ctrl+K, "Menüler" düğmesi) + altında SPSS menü çubuğu (gizlenebilir, tercih kalıcı), sol ikon şeridi (Veri/Değişkenler/Ders/R kodu/Çıktı), alt durum çubuğu (R durumu, gözlem × değişken, ağırlık/bölme), ders sorusu kart düzeninde (H₀/H₁/α kutuları, adım kartları, yapılan adımda ✓), çıktı kartı üstünde **sonuç özeti** ("p = .093 · α = .05 düzeyinde anlamlı değil · H₀ reddedilemez"). Özet APA cümlesindeki TEK p'den okunur ve yalnızca ana hipotez testi olan analizlerde (`P_CARD_ANALYSES`, 54 analizin APA cümleleri WebR'da incelenerek seçildi) gösterilir; Keşfet (Shapiro p), Bartlett, ARIMA artık testi hariç: "anlamlı" yazmak yanıltır. **K26 revizyonu:** zemin hâlâ kırık beyaz ama serin tonlu (#F2F4F8 / panel #FBFCFE), vurgu #2F5DA8; yazı tipi **IBM Plex Sans** (SIL OFL, yerel woff2, yalnızca latin + latin-ext, 6 dosya ≈ 120 KB; dış istek yok). Telefonda "Aa" düğmesi yazı boyutu/çıktı stili seçicilerini açar (QA B9 kapandı). Büyük harfli başlıklar kaldırıldı.
- **K34 (2026-12-12) Açık QA kapanışı:** B7/B8 v1.8.0'da kapandı (klavye); B10 çok sayfalı .xlsx açılınca sayfa seçici diyaloğu (`SheetDialog`, ilk sayfa hemen açılır, seçimle değişir); B11 `c_ordreg.R`/`c_loglinear.R` tek-düzey hataları `NOT_TWO_LEVELS`, seçim/sınır hataları `BAD_OPTION` kodu verir (UNKNOWN değil); B12 tablo/grafik araç çubuğu başlığın üstünde ayrı satırda (başlığı örtmez); .sav'da tanımlı ağırlık değişkeni artık `weightVar` olarak içe aktarılır ve .sav dışa aktarımında geri yazılır.
- **Kapsam:** "SPSS'teki her şey" değil; istatistik lisans müfredatındaki SPSS Analiz menüsü (katalogdaki 32 analiz/grafik) + Dönüştür/Veri menüsünün temel işlemleri.

### v1.1 kararları (2026-12-04, "ders materyalini sadeleştir")
- **K27 Ders paketi:** `.rders` içinde `"format": "rders-ders"` = soru + veri + adım + hocanın R kodu + beklenen değerler tek dosyada (bkz. docs/ders-paketi.md). Hazır paketler `app/public/dersler/` (index.json). Pakette R kodu yalnızca gösterilir, asla otomatik çalışmaz; action'lar katalogla doğrulanır.
- **K28 Pilot dersler:** İST377 (Uygulama 1–3, SPSS notları) ve İST367 (Uygulama 1–7, SPSS çözümleri) paketleri hocanın kendi verisi/.sav dosyalarıyla üretilir (`/home/claude/build/build_packs.py`, `build_ist367.py`). Kabul ölçütü: hocanın R kodundaki ve SPSS çözümündeki her sayı R-Ders'te birebir (r/tests/test_ist377.R, test_ist367.R; app/scripts/run-lessons.mjs).
- **K29:** SPSS ile R'ın farklı sonuç verdiği yerlerde (süreklilik düzeltmesi, kesin/asimptotik p) ikisi de gösterilir (`rstyle`, `continuity` seçenekleri); paket notu farkı açıklar.

### v1.5 kararları (2026-12-05, roadmap A–D)
- **K30 Ağırlık ve bölme R'da:** `rders_run` önce `rders_apply_weight` (tamsayı satır tekrarı), sonra Split File varsa `rders_run_split` ile her alt grubu çalıştırıp çıktıyı birleştirir. Böylece editörde çalıştırılan kod da aynı sonucu verir. `.weight/.split/.split_mode` seçeneklerini yalnızca motor ekler; paket/kullanıcı veremez.
- **K31 Kapsam Hacettepe müfredatına göre:** İST366/467/477/405/432 + kategorik veri için analizler eklendi (c_*.R, d_*.R). Bayesci, sinir ağları, OMS vb. bilinçli olarak kapsam dışı (ROADMAP "Yapılmayacaklar").
- **K32 Plot sözleşmesi v0.3:** errorbar, xy, acf, dendrogram, scattermatrix (docs/json-sozlesmesi.md). Yeni analizler grafiklerini bu türlerle üretir; UI yalnızca bunları çizer.
- **Test komutu notu:** R testleri `LANG=C.UTF-8 LC_ALL=C.UTF-8 Rscript r/tests/test_*.R` ile çalıştırılmalı (yoksa UTF-8 kaynak hatası).

## Performans bütçesi (hedef cihaz: 4 GB RAM, çift çekirdek eski laptop)
- İlk açılış: ilerleme çubuklu yükleme ekranı, arayüz < 1 sn'de etkileşimli (R arka planda yüklenir); önbellekten sonra R hazır < 3 sn — Hf 3'te ölçülüp kesinleşecek
- Arayüz belleği < 300 MB
- Uygulama JS paketi (WebR hariç) < 2 MB, ilk yük < 500 KB gzip
- Her hafta hedef cihazda ölçülür. Bütçeyi aşan PR girmez.

## Arayüz yerleşimi
3 panel: **Sol** Data/Variable View + SPSS tarzı menüler · **Orta** canlı R editörü · **Sağ** APA Output Viewer.
Analiz diyaloğu: değişken listesi → Bağımlı / Bağımsız kutuları (oklarla taşıma), Seçenekler, Tamam / Kodu Yapıştır.
Açık/koyu tema. Tüm metinler Türkçe.

## Variable View → R eşlemesi
| Ölçek | R tipi |
|---|---|
| Nominal | `factor` (etiketler `levels/labels`) |
| Ordinal | `ordered` factor |
| Scale | `numeric` |
Eksik değer tanımı (ör. 99) → `NA`'ya çevrilir, üretilen kodda açıkça gösterilir.

## Fazlar
1. (Hf 1–2) Tasarım + iskelet + REngine sözleşmesi
2. (Hf 3–4) WebR worker, .csv/.xlsx/.sav yükleme, Data/Variable View — **Hf 3 sonunda zayıf laptop ölçümü (K7 kararı)**
3. (Hf 5–8) MVP: **yalnızca Betimsel + Doğrusal Regresyon**, uçtan uca; kod üreteci; APA + varsayım kontrolleri (Shapiro-Wilk, VIF, Breusch-Pagan); Word/CSV kopyalama
4. Ders paketleri (.json) + Türkçe hata çevirmeni
5. t-testi, ANOVA, parametrik olmayan, ki-kare, lojistik; Cloudflare Pages + .exe/.zip; pilot

**Kritik kural:** Faz 3 bitmeden başka teste geçilmez.
**Pilot:** İST 367 (ANOVA) ve İST377 (parametrik olmayan) ders verileri.

## Klasör yapısı
```
rders/
  CLAUDE.md, FINAL.md
  docs/            araştırma, json sözleşmesi, tasarım notları
  app/             Vite + React + TS arayüz (src/engine, src/components, src/features)
  app/src-tauri/   Tauri v2 masaüstü kabuğu
  r/               R analiz betikleri (JSON döndüren fonksiyonlar) + testler
```

## Ajan çalışma kuralları
- Alt ajan görevleri (GLM/DeepSeek/Codex) ve denetim listesi: `docs/AJAN-GOREVLERI.md`. Claude beyindir: görev verir, çıktıyı denetler, birleştirir.
- Kararları (K1–K14) değiştirmek için önce bu dosyada gerekçeli güncelleme.
- Her yeni analiz: R fonksiyonu + JSON şeması + kod üreteci şablonu + test, dördü birlikte.
- UI metni Türkçe; kod/tanımlayıcılar İngilizce.
