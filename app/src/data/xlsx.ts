// XLSX okuyucu: fflate (zip) + kendi küçük XML tarayıcımız. Betik/formül çalıştırmaz, yalnızca değerleri okur.
import { Unzip, UnzipInflate, UnzipPassThrough } from 'fflate';
import type { Dataset } from '../engine/types.ts';
import { checkCells, ImportError, MAX_CELLS } from './limits.ts';
import { inferDataset } from './text.ts';

// O4: açılmış boyut sınırları (hedef cihaz 4 GB RAM). Sınırlar GERÇEK açılan bayt sayısına uygulanır (zip başlığındaki
// bildirilen boyuta güvenilmez) ve açma akışlı yapılır, sınır aşılınca hemen durur.
export const MAX_ENTRY = 50 * 1024 * 1024;
export const MAX_TOTAL = 100 * 1024 * 1024;
/** Açılmış/sıkıştırılmış oranı üst sınırı (zip bombası). Gerçek xlsx XML'i ~5-30x sıkışır. */
export const MAX_RATIO = 200;
const WANTED = /^xl\/(workbook\.xml|_rels\/workbook\.xml\.rels|sharedStrings\.xml|styles\.xml|worksheets\/[^/]+\.xml)$/;

const dec = new TextDecoder('utf-8');

function unescapeXml(s: string): string {
  if (s.indexOf('&') < 0) return s;
  return s.replace(/&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos);/g, (_, e: string) => {
    switch (e) {
      case 'amp': return '&';
      case 'lt': return '<';
      case 'gt': return '>';
      case 'quot': return '"';
      case 'apos': return "'";
    }
    const cp = e[1] === 'x' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10);
    return cp > 0 && cp <= 0x10ffff && !(cp >= 0xd800 && cp <= 0xdfff) ? String.fromCodePoint(cp) : '';
  });
}

function attr(tag: string, name: string): string | null {
  const re = new RegExp(`\\b${name}\\s*=\\s*("([^"]*)"|'([^']*)')`);
  const m = re.exec(tag);
  return m ? unescapeXml(m[2] ?? m[3] ?? '') : null;
}

/** Bir elemanın (ör. "c") tüm örneklerini döndürür: [açılışEtiketi, içerik]. Doğrusal zamanlı. */
function* elements(xml: string, name: string): Generator<[string, string]> {
  const open = '<' + name;
  let i = 0;
  while (true) {
    const s = xml.indexOf(open, i);
    if (s < 0) return;
    const after = xml.charCodeAt(s + open.length);
    // etiket adı tam eşleşmeli: <c ... veya <c> veya <c/>
    if (!(after === 32 || after === 62 || after === 47 || after === 9 || after === 10 || after === 13)) { i = s + open.length; continue; }
    const e = xml.indexOf('>', s);
    if (e < 0) return;
    const tag = xml.slice(s, e + 1);
    if (xml.charCodeAt(e - 1) === 47) { yield [tag, '']; i = e + 1; continue; }
    const close = xml.indexOf('</' + name + '>', e);
    if (close < 0) return;
    yield [tag, xml.slice(e + 1, close)];
    i = close + name.length + 3;
  }
}

/** `<name ...>...</name>` aralıklarını doğrusal zamanda siler (Y4: regex `[\s\S]*?` karesel olurdu). Kapanışsız açılışta durur. */
function stripElement(xml: string, name: string): string {
  const open = '<' + name;
  const close = '</' + name + '>';
  let from = xml.indexOf(open);
  if (from < 0) return xml;
  const parts: string[] = [];
  let i = 0;
  while (from >= 0) {
    const after = xml.charCodeAt(from + open.length);
    if (!(after === 32 || after === 62 || after === 47 || after === 9 || after === 10 || after === 13)) { from = xml.indexOf(open, from + open.length); continue; }
    const tagEnd = xml.indexOf('>', from);
    if (tagEnd < 0) break;
    let end: number;
    if (xml.charCodeAt(tagEnd - 1) === 47) end = tagEnd + 1; // <rPh/>
    else {
      const c = xml.indexOf(close, tagEnd);
      if (c < 0) break; // kapanış yok: sonrası da yok, tarama biter
      end = c + close.length;
    }
    parts.push(xml.slice(i, from));
    i = end;
    from = xml.indexOf(open, i);
  }
  parts.push(xml.slice(i));
  return parts.join('');
}

function textOf(xml: string): string {
  let out = '';
  for (const [, inner] of elements(xml, 't')) out += unescapeXml(inner);
  return out;
}

function colIndex(ref: string): { c: number; r: number } | null {
  const m = /^([A-Za-z]{1,3})(\d{1,7})$/.exec(ref);
  if (!m) return null;
  let c = 0;
  for (const ch of m[1].toUpperCase()) c = c * 26 + (ch.charCodeAt(0) - 64);
  return { c: c - 1, r: Number(m[2]) - 1 };
}

const BUILTIN_DATE_FMT = new Set([14, 15, 16, 17, 18, 19, 20, 21, 22, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 45, 46, 47, 50, 51, 52, 53, 54, 55, 56, 57, 58]);

function isDateFormatCode(code: string): boolean {
  if (code.length > 255) return false; // Excel sınırı; aşırı uzun kodlarda regex karesel olmasın
  const c = code.replace(/"[^"]*"/g, '').replace(/\[[^\]]*\]/g, '').replace(/\\./g, '');
  return /[ymdhs]/i.test(c) && !/^(general|0|#)/i.test(c.trim());
}

function excelSerialToIso(serial: number): string | null {
  if (!Number.isFinite(serial) || serial < 0 || serial > 2958465) return null;
  const ms = Math.round((serial - 25569) * 86400000);
  const d = new Date(ms);
  if (isNaN(d.getTime())) return null;
  const iso = d.toISOString();
  return Number.isInteger(serial) ? iso.slice(0, 10) : iso.slice(0, 19).replace('T', ' ');
}

export interface XlsxSheetInfo { name: string; path: string }

interface Book { files: Record<string, Uint8Array>; sheets: XlsxSheetInfo[] }

/** Zip'i akışlı açar; yalnızca gereken parçaları tutar, gerçek bayt sayısını sınırlar. */
function unzipLimited(bytes: Uint8Array): Record<string, Uint8Array> {
  const out: Record<string, Uint8Array> = {};
  let total = 0;
  const ratioCap = MAX_RATIO * Math.max(bytes.length, 1024) + 1024 * 1024;
  const uz = new Unzip();
  uz.register(UnzipInflate);
  uz.register(UnzipPassThrough);
  uz.onfile = (file) => {
    if (!WANTED.test(file.name)) return;
    const chunks: Uint8Array[] = [];
    let entry = 0;
    file.ondata = (err, data, final) => {
      if (err) throw err;
      entry += data.length;
      total += data.length;
      if (entry > MAX_ENTRY) { file.terminate(); throw new ImportError('XLSX içindeki bir parça aşırı büyük; dosya reddedildi.'); }
      if (total > MAX_TOTAL) { file.terminate(); throw new ImportError('XLSX açılmış boyutu çok büyük; dosya reddedildi.'); }
      if (total > ratioCap) { file.terminate(); throw new ImportError('XLSX sıkıştırma oranı olağandışı yüksek (zip bombası olabilir); dosya reddedildi.'); }
      chunks.push(data);
      if (final) {
        const buf = new Uint8Array(entry);
        let o = 0;
        for (const c of chunks) { buf.set(c, o); o += c.length; }
        out[file.name] = buf;
      }
    };
    file.start();
  };
  uz.push(bytes, true);
  return out;
}

function openBook(bytes: Uint8Array): Book {
  let files: Record<string, Uint8Array>;
  try {
    files = unzipLimited(bytes);
  } catch (e) {
    if (e instanceof ImportError) throw e;
    throw new ImportError('Geçerli bir Excel (.xlsx) dosyası değil ya da dosya bozuk. (Eski .xls biçimi desteklenmez; Excel\'de .xlsx olarak kaydedin.)');
  }
  const wb = files['xl/workbook.xml'];
  if (!wb) throw new ImportError('Excel dosyasında çalışma kitabı bilgisi bulunamadı.');
  const rels: Record<string, string> = {};
  const relsXml = files['xl/_rels/workbook.xml.rels'];
  if (relsXml) {
    for (const [tag] of elements(dec.decode(relsXml), 'Relationship')) {
      const id = attr(tag, 'Id');
      const target = attr(tag, 'Target');
      if (id && target) rels[id] = target.startsWith('/') ? target.slice(1) : 'xl/' + target.replace(/^\.\//, '');
    }
  }
  const sheets: XlsxSheetInfo[] = [];
  const wbXml = dec.decode(wb);
  let k = 0;
  for (const [tag] of elements(wbXml, 'sheet')) {
    k++;
    const name = attr(tag, 'name') ?? `Sayfa${k}`;
    const rid = attr(tag, 'r:id') ?? attr(tag, 'id');
    const path = (rid && rels[rid]) || `xl/worksheets/sheet${k}.xml`;
    sheets.push({ name, path });
  }
  if (!sheets.length) throw new ImportError('Excel dosyasında sayfa bulunamadı.');
  return { files, sheets };
}

export function listXlsxSheets(bytes: Uint8Array): string[] {
  return openBook(bytes).sheets.map((s) => s.name);
}

function readSharedStrings(files: Record<string, Uint8Array>): string[] {
  const f = files['xl/sharedStrings.xml'];
  if (!f) return [];
  const xml = stripElement(dec.decode(f), 'rPh');
  const out: string[] = [];
  for (const [, inner] of elements(xml, 'si')) {
    out.push(textOf(inner));
    if (out.length > MAX_CELLS * 2) throw new ImportError('Paylaşılan metin tablosu çok büyük.');
  }
  return out;
}

function readDateStyles(files: Record<string, Uint8Array>): Set<number> {
  const f = files['xl/styles.xml'];
  const dateXf = new Set<number>();
  if (!f) return dateXf;
  const xml = dec.decode(f);
  const custom = new Map<number, string>();
  for (const [tag] of elements(xml, 'numFmt')) {
    const id = Number(attr(tag, 'numFmtId'));
    const code = attr(tag, 'formatCode');
    if (Number.isFinite(id) && code !== null) custom.set(id, code);
  }
  const xs = xml.indexOf('<cellXfs');
  const xe = xs < 0 ? -1 : xml.indexOf('</cellXfs>', xs);
  if (xs >= 0 && xe >= 0) {
    let idx = 0;
    for (const [tag] of elements(xml.slice(xs, xe), 'xf')) {
      const id = Number(attr(tag, 'numFmtId') ?? 0);
      if (BUILTIN_DATE_FMT.has(id) || (custom.has(id) && isDateFormatCode(custom.get(id)!))) dateXf.add(idx);
      idx++;
    }
  }
  return dateXf;
}

export interface XlsxResult { dataset: Dataset; warnings: string[]; sheets: string[]; sheet: string }

export function importXlsxBytes(bytes: Uint8Array, opts: { sheet?: string | number; fileName?: string } = {}): XlsxResult {
  const book = openBook(bytes);
  let info: XlsxSheetInfo | undefined;
  if (typeof opts.sheet === 'number') info = book.sheets[opts.sheet];
  else if (typeof opts.sheet === 'string') info = book.sheets.find((s) => s.name === opts.sheet);
  info ??= book.sheets[0];
  const warnings: string[] = [];
  const sheetFile = book.files[info.path];
  if (!sheetFile) throw new ImportError(`"${info.name}" sayfası okunamadı (sayfa dosyası eksik). Grafik sayfaları desteklenmez.`);
  const shared = readSharedStrings(book.files);
  const dateXf = readDateStyles(book.files);
  const xml = dec.decode(sheetFile);

  const grid = new Map<number, Map<number, string>>();
  let maxC = -1;
  let cells = 0;
  let curRow = -1;
  let nextCol = 0;
  const rowRe = xml; // satır sırası ilerlemesi için hücre ref'lerine güveniriz
  for (const [ctag, inner] of elements(rowRe, 'c')) {
    const ref = attr(ctag, 'r');
    let pos = ref ? colIndex(ref) : null;
    if (!pos) { pos = { c: nextCol, r: Math.max(curRow, 0) }; }
    if (pos.c > 16383 || pos.r > 1048575) continue;
    curRow = pos.r;
    nextCol = pos.c + 1;
    const t = attr(ctag, 't');
    let val: string | null = null;
    const vs = inner.indexOf('<v>');
    const ve = vs < 0 ? -1 : inner.indexOf('</v>', vs + 3);
    const v = ve >= 0 ? unescapeXml(inner.slice(vs + 3, ve)) : null;
    if (t === 's') {
      const i = v === null ? -1 : Number(v);
      val = Number.isInteger(i) && i >= 0 && i < shared.length ? shared[i] : null;
    } else if (t === 'inlineStr') val = textOf(inner);
    else if (t === 'str') val = v;
    else if (t === 'b') val = v === '1' ? '1' : v === '0' ? '0' : null;
    else if (t === 'e') val = null;
    else if (v !== null && v.trim() !== '') {
      const x = Number(v);
      if (Number.isFinite(x)) {
        const s = Number(attr(ctag, 's') ?? -1);
        val = dateXf.has(s) ? excelSerialToIso(x) ?? String(x) : String(x);
      }
    }
    if (val === null || val === '') continue;
    cells++;
    if (cells > MAX_CELLS * 2) throw new ImportError(`Sayfa çok büyük. En fazla ${MAX_CELLS.toLocaleString('tr-TR')} hücre desteklenir.`);
    let row = grid.get(pos.r);
    if (!row) { row = new Map(); grid.set(pos.r, row); }
    row.set(pos.c, val);
    if (pos.c > maxC) maxC = pos.c;
  }
  if (grid.size === 0) throw new ImportError(`"${info.name}" sayfası boş.`);
  const rowIdx = [...grid.keys()].sort((a, b) => a - b);
  const headerRow = grid.get(rowIdx[0])!;
  const width = maxC + 1;
  const dataRows = rowIdx.slice(1);
  checkCells(dataRows.length, width);
  const headers = Array.from({ length: width }, (_, c) => headerRow.get(c) ?? '');
  const cols: string[][] = Array.from({ length: width }, () => new Array<string>(dataRows.length).fill(''));
  dataRows.forEach((r, i) => {
    for (const [c, v] of grid.get(r)!) cols[c][i] = v;
  });
  // tamamen boş sütunları at
  const keep = cols.map((c, j) => headers[j] !== '' || c.some((x) => x !== ''));
  const dataset = inferDataset({
    headers: headers.filter((_, j) => keep[j]),
    cols: cols.filter((_, j) => keep[j]),
    name: (opts.fileName ?? info.name).replace(/\.[^.]+$/, ''),
    sourceFile: opts.fileName,
  });
  if (book.sheets.length > 1) warnings.push(`"${info.name}" sayfası okundu (çalışma kitabında ${book.sheets.length} sayfa var).`);
  return { dataset, warnings, sheets: book.sheets.map((s) => s.name), sheet: info.name };
}
