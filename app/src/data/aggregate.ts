// Toplulaştır (SPSS AGGREGATE), Yinelenen Olguları Bul (IDENTIFY DUPLICATES), Devrik (FLIP).
import type { CellValue, Dataset, Variable } from '../engine/types.ts';
import { appendColumn, clean, cm, collator, decimalsOf, rStrVec, varIndex, type OpResult } from './columns.ts';
import { checkCells, MAX_VARIABLES } from './limits.ts';
import { defaultVariable, makeVarName, NameSet, validateVarName } from './names.ts';
import { DataError } from './transforms.ts';
import { rString } from '../codegen/rstring.ts';
import { MAX_AGG } from './limits.ts';
export { MAX_AGG };

// ---------- Toplulaştır ----------
export type AggFn = 'mean' | 'sum' | 'n' | 'min' | 'max' | 'sd' | 'median';
export const AGG_FNS: { id: AggFn; label: string; r: string }[] = [
  { id: 'mean', label: 'Ortalama', r: 'mean' }, { id: 'sum', label: 'Toplam', r: 'sum' }, { id: 'n', label: 'N (geçerli)', r: '' },
  { id: 'min', label: 'En küçük', r: 'min' }, { id: 'max', label: 'En büyük', r: 'max' }, { id: 'sd', label: 'Standart sapma', r: 'sd' }, { id: 'median', label: 'Ortanca', r: 'median' },
];
export interface AggSummary { source: string; fn: AggFn; name: string; label?: string }
export interface AggSpec {
  breaks: string[];
  summaries: AggSummary[];
  /** add: mevcut veriye değişken ekle; new: yalnızca grup başına bir satırlık yeni veri kümesi */
  target: 'add' | 'new';
  /** grup içindeki gözlem sayısı değişkeni adı (boşsa eklenmez) */
  countName?: string;
}

function stat(fn: AggFn, vals: number[]): number | null {
  if (!vals.length) return null;
  const n = vals.length;
  switch (fn) {
    case 'n': return n;
    case 'sum': return vals.reduce((a, b) => a + b, 0);
    case 'mean': return vals.reduce((a, b) => a + b, 0) / n;
    case 'min': return Math.min(...vals);
    case 'max': return Math.max(...vals);
    case 'median': { const s = vals.slice().sort((a, b) => a - b); return n % 2 ? s[(n - 1) / 2] : (s[n / 2 - 1] + s[n / 2]) / 2; }
    case 'sd': { if (n < 2) return null; const m = vals.reduce((a, b) => a + b, 0) / n; return Math.sqrt(vals.reduce((a, b) => a + (b - m) ** 2, 0) / (n - 1)); }
  }
}

export function aggregateData(ds: Dataset, spec: AggSpec): OpResult {
  const { breaks, summaries } = spec;
  if (!summaries.length && !spec.countName) throw new DataError('En az bir özet işlevi (ya da gözlem sayısı) seçin.');
  if (summaries.length > MAX_AGG) throw new DataError(`En fazla ${MAX_AGG} özet tanımlanabilir.`);
  if (breaks.length > 5) throw new DataError('En fazla 5 kırılma değişkeni seçilebilir.');
  if (new Set(breaks).size !== breaks.length) throw new DataError('Aynı kırılma değişkeni iki kez seçilmiş.');
  const bi = breaks.map((b) => varIndex(ds, b));
  // yeni adlar: benzersiz ve geçerli
  const taken = new NameSet(spec.target === 'add' ? ds.variables.map((v) => v.name) : breaks);
  const outNames: string[] = [];
  const checkNew = (n: string) => {
    const e = validateVarName(n, taken);
    if (e) throw new DataError(`Yeni değişken adı "${n.slice(0, 40)}": ${e}`);
    taken.add(n); outNames.push(n);
  };
  const si = summaries.map((s) => {
    const j = varIndex(ds, s.source);
    if (breaks.includes(s.source)) throw new DataError(`"${s.source}" hem kırılma hem özet değişkeni olamaz.`);
    if (ds.variables[j].type !== 'numeric' && s.fn !== 'n') throw new DataError(`"${s.source}" metin değişken; yalnızca "N (geçerli)" alınabilir.`);
    checkNew(s.name);
    return j;
  });
  if (spec.countName) checkNew(spec.countName);

  // grupla: eksik kırılma değeri olan gözlemler gruba girmez
  const keys: (string | null)[] = ds.rows.map((r) => {
    const parts: (string | number)[] = [];
    for (const j of bi) { const c = clean(ds.variables[j], r[j]); if (c === null) return null; parts.push(typeof c === 'number' ? c : c.trimEnd()); }
    return JSON.stringify(parts);
  });
  const groups = new Map<string, number[]>();
  keys.forEach((k, i) => { if (k !== null) { const g = groups.get(k); if (g) g.push(i); else groups.set(k, [i]); } });
  const keyVals = (g: number[]) => bi.map((j) => ds.rows[g[0]][j]);
  const order = [...groups.values()].sort((a, b) => {
    const x = keyVals(a), y = keyVals(b);
    for (let t = 0; t < bi.length; t++) {
      const p = x[t], q = y[t];
      const c = typeof p === 'number' && typeof q === 'number' ? p - q : collator.compare(String(p), String(q));
      if (c !== 0) return c;
    }
    return a[0] - b[0];
  });
  const colVals: (number | null)[][] = summaries.map(() => new Array(ds.rows.length).fill(null));
  const counts: number[] = new Array(ds.rows.length).fill(0);
  const perGroup: { first: number; vals: (number | null)[]; n: number }[] = [];
  for (const g of order) {
    const vals = summaries.map((s, m) => {
      const v = ds.variables[si[m]];
      const xs = g.map((i) => clean(v, ds.rows[i][si[m]])).filter((x): x is number | string => x !== null);
      return s.fn === 'n' ? xs.length : stat(s.fn, xs as number[]);
    });
    perGroup.push({ first: g[0], vals, n: g.length });
    for (const i of g) { vals.forEach((x, m) => { colVals[m][i] = x; }); counts[i] = g.length; }
  }
  const mkVar = (s: AggSummary, m: number, vs: (number | null)[]): Partial<Variable> & { name: string } => {
    const src = ds.variables[si[m]];
    const fnLabel = AGG_FNS.find((f) => f.id === s.fn)!.label;
    return { name: s.name, label: s.label ?? `${fnLabel}: ${src.label || src.name}`, measure: 'scale', decimals: s.fn === 'n' ? 0 : Math.max(src.decimals, decimalsOf(vs)), width: 8 };
  };

  const code: string[] = [
    `# Toplulaştır: kırılma = ${breaks.length ? breaks.map(cm).join(', ') : '(yok: tüm veri tek grup)'}`,
    '# Özet işlevi: tamamı eksik grup için eksik (NA) verir; eksik değerler hesaba katılmaz.',
    'ozet <- function(z, f) { z <- z[!is.na(z)]; if (length(z) == 0) return(NA_real_); f(z) }',
  ];
  const rcall = (s: AggSummary, d: string) => {
    const col = `${d}[[${rString(s.source)}]]`;
    return s.fn === 'n' ? `sum(!is.na(${col}))` : `ozet(${col}, ${AGG_FNS.find((f) => f.id === s.fn)!.r})`;
  };
  if (spec.target === 'add') {
    let cur = ds;
    summaries.forEach((s, m) => { cur = appendColumn(cur, mkVar(s, m, colVals[m]), colVals[m]); });
    if (spec.countName) cur = appendColumn(cur, { name: spec.countName, label: 'Grup içindeki gözlem sayısı', measure: 'scale', decimals: 0 }, counts.map((c, i) => (keys[i] === null ? null : c)));
    const kb = breaks.length ? `list(${breaks.map((b) => `veri[[${rString(b)}]]`).join(', ')})` : 'list(rep(1, nrow(veri)))';
    code.push('# Mevcut veriye grup özetleri eklenir (her gözleme kendi grubunun değeri yazılır)', `grup <- ${kb}`);
    summaries.forEach((s) => code.push(`veri[[${rString(s.name)}]] <- ave(seq_len(nrow(veri)), grup, FUN = function(i) { d <- veri[i, , drop = FALSE]; ${rcall(s, 'd')} })`));
    if (spec.countName) code.push(`veri[[${rString(spec.countName)}]] <- ave(seq_len(nrow(veri)), grup, FUN = length)`);
    if (breaks.length) code.push(`veri[!complete.cases(veri[${rStrVec(breaks)}]), ${rStrVec(outNames)}] <- NA   # eksik kırılma değeri: özet eksik`);
    return { dataset: cur, code: code.join('\n'), note: `${outNames.length} değişken eklendi (${order.length} grup).` };
  }
  // yeni veri kümesi: kırılma değişkenleri + özetler
  if (order.length > 0) checkCells(order.length, breaks.length + outNames.length);
  const variables: Variable[] = [
    ...bi.map((j) => ({ ...ds.variables[j] })),
    ...summaries.map((s, m) => defaultVariable(s.name, mkVar(s, m, perGroup.map((g) => g.vals[m])))),
    ...(spec.countName ? [defaultVariable(spec.countName, { label: 'Gözlem sayısı', decimals: 0 })] : []),
  ];
  const rows: CellValue[][] = perGroup.map((g) => [
    ...bi.map((j) => ds.rows[g.first][j]),
    ...g.vals,
    ...(spec.countName ? [g.n] : []),
  ]);
  const dataset: Dataset = { name: 'Toplulaştırılmış', variables, rows };
  code.push('tam <- veri[complete.cases(veri[' + (breaks.length ? rStrVec(breaks) : 'character(0)') + ']), , drop = FALSE]');
  const bl = breaks.length ? `split(tam, tam[${rStrVec(breaks)}], drop = TRUE, lex.order = TRUE)` : 'list(tam)';
  const parts = [
    ...breaks.map((b) => `${rString(b)} = d[[${rString(b)}]][1]`),
    ...summaries.map((s) => `${rString(s.name)} = ${rcall(s, 'd')}`),
    ...(spec.countName ? [`${rString(spec.countName)} = nrow(d)`] : []),
  ];
  code.push('# Grup başına bir satır: yeni veri kümesi', `veri <- do.call(rbind, lapply(${bl}, function(d) data.frame(${parts.join(', ')}, check.names = FALSE)))`, 'rownames(veri) <- NULL');
  return { dataset, code: code.join('\n'), note: `${order.length} grup, ${variables.length} değişken.` };
}

// ---------- Yinelenen olguları bul ----------
export interface DupSpec { vars: string[]; primary: 'first' | 'last'; indicatorName: string; sequenceName?: string }
export function findDuplicates(ds: Dataset, spec: DupSpec): OpResult & { duplicates: number; primaryCount: number } {
  if (!spec.vars.length) throw new DataError('Eşleşme için en az bir değişken seçin.');
  if (new Set(spec.vars).size !== spec.vars.length) throw new DataError('Aynı değişken iki kez seçilmiş.');
  const idx = spec.vars.map((n) => varIndex(ds, n));
  const taken = new NameSet(ds.variables.map((v) => v.name));
  const e1 = validateVarName(spec.indicatorName, taken);
  if (e1) throw new DataError(`Gösterge değişkeni adı: ${e1}`);
  taken.add(spec.indicatorName);
  if (spec.sequenceName) { const e2 = validateVarName(spec.sequenceName, taken); if (e2) throw new DataError(`Sıra değişkeni adı: ${e2}`); }
  const seen = new Map<string, number>();
  const n = ds.rows.length;
  const keyOf = (i: number) => JSON.stringify(idx.map((j) => { const c = clean(ds.variables[j], ds.rows[i][j]); return c === null ? null : typeof c === 'number' ? c : c.trimEnd(); }));
  const order = spec.primary === 'first' ? Array.from({ length: n }, (_, i) => i) : Array.from({ length: n }, (_, i) => n - 1 - i);
  const prim = new Array<number>(n).fill(0);
  const seq = new Array<number>(n).fill(0);
  for (const i of order) {
    const k = keyOf(i);
    const c = seen.get(k) ?? 0;
    seen.set(k, c + 1);
    prim[i] = c === 0 ? 1 : 0;
    seq[i] = c; // birincil = 0, sonrakiler 1, 2, ... (SPSS MatchSequence)
  }
  let cur = appendColumn(ds, {
    name: spec.indicatorName, label: `Birincil olgu göstergesi (${spec.primary === 'first' ? 'ilk' : 'son'} olgu)`, measure: 'nominal', decimals: 0,
    valueLabels: [{ value: 0, label: 'Yinelenen olgu' }, { value: 1, label: 'Birincil olgu' }],
  }, prim);
  if (spec.sequenceName) cur = appendColumn(cur, { name: spec.sequenceName, label: 'Eşleşme sırası (birincil = 0)', measure: 'scale', decimals: 0 }, seq);
  const dup = prim.filter((x) => x === 0).length;
  const sel = `veri[${rStrVec(spec.vars)}]`;
  const code = [
    `# Yinelenen olguları bul: eşleşme değişkenleri = ${spec.vars.map(cm).join(', ')} (eksik değerler birbiriyle eşleşir)`,
    `# Birincil olgu: her eşleşme kümesinin ${spec.primary === 'first' ? 'ilk' : 'son'} olgusu (1); diğerleri yinelenen (0)`,
    `veri[[${rString(spec.indicatorName)}]] <- as.numeric(!duplicated(${sel}${spec.primary === 'last' ? ', fromLast = TRUE' : ''}))`,
    ...(spec.sequenceName ? [`veri[[${rString(spec.sequenceName)}]] <- ave(seq_len(nrow(veri)), do.call(paste, c(${sel}, sep = "\r")), FUN = function(i) { s <- seq_along(i) - 1; if (${spec.primary === 'last' ? 'TRUE' : 'FALSE'}) rev(s) else s })   # eşleşme sırası (birincil = 0)`] : []),
    `table(veri[[${rString(spec.indicatorName)}]])   # 0 = yinelenen, 1 = birincil`,
  ].join('\n');
  return { dataset: cur, code, duplicates: dup, primaryCount: n - dup, note: `${dup} yinelenen olgu bulundu (${n - dup} birincil).` };
}

// ---------- Devrik ----------
export interface TransposeSpec { vars: string[]; /** yeni değişken adları için kullanılacak değişken (isteğe bağlı) */ nameVar?: string; labelName?: string }
export function transposeData(ds: Dataset, spec: TransposeSpec): OpResult {
  if (!spec.vars.length) throw new DataError('Devriği alınacak en az bir değişken seçin.');
  if (new Set(spec.vars).size !== spec.vars.length) throw new DataError('Aynı değişken iki kez seçilmiş.');
  if (spec.nameVar && spec.vars.includes(spec.nameVar)) throw new DataError('Ad değişkeni, devriği alınan değişkenlerden biri olamaz.');
  const idx = spec.vars.map((n) => varIndex(ds, n));
  const types = new Set(idx.map((j) => ds.variables[j].type));
  if (types.size > 1) throw new DataError('Devrik için seçilen değişkenlerin hepsi sayısal ya da hepsi metin olmalı.');
  const n = ds.rows.length;
  if (n > MAX_VARIABLES) throw new DataError(`Devrik alınırsa ${n} değişken oluşur; en fazla ${MAX_VARIABLES} desteklenir (önce gözlem sayısını azaltın).`);
  if (n === 0) throw new DataError('Veride gözlem yok.');
  checkCells(spec.vars.length, n + 1);
  const labelName = spec.labelName?.trim() || 'degisken_adi';
  const lerr = validateVarName(labelName);
  if (lerr) throw new DataError(`Ad sütunu: ${lerr}`);
  const nameCol = spec.nameVar ? varIndex(ds, spec.nameVar) : -1;
  const used = new NameSet([labelName]);
  const newNames: string[] = [];
  for (let i = 0; i < n; i++) {
    const raw = nameCol >= 0 ? clean(ds.variables[nameCol], ds.rows[i][nameCol]) : null;
    const nm = makeVarName(raw === null ? `V${i + 1}` : String(raw), used, i + 1);
    used.add(nm); newNames.push(nm);
  }
  const isNum = [...types][0] === 'numeric';
  const variables: Variable[] = [
    defaultVariable(labelName, { type: 'string', measure: 'nominal', decimals: 0, width: Math.max(8, ...spec.vars.map((v) => v.length)), label: 'Özgün değişken adı' }),
    ...newNames.map((nm) => defaultVariable(nm, isNum ? { decimals: 2 } : { type: 'string', measure: 'nominal', decimals: 0, width: 16 })),
  ];
  const rows: CellValue[][] = idx.map((j, k) => [spec.vars[k], ...ds.rows.map((r) => r[j] ?? null)]);
  const code = [
    `# Devrik: ${spec.vars.map(cm).join(', ')} değişkenleri satıra, gözlemler sütuna çevrilir`,
    `d <- t(veri[${rStrVec(spec.vars)}])`,
    ...(nameCol >= 0 ? [`colnames(d) <- make.names(as.character(veri[[${rString(spec.nameVar!)}]]), unique = TRUE)`] : ['colnames(d) <- paste0("V", seq_len(ncol(d)))']),
    `veri <- data.frame(${rString(labelName)} = rownames(d), d, check.names = FALSE, row.names = NULL)`,
  ].join('\n');
  return { dataset: { name: 'Devrik', variables, rows }, code, note: `${rows.length} satır × ${n} sütun.` };
}
