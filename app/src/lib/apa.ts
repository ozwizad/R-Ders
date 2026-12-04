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

export interface ModelHeader { label: string; italic: boolean; align: 'left' | 'right' }
export interface ModelCell { text: string; sup?: string; bold: boolean; align: 'left' | 'right'; /** grup hücresi için satır birleştirme */ rowSpan?: number; skip?: boolean; indent: number }
export interface ModelRow { cells: ModelCell[] }
export interface TableModel {
  number?: number;
  title: string;
  headerGroups?: { label: string; span: number }[];
  headers: ModelHeader[];
  rows: ModelRow[];
  footnotes: string[];
  note?: string;
  hasGroupCol: boolean;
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
  let columnGroups = t.columnGroups;
  if (columnGroups?.length) {
    const out: { label: string; span: number }[] = [];
    let start = 0;
    for (const g of columnGroups) {
      const span = Math.max(1, Number.isFinite(g.span) ? Math.trunc(g.span) : 1);
      let kept = 0;
      for (let k = start; k < start + span && k < t.columns.length; k++) if (!drop.has(k)) kept++;
      if (kept > 0) out.push({ label: g.label, span: kept });
      start += span;
    }
    columnGroups = out;
  }
  return { ...t, columns, columnGroups };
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
    return { cells };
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
  };
  if (t.columnGroups?.length) {
    // span: en az 1, toplam sütun sayısını (başlık sayısını) aşmaz
    let left = headers.length - (hasGroup ? 1 : 0);
    const groups: { label: string; span: number }[] = [];
    for (const g of t.columnGroups) {
      if (left <= 0) break;
      const span = Math.min(left, Math.max(1, Number.isFinite(g.span) ? Math.trunc(g.span) : 1));
      groups.push({ label: String(g.label ?? ''), span }); left -= span;
    }
    if (left > 0) groups.push({ label: '', span: left });
    model.headerGroups = hasGroup ? [{ label: '', span: 1 }, ...groups] : groups;
  }
  return model;
}

/** Tek bir satır = [grup], hücre metinleri; CSV ve düz metin için. */
export function modelMatrix(m: TableModel): string[][] {
  const out: string[][] = [];
  if (m.headerGroups) {
    const row: string[] = [];
    for (const g of m.headerGroups) { row.push(g.label); for (let i = 1; i < g.span; i++) row.push(''); }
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
