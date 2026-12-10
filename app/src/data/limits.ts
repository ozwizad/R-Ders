// Boyut sınırları (K25): çok büyük / bozuk dosya tarayıcıyı kilitlemesin.
export const MAX_FILE_BYTES = 100 * 1024 * 1024; // TEK kaynak: arayüz (state/actions.ts) da bunu kullanır
export const MAX_CELLS = 2_000_000;
export const MAX_VARIABLES = 5_000;
export const MAX_PROJECT_BYTES = 100 * 1024 * 1024;

/** İçe aktarma hatası: `message` kullanıcıya gösterilebilir Türkçe metindir. */
export class ImportError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'ImportError';
  }
}

export function checkFileSize(size: number): void {
  if (size > MAX_FILE_BYTES) {
    throw new ImportError(`Dosya çok büyük (${(size / 1048576).toFixed(0)} MB). En fazla ${MAX_FILE_BYTES / 1048576} MB desteklenir.`);
  }
}

export function checkCells(rows: number, cols: number): void {
  if (rows * cols > MAX_CELLS) {
    throw new ImportError(`Veri çok büyük (${rows.toLocaleString('tr-TR')} satır × ${cols.toLocaleString('tr-TR')} sütun). En fazla ${MAX_CELLS.toLocaleString('tr-TR')} hücre desteklenir.`);
  }
  if (cols > MAX_VARIABLES) throw new ImportError(`Çok fazla değişken (${cols}). En fazla ${MAX_VARIABLES} desteklenir.`);
}

// ---- Veri işlemi sınırları (Veri menüsü diyalogları; hepsi girdi büyüklüğünü sınırlar, K25) ----
export const MAX_SPLIT_VARS = 3;          // Dosyayı Böl: bölme değişkeni
export const MAX_RANK_VARS = 50;          // Olguları Sırala: sıralanan değişken
export const MAX_AGG = 100;               // Toplulaştır: özet sayısı
export const MAX_BINS = 50;               // Görsel Gruplama: en çok grup
export const MAX_SCAN_VALUES = 200;       // Değişken Özellikleri: taranan farklı değer
export const MAX_DEF_VARS = 200;          // Değişken Özellikleri: birlikte tanımlanan değişken
export const MAX_LABEL = 2000;            // etiket uzunluğu
export const MAX_CATS = 30;               // Tablodan Veri Gir: satır/sütun kategorisi
export const MAX_CAT_LEN = 100;           // kategori adı uzunluğu
export const MAX_FREQ = 1e9;              // tek hücre frekansı
export const MAX_INDEX_VALUES = 500;      // Yeniden Yapılandır (uzun -> geniş): farklı indeks değeri
export const MAX_WEIGHT_N = 5_000_000;    // ağırlıklı toplam gözlem (R tarafında .RDERS_WEIGHT_MAX ile aynı)

// ---- Tablo düzenleme (çıktı pivot tablo düzenleyicisi) ve Veri Görünümü yapıştırma sınırları (K25) ----
export const MAX_EDIT_ENTRIES = 5_000;     // bir tablodaki düzenlenmiş hücre/başlık/gizleme sayısı
export const MAX_EDIT_TEXT = 500;          // düzenlenmiş hücre/başlık metni uzunluğu
export const MAX_EDIT_FOOTNOTES = 30;      // elle yazılmış dipnot sayısı
export const MAX_EDIT_FOOTNOTE_LEN = 2_000;
export const PASTE_CONFIRM_CELLS = 100_000; // bundan büyük yapıştırmada onay istenir
export const MAX_PASTE_BYTES = 20 * 1024 * 1024; // panodan en çok 20 MB metin işlenir
export const MAX_FIND_RESULTS = 200_000;    // Bul: en çok bu kadar eşleşme izlenir
