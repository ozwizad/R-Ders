# Alt ajan görevleri (GLM · DeepSeek · Codex) — 2026-12-12

Düzen: Claude (beyin) görevi verir, ajan ayrı dalda çalışır (`ajan/<model>-<görev>`), Claude çıktıyı denetler ve birleştirir.
Ortak kurallar: önce `CLAUDE.md` oku; K1–K34 kararlarını değiştirme; UI metni Türkçe, kod İngilizce; R tarafında paket yok (K20);
dış ağ isteği/eval yok (K25). Teslim: `cd app && npx tsc --noEmit && npx vitest run && npm run build` temiz + ilgili R testleri.

## G1 — Codex: içe aktarma sağlamlık testleri
Dosyalar: `app/tests/import.test.ts`, `app/tests/fuzz.test.ts`. İş: bozuk/kesik .xlsx, .sav (ağırlık yuvası sınır değerleri, 0 ve nvar üstü), boş sayfalı çalışma kitabı için testler; ayrıştırıcı çökmeden `ImportError` vermeli. Üretim kodu yalnızca test bir hatayı ortaya çıkarırsa değişir.
Kabul: yeni testler geçer, mevcut 445 test bozulmaz.

## G2 — DeepSeek: R hata kodu testleri
Dosyalar: `r/tests/` (yeni `test_error_codes.R`). İş: `c_ordreg.R` ve `c_loglinear.R` için tek düzeyli faktör → `NOT_TWO_LEVELS`, seçim/sınır hatası → `BAD_OPTION` doğrulayan testler (mevcut test kalıbını kullan).
Kabul: `LANG=C.UTF-8 LC_ALL=C.UTF-8 Rscript r/tests/test_error_codes.R` FAIL yok; diğer R testleri etkilenmez.

## G3 — GLM: Türkçe metin denetimi
Dosyalar: salt okunur tarama `app/src/**`, `shared/katalog.json`, `app/public/dersler/*.rders`. İş: yazım, noktalama, terim tutarsızlığı (ör. "Bağımsız Örneklemler t Testi") listesi → `docs/METIN-DENETIMI.md` (dosya:satır, mevcut, önerilen). Kod DEĞİŞTİRME.
Kabul: liste doğrulanabilir; Claude onaylananları uygular.

## Claude'un denetim listesi
diff yalnızca görev dosyalarında · testler gerçekten çalıştırıldı · K-kararlarına aykırı yok · CI yeşil → ana dala birleştir.
