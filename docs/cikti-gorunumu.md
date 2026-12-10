# Çıktı görünümü v2 — SPSS benzeri, okunur, sade

> 2026-12-05. Kaynak: mevcut çıktıların ekran görüntüleriyle incelenmesi (17 analiz, 1366 px) ve SPSS 25–29 Output Viewer görünümü (varsayılan TableLook ve varsayılan grafik şablonu).
> Amaç: Öğrencinin ekranda gördüğü, SPSS'te göreceğine **yapı olarak** benzesin (aynı tablo adları, aynı satır/sütun yerleşimi, aynı başlık/dipnot düzeni). Görsel dil sade ve göz dostu kalsın (K12, K26). APA biçimi kaybolmaz: **"Çıktı stili: SPSS / APA"** ayarı; varsayılan SPSS. Dışa aktarma (Word/HTML/PDF) seçili stili izler.

## 1. Mevcut durumda bulunan sorunlar

### Tablolar
1. **Stil SPSS'e benzemiyor:** "Tablo 1" + italik başlık (APA), Times benzeri serif yazı; SPSS'te başlık kalın ve ortalanmış, gövde sans-serif, başlık/satır etiketi hücreleri hafif gölgeli.
2. **Yazı tipi karışık:** tablolar serif, arayüz ve grafikler sans. Tek aile olmalı.
3. **Geniş tablolar taşıyor:** Doğrusal regresyon "Katsayılar" tablosu sağdan kesiliyor (Tolerans/VIF görünmüyor), yatay kaydırma fark edilmiyor.
4. **Çok uzun tablolar:** Birleşme çizelgesi (99 satır), sürekli değişkenin frekans tablosu (100 satır), yakınlık matrisi. SPSS de hepsini basar ama ekranda kaybolunuyor.
5. **Betimsel "İstatistikler" tablosu SPSS'e göre devrik:** SPSS FREQUENCIES'te satırlar istatistik (N Geçerli/Eksik, Ortalama…), sütunlar değişkenlerdir. Bizde tersi ve 13 sütun yana taşıyor.
6. **Sayı biçimi tutarsız:** "0.7" ile "0.700", grafik eksenlerinde "0,1" (virgül) ile tablolarda "0.1" (nokta).
7. **Bildirimler çıktıyı örtüyor:** "Proje kaydedildi." üç kez üst üste, çıktının ortasında.

### Grafikler
1. **Başlık üç kez:** öğe başlığı + "Şekil 1" + italik başlık + bazen kartın kendi başlığı.
2. **Genişlik kullanılmıyor:** 640 px sabit; sağda boşluk, mobil/dar panelde küçülmüyor.
3. **Eksen başlığı eksenden uzak** (kutu grafiği, çubuk: "bolum" ~60 px aşağıda).
4. **Kutu grafiği:** aykırı değer etiketleri üst üste ("65/65"); SPSS'te aykırı = ○ ve satır no, uç değer = ✱; renkli kutular SPSS'te tek renk.
5. **Zaman serisi:** x ekseni 150'ye uzuyor (veri 110'da bitiyor); "GA alt/GA üst" ayrı renkli iki seri — tek "%95 GA" bandı (gölgeli alan ya da aynı stilde iki kesikli çizgi, tek lejant girdisi) olmalı.
6. **Lejant çizim alanının içinde** veriyle çakışabiliyor; SPSS lejantı sağda, dışarıda.
7. **Dipnot italik ve gri**, SPSS'te grafik altında küçük düz metin ("Hata çubukları: %95 GA").

## 2. Hedef: SPSS tablo görünümü ("SPSS" stili)
- **Başlık:** tablonun üstünde, **kalın, ortalanmış**, tablo genişliğinde (SPSS: "Group Statistics"). Numara yok. (APA stilinde "Tablo n" + italik başlık aynen kalır.)
- **Yazı:** arayüzün sans-serif ailesi, 13 px, rakamlar `font-variant-numeric: tabular-nums`.
- **Hücre alanları (SPSS TableLook alanları):**
  - *Köşe* (sol üst boş alan), *sütun başlıkları* ve *satır etiketleri (stub)*: hafif gölgeli zemin (açık temada ~#EEF1F5, koyu temada panel rengine yakın bir ton), metin koyu gri.
  - *Veri hücreleri:* zemin beyaza yakın (kırık beyaz panel üzerinde biraz daha açık), sayı sağa dayalı, metin sola.
  - Çizgiler: tüm hücre sınırları **ince açık gri** (1 px, ~#D5DAE1); dış çerçeve biraz daha koyu. Çift çizgi yok.
  - Sütun grubu başlıkları (columnGroups) ortalanmış, altında ince çizgi.
  - `_group` satır grubu etiketleri stub'da dikey birleşik (rowspan) ve üstte hizalı — SPSS gibi.
  - `_bold` satırlar (Toplam) kalın; `_indent` girintili.
- **Dipnotlar:** tablonun hemen altında, küçük (12 px), "a. …" biçimi; işaret harfleri hücrede üst simge.
- **Sayılar:** tablo içi ondalık tutarlılığı mevcut kurallarla (p için .000 değil "< .001"; SPSS "0.000" basar ama öğretim için "< .001" kalır — dipnotta "SPSS bunu .000 olarak gösterir" ipucu **yalnızca ilk kez**). Grafik eksenleri de nokta ondalık ayırıcı kullanır (tüm uygulamada tek kural).
- **Geniş tablolar:** kaydırma kabı; stub (ilk sütun/sütunlar) yapışkan (sticky left), sağ kenarda kaydırma gölgesi, kap üstünde "→ yana kaydırın" küçük ipucu yalnızca taşma varken.
- **Uzun tablolar:** > 30 satırda ilk 20 satır + "Tümünü göster (99 satır)" düğmesi; dışa aktarmada her zaman tam tablo. Birleşme çizelgesi ve frekans tabloları buna girer.
- **Devrik tablolar:** `descriptives`/`frequencies` "İstatistikler" tablosu SPSS düzenine getirilir (satır = istatistik, sütun = değişken). Bu R tarafında düzenlenir (veya tabloya `layout: "transpose"` ipucu). Diğer analizlerde SPSS ile satır/sütun yönü farklı olan tablolar listelenip düzeltilir.

## 3. Hedef: SPSS grafik görünümü
- **Tek başlık:** grafiğin üstünde kalın ortalanmış başlık (SPSS stili) — kart/öğe başlığı tekrarı kaldırılır; APA stilinde "Şekil n" + italik başlık.
- **Duyarlı genişlik:** çıktı panelinin genişliğine uyar (en az 360, en çok 760 px; en-boy oranı korunur); dışa aktarma sabit 720×450.
- **Çizim alanı:** beyaza yakın zemin, ince gri çerçeve (SPSS çizim kutusu), yalnızca yatay ızgara çizgileri (açık gri). Eksen başlıkları eksenin hemen dışında (tik etiketleri + 8 px).
- **Renkler:** SPSS'in varsayılan şablonuna yakın, renk körü dostu sıra: 1. mavi (#1F5FA8 ton), 2. turuncu, 3. yeşil, 4. mor, 5. kırmızı, 6. gri-kahve. Tek seri grafiklerde **tek renk** (kutu grafiği dahil; SPSS'te kutular aynı renk). Koyu temada aynı tonların açık sürümleri.
- **Lejant:** çizim alanının **sağında, dışında**, başlığı değişken adı (SPSS: lejant başlığı = gruplama değişkeni).
- **Kutu grafiği:** aykırı değer ○ + satır no, uç değer (3×IQR) ✱ + satır no; çakışan etiketler yatay kaydırılır ya da "65, 81" olarak birleştirilir; bıyık uçlarında kısa yatay çizgi; medyan kalın siyah.
- **Hata çubukları:** dipnotta "Hata çubukları: %95 GA" (SPSS dili).
- **Histogram:** çubuklar arası boşluksuz, ince kenar; normal eğri koyu çizgi; sağ üstte "Ortalama = 59.80, Std. Sapma = 10.86, N = 100" kutusu (SPSS'teki gibi).
- **Zaman serisi/öngörü:** x ekseni veri+öngörü sonunda biter; GA tek lejant girdisi ("%95 GA"), gölgeli bant; gözlenen düz, uyum ince, öngörü kesikli.
- **ACF/PACF:** SPSS gibi çubuklar + "Güven Üst Sınırı / Alt Sınırı" çizgileri; y ekseni −1…1 sabit.
- **Eksen sayıları:** "güzel" tik değerleri (1-2-5 serisi), binlik ayırıcı yok, ondalık nokta.
- **Erişilebilirlik:** `<title>/<desc>` korunur; kontrast WCAG AA.

## 4. Uygulama dışı kalan (bilinçli)
- SPSS'in pivot editörünün katman/sürükle-bırak boyut döndürmesi ve TableLook dosyaları (.stt) — kapsam dışı. (Yerine §6: yer değiştirme düğmesi ve yerinde düzenleme.)
- SPSS'in eski (v24 öncesi) gri grafik zemini — sade beyaz tercih edildi.

## 5. Kabul ölçütleri
- 17 örnek analizin 1366 px ekran görüntüsü önce/sonra; hiçbir tablo kesik değil, hiçbir grafik başlığı tekrar etmiyor.
- Açık ve koyu temada WCAG AA kontrast (başlık gölgesi üzerindeki metin dahil).
- Word/HTML/PDF dışa aktarma seçili stile uyar; Word'de tablolar sayfa genişliğine sığar (gerekirse yazı 9 pt, yatay sayfa önerisi).
- Mevcut testler (vitest, e2e 74) geçer; e2e tablo sayım kontrolleri "Tümünü göster" ile uyumlu güncellenir.

## 6. Tablo düzenleme ve yer değiştirme (v1.7)
SPSS Pivot Tablo Düzenleyicisi'nin öğretimde işe yarayan çekirdeği. Hepsi **yalnızca görünümü** değiştirir; R'ın ürettiği özgün sayılar blokta kalır.
- **Yer değiştir (⇄)**: her tablo bloğunda küçük düğme ("Satırları ve sütunları değiştir"); yalnızca basit tablolarda (grupsuz, birleşik hücresiz, tek etiket sütunlu; etiketsiz boş üst başlık satırı grup sayılır) etkindir. Dışa aktarma (Word/HTML/PDF/CSV/pano) ekrandaki yönü izler.
- **Düzenle**: düğmeyle ya da tabloya çift tıklayarak düzenleme kipi. Çift tık: başlık, üst başlık, sütun başlığı, hücre metni yerinde değişir (Enter onay, Esc iptal). Hücre/sütun/satır seç: ondalık artır/azalt (özgün değerden yeniden biçimlenir), sütunu/satırı gizle, "Gizlenenleri göster (n)", dipnot ekle/düzenle/sil, "Özgün haline döndür", tablo başına geri al / yinele.
- **Saklama**: `OutputItem.edits?: Record<blokDizini, TableEdit>` (geriye uyumlu; `engine/types.ts`). `.rders` kaydet/aç ile korunur; `project.ts` katı doğrular (yalnızca bilinen alanlar, metin ≤ 500 karakter, ≤ 5000 giriş, ondalık 0-10, dizinler tam sayı). Metin düz metindir (HTML yok; React metin düğümü, Word'de `TextRun`).
- **Dürüstlük**: elle değiştirilen hücre/başlık ekranda ✎ işaretiyle ve "Elle düzenlendi" ipucuyla görünür; özgün R değeri `result` içinde durur. Yer değiştirmişken yalnızca başlık, dipnot, yer değiştirme ve sıfırlama etkindir (koordinatlar karışmasın).
- Kod: `lib/tableEdit.ts` (`buildEditedModel`, saf işlemler `editOps`), ekran `output/ApaTable.tsx` + `output/blocks.tsx`, dışa aktarma `export/docx.ts`, `export/html.tsx`, `lib/clipboard.ts` aynı modeli kullanır.
