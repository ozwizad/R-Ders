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
| `bar` | `{ "categories": [..], "series": [ { "name", "values": [..], "lower"?: [..], "upper"?: [..] } ] }` |
| `pie` | `{ "categories": [..], "values": [..] }` |
| `box` | `{ "groups": [ { "name", "min", "q1", "median", "q3", "max", "outliers": [ { "value", "row" } ] } ] }` (bıyıklar 1.5×IQR, SPSS gibi) |
| `scatter` | `{ "series": [ { "name", "x": [..], "y": [..] } ], "fit": { "x": [..], "y": [..], "label": "y = 2.1x + 3, R² = .45" } \| null }` |
| `line` | `{ "categories": [..], "series": [ { "name", "values": [..] } ] }` (profil/ortalama grafikleri de bu) |
| `qq` | `{ "theoretical": [..], "sample": [..], "line": { "x": [a,b], "y": [c,d] } }` |
| `scree` | `{ "x": [1..k], "y": [özdeğerler] }` |
Nokta sayısı ≤ 2000 (fazlaysa eşit aralıklı seyreltme).

### text blokları
- `apa`: APA 7 raporlama cümlesi (Türkçe), ör. "Kadınların final notu (M = 72.4, SS = 8.1) erkeklerden (M = 66.0, SS = 9.3) anlamlı olarak yüksekti, t(98) = 3.65, p < .001, d = 0.73."
- `interpretation`: öğrenci için sade Türkçe yorum (ne anlama geliyor, varsayım uyarıları).

## Hata
`{ "error": { "code", "message", "trMessage", "fix" } }`
Kodlar: `MISSING_PACKAGE`, `NON_NUMERIC`, `ALL_NA`, `TOO_FEW_OBS`, `SINGULAR_FIT`, `BAD_OPTION`, `NOT_TWO_LEVELS`, `CONSTANT` (seçilen değişken/madde sabit: tüm değerleri aynı, varyans sıfır; mesaj sabit değişkenlerin adını verir), `UNKNOWN`. Ek olarak çalışma zamanı kodları `CANCELLED` ve `ENGINE` motor tarafından üretilir. `warnings[].code` içinde de `CONSTANT` kullanılabilir (analiz sürer, ilgili tablo atlanır).
