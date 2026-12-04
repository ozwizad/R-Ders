# R-Ders Yol Haritası (v1.2 → v2.0)

> Durum: **Faz A–D tamamlandı (2026-12-05)**; sürüm notu FINAL.md'de. Faz C kapsamı Hacettepe İstatistik lisans programına göre belirlendi (aşağıda).
> Ölçüt: Bir özellik ancak **lisans istatistik derslerinde gerçekten kullanılıyorsa** eklenir. SPSS'in her menüsü kopyalanmaz (K26: sade öğretim aracı).
> Kural (CLAUDE.md'den): Her yeni analiz için R fonksiyonu, katalog girdisi, kod üreteci ve test birlikte yazılır. Kabul ölçütü: hocanın SPSS/R çıktısıyla aynı sonuç.

---

## Faz A — v1.2 "Ders verisini SPSS gibi hazırla" (1. öncelik)
Ders materyalinde ihtiyacı **zaten görülen** veri işlemleri.

| # | Özellik | SPSS karşılığı | Neden gerekli (kanıt) | Kabul ölçütü |
|---|---|---|---|---|
| A1 | **Olguları Ağırlıklandır** | Data → Weight Cases | İST377 U1 S11 (Poisson, 200 satıra açıldı), U2 S9 (McNemar 2×2, 113 satıra açıldı), ki-kare tabloları | Tüm analizler ağırlığa uyar (frekans, çapraz tablo, ki-kare, parametrik olmayan, betimsel). Ağırlık açıkken durum çubuğunda "Ağırlık: x" yazar. Üretilen R kodu `rep()` veya `weights=` gösterir. SPSS'le aynı N ve test sonucu. |
| A2 | **Yeniden Yapılandır (uzun ↔ geniş)** | Data → Restructure | İST377 U3 Friedman/Cochran verisi hocanın kodunda uzun biçimde, SPSS geniş biçim istiyor | Sihirbaz: (1) değişkenleri satırlara, (2) satırları değişkenlere. Geri alınabilir. R kodu `reshape()` gösterir. |
| A3 | **Dosyayı Böl** | Data → Split File | Grup bazında normallik ve betimsel; derslerde sık geçiyor | "Grupları karşılaştır" ve "çıktıyı gruplara göre düzenle" modları. Her analiz gruba göre tekrarlanır, çıktıda grup başlığı çıkar. |
| A4 | **Olguları Sırala** | Transform → Rank Cases | Parametrik olmayan derste sıra sayılarını göstermek | Bağ yöntemi (ortalama/en küçük/en büyük/sıralı), gruba göre sıralama. `rank()` ile aynı. |
| A5 | **Paket sadeleştirme** | — | A1 gelince | İST377 U1 S11 ve U2 S9 paketleri 9 ve 4 satırlık frekans tablosuna döner. Adımda "Weight Cases" yer alır. |

**Tahmini iş:** 2 R/veri ajanı ve 1 arayüz ajanı, yaklaşık 1 oturum.
**Risk:** Ağırlıklandırma her analizi etkiler. Mevcut 1.388 R testi ağırlıksız da geçmeye devam etmeli. Ağırlıklı her analiz için ayrıca bir test yazılır.

---

## Faz B — v1.3 "Müfredatta sık geçenler" (2. öncelik)

### B1. Veri işlemleri
- **Toplulaştır** (Data → Aggregate): gruba göre ortalama, toplam ve N ile yeni veri kümesi ya da değişken.
- **Devrik** (Data → Transpose).
- **Yinelenen Olguları Bul** (Data → Identify Duplicate Cases).
- **Değişken Özelliklerini Tanımla** (Data → Define Variable Properties): değer etiketlerini veriden önerir.
- **Görsel Gruplama** (Transform → Visual Binning): eşit aralık ve yüzdeliklerle kesme.

### B2. Grafikler
- **Q-Q / P-P grafiği** (ayrı menü; şu an yalnızca Keşfet içinde var).
- **Hata çubuğu** (ortalama ± GA / SH).
- **Basit grafik oluşturucu:** sürükle-bırak, grafik türü seçimi ve gruplama. SPSS Chart Builder'ın tamamı değil, öğretim için yeterli alt küme.
- **Matris saçılım grafiği.**

### B3. Analiz
- **Tables → Custom Tables (sade):** çok katmanlı betimsel tablo.
- **Regression → Ordinal, Curve Estimation.**
- **Ki-kare: "frekanslardan" hızlı giriş.** Tabloyu doğrudan yazıp çapraz tablo ya da uyum testi çalıştırmak (A1'in kolay yolu).

**Kabul:** Her biri için SPSS çıktısıyla karşılaştırmalı test. B2'deki grafikler hafif SVG ile çizilir (K8).

---

## Faz C — v1.4 "İleri dersler" (ders programına bağlı; önce sorulacak)
Yalnızca öğrencinin/hocanın dersleri gerektirirse yapılır.

| Ders türü | Eklenecekler |
|---|---|
| Çok değişkenli istatistik | Classify: k-ortalamalar, hiyerarşik kümeleme (dendrogram), ayırma analizi. MANOVA. |
| Sağkalım analizi | Kaplan-Meier (log-rank), Cox regresyonu. |
| Örnekleme / kategorik veri | Loglinear (hiyerarşik), genelleştirilmiş doğrusal modeller (Poisson, binom). |
| Zaman serisi | Forecasting: ACF/PACF, basit ARIMA, üstel düzeltme. |

**Kapsam kararı (2026-12-05):** Hacettepe İstatistik lisans programında SPSS/R uygulaması olan dersler esas alındı: İST366 Regresyon Çözümlemesi, İST467 Çok Değişkenli Çözümleme (zorunlu), İST477 Zaman Dizileri Çözümlemesi, İST405 Veri Madenciliği, İST432 Grafiksel Veri Analizi, olumsallık tabloları / kategorik veri (seçmeli). Sağkalım (Yaşam Çözümlemesi) ve kalite kontrol kartları lisansüstü/seçmeli düzeyde; hafif sürümleri eklenir. Bayesci İstatistik (İST333) ayrı yazılımla işlendiği için yine kapsam dışı.

| Ajan | Kapsam | Dosya sahipliği |
|---|---|---|
| Veri | A1–A4, B1, "Tablodan veri gir" | app/src/data/*, app/src/features/data diyalogları, engine (ağırlık + bölme), r/R/blocks.R (`rders_apply_weight`) |
| Grafik | B2, tüm yeni plot türlerinin çizimi (errorbar, xy, acf, dendrogram, scattermatrix) | r/R/b_graphs*.R, app/src/output/plots.tsx, exportPlot.ts, grafik oluşturucu |
| Analiz-1 | B3, regresyon ekleri (ordinal, eğri tahmini), kategorik (loglinear, GLM), zaman dizileri | r/R/c_*.R |
| Analiz-2 | Çok değişkenli (k-ortalamalar, hiyerarşik, diskriminant, MANOVA, kanonik), kalite kontrol kartları, sağkalım (KM, log-rank, Cox) | r/R/d_*.R |
| Ders | Faz D | app/src/features/Lesson*, app/src/data/lesson.ts |
Ortak dosyalar (shared/katalog.json, MenuBar.tsx, store.ts): yalnızca kendi bölümüne, düzenlemeden hemen önce yeniden okuyarak, küçük hedefli değişiklik.

---

## Faz D — v1.5 "Ders paketi ekosistemi"
- **Paket düzenleyicisine dosyadan veri ekleme** (şu an yalnızca açık veri eklenebiliyor).
- **Alıştırma modu:** "Sen yap" sorularında öğrencinin sonucu `expected` ile otomatik karşılaştırılır (✓ / ✗ ve ipucu).
- **Tamamlanma işaretinin kalıcılığı** (yerel depolama, try/catch).
- **İST377 Uygulama 2 soru metinleri** (docx bulunursa birebir eklenir).
- **Paketten sınav kâğıdı / çözüm PDF'i** çıktısı.

---

## Bilinçli olarak YAPILMAYACAKLAR
| SPSS menüsü | Neden |
|---|---|
| Bayesian Statistics | Lisans müfredatında yok; ağır hesaplama (zayıf laptop hedefi, K12) |
| Neural Networks, Direct Marketing, Spatial & Temporal Modeling | Sektör araçları, öğretim kapsamı dışında |
| Complex Samples, Multiple Imputation, Missing Value Analysis, Simulation | Lisansüstü ya da uzmanlık konusu |
| Quality Control | Ayrı bir ders olursa Faz C'ye alınır |
| Utilities (OMS, Production Facility, Scoring Wizard, Scripts), Extensions | SPSS otomasyon altyapısı. Bizdeki karşılığı zaten R editörü |
| Propensity Score / Case Control Matching, Rake Weights, Orthogonal Design | Araştırma tasarımı araçları, ders kapsamında değil |

Hoca "neden yok" diye sorarsa: *R-Ders dersin kapsamına göre tasarlandı. Kapsam dışı bir şey gerekirse kod panelinde aynı işi R ile yapmak mümkün.*

---

## Her fazın sonunda (değişmez)
1. R testleri, vitest, e2e ve tüm ders paketlerinin `run-lessons.mjs` ile hatasız çalışması.
2. Bağımsız güvenlik/doğruluk denetimi (yeni dosya ayrıştırıcıları için zorunlu).
3. CLAUDE.md'ye yeni K kararları, FINAL.md'ye sürüm notu.
4. `main`'e push. GitHub Actions yeni .exe üretir.
