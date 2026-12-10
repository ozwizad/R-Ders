import { AlignmentType, BorderStyle, Document, HeadingLevel, ImageRun, Packer, PageOrientation, Paragraph, ShadingType, Table, TableCell, TableLayoutType, TableRow, TextRun, VerticalAlign, WidthType, type FileChild } from 'docx';
import type { OutputItem, PlotBlock } from '../engine/types';
import { splitNote, wordTableLayout, type OutputStyle, type TableModel } from '../lib/apa';
import { buildEditedModel } from '../lib/tableEdit';
import { getState } from '../state/store';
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

export type PlotPng = (block: PlotBlock, number: number, style: OutputStyle) => Promise<{ data: Uint8Array; width: number; height: number } | null>;

export interface DocxTable { children: FileChild[]; landscape: boolean; fontPt: number }

/** Tablo -> Word. SPSS: kalın ortalı başlık, gölgeli başlık/stub, ince ızgara. APA: üç çizgili APA 7. Sığmazsa 9 pt, yine sığmazsa yatay bölüm. */
export function tableToDocx(m: TableModel, style: OutputStyle = 'apa'): DocxTable {
  const spss = style === 'spss';
  const font = spss ? 'Arial' : FONT;
  const layout = wordTableLayout(m, spss ? [10, 9] : [12, 10, 9]);
  const sz = layout.fontPt * 2, noteSz = Math.max(16, sz - 4);
  const r = (text: string, o: { bold?: boolean; italics?: boolean; sup?: boolean; size?: number } = {}) =>
    new TextRun({ text, font, size: o.size ?? sz, bold: o.bold, italics: o.italics, superScript: o.sup });
  const p = (children: TextRun[], o: { align?: (typeof AlignmentType)[keyof typeof AlignmentType]; after?: number; before?: number; keepNext?: boolean } = {}) =>
    new Paragraph({ children, alignment: o.align, spacing: { after: o.after ?? 120, before: o.before ?? 0, line: spss ? 276 : 360 }, keepNext: o.keepNext });
  const out: FileChild[] = [];
  if (spss) out.push(p([r(m.title, { bold: true, size: sz + 2 })], { align: AlignmentType.CENTER, keepNext: true, after: 80 }));
  else {
    if (m.number !== undefined) out.push(p([r(`Tablo ${m.number}`, { bold: true })], { after: 0, keepNext: true }));
    out.push(p([r(m.title, { italics: true })], { keepNext: true, after: 80 }));
  }
  const colW = layout.colPt.map((x) => Math.round(x * 20));
  const total = colW.reduce((x, y) => x + y, 0);
  const nCols = m.headers.length;
  const GRID = { style: BorderStyle.SINGLE, size: 4, color: 'D5DAE1' } as const;
  const FRAME = { style: BorderStyle.SINGLE, size: 6, color: 'AEB6C1' } as const;
  const HEAD = 'EEF1F5';
  type Al = 'left' | 'right' | 'center';
  const cell = (text: string, col: number, o: { align?: Al; italics?: boolean; bold?: boolean; sup?: string; span?: number; bottomRule?: boolean; indent?: number; rowSpan?: number; head?: boolean; stub?: boolean; top?: boolean; bottom?: boolean }) => {
    const span = o.span ?? 1;
    const w = colW.slice(col, col + span).reduce((x, y) => x + y, 0);
    const borders = spss
      ? { top: o.top ? FRAME : GRID, bottom: o.bottom ? FRAME : GRID, left: col === 0 ? FRAME : GRID, right: col + span >= nCols ? FRAME : GRID }
      : { ...NOB, bottom: o.bottomRule ? LINE : NONE };
    return new TableCell({
      columnSpan: o.span, rowSpan: o.rowSpan, width: { size: w, type: WidthType.DXA }, borders,
      shading: spss && (o.head || o.stub) ? { type: ShadingType.CLEAR, fill: HEAD, color: 'auto' } : undefined,
      verticalAlign: o.rowSpan ? VerticalAlign.TOP : o.head ? VerticalAlign.BOTTOM : undefined,
      children: [new Paragraph({
        alignment: o.align === 'right' ? AlignmentType.RIGHT : o.align === 'center' ? AlignmentType.CENTER : AlignmentType.LEFT,
        spacing: { after: 20, before: 20 }, indent: o.indent ? { left: o.indent * 240 } : undefined,
        children: [r(text, { italics: o.italics, bold: o.bold }), ...(o.sup ? [r(o.sup, { sup: true })] : [])],
      })],
    });
  };
  const rows: TableRow[] = [];
  const hasGroups = !!m.headerGroups || !!m.headerGroups2;
  let firstHead = true;
  for (const groups of [m.headerGroups2, m.headerGroups]) {
    if (!groups) continue;
    let c = 0;
    const top = firstHead; firstHead = false;
    rows.push(new TableRow({ tableHeader: true, children: groups.map((g) => { const x = cell(g.label, c, { align: 'center', span: g.span, bottomRule: !!g.label, head: true, top }); c += g.span; return x; }) }));
  }
  rows.push(new TableRow({ tableHeader: true, children: m.headers.map((h, i) => cell(h.label, i, { align: spss && h.align === 'right' ? 'center' : h.align, italics: h.italic && !spss, bottomRule: true, head: true, top: !hasGroups })) }));
  m.rows.forEach((row, ri) => {
    let ci = 0;
    const cells: TableCell[] = [];
    for (const c of row.cells) {
      if (!c.skip) cells.push(cell(c.text, ci, { align: c.align, bold: c.bold, sup: c.sup, indent: c.indent, rowSpan: c.rowSpan, stub: ci < m.stubCols || !!c.rowSpan, bottom: ri + (c.rowSpan ?? 1) >= m.rows.length }));
      ci++;
    }
    rows.push(new TableRow({ cantSplit: true, children: cells }));
  });
  out.push(new Table({
    rows, columnWidths: colW, layout: TableLayoutType.FIXED, alignment: spss ? AlignmentType.CENTER : undefined, width: { size: total, type: WidthType.DXA },
    borders: spss ? { top: FRAME, bottom: FRAME, left: FRAME, right: FRAME, insideHorizontal: GRID, insideVertical: GRID } : { top: LINE, bottom: LINE, left: NONE, right: NONE, insideHorizontal: NONE, insideVertical: NONE },
  }));
  for (const f of m.footnotes) out.push(p([r(f, { size: noteSz })], { after: 0, before: 40 }));
  if (m.note) {
    const { lead, rest } = splitNote(m.note);
    out.push(p(spss ? [r((lead ? rest.trimStart() : rest), { size: noteSz })] : [...(lead ? [r(lead, { italics: true, size: noteSz })] : []), r(rest, { size: noteSz })], { before: 40 }));
  }
  out.push(p([r('')]));
  return { children: out, landscape: layout.landscape, fontPt: layout.fontPt };
}

/** Tüm çıktıyı Word belgesine çevirir (APA tabloları gerçek Word tablosu). */
export async function buildDocx(items: OutputItem[], plotPng?: PlotPng, style: OutputStyle = getState().outputStyle): Promise<Document> {
  const sections: { landscape: boolean; children: FileChild[] }[] = [{ landscape: false, children: [] }];
  let children = sections[0].children;
  const setOrientation = (landscape: boolean) => { if (sections[sections.length - 1].landscape !== landscape) { const sec = { landscape, children: [] as FileChild[] }; sections.push(sec); children = sec.children; } };
  let started = false;
  let t = 0, f = 0;
  for (const it of items) {
    setOrientation(false);
    children.push(new Paragraph({ heading: HeadingLevel.HEADING_1, spacing: { before: 240, after: 160 }, pageBreakBefore: started, children: [run(it.title, { bold: true, size: 28 })] }));
    started = true;
    const r = it.result;
    if (r.error) { children.push(para([run(`Bu analiz çalıştırılamadı: ${r.error.trMessage || r.error.message}`, { italics: true })])); continue; }
    for (const w of r.warnings ?? []) children.push(para([run(`Uyarı: ${w.message}`, { italics: true, size: 20 })]));
    for (const [bi, b] of r.blocks.entries()) {
      if (b.type !== 'table') setOrientation(false);
      if (b.type === 'heading') children.push(new Paragraph({ heading: HeadingLevel.HEADING_2, spacing: { before: 200, after: 100 }, children: [run(b.text, { bold: true, size: 26 })] }));
      else if (b.type === 'table') { const tb = tableToDocx(buildEditedModel(b, ++t, it.edits?.[String(bi)]), style); setOrientation(tb.landscape); children.push(...tb.children); }
      else if (b.type === 'plot') {
        const n = ++f;
        // APA: "Şekil n" + italik başlık Word metni; SPSS: kalın ortalanmış başlık görüntünün içinde
        if (style === 'apa') children.push(para([run(`Şekil ${n}`, { bold: true })], { after: 0, keepNext: true }), para([run(b.title, { italics: true })], { keepNext: true }));
        const png = plotPng ? await plotPng(b, n, style) : null;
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
    sections: sections.map((sec) => ({ properties: { page: { margin: { top: 1440, bottom: 1440, left: 1440, right: 1440 }, size: { orientation: sec.landscape ? PageOrientation.LANDSCAPE : PageOrientation.PORTRAIT, width: 11906, height: 16838 } } }, children: sec.children })),
  });
}

export async function exportDocx(items: OutputItem[], name: string) {
  const { plotToSvgString, svgToPngBlob, plotPixelSize } = await import('../output/exportPlot');
  const doc = await buildDocx(items, async (block, n, style) => {
    const mode = style === 'apa' ? 'none' : 'spss';
    const blob = await svgToPngBlob(await plotToSvgString(block, n, mode), 2);
    return { data: new Uint8Array(await blob.arrayBuffer()), ...plotPixelSize(block, mode, n) };
  });
  await downloadBlob(await Packer.toBlob(doc), `${safeFileName(name, 'cikti')}.docx`);
}
