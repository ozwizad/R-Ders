// Tablodan Veri Gir: kategori adları ve hücre frekanslarından (çapraz tablo ya da tek değişkenli) veri kümesi kurar; frekansla ağırlıklandırır.
import type { CellValue, Dataset } from '../engine/types.ts';
import { rNumVec, rStrVec, type OpResult } from './columns.ts';
import { defaultVariable, NameSet, validateVarName } from './names.ts';
import { DataError } from './transforms.ts';
import { rString } from '../codegen/rstring.ts';
import { MAX_CATS, MAX_CAT_LEN, MAX_FREQ } from './limits.ts';
export { MAX_CATS, MAX_CAT_LEN, MAX_FREQ };


export interface FreqTableSpec {
  kind: 'cross' | 'single';
  rowName: string;
  rowCats: string[];
  /** yalnızca kind = cross */
  colName?: string;
  colCats?: string[];
  /** counts[i][j] (single için counts[i][0]); boş hücre = null */
  counts: (number | null)[][];
  freqName: string;
  weight: boolean;
}

function checkCats(what: string, cats: string[]) {
  if (cats.length < 2) throw new DataError(`${what} için en az iki kategori gerekli.`);
  if (cats.length > MAX_CATS) throw new DataError(`${what} için en fazla ${MAX_CATS} kategori girilebilir.`);
  const seen = new Set<string>();
  for (const c of cats) {
    if (!c.trim()) throw new DataError(`${what} kategori adı boş olamaz.`);
    if (c.length > MAX_CAT_LEN) throw new DataError(`${what} kategori adı çok uzun (en fazla ${MAX_CAT_LEN} karakter).`);
    const k = c.trim().toLocaleLowerCase('tr');
    if (seen.has(k)) throw new DataError(`${what} kategorileri farklı olmalı: "${c.trim().slice(0, 30)}" tekrarlanıyor.`);
    seen.add(k);
  }
}

export function datasetFromFreqTable(spec: FreqTableSpec): OpResult {
  const cross = spec.kind === 'cross';
  const rowCats = spec.rowCats.map((c) => c.trim());
  const colCats = cross ? (spec.colCats ?? []).map((c) => c.trim()) : [];
  checkCats('Satır', rowCats);
  if (cross) checkCats('Sütun', colCats);
  const names = new NameSet();
  for (const [what, nm] of [['Satır değişkeni adı', spec.rowName], ...(cross ? [['Sütun değişkeni adı', spec.colName ?? '']] : []), ['Frekans değişkeni adı', spec.freqName]] as [string, string][]) {
    const e = validateVarName(nm, names);
    if (e) throw new DataError(`${what}: ${e}`);
    names.add(nm);
  }
  const nr = rowCats.length, nc = cross ? colCats.length : 1;
  if (spec.counts.length < nr) throw new DataError('Frekans tablosu eksik satır içeriyor.');
  const rows: CellValue[][] = [];
  let total = 0;
  for (let i = 0; i < nr; i++) {
    for (let j = 0; j < nc; j++) {
      const f = spec.counts[i]?.[j] ?? null;
      if (f === null) throw new DataError(`Boş hücre: ${cross ? `"${rowCats[i]}" × "${colCats[j]}"` : `"${rowCats[i]}"`}. Frekans 0 da olsa bir sayı girin.`);
      if (typeof f !== 'number' || !Number.isFinite(f) || f < 0) throw new DataError(`Frekanslar sıfır ya da pozitif sayı olmalı (${cross ? `"${rowCats[i]}" × "${colCats[j]}"` : `"${rowCats[i]}"`}).`);
      if (f > MAX_FREQ) throw new DataError('Frekans çok büyük.');
      total += f;
      rows.push(cross ? [i + 1, j + 1, f] : [i + 1, f]);
    }
  }
  if (total <= 0) throw new DataError('Tüm frekanslar sıfır; en az bir hücrede gözlem olmalı.');
  const mk = (nm: string, cats: string[]) => defaultVariable(nm, { measure: 'nominal', decimals: 0, valueLabels: cats.map((c, i) => ({ value: i + 1, label: c })) });
  const variables = [mk(spec.rowName, rowCats), ...(cross ? [mk(spec.colName!, colCats)] : []), defaultVariable(spec.freqName, { measure: 'scale', decimals: 0, label: 'Frekans' })];
  const dataset: Dataset = { name: 'Tablodan veri', variables, rows, ...(spec.weight ? { weightVar: spec.freqName } : {}) };
  const f = rows.map((r) => r[r.length - 1] as number);
  const code = [
    '# Tablodan veri gir: kategori çarpımı + hücre frekansları',
    cross
      ? `veri <- data.frame(${rString(spec.rowName)} = factor(rep(${rStrVec(rowCats)}, each = ${nc}), levels = ${rStrVec(rowCats)}),\n                   ${rString(spec.colName!)} = factor(rep(${rStrVec(colCats)}, times = ${nr}), levels = ${rStrVec(colCats)}))`
      : `veri <- data.frame(${rString(spec.rowName)} = factor(${rStrVec(rowCats)}, levels = ${rStrVec(rowCats)}))`,
    `veri[[${rString(spec.freqName)}]] <- ${rNumVec(f)}`,
    'rownames(veri) <- NULL',
    ...(spec.weight ? [
      `# Frekansla ağırlıklandır: satırlar frekans kadar çoğaltılır (R-Ders analizlerinde bu otomatik yapılır)`,
      `veri <- veri[rep(seq_len(nrow(veri)), round(veri[[${rString(spec.freqName)}]])), , drop = FALSE]`,
    ] : []),
  ].join('\n');
  return { dataset, code, note: `${nr}${cross ? ` × ${nc}` : ''} kategori, toplam N = ${total}.` };
}
