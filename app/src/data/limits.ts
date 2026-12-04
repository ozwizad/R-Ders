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
