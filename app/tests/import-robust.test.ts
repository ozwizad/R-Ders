import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { strToU8, zipSync } from 'fflate';
import { importXlsxBytes } from '../src/data/xlsx.ts';
import { importSavBytes } from '../src/data/sav.ts';
import { ImportError } from '../src/data/limits.ts';

const fx = (n: string) => new Uint8Array(readFileSync(new URL(`./fixtures/${n}`, import.meta.url)));

function rng(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Çökmemeli: ya geçerli sonuç ya ImportError. */
function mustBeClean(fn: () => unknown) {
  try {
    fn();
  } catch (e) {
    if (!(e instanceof ImportError)) {
      const raw = e instanceof Error ? `${e.name}: ${e.message}` : String(e);
      throw new Error('Temiz olmayan hata: ' + raw);
    }
  }
}

/** Sıfır baytlık, PK başlıklı ama içi rastgele bozuk bir dosya. */
function corruptPk(seed: number, length: number): Uint8Array {
  const r = rng(seed);
  const b = new Uint8Array(length);
  for (let k = 0; k < b.length; k++) b[k] = Math.floor(r() * 256);
  b[0] = 0x50;
  b[1] = 0x4b;
  b[2] = 0x03;
  b[3] = 0x04;
  return b;
}

/** Yalnızca boş bir sayfa içeren asgari bir .xlsx üretir (zip fflate ile). */
function emptySheetXlsx(): Uint8Array {
  const enc = (s: string) => strToU8(s);
  return zipSync({
    '[Content_Types].xml': enc(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">' +
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' +
        '<Default Extension="xml" ContentType="application/xml"/>' +
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>' +
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>' +
        '</Types>',
    ),
    'xl/workbook.xml': enc(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" ' +
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">' +
        '<sheets><sheet name="Boş" sheetId="1" r:id="rId1"/></sheets></workbook>',
    ),
    'xl/_rels/workbook.xml.rels': enc(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' +
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>' +
        '</Relationships>',
    ),
    'xl/worksheets/sheet1.xml': enc(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' +
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>',
    ),
  });
}

describe('XLSX: dayanıklılık', () => {
  it('yarısı kesilmiş geçerli .xlsx temiz hata verir', () => {
    const src = fx('basic.xlsx');
    mustBeClean(() => importXlsxBytes(src.slice(0, Math.floor(src.length / 2))));
  });

  it('her önekte temiz davranır (kesilmiş zip)', () => {
    const src = fx('basic.xlsx');
    const step = Math.max(1, Math.floor(src.length / 40));
    for (let n = 0; n < src.length; n += step) mustBeClean(() => importXlsxBytes(src.slice(0, n)));
  });

  it('PK başlıklı rastgele baytlar temiz hata verir', () => {
    for (let i = 0; i < 40; i++) {
      const b = corruptPk(i + 1, 200 + ((i * 37) % 400));
      mustBeClean(() => importXlsxBytes(b));
    }
  });

  it('boş sayfa içeren çalışma kitabı çökmez', () => {
    const bytes = emptySheetXlsx();
    mustBeClean(() => importXlsxBytes(bytes));
    // Beklenen: temiz Türkçe hata (boş sayfa), TypeError/RangeError değil.
    expect(() => importXlsxBytes(bytes)).toThrow(ImportError);
  });
});

describe('SAV: dayanıklılık', () => {
  // Header alanları: 68 caseSize, 72 compression, 76 weightIndex, 80 ncases (bkz. fuzz.test.ts).
  const setI32 = (b: Uint8Array, off: number, v: number) =>
    new DataView(b.buffer, b.byteOffset, b.byteLength).setInt32(off, v, true);

  it('ağırlık yuvası 0 (yok) temiz davranır', () => {
    const b = fx('basic_none.sav').slice();
    setI32(b, 76, 0);
    mustBeClean(() => importSavBytes(b));
    const r = importSavBytes(b);
    expect(r.dataset.weightVar).toBeUndefined();
  });

  it('ağırlık yuvası değişken sayısından büyük temiz davranır', () => {
    const src = fx('basic_none.sav');
    const probe = importSavBytes(src).dataset;
    const tooBig = probe.variables.length + 100;
    const b = src.slice();
    setI32(b, 76, tooBig);
    mustBeClean(() => importSavBytes(b));
    const r = importSavBytes(b);
    expect(r.dataset.weightVar).toBeUndefined();
  });

  it('ağırlık yuvası uç değerleri (INT32 max) temiz davranır', () => {
    const src = fx('basic_none.sav');
    for (const w of [0x7fffffff, -1]) {
      const b = src.slice();
      setI32(b, 76, w);
      mustBeClean(() => importSavBytes(b));
    }
  });

  it('kesilmiş .sav her önekte temiz hata verir', () => {
    const src = fx('basic_none.sav');
    const step = Math.max(1, Math.floor(src.length / 40));
    for (let n = 0; n < src.length; n += step) mustBeClean(() => importSavBytes(src.slice(0, n)));
  });

  it('yarısı kesilmiş .sav temiz hata verir', () => {
    const src = fx('py_basic.sav');
    mustBeClean(() => importSavBytes(src.slice(0, Math.floor(src.length / 2))));
  });
});
