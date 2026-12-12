import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { importDelimitedBytes, parseDelimited, sniffDelimiter } from '../src/data/text.ts';
import { importXlsxBytes } from '../src/data/xlsx.ts';
import { importSavBytes } from '../src/data/sav.ts';
import { encodeSav } from '../src/data/savWriter.ts';
import { datasetToCsv } from '../src/data/exporters.ts';
import { ImportError } from '../src/data/limits.ts';
import { importFile } from '../src/data/api.ts';

const fx = (n: string) => new Uint8Array(readFileSync(new URL(`./fixtures/${n}`, import.meta.url)));
const enc = (s: string) => new TextEncoder().encode(s);

describe('CSV', () => {
  it('Türkçe Excel: BOM, ; ayracı, ondalık virgül, binlik nokta, tırnaklı ;', () => {
    const { dataset: d } = importDelimitedBytes(fx('tr_semicolon.csv'), { fileName: 'a.csv' });
    expect(d.variables.map((v) => v.name)).toEqual(['ad', 'not_1', 'boy']);
    expect(d.variables.map((v) => v.type)).toEqual(['string', 'numeric', 'numeric']);
    expect(d.rows[0]).toEqual(['Ayşe', 85.5, 1234.5]);
    expect(d.rows[1][0]).toBe('Ç;ağrı');
    expect(d.rows[2][1]).toBeNull();
  });
  it('UTF-8 geçersizse Windows-1254', () => {
    const r = importDelimitedBytes(fx('latin5.csv'));
    expect(r.dataset.rows[0][0]).toBe('İşçi');
    expect(r.warnings.join(' ')).toMatch(/1254/);
  });
  it('ayraç tahmini ve tırnak/satır sonu', () => {
    expect(sniffDelimiter('a\tb\tc\n1\t2\t3\n')).toBe('\t');
    expect(sniffDelimiter('a,b\n1,2\n')).toBe(',');
    expect(sniffDelimiter('a;b;c\n1,5;2,5;3\n')).toBe(';');
    const { rows } = parseDelimited('a,"b\nc","d""e"\r\n1,2,3\r\n', ',');
    expect(rows).toEqual([['a', 'b\nc', 'd"e'], ['1', '2', '3']]);
  });
  it('ölçek tahmini: ≤8 tam sayı -> nominal, aksi scale; baştaki sıfır -> metin', () => {
    const csv = 'g,p,z\n' + Array.from({ length: 20 }, (_, i) => `${(i % 3) + 1},${i * 1.5},0${i + 100}`).join('\n');
    const d = importDelimitedBytes(enc(csv)).dataset;
    expect(d.variables[0].measure).toBe('nominal');
    expect(d.variables[1].measure).toBe('scale');
    expect(d.variables[2].type).toBe('string');
  });
  it('boş dosya ve hücre sınırı Türkçe hata verir', () => {
    expect(() => importDelimitedBytes(enc(''))).toThrow(ImportError);
    const big = 'a,b\n' + '1,2\n'.repeat(1_100_000);
    expect(() => importDelimitedBytes(enc(big))).toThrow(/hücre/);
  });
  it('geçersiz/yinelenen başlıklardan SPSS adı üretir', () => {
    const d = importDelimitedBytes(enc('Ad Soyad,Ad Soyad,1x,\n1,2,3,4\n')).dataset;
    const names = d.variables.map((v) => v.name);
    expect(new Set(names.map((n) => n.toLowerCase())).size).toBe(4);
    expect(names[0]).toBe('Ad_Soyad');
    expect(names[2]).toBe('v1x');
  });
  it('CSV dışa aktarma: ; ve ondalık virgül, tırnak', () => {
    const d = importDelimitedBytes(fx('tr_semicolon.csv')).dataset;
    const out = datasetToCsv(d, { semicolon: true });
    expect(out).toContain('"Ç;ağrı";70;1000,25');
  });
});

describe('XLSX', () => {
  it('ilk sayfa, tarih, boş hücre, XML kaçışları, sayfa listesi', () => {
    const r = importXlsxBytes(fx('basic.xlsx'), { fileName: 'basic.xlsx' });
    expect(r.sheets).toEqual(['Veri', 'İkinci']);
    const d = r.dataset;
    expect(d.variables.map((v) => v.name)).toEqual(['Ad_Soyad', 'Yaş', 'Not_1', 'Tarih', 'Cinsiyet']);
    expect(d.rows[1][0]).toBe('Öztürk <&>');
    expect(d.rows[1][2]).toBeNull();
    expect(d.rows[0][3]).toBe('2024-03-01');
    expect(d.rows[0][2]).toBe(85.5);
  });
  it('sayfa seçimi', () => {
    const r = importXlsxBytes(fx('basic.xlsx'), { sheet: 'İkinci' });
    expect(r.dataset.rows).toEqual([[1, 2], [3, 4]]);
  });
  it('xlsx olmayan baytlar temiz hata verir', () => {
    expect(() => importXlsxBytes(enc('bu bir zip değil'))).toThrow(ImportError);
  });
});

describe('SAV okuyucu', () => {
  it('haven: bayt kodu sıkıştırma = sıkıştırmasız', () => {
    const a = importSavBytes(fx('basic_byte.sav')).dataset;
    const b = importSavBytes(fx('basic_none.sav')).dataset;
    expect(a.rows).toEqual(b.rows);
    expect(a.rows.length).toBe(40);
  });
  it('etiketler, eksik değerler, uzun metin, uzun ad, Türkçe karakter, tarih', () => {
    const d = importSavBytes(fx('basic_byte.sav')).dataset;
    const byName = Object.fromEntries(d.variables.map((v) => [v.name, v]));
    expect(byName.cinsiyet.label).toBe('Cinsiyet');
    expect(byName.cinsiyet.valueLabels.map((l) => l.label)).toEqual(['Erkek', 'Kadın']);
    expect(byName.memnuniyet.missing).toEqual([99]);
    expect(byName.uzun_degisken_adi_ornek).toBeTruthy();
    expect(byName['kısa_ad'].type).toBe('string');
    expect(byName.cok_uzun.width).toBe(340);
    expect(String(d.rows[0][d.variables.indexOf(byName.cok_uzun)]).length).toBe(301);
    expect(d.rows[0][d.variables.indexOf(byName.tarih)]).toBe('2024-01-15');
    expect(d.rows[2][d.variables.indexOf(byName.notu)]).toBeNull();
  });
  it('pyreadstat: ölçek düzeyi, eksik aralık, değer etiketi, görüntü genişliği', () => {
    const d = importSavBytes(fx('py_basic.sav')).dataset;
    const v = Object.fromEntries(d.variables.map((x) => [x.name, x]));
    expect(v.grup.measure).toBe('nominal');
    expect(v.kod.measure).toBe('ordinal');
    expect([...v.kod.missing].sort((a, b) => Number(a) - Number(b))).toEqual([-9, -8]);
    expect(v.puan.missing).toEqual([999]);
    expect(v.puan.width).toBe(12);
    expect(v.grup.valueLabels.length).toBe(3);
    expect(d.rows.length).toBe(30);
  });
  it('zsav açık Türkçe hata ile reddedilir', () => {
    expect(() => importSavBytes(fx('basic_zsav.zsav'))).toThrow(/zsav/i);
  });
  it('yazıcı: gidiş-dönüş (little ve big endian) ve haven ile uyum', () => {
    const src = importSavBytes(fx('py_basic.sav')).dataset;
    for (const le of [true, false]) {
      const { bytes } = encodeSav(src, { littleEndian: le });
      const back = importSavBytes(bytes).dataset;
      expect(back.rows).toEqual(src.rows);
      expect(back.variables.map((v) => [v.name, v.type, v.measure, v.label, v.missing, v.valueLabels.length])).toEqual(
        src.variables.map((v) => [v.name, v.type, v.measure, v.label, v.missing, v.valueLabels.length]),
      );
    }
  });
  it('yazıcı: uzun metin etiketi (>8 bayt) ve Türkçe', () => {
    const ds = {
      name: 't', variables: [{ name: 'sehir', type: 'string' as const, label: 'Şehir', valueLabels: [{ value: 'Şanlıurfa', label: 'Güneydoğu' }], missing: [], measure: 'nominal' as const, decimals: 0, width: 9, role: 'input' as const }],
      rows: [['Şanlıurfa'], ['Ankara'], [null]],
    };
    const back = importSavBytes(encodeSav(ds).bytes).dataset;
    expect(back.rows).toEqual([['Şanlıurfa'], ['Ankara'], [null]]);
    expect(back.variables[0].valueLabels).toEqual([{ value: 'Şanlıurfa', label: 'Güneydoğu' }]);
  });
});

describe('importFile (api)', () => {
  it('uzantıya göre yönlendirir; .xls/.zsav/.rders reddedilir', async () => {
    const f = new File([fx('basic_none.sav') as BlobPart], 'a.sav');
    expect((await importFile(f)).dataset.rows.length).toBe(40);
    await expect(importFile(new File([new Uint8Array(10)], 'a.xls'))).rejects.toThrow(/xls/);
    await expect(importFile(new File([new Uint8Array(10)], 'a.zsav'))).rejects.toThrow(/zsav/);
    await expect(importFile(new File([new Uint8Array(10)], 'a.rders'))).rejects.toThrow(/proje/i);
  });
  it('yazıcı/okuyucu: ağırlık değişkeni gidiş-dönüşte korunur (ikinci sütun, metin sütunu arada)', () => {
    const mk = (n: string, t: 'numeric' | 'string') => ({ name: n, type: t, measure: t === 'string' ? 'nominal' as const : 'scale' as const, label: '', valueLabels: [], missing: [], decimals: 2, width: 8, align: 'right' as const, role: 'input' as const, columns: 8 });
    const ds = { name: 'w', variables: [mk('ad', 'string'), mk('x', 'numeric'), mk('agirlik', 'numeric')] as never, rows: [['a', 1, 2], ['b', 3, 1]], weightVar: 'agirlik' };
    const back = importSavBytes(encodeSav(ds).bytes);
    expect(back.dataset.weightVar).toBe('agirlik');
    expect(back.warnings.join(' ')).toMatch(/ağırlık/);
    const none = importSavBytes(encodeSav({ ...ds, weightVar: undefined }).bytes);
    expect(none.dataset.weightVar).toBeUndefined();
  });
});
