import type { Cell, Column, FlaggedCell, TableBlock, TableRow } from '../engine/types';

/** APA: 0.45 -> ".45" (r, β, p, η² gibi 1'i aşamayan istatistikler) */
export function noLead(s: string): string {
  return s.replace(/^(-?)0(\.|$)/, (m, sign, dot) => (dot ? `${sign}.` : m));
}

export function isNum(v: unknown): v is number {
  return typeof v === 'number' && Number.isFinite(v);
}

export function formatNumber(n: number, digits = 2, bounded = false): string {
  if (!Number.isFinite(n)) return '';
  const dg = Number.isFinite(digits) ? Math.min(10, Math.max(0, Math.trunc(digits))) : 2;
  let s = n.toFixed(dg);
  if (/^-0(\.0*)?$/.test(s)) s = s.slice(1); // -0.00 -> 0.00
  return bounded && Math.abs(n) < 1 ? noLead(s) : s;
}

/** p değeri: "< .001" ya da baştaki sıfırsız üç ondalık. */
export function formatP(p: number | null | undefined): string {
  if (p === null || p === undefined || !Number.isFinite(p)) return '';
  if (p < 0.001) return '< .001';
  return noLead(p.toFixed(3));
}

export function isFlagged(c: unknown): c is FlaggedCell {
  return typeof c === 'object' && c !== null && !Array.isArray(c) && 'v' in c;
}

export interface FormattedCell { text: string; sup?: string }

export function formatCell(raw: Cell | boolean | undefined, col: Column): FormattedCell {
  let v: Cell | boolean | undefined = raw;
  let sup: string | undefined;
  if (isFlagged(v)) { sup = v.flag || undefined; v = v.v; }
  if (v === null || v === undefined || v === '') return { text: '', sup };
  if (typeof v === 'boolean') return { text: v ? 'Evet' : 'Hayır', sup };
  if (col.type === 'ci') {
    if (Array.isArray(v)) {
      const d = col.digits ?? 2;
      const f = (x: number | null) => (isNum(x) ? formatNumber(x, d, col.bounded) : '');
      return { text: `[${f(v[0])}, ${f(v[1])}]`, sup };
    }
    return { text: String(v), sup };
  }
  if (col.type === 'text') return { text: Array.isArray(v) ? v.join(', ') : String(v), sup };
  if (Array.isArray(v)) return { text: v.join(', '), sup };
  // Önceden biçimlenmiş metin (ör. çapraz tablo gövdesi) olduğu gibi gösterilir.
  if (typeof v === 'string') return { text: v, sup };
  const n = v;
  switch (col.type) {
    case 'pvalue': return { text: formatP(n), sup };
    case 'integer': return { text: Number.isFinite(n) ? String(Math.round(n)) : '', sup };
    case 'percent': return { text: Number.isFinite(n) ? `${formatNumber(n, col.digits ?? 1)}%` : '', sup };
    default:
      // Serbestlik derecesi gibi sütunlarda tam sayı değerler SPSS gibi ondalıksız yazılır (98; Welch 97.982).
      if (Number.isInteger(n) && DF_LABEL.test(col.label.trim())) return { text: String(n), sup };
      return { text: formatNumber(n, col.digits ?? 2, col.bounded), sup };
  }
}

const DF_LABEL = /^(sd|df|sd ?[12]|df ?[12]|serbestlik derecesi)$/i;

/** Başlıkta italik yazılacak istatistik sembolleri (APA). */
const ITALIC = new Set(['M', 'SD', 'SS', 'SE', 'SH', 'Ort.', 't', 'F', 'p', 'r', 'R', 'R²', 'Düz. R²', 'N', 'n', 'B', 'd', 'g', 'U', 'W', 'H', 'Z', 'z', 'χ²', 'Q', 'α', 'V', 'rs', 'W']);
export function isItalicSymbol(label: string): boolean { return ITALIC.has(label.trim()); }

export type OutputStyle = 'spss' | 'apa';
export const OUTPUT_STYLES: readonly OutputStyle[] = ['spss', 'apa'];
export function asOutputStyle(v: unknown): OutputStyle { return v === 'apa' ? 'apa' : 'spss'; }

/** Uzun tablo: bu satır sayısını aşarsa ekranda ilk PREVIEW satır gösterilir (dışa aktarma her zaman tam). */
export const LONG_TABLE_ROWS = 30;
export const LONG_TABLE_PREVIEW = 20;
export function isLongTable(totalRows: number): boolean { return totalRows > LONG_TABLE_ROWS; }
export function visibleRowCount(totalRows: number, expanded: boolean): number {
  return isLongTable(totalRows) && !expanded ? Math.min(LONG_TABLE_PREVIEW, totalRows) : totalRows;
}

export interface ModelHeader { label: string; italic: boolean; align: 'left' | 'right'; /** elle düzenlendi (tableEdit.ts) */ edited?: boolean }
export interface ModelCell { text: string; sup?: string; bold: boolean; align: 'left' | 'right'; /** grup hücresi için satır birleştirme */ rowSpan?: number; skip?: boolean; indent: number; /** elle düzenlendi (özgün R değeri farklı) */ edited?: boolean }
export interface ModelRow { cells: ModelCell[]; /** _group değeri (birleşik grup hücresi yeniden kurulurken) */ group?: string }
export interface TableModel {
  number?: number;
  title: string;
  headerGroups?: { label: string; span: number }[];
  /** columnGroups2: headerGroups'un ÜSTÜNDEKİ başlık satırı */
  headerGroups2?: { label: string; span: number }[];
  headers: ModelHeader[];
  rows: ModelRow[];
  footnotes: string[];
  note?: string;
  hasGroupCol: boolean;
  /** Sol baştaki satır etiketi (stub) sütunu sayısı: gölgeli ve yatay kaydırmada yapışkan (0-2). */
  stubCols: number;
  /** Başlıkların ÖZGÜN sütun dizinleri / satırların özgün satır dizinleri (düzenleme koordinatları; yer değiştirmede boş). */
  colIds?: number[];
  rowIds?: number[];
  /** Başlık sırasına göre blok sütun anahtarı (grup sütunu için null). */
  colKeys?: (string | null)[];
  /** Ekrandaki üst başlıkların özgün dizinleri (düzey 1 = headerGroups, düzey 2 = headerGroups2). */
  groupIds?: { 1: number[]; 2: number[] };
  /** Başlık dışı: tablo yer değiştirdi mi? */
  pivoted?: boolean;
  /** Başlığı elle düzenlendi */
  titleEdited?: boolean;
}

/** _group değerini tekrar eden metin sütunlarını (ör. değişken adı hem grup hücresinde hem
 *  ilk sütunda) çıkarır; columnGroups açıklıklarını buna göre daraltır. */
export function dropRedundantGroupColumns(t: TableBlock): TableBlock {
  const grouped = t.rows.some((r) => r._group !== undefined && r._group !== '');
  if (!grouped) return t;
  const drop = new Set<number>();
  t.columns.forEach((c, i) => {
    if (c.type !== 'text') return;
    let seen = false;
    const redundant = t.rows.every((r) => {
      const v = r[c.key];
      if (v === null || v === undefined || v === '') return true;
      if (String(v) === String(r._group ?? '')) { seen = true; return true; }
      return false;
    });
    if (redundant && seen) drop.add(i);
  });
  if (!drop.size) return t;
  const columns = t.columns.filter((_, i) => !drop.has(i));
  const shrink = (groups: { label: string; span: number }[] | undefined) => {
    if (!groups?.length) return groups;
    const out: { label: string; span: number }[] = [];
    let start = 0;
    for (const g of groups) {
      const span = Math.max(1, Number.isFinite(g.span) ? Math.trunc(g.span) : 1);
      let kept = 0;
      for (let k = start; k < start + span && k < t.columns.length; k++) if (!drop.has(k)) kept++;
      if (kept > 0) out.push({ label: g.label, span: kept });
      start += span;
    }
    return out;
  };
  return { ...t, columns, columnGroups: shrink(t.columnGroups), columnGroups2: shrink(t.columnGroups2) };
}

/** Baştaki metin (sola dayalı) sütunlar stub sayılır; en çok 2, en az bir veri sütunu kalır. */
export function stubColumnCount(headers: ModelHeader[], hasGroup: boolean): number {
  let n = 0;
  while (n < Math.min(2, headers.length - 1) && headers[n].align === 'left') n++;
  return hasGroup ? Math.max(n, 1) : n;
}

/** p sütununda gösterilecek "< .001" olan bir hücre var mı (SPSS ".000" ipucu için). */
export function hasTinyP(t: TableBlock): boolean {
  return t.rows.some((r) => t.columns.some((c) => {
    const ty = r._type === 'pvalue' ? 'pvalue' : c.type;
    if (ty !== 'pvalue') return false;
    const raw = r[c.key] as Cell | undefined;
    const v = isFlagged(raw) ? raw.v : raw;
    return typeof v === 'number' && Number.isFinite(v) && v < 0.001;
  }));
}

/** Tablo bloğu -> APA tablo modeli (ekran, panoya kopyalama, Word, HTML aynı modeli kullanır). */
export function buildTableModel(t0: TableBlock, number?: number): TableModel {
  const t = dropRedundantGroupColumns(t0);
  const hasGroup = t.rows.some((r) => r._group !== undefined && r._group !== '');
  const headers: ModelHeader[] = t.columns.map((c, i) => ({
    label: c.label,
    italic: !!c.italic || isItalicSymbol(c.label),
    align: c.type === 'text' ? 'left' : 'right',
  }));
  if (hasGroup) headers.unshift({ label: '', italic: false, align: 'left' });

  const rows: ModelRow[] = t.rows.map((r: TableRow, ri) => {
    const indent = typeof r._indent === 'number' ? r._indent : 0;
    const bold = !!r._bold;
    const cells: ModelCell[] = t.columns.map((c, ci) => {
      const rowType = r._type === 'pvalue' || r._type === 'integer' || r._type === 'text' ? r._type : undefined;
      const col = rowType ? { ...c, type: rowType as Column['type'] } : c;
      const f = formatCell(r[c.key] as Cell | undefined, typeof r._digits === 'number' && col.type !== 'pvalue' ? { ...col, digits: r._digits } : col);
      return { text: f.text, sup: f.sup, bold, align: c.type === 'text' ? 'left' : 'right', indent: ci === 0 ? indent : 0 };
    });
    if (hasGroup) cells.unshift({ text: '', bold: false, align: 'left', indent: 0 });
    return { cells, group: r._group !== undefined && r._group !== '' ? String(r._group) : undefined };
  });
  if (hasGroup) {
    let i = 0;
    while (i < t.rows.length) {
      const g = t.rows[i]._group ?? '';
      let j = i + 1;
      while (j < t.rows.length && (t.rows[j]._group ?? '') === g) j++;
      rows[i].cells[0] = { ...rows[i].cells[0], text: g, rowSpan: j - i, bold: false };
      for (let k = i + 1; k < j; k++) rows[k].cells[0] = { ...rows[k].cells[0], skip: true };
      i = j;
    }
  }
  const model: TableModel = {
    number, title: t.title, headers, rows,
    footnotes: t.footnotes ?? [], note: t.note, hasGroupCol: hasGroup,
    stubCols: stubColumnCount(headers, hasGroup),
  };
  const clampGroups = (src: { label: string; span: number }[]) => {
    // span: en az 1, toplam sütun sayısını (başlık sayısını) aşmaz
    let left = headers.length - (hasGroup ? 1 : 0);
    const groups: { label: string; span: number }[] = [];
    for (const g of src) {
      if (left <= 0) break;
      const span = Math.min(left, Math.max(1, Number.isFinite(g.span) ? Math.trunc(g.span) : 1));
      groups.push({ label: String(g.label ?? ''), span }); left -= span;
    }
    if (left > 0) groups.push({ label: '', span: left });
    return hasGroup ? [{ label: '', span: 1 }, ...groups] : groups;
  };
  if (t.columnGroups?.length) model.headerGroups = clampGroups(t.columnGroups);
  if (t.columnGroups2?.length) model.headerGroups2 = clampGroups(t.columnGroups2);
  model.colKeys = [...(hasGroup ? [null] : []), ...t.columns.map((c) => c.key)];
  model.colIds = headers.map((_, i) => i);
  model.rowIds = t.rows.map((_, i) => i);
  return model;
}

/** Tek bir satır = [grup], hücre metinleri; CSV ve düz metin için. */
export function modelMatrix(m: TableModel): string[][] {
  const out: string[][] = [];
  for (const groups of [m.headerGroups2, m.headerGroups]) {
    if (!groups) continue;
    const row: string[] = [];
    for (const g of groups) { row.push(g.label); for (let i = 1; i < g.span; i++) row.push(''); }
    out.push(row);
  }
  out.push(m.headers.map((h) => h.label));
  for (const r of m.rows) out.push(r.cells.map((c) => (c.indent ? '  '.repeat(c.indent) : '') + c.text + (c.sup ?? '')));
  return out;
}

/** Tablo CSV'si: yalnızca TAM olarak düz sayı olan hücreler (ör. "-0.45", "1e-5") korunur; =, +, -, @, sekme, CR ile başlayan diğer her şeyin başına ' konur. */
const PLAIN_NUMBER = /^[-+]?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?$/;
export function csvSafe(s: string): string {
  return /^[=+\-@\t\r]/.test(s) && !PLAIN_NUMBER.test(s) ? `'${s}` : s;
}

export function csvEscape(s: string): string {
  return /[",;\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

export function modelToCsv(m: TableModel): string {
  // Excel (TR) için BOM'lu UTF-8 çağıran tarafta eklenir.
  return modelMatrix(m).map((r) => r.map((x) => csvEscape(csvSafe(x))).join(',')).join('\r\n');
}

export function modelToText(m: TableModel): string {
  const lines: string[] = [];
  if (m.number !== undefined) lines.push(`Tablo ${m.number}`);
  lines.push(m.title);
  for (const r of modelMatrix(m)) lines.push(r.join('\t'));
  for (const f of m.footnotes) lines.push(f);
  if (m.note) lines.push(m.note);
  return lines.join('\n');
}

/** "Not." ile başlayan APA notunun "Not." kısmı italik gösterilir. */
export function splitNote(note: string): { lead: string; rest: string } {
  const mm = /^(Not\.?)(\s*)([\s\S]*)$/.exec(note);
  if (mm) return { lead: 'Not.', rest: (mm[2] || ' ') + mm[3] };
  return { lead: '', rest: note };
}

/** Güvenli dosya adı (Türkçe karakterler korunur, yol ayırıcılar ve kontrol karakterleri atılır). */
export function safeFileName(name: string, fallback = 'dosya'): string {
  const cleaned = name
    .normalize('NFC')
    // eslint-disable-next-line no-control-regex
    .replace(/[\u0000-\u001f\u007f<>:"/\\|?*]/g, '_')
    .replace(/\s+/g, '_')
    .replace(/^[._]+/, '')
    .replace(/[. ]+$/, '')
    .slice(0, 80);
  return cleaned || fallback;
}

/** Word için sütun içerik genişliği tahmini (karakter): başlık ve en uzun hücre; birleşik (colspan) başlıklar dışarıda. */
export function columnChars(m: TableModel): number[] {
  const n = m.headers.length;
  const w = m.headers.map((h) => h.label.length);
  for (const r of m.rows) {
    let ci = 0;
    for (const c of r.cells) {
      if (c.skip) { ci++; continue; }
      const len = c.text.length + (c.sup?.length ?? 0) + c.indent * 2;
      if (ci < n) w[ci] = Math.max(w[ci], len);
      ci++;
    }
  }
  return w.map((x) => Math.max(2, Math.min(60, x)));
}

export interface WordTableLayout { fontPt: number; landscape: boolean; widthPt: number; colPt: number[] }
const PORTRAIT_PT = 451;  // A4, 1 inç kenar boşlukları
const LANDSCAPE_PT = 698;
/** Word tablo yerleşimi: yazı boyutu adaylarından sığan ilki; hiçbiri dikeyde sığmazsa yatay bölüm. */
export function wordTableLayout(m: TableModel, sizes: number[]): WordTableLayout {
  const chars = columnChars(m);
  const natural = (pt: number) => chars.map((c) => c * pt * 0.52 + 14);
  const sum = (a: number[]) => a.reduce((x, y) => x + y, 0);
  const smallest = sizes[sizes.length - 1];
  for (const landscape of [false, true]) {
    const avail = landscape ? LANDSCAPE_PT : PORTRAIT_PT;
    for (const pt of sizes) {
      const cols = natural(pt);
      if (sum(cols) <= avail) return { fontPt: pt, landscape, widthPt: sum(cols), colPt: cols };
    }
  }
  const avail = LANDSCAPE_PT;
  const cols = natural(smallest);
  const k = avail / sum(cols);
  return { fontPt: smallest, landscape: true, widthPt: avail, colPt: cols.map((c) => c * k) };
}
