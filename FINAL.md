# R-Ders v1.0 — Durum (2026-12-04)

SPSS tarzı, R motorlu, Türkçe istatistik öğretim aracı. Web + Windows masaüstü (Tauri). Tek kod tabanı.

## Ne var
- **31 analiz/grafik** (shared/katalog.json):
  - Betimsel: Frekanslar, Betimsel, Keşfet, Çapraz Tablolar
  - Ortalamalar: üç t testi, tek yönlü ANOVA + 7 post hoc
  - GLM: faktöriyel ANOVA/ANCOVA (Tip I/II/III), tekrarlı ölçümler (Mauchly, GG, HF)
  - Korelasyon ve regresyon: Pearson/Spearman/Kendall, kısmi korelasyon; doğrusal regresyon (enter/stepwise/forward/backward), ikili lojistik regresyon
  - Ölçek ve boyut: Cronbach α / iki yarı; faktör analizi (PCA/ML/PAF, varimax/promax, KMO/Bartlett)
  - Parametrik olmayan 8 test
  - 6 grafik türü
- **Her analizde:**
  - SPSS tablo yapısı, APA 7 biçim
  - APA cümlesi ve öğrenciye sade Türkçe yorum
  - Kendi başına çalışan düz R kodu
  - Türkçe hata mesajı
- **Veri:**
  - Açma: .sav (etiketler, eksik değerler, ölçü), .xlsx, .csv (`;` ve ondalık virgül, Windows-1254)
  - Kaydetme: .rders proje dosyası
  - Dışa aktarma: CSV, .sav
- **Dönüştür / Veri menüleri:** değişken hesapla (güvenli ifade dili), yeniden kodla, filtre, rastgele örneklem, sırala, geri al/yinele
- **Çıktı:**
  - SPSS gibi ağaç görünümü
  - Dışa aktarma: Word .docx, HTML, PDF (yazdır)
  - Tablo başına "Word'e kopyala" ve CSV; grafik başına SVG/PNG
- **Arayüz:**
  - Karşılama ekranı, "Hangi testi seçmeliyim?" sihirbazı
  - Göz dostu açık/koyu tema (WCAG AA), 3 yazı boyutu
  - Basit görünüm (kod paneli gizli)
- **R motoru:**
  - WebR, tarayıcı sanal alanında
  - SIFIR R paketi, tamamen çevrimdışı
  - Ağ kilidi: R kodu internete çıkamaz

## Doğrulama (hepsi yeşil)
- **R:** test_all 59, test_a 346, test_b 214, test_inject 396, test_audit 21. Referanslar: t.test, aov, TukeyHSD, car, psych, multcomp, rstatix…
- **Arayüz birim testleri:** 173 (vitest)
- **Diğer kontroller:** `tsc` temiz, `npm audit` 0 açık
- **WebR duman testi:** 31/31
- **Uçtan uca (gerçek Chromium + gerçek WebR):** 42/42. Kapsam: 31 analiz ve 11 akış (içe aktarma, dönüşümler, İptal, proje kaydet/aç, Word/HTML/PDF, CSV formül koruması)
- **Ağ sızıntı testi:** başlıksız sunucuda bile GEÇTİ
- **Bağımsız denetim** (docs/DENETIM.md): 0 kritik. 4 yüksek ve 6 orta bulgunun hepsi düzeltildi ve testlendi.

## Çalıştırma (Windows PC)
```
cd R-Ders\app
npm install
npm run dev          # http://localhost:5173
```
Sunuma hazır sürüm: `npm run build` ardından `npx vite preview` (http://localhost:4173, güvenlik başlıkları açık).

## .exe
Bu ortamda derlenemedi: Windows için Rust standart kütüphanesi indirilemiyor. Yapılandırma, ikonlar ve CSP hazır.
- **Kendi PC'nde:**
  - Rust'ı kur (https://rustup.rs).
  - `cd app` → `npm install` → `npm run tauri build -- --bundles nsis`
  - Çıktı: `app/src-tauri/target/release/bundle/nsis/`
- **GitHub Actions:** `.github/workflows/build.yml` hazır. Depoya yükleyip Actions sekmesinden çalıştırınca .exe artefakt olarak iner.
- **Not:** WebView2'de COOP/COEP davranışı ve blob indirme Windows'ta henüz denenmedi (docs/MASAUSTU.md).

## Bilinen sınırlar
- **SPSS'in tamamı değil, lisans müfredatı kapsanıyor.** Yok olanlar: Somers d, Goodman-Kruskal tau, oblimin (promax'a düşer), Glass delta, gözlenen güç, özel kontrastlar.
- **Yaklaşık hesaplar** (ayrıntı: r/docs/spss-karsilastirma-a.md ve -b.md):
  - Lilliefors p: Dallal-Wilkinson yaklaşımı
  - Dunnett: sayısal integral (~1e-4)
  - Marjinal homojenlik: Stuart-Maxwell
  - Binom testi: her N için kesin p
- **12 sütunlu t testi tablosu** 1366 px ekranda yatay kayıyor (veri paneli daraltılabilir).
- **.zsav** desteklenmiyor. **Ağırlık değişkeni** yok sayılıyor (uyarı verir).

## Belgeler
- CLAUDE.md: kararlar K1–K26
- docs/json-sozlesmesi.md
- docs/GUVENLIK.md
- docs/DENETIM.md
- docs/MASAUSTU.md
- docs/BOYUT.md
- app/README.md
- docs/ekran/*.png: 16 gerçek ekran görüntüsü
