// Ayrıştırma çekirdeği: hem import.worker.ts (tarayıcı) hem de Worker olmayan ortamlar (Node testleri) kullanır. Saf, eşzamanlı.
import type { Dataset } from '../engine/types.ts';
import { ImportError } from './limits.ts';
import { importDelimitedBytes } from './text.ts';
import { importXlsxBytes, listXlsxSheets } from './xlsx.ts';
import { importSavBytes } from './sav.ts';

export interface ImportOptions { sheet?: string | number; delimiter?: string; header?: boolean }
export interface ImportResult { dataset: Dataset; warnings: string[]; sheets?: string[]; sheet?: string }

const ext = (name: string) => (/\.([^.]+)$/.exec(name.toLowerCase())?.[1] ?? '');

type Kind = 'text' | 'xlsx' | 'sav';

function detect(name: string, head: Uint8Array): Kind {
  const e = ext(name);
  if (e === 'xlsx' || e === 'xlsm') return 'xlsx';
  if (e === 'sav') return 'sav';
  if (e === 'zsav') throw new ImportError('Sıkıştırılmış .zsav biçimi desteklenmiyor. SPSS\'te "Farklı kaydet" ile normal .sav olarak kaydedin.');
  if (e === 'xls') throw new ImportError('Eski Excel (.xls) biçimi desteklenmiyor. Excel\'de "Farklı kaydet" ile .xlsx veya .csv olarak kaydedin.');
  if (e === 'rders') throw new ImportError('Bu bir proje dosyası. Veri için değil, "Dosya > Proje aç" ile açın.');
  if (['csv', 'tsv', 'txt', 'dat'].includes(e)) return 'text';
  if (head.length >= 4 && head[0] === 0x50 && head[1] === 0x4b && head[2] === 3 && head[3] === 4) return 'xlsx';
  if (head.length >= 4 && String.fromCharCode(head[0], head[1], head[2], head[3]) === '$FL2') return 'sav';
  if (head.length >= 8 && head[0] === 0xd0 && head[1] === 0xcf && head[2] === 0x11 && head[3] === 0xe0) throw new ImportError('Eski Excel (.xls) biçimi desteklenmiyor. .xlsx veya .csv olarak kaydedin.');
  return 'text';
}

/** Baytlardan içe aktarır; ImportError dışındaki her hata genel Türkçe iletiye çevrilir (ham ileti sızdırılmaz). */
export function parseImport(fileName: string, bytes: Uint8Array, opts: ImportOptions = {}): ImportResult {
  const kind = detect(fileName, bytes.subarray(0, 16));
  try {
    if (kind === 'xlsx') {
      const r = importXlsxBytes(bytes, { sheet: opts.sheet, fileName });
      return { dataset: r.dataset, warnings: r.warnings, sheets: r.sheets, sheet: r.sheet };
    }
    if (kind === 'sav') return importSavBytes(bytes, { fileName });
    return importDelimitedBytes(bytes, { delimiter: opts.delimiter, header: opts.header, fileName });
  } catch (e) {
    if (e instanceof ImportError) throw e;
    throw new ImportError('Dosya okunamadı; bozuk ya da desteklenmeyen bir biçimde olabilir.');
  }
}

export function parseSheets(bytes: Uint8Array): string[] {
  try { return listXlsxSheets(bytes); } catch (e) {
    if (e instanceof ImportError) throw e;
    throw new ImportError('Excel dosyası okunamadı.');
  }
}
