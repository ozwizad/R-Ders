# WebR varlık boyutları ve açılış süreleri (v1.0)

WebR 0.6.1 (K15: sürüm kilitli). `scripts/sync-r.mjs` yalnızca **gerekli** dosyaları `app/public/webr/` altına kopyalar.
Paket indirilmez (K20); `vfs/` (yardım, doc, çeviri, proj, gdal, yazı tipleri, ssl) kopyalanmaz.
**Doğrulama:** hem Node'da (`npm run smoke -- --webr public/webr`, 31/31 analiz) hem Chromium'da (Playwright, CSP + COOP/COEP altında, SharedArrayBuffer kanalı) bu asgari kümeyle açılır ve çalışır.

| Dosya | Ham | gzip -9 |
|---|---|---|
| R.wasm | 18.65 MB | 12.38 MB |
| libRlapack.so | 1.90 MB | 0.70 MB |
| R.js | 0.79 MB | 0.14 MB |
| libRblas.so | 0.38 MB | 0.08 MB |
| webr-worker.js | 0.13 MB | 0.04 MB |
| vfs/.../translations/DESCRIPTION | 238 B | - |
| **Toplam (kopyalanan)** | **21.9 MB** | **~13.4 MB** |

Karşılaştırma: `node_modules/webr/dist` toplam 48 MB (vfs tek başına 26 MB). Atılanlar: vfs (26 MB), webr.mjs/cjs/js + haritalar (uygulama paketine zaten gömülü), repl/tests.
Uygulama işçisi (`webr.worker-*.js`, webr istemcisi + katalog gömülü): ~100 KB.

## Süreler (bu konteyner, yerel sunucu; hedef cihazda Hf 3'te ölçülecek)
| Ölçüm | Süre |
|---|---|
| Node: WebR açılış (`init`) | ~1.0 s |
| Node: R dosyaları `source` (22 dosya) | ~0.3 s |
| Node: `setData` 100×6 | ~20 ms |
| Node: ilk analiz (frequencies) | ~0.4 s; sonrakiler 10-500 ms |
| Tarayıcı (Chromium, soğuk, yerel): `init()` (indirme + başlatma + source) | ~2.6-2.8 s |
| Tarayıcı: `init()` 2. yükleme (SW önbelleği) | ~2.2 s |
| Tarayıcı: descriptives | ~50-90 ms |
| Tarayıcı: `cancel()` (worker öldür + yeniden başlat + veriyi geri yükle) | ~3.7-4.6 s |

## Notlar
- Servis çalışanı `/webr/` ve `/r/` için cache-first; önbellek adı derleme özetini (R dosyaları + WebR sürümü) içerir, eski sürümler silinir.
- `LazyFiles on gzip...` konsol uyarısı WebR'ın vfs yoklamasından gelir; zararsızdır.
- Büyük dosyaların Brotli/gzip sıkıştırmasını Cloudflare Pages otomatik yapar.
