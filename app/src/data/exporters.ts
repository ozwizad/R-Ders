// Dışa aktarma: CSV (UTF-8 BOM), .rders proje dosyası, .sav.
import type { Dataset } from '../engine/types.ts';
import { encodeSav } from './savWriter.ts';

export interface CsvOptions {
  /** true: ';' ayracı + ondalık virgül (Türkçe Excel). Varsayılan false: ',' ve nokta. */
  semicolon?: boolean;
  /** Değer etiketleri yerine kodlar yazılır (varsayılan: kodlar). */
  labels?: boolean;
  /** UTF-8 BOM (Excel için). Varsayılan true. */
  bom?: boolean;
}

/** CSV formül enjeksiyonuna karşı (OWASP): =, +, -, @, sekme ya da CR ile başlayan METİN hücrelerin başına tek tırnak konur.
 *  Yalnızca metin hücreler için; sayısal hücreler (negatif sayılar dahil) dokunulmaz. bkz. docs/GUVENLIK.md. */
export function neutralizeFormula(s: string): string {
  return /^[=+\-@\t\r]/.test(s) ? `'${s}` : s;
}

function quote(s: string, d: string): string {
  return /["\r\n]/.test(s) || s.includes(d) || /^\s|\s$/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

export function datasetToCsv(ds: Dataset, opts: CsvOptions = {}): string {
  const d = opts.semicolon ? ';' : ',';
  const lines: string[] = [ds.variables.map((v) => quote(v.name, d)).join(d)];
  const labelMaps = ds.variables.map((v) => (opts.labels && v.valueLabels.length ? new Map(v.valueLabels.map((l) => [String(l.value), l.label])) : null));
  for (const row of ds.rows) {
    const cells = ds.variables.map((v, j) => {
      const c = row[j];
      if (c === null || c === undefined) return '';
      const lm = labelMaps[j];
      if (lm) { const l = lm.get(String(c)); if (l !== undefined) return quote(neutralizeFormula(l), d); }
      if (typeof c === 'number') {
        const s = String(c);
        return opts.semicolon ? s.replace('.', ',') : s;
      }
      return quote(neutralizeFormula(c), d);
    });
    lines.push(cells.join(d));
  }
  return lines.join('\r\n') + '\r\n';
}

export function exportCsv(ds: Dataset, opts: CsvOptions = {}): Blob {
  const text = datasetToCsv(ds, opts);
  const parts: BlobPart[] = opts.bom === false ? [text] : ['﻿', text];
  return new Blob(parts, { type: 'text/csv;charset=utf-8' });
}

export function exportSav(ds: Dataset): { blob: Blob; warnings: string[] } {
  const { bytes, warnings } = encodeSav(ds);
  return { blob: new Blob([bytes as BlobPart], { type: 'application/x-spss-sav' }), warnings };
}
