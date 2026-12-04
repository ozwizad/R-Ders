# R-Ders: kullanıcı kuralları

Proje: `C:/Users/Ozai/Desktop/Klasörler/projeler/R-Ders` (React + TS + Vite, WebR, Tauri v2; R analizleri base R). Güncel kural kaynağı projenin `CLAUDE.md` dosyasıdır; çelişirse o geçerli. Burası kısa özet (2026-12-04).

## Projede de yazılı olanlar (özet)
- **Ultra hafif:** en kötü laptopta akıcı çalışmalı. Lab PC'leri 16 GB RAM + Intel HD 4600 (2026-12-03, kullanıcı). Kaynak: CLAUDE.md performans bütçesi
- **Tek kod tabanı, web + .exe** (2026-12-03, kullanıcı). Kaynak: CLAUDE.md K1, K6, K21
- **Tam işlevsel, güvenlik açığı yok, çok basit kullanım, göz yormayan arayüz** (2026-12-04, kullanıcı). Kaynak: CLAUDE.md K25, K26
- **SPSS'teki tablo ve çıktı türleri; hocaya sunuma hazır** (2026-12-04, kullanıcı). Kapsam lisans müfredatı. Kaynak: shared/katalog.json
- **Önce tek analiz uçtan uca** (Faz 3 kuralı). Kaynak: CLAUDE.md

## Çalışma biçimi
- Sonnet alt ajanlarla paralel çalışılır, yönetimi ana oturum yapar (2026-12-03, kullanıcı).
- Her yeni analiz: önce katalog, sonra R fonksiyonu + test + arayüz e2e.

## Kaynaklar
- Proje CLAUDE.md, FINAL.md, docs/DENETIM.md
