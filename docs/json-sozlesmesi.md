# R ↔ UI JSON sözleşmesi (v0.2)

## Çağrı
- UI veriyi WebR'a **kod metni olarak değil**, yapılandırılmış nesne olarak aktarır (`veri` adlı data.frame; değişken türleri Değişken Görünümü'nden: scale → numeric, ordinal → ordered factor, nominal → factor; değer etiketleri uygulanmış, eksik kodlar NA).
- Analiz: `rders_run(id, veri, opts)` → `rders_<id>(veri, opts)` → JSON metni. `opts` = katalogdaki slot id'leri (character vektör) + option id'leri.
- Katalog: `shared/katalog.json` (menüler, slotlar, seçenekler). Yeni analiz eklenince ÖNCE katalog.
- R tarafında **hiçbir paket zorunlu değil** (jsonlite dahil). Yalnızca base + stats + utils + graphics değil (grafik yok). car/lmtest yalnızca testlerde doğrulama için.
- `rders_run` her şeyi `rders_safe` ile sarar: R asla istisna fırlatmaz, hata JSON'u döner.

## Sonuç nesnesi
```jsonc
{
  "analysis": "ttest_ind",
  "title": "Bağımsız Örneklemler t Testi",
  "code": "# kendi başına çalışan, yorumlu düz R karşılığı (öğretim için)",
  "blocks": [                      // ÇIKTI SIRASI = blok sırası (SPSS Output Viewer ağacı)
    { "type": "heading", "text": "final_notu" },
    { "type": "table", ... },       // aşağıda
    { "type": "plot",  ... },
    { "type": "text", "style": "apa" | "interpretation" | "note", "text": "..." },
    { "type": "assumptions", "items": [ { "name", "statistic", "p", "passed", "message" } ] }
  ],
  "warnings": [ { "code": "NA_REMOVED", "message": "..." } ],
  "saved": { "columns": [ { "name": "ZRE_1", "label": "Std. artık", "measure": "scale", "values": [..] } ] } // isteğe bağlı: veriye eklenecek yeni değişkenler (satır sırası = veri satır sırası, eksik → null)
}
```
Geriye uyum: v0.1'deki `tables`, `assumptions`, `plots`, `apaText` alanları KALDIRILDI; her şey `blocks` içinde. (linreg ve descriptives yeni biçime taşınmalı.)

### table bloğu (SPSS pivot tablo karşılığı)
```jsonc
{ "type": "table", "id": "group_stats", "title": "Grup İstatistikleri", "apaNumber": 1,
  "columnGroups": [ { "label": "", "span": 2 }, { "label": "Levene Testi", "span": 2 }, { "label": "Ortalamaların eşitliği için t testi", "span": 7 } ], // isteğe bağlı üst başlık satırı
  "columns": [ { "key": "term", "label": "Değişken", "type": "text" },
               { "key": "t", "label": "t", "type": "number", "digits": 3, "italic": true },
               { "key": "p", "label": "p", "type": "pvalue" } ],
  "rows": [ { "term": "Eşit varyans", "t": 2.1, "p": 0.04, "_group": "final_notu", "_indent": 1, "_bold": false } ],
  "footnotes": [ "a. Lilliefors anlamlılık düzeltmesi" ],  // SPSS tarzı dipnotlar
  "note": "Not. APA tablo notu" }
```
- `type`: `text` | `number` | `integer` | `pvalue` | `percent` (0–100) | `ci` (değer `[alt, üst]` dizisi).
- `digits` varsayılan 2; `pvalue` her zaman ".001" kuralıyla; `bounded: true` ise baştaki sıfır yazılmaz (r, β, p, η²).
- Satır düzeyinde `_digits` (isteğe bağlı): o satırın sayısal hücreleri için ondalık sayısı (ör. N ve sd satırlarında 0); yoksa sütunun `digits` değeri.
- Satır düzeyinde `_type` (isteğe bağlı: `pvalue` | `integer` | `text`): o satırın hücrelerinde sütun türünü ezer (ör. korelasyon matrisindeki p satırları).
- `_group` aynı olan ardışık satırlar UI'da birleşik grup hücresiyle gösterilir (SPSS katmanlı tablolar).
- Korelasyon matrisi gibi hücreye işaret gereken durumlarda sayı yerine `{ "v": 0.45, "flag": "**" }` hücre nesnesi kullanılabilir.

### plot bloğu (ham veri; UI SVG ile çizer, ggplot2 YOK)
```jsonc
{ "type": "plot", "id": "hist_final", "title": "Histogram", "kind": "histogram",
  "xLabel": "final_notu", "yLabel": "Frekans", "data": { ... } }
```
| kind | data |
|---|---|
| `histogram` | `{ "breaks": [..], "counts": [..], "normal": { "x": [..], "y": [..] } \| null, "mean", "sd", "n" }` (normal eğrisi frekans ölçeğinde) |
| `bar` | `{ "legendTitle"?: "grup değişkeni", "categories": [..], "series": [ { "name", "values": [..], "lower"?: [..], "upper"?: [..] } ] }` |
| `pie` | `{ "categories": [..], "values": [..] }` |
| `box` | `{ "groups": [ { "name", "min", "q1", "median", "q3", "max", "outliers": [ { "value", "row", "extreme": bool } ] } ] }` (bıyıklar 1.5×IQR, SPSS gibi; `extreme` = 3×IQR dışı → ✱, değilse ○) |
| `scatter` | `{ "series": [ { "name", "x": [..], "y": [..] } ], "fit": { "x": [..], "y": [..], "label": "y = 2.1x + 3, R² = .45" } \| null }` |
| `line` | `{ "categories": [..], "series": [ { "name", "values": [..] } ] }` (profil/ortalama grafikleri de bu) |
| `qq` | `{ "theoretical": [..], "sample": [..], "line": { "x": [a,b], "y": [c,d] } }` |
| `scree` | `{ "x": [1..k], "y": [özdeğerler] }` |
| `errorbar` (v0.3) | `{ "categories": [..], "series": [ { "name", "mean": [..], "lower": [..], "upper": [..] } ], "note": "%95 GA" }` |
| `xy` (v0.3, genel çizgi/basamak/nokta) | `{ "series": [ { "name", "x": [..], "y": [..], "mode": "line"\|"step"\|"points"\|"linepoints", "dash"?: bool, "thin"?: bool, "censor"?: { "x": [..], "y": [..] } } ], "hlines"?: [ { "y", "label", "dash"?: bool } ], "vlines"?: [ { "x", "label" } ], "xCategories"?: [..], "bands"?: [ { "name", "x": [..], "lower": [..], "upper": [..] } ] }` — zaman serisi, kontrol kartı (UCL/CL/LCL = hlines), Kaplan-Meier (step + censor işaretleri), eğri tahmini |
| `acf` (v0.3) | `{ "lags": [..], "values": [..], "bound": 0.196 }` (±bound güven sınırı) |
| `dendrogram` (v0.3) | `{ "labels": [..sıralı yaprak etiketleri], "merge": [[a,b],..], "height": [..], "order": [..] }` (R `hclust` biçimi: negatif = yaprak, pozitif = önceki birleşme) |
| `scattermatrix` (v0.3) | `{ "vars": [..], "data": [[..sütun1], [..sütun2], ..] }` (≤ 6 değişken) |

**v0.3 türleri için kesinleştirilen ayrıntılar (Grafik ajanı, çizim bu kurallara göre yazıldı):**
- `errorbar`: `mean/lower/upper` dizileri `categories` ile aynı uzunlukta; çubuk yoksa `null` (n < 2). `note` grafiğin sol üstünde yazılır. Seriler yan yana (dodge) çizilir.
- `xy`: `x/y` içindeki `null`/sayı olmayan nokta çizgiyi böler. `mode: "step"` = sağa doğru basamak (önce yatay, sonra dikey; Kaplan-Meier). `censor` noktaları "+" ile işaretlenir. `hlines[].dash` verilmezse düz çizgi (kontrol kartında CL düz, UCL/LCL için `dash: true`). `vlines` kesik çizgidir. `xCategories` varsa `x` değerleri **1 tabanlı konumdur**: x = i etiketi `xCategories[i-1]` olur; 12'den fazla etiket seyreltilir.
- `acf`: `lags` 0 ya da 1'den başlayabilir; ±`bound` kesikli çizgi, sınırı aşan çubuklar farklı renkte. `bound` yoksa çizgi çizilmez.
- `dendrogram`: R `hclust` nesnesiyle birebir: `labels[i-1]` = **özgün gözlem i'nin** etiketi (`hclust$labels`, yani sıralanmamış), `merge` negatif = gözlem, pozitif = önceki birleşme (1 tabanlı), `order` = `hclust$order` (1 tabanlı yaprak sırası; 0 tabanlı gelirse otomatik düzeltilir). Genişlik yaprak başına 18 px (640–3200 px); ekranda yatay kaydırılır, 170'ten fazla yaprakta etiketler seyreltilir. Geçersiz `merge` "Grafik çizilemedi" metni üretir.
- `scattermatrix`: `data[j]` = `vars[j]` sütunu, tüm sütunlar aynı uzunlukta; ilk 6 değişken çizilir; panel başına en çok 250 nokta gösterilir. Köşegende değişken adı + aralık.
- `qq` (graph_qq): P-P için `theoretical` = çizim konumu (gözlenen birikimli olasılık), `sample` = beklenen birikimli olasılık, `line` köşegen; eğilimden arındırılmış grafiklerde `line.y = [0, 0]`. Eksen etiketleri bloğun `xLabel/yLabel` alanından gelir.
- Çizim boyutu: dendrogram ve scattermatrix doğal boyutu veriden hesaplanır (`plotSize` in plots.tsx); diğerleri 640×400. SVG/PNG/Word/HTML dışa aktarma aynı boyutu kullanır.

**Grafik görünümü (SPSS, docs/cikti-gorunumu.md §3) — çizim kuralları:**
- Başlık SVG içinde tek kez çizilir: SPSS stilinde kalın ortalanmış; APA stilinde "Şekil n" + italik (`titleMode`: `spss` | `apa` | `none`; Word APA'da başlık metin paragrafı, görüntü başlıksız). Genişlik ekranda 360–760 px (kapsayıcıya uyar, en-boy 8:5); SVG/PNG/Word dışa aktarma 720×450 sabit. Dendrogram ve matris saçılım doğal boyutta kalır.
- Çizim kutusu ince çerçeveli, yalnız yatay ızgara; eksen başlıkları tik etiketlerinin hemen dışında; tüm sayılar ondalık NOKTA.
- `legendTitle` (bar, line, scatter, errorbar): gruplama değişkeni adı; lejant çizim kutusunun sağında dışarıdadır. Tek seride lejant yoktur.
- `box`: tek renk; aykırı ○ + `row`, `extreme: true` ise ✱ + `row`; birbirine yakın etiketler "65, 81" diye birleşir.
- `errorbar.note` ("Ortalama ve %95 GA") grafiğin altında SPSS diliyle "Hata çubukları: %95 GA" yazılır; `bar`'da `lower/upper` varsa aynı dipnot (%95 GA) eklenir.
- `histogram`: çubuklar boşluksuz; sağda "Ortalama = …, Std. Sapma = …, N = …" kutusu (`mean`, `sd`, `n`).
- `xy.bands`: gölgeli bant, lejantta TEK girdi (`name`, ör. "%95 GA"); rengi ilk `dash` serinin rengidir. `xy.series[].thin`: ince çizgi (uyum). x ekseni verinin son noktasında biter. c_ts.R ARIMA/üstel düzeltme öngörüleri GA'yı `bands` ile verir (KM'de GA bandı yok).
- `acf`: y ekseni −1…1 sabit; ±`bound` kesikli çizgiler lejantta "Güven sınırları".

Nokta sayısı ≤ 2000 (fazlaysa eşit aralıklı seyreltme).

### Ağırlık ve dosya bölme (v0.3)
- Veri kümesinde `weightVar` (Olguları Ağırlıklandır) tanımlıysa motor `rders_run` çağrısında `opts$.weight = "<değişken>"` geçirir; `rders_run` veriyi analizden ÖNCE `rders_apply_weight()` ile satır tekrarına açar (tamsayıya yuvarlanır; ≤0 / NA ağırlıklı satır düşer; yuvarlama yapıldıysa `warnings` içinde `WEIGHT_ROUNDED`, satır düştüyse `WEIGHT_DROPPED`; toplam N > 5.000.000 ise `BAD_OPTION`; ağırlık değişkeni sayısal değilse `BAD_OPTION`). Analiz fonksiyonları ağırlıktan habersizdir. Sonucun `code` alanının başına `data <- data[rep(seq_len(nrow(data)), round(data[["w"]])), , drop = FALSE]` satırı eklenir. Ağırlık açıkken satır sayısı değiştiği için `saved` (z puanı, artık vb.) düşer (`WEIGHT_SAVED_DROPPED`); tüm ağırlıklar 1 ise korunur.
- Veri kümesinde `splitBy = { vars: [1-3 değişken], mode: "organize" | "compare" }` tanımlıysa motor `opts$.split` (karakter vektörü) ve `opts$.split_mode` geçirir. `rders_run` (r/R/blocks.R, `rders_run_split`) analizi her alt grup için ayrı çalıştırır (grup sırası: değişken düzeyleri/değerleri artan; bölme değişkeni eksik olan gözlemler hiçbir gruba girmez, `SPLIT_MISSING`) ve sonucu TEK sonuç nesnesinde birleştirir:
  - `organize`: her grup için `heading` bloğu ("cinsiyet = Kadın", çok değişkenli: "a = x, b = y") ve ardından o grubun blokları.
  - `compare`: aynı sıradaki bloklar art arda gelir (her grubun başında grup `heading`'i, tablo/grafik başlığına " [cinsiyet = Kadın]" eklenir); tüm gruplarda aynı olan `heading` bir kez yazılır.
  - Bir grupta analiz yapılamazsa o grup için `note` metni ve `SPLIT_GROUP_FAILED` uyarısı; tüm gruplar başarısızsa ilk hata döner. Uyarı iletileri "[grup] ..." önekiyle birleşir. `saved` sütunları özgün satır sırasına yerleştirilir (ağırlık yoksa).
  - Sıra: önce ağırlık, sonra bölme.
- `.weight`, `.split`, `.split_mode` YALNIZCA motor tarafından, `validateRun` sonrasında eklenir; kullanıcı/ders paketi seçeneklerinde bulunursa "tanınmayan seçenek" olarak reddedilir. Katalogda tanımlı değildir.
- R'a yalnızca değişken ADLARI geçer; kod metninde `rString` / `encodeString` ile kaçışlı dizgi olarak yer alır.
- Yeniden yapılandırma, toplulaştırma, devrik, sıralama, görsel gruplama, yinelenen olgular ve tablodan veri girişi tamamen arayüz katmanında (JS) yapılır; her biri `veri`yi dönüştüren, kendi başına çalışan R karşılığını (reshape/aggregate/t/rank/cut/duplicated) üretir ve tek geri al adımıdır.

### text blokları
- `apa`: APA 7 raporlama cümlesi (Türkçe), ör. "Kadınların final notu (M = 72.4, SS = 8.1) erkeklerden (M = 66.0, SS = 9.3) anlamlı olarak yüksekti, t(98) = 3.65, p < .001, d = 0.73."
- `interpretation`: öğrenci için sade Türkçe yorum (ne anlama geliyor, varsayım uyarıları).

## Hata
`{ "error": { "code", "message", "trMessage", "fix" } }`
Kodlar: `MISSING_PACKAGE`, `NON_NUMERIC`, `ALL_NA`, `TOO_FEW_OBS`, `SINGULAR_FIT`, `BAD_OPTION`, `NOT_TWO_LEVELS`, `CONSTANT` (seçilen değişken/madde sabit: tüm değerleri aynı, varyans sıfır; mesaj sabit değişkenlerin adını verir), `UNKNOWN`. Ek olarak çalışma zamanı kodları `CANCELLED` ve `ENGINE` motor tarafından üretilir. `warnings[].code` içinde de `CONSTANT` kullanılabilir (analiz sürer, ilgili tablo atlanır).

### Dikey tablolar (v0.3)
SPSS'in "Test İstatistikleri" düzeni: satır = istatistik, sütun = değişken/çift (`rders_b_vtbl`). Her satırda `statKey` (özgün istatistik anahtarı, ör. `"W"`, `"p"`) bulunur; testler ve dışa aktarıcılar satırı bu anahtarla bulur. Satır biçimi `_type` (`pvalue` | `integer` | `text`) ve `_digits` ile verilir.
