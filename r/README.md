# R-Ders — R tarafı

R analiz fonksiyonları. Hepsi sözleşmeye (`../docs/json-sozlesmesi.md`) uygun **tek bir JSON metni** döndürür; hata olursa `{"error": {...}}` döner (R hatası fırlatmaz).

**Bağımlılık:** yalnızca `jsonlite` zorunlu. `car`, `lmtest` (VIF, Breusch-Pagan, DW p-değeri), `readxl` (.xlsx), `haven` (.sav) isteğe bağlıdır; yoksa base R yedek hesabı kullanılır (xlsx/sav için `MISSING_PACKAGE` hatası döner). Paketler yalnızca gerektiğinde yüklenir (K9).

## Klasör
```
R/utils.R         ortak yardımcılar, hata altyapısı (rders_stop, rders_safe), JSON
R/error_tr.R      R hata mesajı -> Türkçe açıklama + düzeltme önerisi tablosu (24 girdi)
R/descriptives.R  rders_descriptives()
R/helpers_b.R     B mühendisi ortak yardımcıları (rders_b_*)
R/b_linreg.R      rders_linreg(data, opts) (v0.2; enter/stepwise/forward/backward), kendi VIF/BP/DW kodumuz
R/b_logreg.R, b_reliability.R, b_factor.R, b_nonpar1.R, b_nonpar2.R, b_graphs.R   rders_logreg, rders_reliability, rders_factor, parametrik olmayan testler, grafikler
R/meta.R          rders_apply_meta()
R/read.R          rders_read(), rders_source_all()
tests/test_all.R  base R testleri (testthat yok)
inst/sample/      ornek-veri.csv (100 satır) + üretici betik
```

## Fonksiyonlar
| Fonksiyon | Açıklama |
|---|---|
| `rders_descriptives(data, vars, stats)` | Sayısal değişkenler için tek APA tablosu (n, ort., SS, min, maks, medyan, çarpıklık G1, basıklık G2 — SPSS uyumlu); faktörler için frekans tablosu (`percent` 0–100 arası) |
| `rders_linreg(data, opts)` | opts: `dv`, `ivs`, `method` (enter/stepwise/forward/backward), `ci`, `conf`, `descriptives`, `part_partial`, `assumptions`, `casewise`, `plots`, `save`. SPSS çıktı tabloları (Girilen/Çıkarılan, Model Özeti + değişim istatistikleri, ANOVA, Katsayılar, Dışlanan, Eşdoğrusallık, Artık İstatistikleri), 4 artık grafiği, APA + yorum, kod. Ayrıntı: `docs/spss-karsilastirma-b.md` |
| `rders_apply_meta(data, meta)` | Variable View meta verisini uygular: nominal→`factor`, ordinal→`ordered`, scale→`numeric`, eksik değer kodları→`NA`. `meta` liste ya da JSON metni: `{"variables":[{"name","measure","labels":{"1":"Kadın"},"missing":[99],"label"}]}` |
| `rders_read(path, format)` | csv (`;`/`,`/sekme otomatik, UTF-8/BOM/Windows-1254, virgüllü ondalık), xlsx (readxl), sav (haven; etiketli sütunlar faktöre çevrilir) |
| `rders_translate_error(msg)` | Ham R hata mesajını `list(code, trMessage, fix)` olarak çevirir |
| `rders_source_all(dir)` | `R/*.R` dosyalarını yükler |

Hata kodları: `MISSING_PACKAGE`, `NON_NUMERIC`, `ALL_NA`, `TOO_FEW_OBS`, `SINGULAR_FIT`, `UNKNOWN`. Eksik gözlem çıkarımı `warnings` içinde `NA_REMOVED` olarak bildirilir.

## Testleri çalıştırma
```
cd r
LC_ALL=C.UTF-8 Rscript tests/test_all.R
```
UTF-8 yerel ayar gerekir (kaynak dosyalar Türkçe karakter içerir). Örnek veriyi yeniden üretmek için: `Rscript inst/sample/uret_ornek_veri.R` (r/ klasöründen).

## WebR nasıl kullanacak
UI'daki WebR worker'ı başlangıçta `R/*.R` dosyalarını oturuma yükler (dosya metinleri uygulama paketinden `fetch` edilir, WebR sanal dosya sistemine yazılır):
```js
for (const f of files) await webR.FS.writeFile(`/rders/R/${f.name}`, f.bytes);
await webR.evalRVoid(`for (f in sort(list.files('/rders/R', '\\\\.R$', full.names = TRUE))) source(f, encoding = 'UTF-8')`);
await webR.installPackages(['jsonlite']);           // tek zorunlu paket
const json = await (await webR.evalR(`rders_linreg(data, "y", c("x1","x2"))`)).toString();
```
`car` / `lmtest` yalnızca kullanıcı regresyon menüsünü açınca `webR.installPackages` ile yüklenir (K9); yüklenmezse yedek hesaplar devreye girer. Dosyalar arasında yükleme sırası bağımlılığı yoktur.

## Yapılacaklar
- Kod üretecinin UI tarafındaki şablonlarla birebir eşlenmesi (`code` alanı şimdilik R tarafında üretiliyor).
- Çok düzeyli faktörler için GVIF (şimdilik sütun başına VIF).
- WebR içinde gerçek yük/süre ölçümü (K7).
