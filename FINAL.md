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

---

## v1.1 (2026-12-04 akşam) — Ders paketleri

**Ne eklendi**
- **Ders paketi** (`.rders`, format `rders-ders`): soru metni + veri + adım adım yönerge (düğmeyle önceden doldurulmuş diyalog) + hocanın R kodu + "Kontrol" değerleri + gizli yorum, tek dosyada. Sol panelde **Ders** sekmesi. Hoca için **Dosya → Ders Paketi Oluştur…** düzenleyicisi. Biçim: `docs/ders-paketi.md`.
- **Hazır paketler** (Karşılama ekranı ve Dosya → Ders Paketleri):
  - İST377 Uygulama 1–3: 39 soru + 6 çözümlü SPSS örneği.
  - İST367 Uygulama 1–7: 20 soru (hocanın kendi .sav verileri).
- **Yeni analizler / seçenekler:** Tek örneklem işaret/Wilcoxon (`np_one_sample`), alternatif hipotez ve güven düzeyi, Siegel-Tukey, Mood, Durbin, Nemenyi (KW ve Friedman), SPSS tarzı Friedman/medyan ikili karşılaştırmaları, kısmi Spearman/Kendall, KS'de verilen parametreler, Cramér-von Mises, seriler testinde özel kesim ve süreklilik düzeltmesi, ki-kare uyumda tahmin edilen parametre; **Varyans Bileşenleri** (`varcomp`), GLM'de rasgele faktör (EMS, Satterthwaite), S-N-K, Tamhane, kontrastlar, Dunnett kontrol seçimi (kesin integral), EMM ikili karşılaştırmaları (BIBD).
- "R çıktısını da göster" (`rstyle`): SPSS ve R'ın farklı p verdiği yerlerde ikisi yan yana.

**Doğrulama:** R testleri 1.388 (yeni: test_ist377 180, test_ist367 148), vitest 196, e2e 45/45, 10 paketin 131 adımı gerçek WebR'da hatasız; hocanın R kodundaki ve SPSS çözümlerindeki sayılar birebir (ayrıntı: `r/docs/ist377-dogrulama.md`, `r/docs/spss-karsilastirma-ist367.md`).

**Ders materyalinde bulunan hatalar (paketlerde not olarak var):**
- İST377 U1 S9: R kodundaki veri soru metnindekinden farklı.
- İST377 U1 S11: Poisson uyumunda sd 5 alınmış; λ tahmin edildiği için doğrusu 4.
- İST377 U1 S10: SPSS (düzeltmeli) p = .068, hocanın R kodu (tseries) p = .040 — karar değişiyor.
- İST377 SPSS notu Yorum 17: "B ve C" yazılmış, doğrusu B ve D.
- İST367 U6 S2: SPSS tablosunda Test/Gün satır etiketleri yer değiştirmiş.
- İST367 U2 çözüm PDF'inde Diyet5 satırı soru metninden farklı basılmış.

**Bilinen sınırlar:** Lilliefors p, .10–.20 aralığında SPSS'ten ±.015 sapabilir (karar değişmez). İST377 Uygulama 2 soru metinleri materyalde yoktu, görevler R kodundan çıkarıldı. Siegel-Tukey ve kısmi Kendall, DescTools/ppcor ile doğrudan çalıştırılarak değil formülle doğrulandı.

---

## v1.5 (2026-12-05) — Yol haritası A–D

**Veri / Dönüştür menüsü (SPSS karşılıkları):** Olguları Ağırlıklandır, Yeniden Yapılandır (uzun ↔ geniş), Dosyayı Böl (karşılaştır / gruplara göre), Olguları Sırala (Rank), Toplulaştır, Devrik, Yinelenen Olguları Bul, Değişken Özelliklerini Tanımla, Görsel Gruplama, **Tablodan Veri Gir** (frekans tablosu → ağırlıklı veri). Hepsi geri alınabilir, R kodu editöre yapıştırılabilir.

**Grafikler:** Grafik Oluşturucu (8 tür, sürükle-bırak), Q-Q / P-P (eğilimden arındırılmış dahil), Hata Çubuğu, Matris Saçılım. Yeni çizim türleri: dendrogram, Kaplan-Meier eğrisi, kontrol kartı, ACF/PACF, zaman serisi/öngörü.

**Yeni analizler (katalog 32 → 54):**
- Regresyon: Sıralı (ordinal) regresyon, Eğri Tahmini (11 model).
- Kategorik: Loglineer (hiyerarşik, geriye eleme), Genelleştirilmiş Doğrusal Modeller (normal/Poisson/binom/gamma).
- Zaman Dizileri: Otokorelasyonlar (ACF/PACF, Box-Ljung), ARIMA (mevsimsel, öngörü), Üstel Düzeltme (basit/Holt/Holt-Winters), Mevsimsel Ayrıştırma.
- Sınıflandır: K-ortalamalar, Hiyerarşik kümeleme (6 bağlantı × 4 uzaklık), Ayırma (diskriminant) analizi.
- Genel Doğrusal Model: MANOVA. Korelasyon: Kanonik korelasyon.
- Kalite Kontrol: X̄-R, X̄-S, I-MR, p, np, c, u kartları (Western Electric kuralları).
- Yaşam Çözümlemesi: Kaplan-Meier (log-rank/Breslow/Tarone-Ware), Cox regresyonu, Yaşam tabloları.
- Tablolar: Özel Tablolar (sade).

**Ders paketleri:** Alıştırma modu (öğrencinin sonucu ve yazdığı cevap otomatik ✓/✗), kalıcı ilerleme, föy / çözüm anahtarı yazdırma (PDF), düzenleyiciye dosyadan veri, arama ve klavye gezintisi. İST377 paketleri Olguları Ağırlıklandır ile sadeleşti (Poisson 200 → 9 satır, McNemar 113 → 4 satır).

**Doğrulama:** R testleri 2.021 (11 dosya), vitest 360, WebR duman testi 54/54 analiz, 10 ders paketinin tüm adımları WebR'da hatasız, e2e 74/74 (gerçek Chromium + WebR). Karşılaştırma referansları: stats (glm, loglin, arima, HoltWinters, acf, kmeans, hclust, manova, cancor), MASS (polr, lda), survival (survfit, survdiff, coxph), R yardım dosyalarındaki yayımlanmış değerler, Montgomery kalite kontrol tabloları.

**SPSS'ten bilinen farklar (ayrıntı ajan raporlarında, özet):** k-ortalamalarda SPSS başlangıç kuralı belgeye göre uygulandı ama SPSS çıktısıyla birebir denenmedi; hiyerarşik kümeleme dendrogramı 0–25'e ölçeklenmiyor; ARIMA'da MA işaretleri SPSS kuralında; üstel düzeltmede parametre araması SPSS'ten farklı olabilir; GENLIN'de negatif binom ve etkileşim terimi yok; loglineer'de parametre tahminleri yok; kesirli ağırlık yok (yuvarlanır).

---

## v1.6 (2026-12-06) — SPSS benzeri çıktı görünümü
Ayrıntı: `docs/cikti-gorunumu.md`.
- **Çıktı stili ayarı:** SPSS (varsayılan) / APA. Word, HTML ve PDF dışa aktarma seçili stili izler.
- **Tablolar (SPSS stili):** kalın ortalanmış başlık, gölgeli başlık ve satır etiketleri, ince ızgara, tek sans-serif yazı, sarılan başlıklar (geniş tablolar panele sığar), sabit ilk sütunlu yatay kaydırma, 30+ satırda "Tümünü göster". Word'de sığmayan tablo 9 pt'ye iner, gerekirse yatay sayfaya geçer.
- **Tablo düzeni SPSS'e uyarlandı:** Frekanslar "İstatistikler" (satır = istatistik, sütun = değişken), parametrik olmayan "Test İstatistikleri" dikey düzende, t testlerinde SPSS sütun grupları (Levene / t Testi / Farkın %95 GA), "Sig. (2 yönlü)", "Ortalama Fark", çapraz tabloda "Sayı / … içinde %", korelasyon "Pearson Korelasyonu / Sig. (2 yönlü) / N", KMO ve Bartlett.
- **Grafikler:** tek başlık, panele göre genişlik, çizim kutusu + yatay ızgara, SPSS'e yakın renk körü dostu palet, lejant sağda başlıklı, kutu grafiğinde ○ aykırı / ✱ uç + satır no (çakışanlar birleşik), histogramda istatistik kutusu, zaman serisinde tek GA bandı, ACF −1…1, her yerde ondalık nokta.
- **Bildirimler:** tekilleştirildi, sağ alta taşındı; "Kaydedildi ✓" üst çubukta.
- **Doğrulama:** R testleri (11 dosya) hatasız, vitest 385, WebR duman 54/54, ders paketleri hatasız, e2e 74/74.
- **Kalan:** iç içe iki düzeyli sütun başlıkları (SPSS'te "t Testi > Farkın %95 GA") henüz tek düzey; bazı Türkçe terimler ("Ranj", "Standardize Edilmemiş") SPSS Türkçe arayüzüyle birebir doğrulanmadı.

---

## v1.7 (2026-12-10) — veri düzenleme, özel tablolar, masaüstü doğrulama
- **Veri Görünümü:** Excel/Sheets yapıştırma (TSV), dikdörtgen seçim, Bul/Değiştir, Gözleme/Değişkene git, aşağı doldur.
- **Özel Tablolar (CTABLES çekirdeği):** iç içe/alt alta satır-sütun (1–3 düzey), Sayı/%/ortalama vb., toplamlar, z/t sütun testi (harfli), `columnGroups2`.
- **Çıktı tabloları düzenlenebilir:** çift tıkla başlık/etiket/hücre düzenle, ondalık, satır/sütun gizle, dipnot, pivot, sıfırla ("elle düzenlendi" işareti).
- **Masaüstü:** WebView2'de iç içe Worker yaması, Rust `save_file`, tek örnek, `.rders` dosya ilişkisi; Windows CI'da tauri-driver e2e (taşınabilir zip + NSIS kurulum). Eski .exe'de R motoru Windows'ta açılmıyordu; düzeldi (2–4 sn).
- **QA düzeltmeleri:** Likert (sayı kodlu faktör) güvenirlik, telefonda alt menü taşması, ikili csv algılama, sw.js 404, R kenar durumları.

## v1.8 (2026-12-11) — arayüz yenilemesi "A + C" (K33)
- **Üst çubuk:** koyu lacivert; R-Ders · ders/veri adı · **Analiz ara** (Ctrl+K, Türkçe harf-duyarsız, ok tuşları/Enter, "Hangi testi seçmeliyim?" sihirbazı son satırda) · Menüler · Kodu göster · Yazı · Çıktı stili · tema.
- **Menü çubuğu** SPSS'teki gibi ikinci satırda; "Menüler" düğmesiyle gizlenir, tercih kalıcı.
- **Sol şerit** (geniş ekran) ve **alt durum çubuğu**; ders sorusu kart düzeninde, yapılan adımlarda ✓.
- **Sonuç özeti kartı** (yalnızca ana hipotez testlerinde; bkz. K33) ve yazı tipi IBM Plex Sans (yerel).
- **Telefon:** "Aa" düğmesi ayar seçicilerini açar; durum çipi kompakt.
- **Doğrulama:** tsc temiz, vitest 444, e2e (4 yeni arayüz akışı dahil), önceki R/WebR duman testleri etkilenmedi (R koduna dokunulmadı).

## v1.8.0 (2026-12-11 öğleden sonra) — sürümleme ve klavye
- Sürüm numarası her yerde 1.8.0 (package.json, tauri.conf.json, Cargo.toml); .exe artık doğru sürümü taşır.
- **Klavye (QA B7/B8 kapandı):** veri tablosunda sütun başlıkları tek tek Tab durağı değil; son/ilk sütunda Tab odağı tablodan çıkarır (klavye tuzağı yok); Ctrl+Boşluk etkin sütunu seçer. Diyalog Escape/Kapat ile kapanınca odak sayfa gövdesine düşmez, açıldığı yere (menü başlığı, arama kutusu, tablo) döner.
- **Doğrulama:** tsc temiz, vitest 418 geçti / 26 atlandı (444). Windows derlemesi + WebView2 e2e GitHub Actions'ta.

## v1.8.1 (2026-12-12) — açık QA maddelerinin kapanışı (K34)
- B7/B8: v1.8.0'da kapandı (klavye); bu sürümde yalnızca e2e akışlarıyla (`ui_diyalog_kapaninca_odak_geri_doner`, `ui_veri_tablosu_tek_tab_duragi`) kilitlendi.
- B10: çok sayfalı Excel için `SheetDialog` ("Excel sayfasını seçin"); `openSheet` seçilen sayfayla veri kümesini değiştirir.
- B11: R tarafında doğrulama hataları `NOT_TWO_LEVELS` / `BAD_OPTION` kodlarıyla (c_ordreg, c_loglinear).
- B12: `.block-actions` araç çubuğu mutlak konumdan akışa alındı; tablo/grafik başlığını örtmez.
- .sav ağırlık değişkeni: içe aktarmada `dataset.weightVar`, dışa aktarmada başlıkta ağırlık yuvası (gidiş-dönüş testli).
- Yeni testler: vitest (ağırlık gidiş-dönüşü) + e2e `ui_xlsx_sayfa_secici`, `ui_diyalog_kapaninca_odak_geri_doner`, `ui_veri_tablosu_tek_tab_duragi`.

## 14 Aralık 2026 · v1.8.1 tabanlı web pilotu

- Karşılama ekranı WebR'ı veri veya kod açılınca başlatır. **R kodu yaz** boş bir çalışma alanı açar. Bağımsız analiz kodundaki `data` ve dönüşümlerdeki `veri` adları, veri aktarımında aynı tabloya bağlanır.
- **Kütüphane** ile yerel UTF-8 .R dosyaları (256 KiB) incelenebilir, kaydedilebilir ve açık onayla çalıştırılabilir. Paket kurulumu yok. [Kullanım](docs/R-KUTUPHANESI.md)
- Çapraz tablolarda iki yönde Somers d ve Goodman–Kruskal tau, bağımsız t testinde Glass delta (ikinci grup referans, nokta tahmini), üç t testinde iki düzeyli başlıklar ve seçili güven düzeyine uygun etki büyüklüğü başlığı.
- GENLIN'de negatif binom (NB2, log bağlantısı, sabit θ). Loglineer analizde isteğe bağlı son model katsayıları (en çok 400 hücre, ilk düzey referans). Tek yönlü ANOVA özel kontrastları mevcut katsayı alanından girilir.
- Wilcoxon için bağlar ve sıfırlarda R sürümleri arasındaki yöntem farkları ele alındı. İST377 örneğinde asimptotik ve kesin sonuçlar ayrı kontrol edildi. [15 dakikalık ders](docs/PILOT-DERS.md) · [Bölüm pilotu](docs/PILOT-KABUL.md)
- Windows'ta R 4.6.0 ile 12 test dosyasında 2.115 kontrol geçti. goftest, tseries, effectsize, multcomp, rstatix ve vcd için isteğe bağlı ek karşılaştırmalar çalıştırılmadı. Vitest 459/459. Bu pilotun kapsamı web sürümüdür.
