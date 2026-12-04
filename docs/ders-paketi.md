# Ders paketi (v1) — biçim ve davranış

Amaç: hocanın Moodle'a koyduğu dağınık materyali (RAR içinde R kodları, TXT veriler, SPSS notları PDF,
xlsx/sav veriler, soru docx'leri) **tek dosyaya** indirmek. Öğrenci dosyayı açar; sorular, veriler,
adım adım yönerge, analiz düğmesi ve hocanın R kodu tek ekranda gelir.

## Dosya
- Uzantı yine `.rders`. Üst düzeyde `"format": "rders-ders"` olan dosya ders paketidir
  (`"format": "rders"` olan normal proje dosyasıdır). Aynı "Aç" komutu ikisini de açar.
- Uygulama içi hazır paketler: `app/public/dersler/index.json` (liste) + `app/public/dersler/*.rders`.
  Karşılama ekranında ve **Dosya → Ders Paketleri** menüsünde listelenir.

```ts
interface LessonPack {
  format: 'rders-ders';
  version: 1;
  title: string;                 // "İST377 · Uygulama 3 — k Örneklem Testleri"
  course?: string;               // "İST377 Parametrik Olmayan İstatistiksel Yöntemler"
  author?: string;
  description?: string;          // 1-3 cümle
  datasets: Record<string, Dataset>;   // anahtar: [a-z0-9_]{1,40}; Dataset = engine/types.ts
  items: LessonItem[];           // 1..200
}

interface LessonItem {
  id: string;                    // [a-z0-9_]{1,40}, pakette benzersiz
  kind: 'soru' | 'ornek';        // ornek = SPSS notlarındaki çözümlü örnek
  title: string;                 // "Soru 1 · Kruskal-Wallis"
  section?: string;              // kenar çubuğunda gruplama: "k Bağımsız Örneklem"
  text: string;                  // soru metni, düz metin; boş satır = paragraf
  hypotheses?: { h0: string; h1: string };
  alpha?: number;                // 0.01 / 0.05 / 0.10
  dataset?: string;              // datasets anahtarı; soru açılınca bu veri yüklenir
  steps: LessonStep[];           // 0..30
  rCode?: { title: string; code: string }[];   // hocanın R kodu (yalnızca gösterilir)
  notes?: string[];              // "Dikkat" kutuları
  expected?: { label: string; value: string }[]; // "Kontrol": SPSS notlarındaki / hocanın değerleri
  check?: LessonCheck[];         // 0..50, isteğe bağlı (v1'e geriye uyumlu ek): alıştırma modu, bkz. aşağıda
  answer?: string;               // gizli "Yorum" — öğrenci düğmeyle açar
}

interface LessonStep {
  text: string;                  // "Analiz → Parametrik Olmayan → K Bağımsız Örneklem"
  action?: {
    analysis: string;            // katalog id'si
    opts: AnalysisOptions;       // slot id → değişken adları, option id → değer (diyaloğun kullandığı nesne)
    label?: string;              // düğme metni, varsayılan "Diyaloğu aç"
  };
}
```

```ts
interface LessonCheck {          // öğrencinin son çıktısındaki bir tablo hücresi otomatik denetlenir
  analysis: string;              // katalog id'si (katalogda yoksa kontrol atılır + uyarı)
  table?: string;                // tablo id'si ya da başlığında geçen metin; boş = ilk tablo
  row?: string;                  // satırı tanımlayan metin (_group ya da metin hücresi); boş = ilk satır
  column: string;                // sütun anahtarı ya da başlığı
  value: number;                 // doğru değer (|değer| ≤ 1e12)
  tol?: number;                  // mutlak tolerans 0..1e6, varsayılan 0,01
  label: string;                 // öğrenciye görünen ad (≤ 300); doğru değer arayüzde GÖSTERİLMEZ
}
```
`version` 1 kalır: `check` olmayan paketler aynen açılır; eski sürüm uygulamalar `check`i bilinmeyen alan diye reddeder.

## Alıştırma modu (öğrenci)
"Kontrol" bölümünde her `check` için: ilgili analiz çalıştırılınca son (gizli/hatasız) çıktıdaki hücre okunur,
✓ ya da ✗ (+ ipucu: hangi tablo/satır/sütun, değer verilmez) gösterilir; çalıştırılmadıysa "henüz çalıştırmadınız".
Her `check` ve sayı olarak okunabilen her `expected` değeri için "Cevabın" kutusu: Enter/odak kaybında
karşılaştırılır (virgül ya da nokta; `expected` toleransı yazıldığı ondalık sayısının yarısı). Soru, adım
analizlerinden biri ya da `check.analysis` çalışınca "tamamlandı" olur; işaret yerel depolamada
(`rders-ders-ilerleme:<paket başlığı>` → soru kimlikleri; yoksa/hata verirse yalnızca bellek) saklanır,
"İlerlemeyi sıfırla" siler. Mantık: `src/data/lessonCheck.ts`, `src/data/lessonProgress.ts`.

## Arayüz (öğrenci)
- Paket açılınca sol panelin üstüne **Ders** sekmesi eklenir (Veri / Değişken / **Ders**), ders sekmesi seçili açılır.
- Ders sekmesi: üstte paket başlığı; altında `section`a göre gruplanmış soru listesi (akordeon değil, düz liste,
  seçili soru vurgulu, "✓" tamamlandı işareti — en az bir action çalıştırılmışsa).
- Soru görünümü (aynı sekmede, "← Sorular" geri düğmesi): başlık, metin, H0/H1 kutusu, α, adımlar
  (numaralı; action'lı adımda düğme), notlar, "Hocanın R kodu" (katlanır, kod bloğu, "Editöre kopyala"),
  "Kontrol" (beklenen değerler tablosu), "Yorumu göster" (answer).
- Soru seçilince `dataset` yüklenir. Mevcut veri değiştirilmişse onay sorulur (normal "kaydedilmemiş değişiklik" akışı).
- Action düğmesi: analiz diyaloğunu `opts` ile doldurulmuş açar; öğrenci **Tamam**'a kendi basar (öğretim için).
  Shift+tık veya ikinci düğme "Doğrudan çalıştır" yok — sade tut.

## Arayüz (hoca)
**Dosya → Ders Paketi Oluştur…**: basit düzenleyici.
- Paket başlığı, ders, açıklama.
- "Soru ekle": başlık, bölüm, metin, H0, H1, α, notlar, R kodu (metin alanları).
  Veri = o anki veri kümesi (kopyası pakete eklenir). Adım = "Son çalıştırılan analizi ekle" (çıktı panelindeki
  son analiz öğesinin analysisId + opts'u) + serbest metin adımı.
- **Dosyadan veri ekle (.sav/.xlsx/.csv)**: mevcut içe aktarıcılarla okunur, pakete otomatik anahtarla eklenir ve
  seçili soruya atanır (soru için veri açılır listesi de var). Paket sınırları (≤ 50 veri kümesi, hücre tavanı) denetlenir.
- **Alıştırma kontrolleri**: "Son çıktıdan hücre seç" son analizin tablolarını gösterir; hücreye tıklamak
  `check` satırı üretir (tolerans = gösterilen basamağın yarısı). Elle ekleme formu da var.
- **Dosya → Ders Paketini Yazdır / PDF…**: "Öğrenci föyü" (soru, hipotez, veri tablosu ≤ 50 satır — fazlası özet —,
  adımlar; cevap/yorum/kod/beklenen YOK) ya da "Çözüm anahtarı" (artı expected, check, yorum, notlar, R kodu).
  Gizli iframe (srcdoc) ile yazdırır ya da HTML indirir; metin React ile kaçışlanır (HTML enjeksiyonu yok). `src/export/lessonSheet.tsx`.
- Soruları yukarı/aşağı taşıma, silme. **Kaydet** → `.rders` (format rders-ders).
- Açık bir paketi düzenlemek de aynı ekran.

## Ders paneli
≥ 20 soruluk pakette arama kutusu (başlık/bölüm/metin; Türkçe harf duyarsız) ve bölüm katlama (varsayılan kapalı,
aramada açık). Soru açıkken **Alt+←/→** önceki/sonraki soru (diyalog açıkken çalışmaz).

## Güvenlik (K25)
Paket güvenilmeyen girdidir:
- Boyut sınırı (data/limits.ts'teki proje sınırları), JSON ayrıştırma `project.ts` ile aynı katı doğrulama.
- Tüm metinler düz metin olarak gösterilir (HTML yok, dangerouslySetInnerHTML yok, bağlantı yok).
- `action.analysis` katalogda olmalı; opts anahtarları o analizin slot/option id'leri olmalı; değerler
  option tipine uymalı (enum/multi seçenekleri choices içinde); slot değişkenleri veri kümesinde yoksa
  düğme devre dışı + uyarı. Uymayan action atılır, paket yine açılır (uyarı listesi).
- `rCode` asla otomatik çalıştırılmaz; yalnızca gösterilir / kullanıcı isterse editöre kopyalanır.
- `check`: sayı/uzunluk sınırları (value ≤ 1e12, tol ≤ 1e6, metinler ≤ 200/300), bilinmeyen alan reddi, `analysis` katalogda olmalı.
- id/anahtar desenleri, dizi uzunluk sınırları, metin uzunluk sınırı (soru metni ≤ 20 000 karakter).
