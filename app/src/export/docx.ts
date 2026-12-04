import { AlignmentType, BorderStyle, Document, HeadingLevel, ImageRun, Packer, Paragraph, Table, TableCell, TableRow, TextRun, WidthType, type FileChild } from 'docx';
import type { OutputItem, PlotBlock } from '../engine/types';
import { buildTableModel, splitNote, type TableModel } from '../lib/apa';
import { downloadBlob } from '../lib/download';
import { safeFileName } from '../lib/apa';

const FONT = 'Times New Roman';
const SZ = 24; // 12 pt
const NONE = { style: BorderStyle.NONE, size: 0, color: 'FFFFFF' } as const;
const LINE = { style: BorderStyle.SINGLE, size: 6, color: '000000' } as const;
const NOB = { top: NONE, bottom: NONE, left: NONE, right: NONE } as const;

const run = (text: string, o: { bold?: boolean; italics?: boolean; sup?: boolean; size?: number } = {}) =>
  new TextRun({ text, font: FONT, size: o.size ?? SZ, bold: o.bold, italics: o.italics, superScript: o.sup });
const para = (children: TextRun[], o: { align?: (typeof AlignmentType)[keyof typeof AlignmentType]; after?: number; before?: number; keepNext?: boolean } = {}) =>
  new Paragraph({ children, alignment: o.align, spacing: { after: o.after ?? 120, before: o.before ?? 0, line: 360 }, keepNext: o.keepNext });

export type PlotPng = (block: PlotBlock, number: number) => Promise<{ data: Uint8Array; width: number; height: number } | null>;

export function tableToDocx(m: TableModel): FileChild[] {
  const out: FileChild[] = [];
  if (m.number !== undefined) out.push(para([run(`Tablo ${m.number}`, { bold: true })], { after: 0, keepNext: true }));
  out.push(para([run(m.title, { italics: true })], { keepNext: true, after: 80 }));
  const cols = m.headers.length;
  const w = Math.floor(100 / cols);
  const cell = (text: string, o: { align?: 'left' | 'right' | 'center'; italics?: boolean; bold?: boolean; sup?: string; span?: number; bottom?: boolean; indent?: number; rowSpan?: number }) =>
    new TableCell({
      columnSpan: o.span, rowSpan: o.rowSpan, width: { size: w * (o.span ?? 1), type: WidthType.PERCENTAGE },
      borders: { ...NOB, bottom: o.bottom ? LINE : NONE },
      children: [new Paragraph({
        alignment: o.align === 'right' ? AlignmentType.RIGHT : o.align === 'center' ? AlignmentType.CENTER : AlignmentType.LEFT,
        spacing: { after: 20, before: 20 }, indent: o.indent ? { left: o.indent * 240 } : undefined,
        children: [run(text, { italics: o.italics, bold: o.bold }), ...(o.sup ? [run(o.sup, { sup: true })] : [])],
      })],
    });
  const rows: TableRow[] = [];
  if (m.headerGroups) rows.push(new TableRow({ tableHeader: true, children: m.headerGroups.map((g) => cell(g.label, { align: 'center', span: g.span, bottom: !!g.label })) }));
  rows.push(new TableRow({ tableHeader: true, children: m.headers.map((h) => cell(h.label, { align: h.align, italics: h.italic, bottom: true })) }));
  for (const r of m.rows) {
    rows.push(new TableRow({ cantSplit: true, children: r.cells.filter((c) => !c.skip).map((c) => cell(c.text, { align: c.align, bold: c.bold, sup: c.sup, indent: c.indent, rowSpan: c.rowSpan })) }));
  }
  out.push(new Table({ rows, width: { size: 100, type: WidthType.PERCENTAGE }, borders: { top: LINE, bottom: LINE, left: NONE, right: NONE, insideHorizontal: NONE, insideVertical: NONE } }));
  for (const f of m.footnotes) out.push(para([run(f, { size: 20 })], { after: 0, before: 40 }));
  if (m.note) { const { lead, rest } = splitNote(m.note); out.push(para([...(lead ? [run(lead, { italics: true, size: 20 })] : []), run(rest, { size: 20 })], { before: 40 })); }
  out.push(para([run('')]));
  return out;
}

/** Tüm çıktıyı Word belgesine çevirir (APA tabloları gerçek Word tablosu). */
export async function buildDocx(items: OutputItem[], plotPng?: PlotPng): Promise<Document> {
  const children: FileChild[] = [];
  let t = 0, f = 0;
  for (const it of items) {
    children.push(new Paragraph({ heading: HeadingLevel.HEADING_1, spacing: { before: 240, after: 160 }, pageBreakBefore: children.length > 0, children: [run(it.title, { bold: true, size: 28 })] }));
    const r = it.result;
    if (r.error) { children.push(para([run(`Bu analiz çalıştırılamadı: ${r.error.trMessage || r.error.message}`, { italics: true })])); continue; }
    for (const w of r.warnings ?? []) children.push(para([run(`Uyarı: ${w.message}`, { italics: true, size: 20 })]));
    for (const b of r.blocks) {
      if (b.type === 'heading') children.push(new Paragraph({ heading: HeadingLevel.HEADING_2, spacing: { before: 200, after: 100 }, children: [run(b.text, { bold: true, size: 26 })] }));
      else if (b.type === 'table') children.push(...tableToDocx(buildTableModel(b, ++t)));
      else if (b.type === 'plot') {
        const n = ++f;
        children.push(para([run(`Şekil ${n}`, { bold: true })], { after: 0, keepNext: true }), para([run(b.title, { italics: true })], { keepNext: true }));
        const png = plotPng ? await plotPng(b, n) : null;
        if (png) children.push(new Paragraph({ alignment: AlignmentType.CENTER, children: [new ImageRun({ type: 'png', data: png.data, transformation: { width: Math.min(460, png.width), height: Math.min(460, png.width) * (png.height / png.width) }, altText: { title: b.title, description: b.title, name: b.id } })] }));
        else children.push(para([run('[Grafik bu ortamda eklenemedi]', { italics: true })]));
      } else if (b.type === 'text') {
        if (b.style === 'apa') children.push(para([run(b.text)]));
        else if (b.style === 'interpretation') children.push(para([run('Yorum: ', { bold: true }), run(b.text, { italics: true })]));
        else if (b.style === 'note') children.push(para([run(b.text, { italics: true, size: 20 })]));
        else for (const line of b.text.split('\n')) children.push(new Paragraph({ children: [new TextRun({ text: line, font: 'Consolas', size: 20 })], spacing: { after: 0 } }));
      } else if (b.type === 'assumptions') {
        children.push(para([run('Varsayım kontrolleri', { bold: true })], { after: 40, keepNext: true }));
        for (const a of b.items) children.push(para([run(`${a.passed ? '✓' : '⚠'} ${a.name}: `, { bold: true }), run(a.message)], { after: 40 }));
      }
    }
  }
  return new Document({
    creator: 'R-Ders', title: 'R-Ders çıktısı',
    styles: { default: { document: { run: { font: FONT, size: SZ } } } },
    sections: [{ properties: { page: { margin: { top: 1440, bottom: 1440, left: 1440, right: 1440 } } }, children }],
  });
}

export async function exportDocx(items: OutputItem[], name: string) {
  const { plotToSvgString, svgToPngBlob, PLOT_SIZE } = await import('../output/exportPlot');
  const doc = await buildDocx(items, async (block, n) => {
    const blob = await svgToPngBlob(await plotToSvgString(block, n), 2);
    return { data: new Uint8Array(await blob.arrayBuffer()), width: PLOT_SIZE.width, height: PLOT_SIZE.height };
  });
  downloadBlob(await Packer.toBlob(doc), `${safeFileName(name, 'cikti')}.docx`);
}
