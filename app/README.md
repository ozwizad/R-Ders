# R-Ders — Arayüz (app)

Türkçe, R motorlu istatistik öğretim aracının arayüzü: Vite + React + TypeScript + Tailwind v4.
Hesaplama tarayıcıda **WebR** (WebAssembly R) ile, bir Web Worker içinde yapılır; verileriniz bilgisayardan çıkmaz.
Mimari kararlar: `../CLAUDE.md` · R↔UI JSON sözleşmesi: `../docs/json-sozlesmesi.md` · Analiz kataloğu: `../shared/katalog.json`.

## Kurulum

Önkoşul: Node 20+ (masaüstü sürümü için ayrıca Rust ve Windows'ta WebView2).

```bash
npm install
```

`dev`, `build` ve `test` öncesi `scripts/sync-r.mjs` otomatik çalışır: `../r/R/*.R` → `public/r/`, `../shared/katalog.json` → `src/generated/`,
örnek veri (`../r/inst/sample/ornek-veri.csv` ve `.meta.json`) → `public/`, WebR çalışma zamanı → `public/webr/`.

## Çalıştırma

```bash
npm run dev          # http://localhost:5173 (COOP/COEP başlıklarıyla)
npm run build        # tsc + üretim derlemesi (dist/)
npm run preview      # derlemeyi üretim başlıklarıyla (COOP/COEP + CSP) yerelde sına
npm run tauri dev    # masaüstü kabuğu (Rust + Tauri v2)
npm run tauri build  # Windows .exe / kurulum paketi
```

İlk açılışta "Örnek veriyle dene" ile 100 gözlemli, 16 değişkenli öğrenci verisi yüklenir; 54 analizin hepsi bu tek veri kümesiyle denenebilir
(`ders_calisma_saati, devamsizlik, onceki_not, final_notu, cinsiyet, bolum` + tekrarlı ölçüm `on_test/son_test/takip`, ikili `gecti`, Likert `madde1..5`, sıralı `memnuniyet`).
Örnek veri `../r/inst/sample/uret_ornek_veri.R` ile yeniden üretilir:

```bash
cd ../r && LC_ALL=C.UTF-8 Rscript inst/sample/uret_ornek_veri.R
```

## Testler

| Komut | Ne sınar | Süre |
|---|---|---|
| `npm test` | Vitest: veri katmanı, içe/dışa aktarma, dönüşümler, kod üretici, APA biçimleme, CSV enjeksiyonu, fuzz | ~5 sn |
| `npm run smoke` | Node'da gerçek WebR: 54 analizin hepsi (`node scripts/smoke-webr.mjs --webr public/webr`) | ~1 dk |
| `npm run e2e` | Chromium + gerçek WebR, tam arayüz (aşağıya bakın) | ~5 dk |
| `cd ../r && LC_ALL=C.UTF-8 Rscript tests/test_all.R` (+ `test_a.R`, `test_b.R`) | R analiz işlevleri | ~1 dk |

### Uçtan uca (e2e) testler

Python Playwright + Chromium gerekir (`pip install playwright && playwright install chromium`; ayrıca `python-docx`, `openpyxl`; `.sav` fixture'ı için R + `haven`).

```bash
npm run e2e                                   # derler, vite preview başlatır, her şeyi çalıştırır
python3 tests/e2e/run_e2e.py analizler        # yalnızca 54 analiz
python3 tests/e2e/run_e2e.py akislar          # yalnızca akışlar (içe aktarma, dönüşümler, iptal, proje, dışa aktarma…)
python3 tests/e2e/run_e2e.py hepsi -k ttest_ind,project_save_reload   # seçili testler
RDERS_TALL=1 python3 tests/e2e/run_e2e.py analizler   # her çıktıyı ayrı PNG olarak kaydeder (görsel inceleme)
RDERS_URL=http://localhost:4173 RDERS_SHOTS=/tmp/rders-e2e …          # adres ve ekran görüntüsü klasörü
```

- **54 analiz:** her biri gerçek menüden açılır, değişkenler arayüzle (ok düğmesi) atanır, tüm seçenekler açılır, Tamam'a basılır.
  Çıktı, projeyi `.rders` olarak indirip içindeki gerçek R sonucuyla (`blocks`) karşılaştırılır: tablo/satır/sütun sayıları, grafik işaretleri, APA ve Yorum kutuları, varsayımlar, uyarılar; hata kartı ve konsol hatası olmamalı.
- **Akışlar:** .sav (değer etiketleri), .xlsx, `;` ve ondalık virgüllü .csv; Değişken hesapla, Yeniden kodla, Filtre, Sırala, Geri al; kaydedilen sütunların veriye eklenmesi; Türkçe hata kartları; sürükle-bırak/çift tıklama/klavye ile atama; editörde R kodu + `while(TRUE){}` sırasında İptal; proje kaydet → yeniden aç; Word (.docx, python-docx ile), HTML ve yazdırma; CSV formül enjeksiyonu.
- Sonuç tablosu terminale ve `tests/e2e/sonuc.json`'a yazılır; başarısızlıkta çıkış kodu 1.

## Proje yapısı

```
src/
  App.tsx, main.tsx         kabuk; ağır bölümler React.lazy ile ayrı parçalarda (ErrorBoundary ile korunur)
  engine/                   REngine arayüzü, tipler, webr/ (worker, aktarım, doğrulama)
  data/                     içe/dışa aktarma (.csv .xlsx .sav .rders), dönüşümler, ifade ayrıştırıcı (eval yok)
  codegen/                  diyalog seçeneklerinden yorumlu, kendi başına çalışan R kodu
  features/                 veri tablosu, değişken görünümü, analiz diyaloğu (katalogdan), editör, sihirbaz
  output/                   APA tabloları, 8 tür SVG grafik, çıktı görüntüleyici
  export/                   Word / HTML dışa aktarma (tembel yüklenir)
  state/                    tek küçük store + eylemler
  lib/                      APA biçimleme, eksen aralıkları, pano, tema belirteçleri
public/                     r/ (R betikleri), webr/ (çalışma zamanı), ornek-veri.csv + .meta.json, sw.js, _headers
scripts/                    sync-r.mjs, smoke-webr.mjs
tests/                      Vitest testleri; tests/e2e/ Playwright (Python) paketi
src-tauri/                  Tauri v2 kabuğu
```

## Boyut bütçesi

Karşılama ekranında WebR indirilmez. Ana JS yaklaşık 153 kB gzip boyutundadır. Diyaloglar, veri tablosu, çıktı/grafikler, kod editörü, Word/HTML dışa aktarma ve değişken görünümü gereksindiğinde yüklenir. İlk kez veri, ders veya R düzenleyicisi açıldığında WebR varlıkları (~21 MB) yüklenir ve tarayıcı izin verdiğinde önbelleğe alınır.
