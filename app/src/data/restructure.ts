// Yeniden Yapılandır (SPSS RESTRUCTURE / R reshape): (1) değişkenleri olgulara (geniş -> uzun), (2) olguları değişkenlere (uzun -> geniş).
import type { CellValue, Dataset, ValueLabel, Variable } from '../engine/types.ts';
import { clean, cm, collator, rNumVec, rStrVec, varIndex, type OpResult } from './columns.ts';
import { checkCells } from './limits.ts';
import { defaultVariable, makeVarName, NameSet, validateVarName } from './names.ts';
import { DataError } from './transforms.ts';
import { rString } from '../codegen/rstring.ts';
import { MAX_INDEX_VALUES } from './limits.ts';
export { MAX_INDEX_VALUES };

// ---------- geniş -> uzun ----------
export interface ToLongSpec {
  /** tek sütuna yığılacak değişkenler (≥ 2; aynı tür) */
  vars: string[];
  /** kimlik: 'rowno' = satır numarasından yeni değişken; 'variable' = idVar'daki değer (olguyu tanımlar) */
  idMode: 'rowno' | 'variable';
  idVar?: string;
  /** idMode = rowno ise yeni kimlik değişkeni adı */
  idName?: string;
  /** her olgu için kopyalanacak (sabit) değişkenler */
  fixed: string[];
  indexName: string;
  /** indeks değeri etiketleri (vars ile aynı sırada); boşsa değişken etiketi, o da yoksa adı */
  indexLabels?: string[];
  valueName: string;
  valueLabel?: string;
}

export function sameLabels(a: ValueLabel[], b: ValueLabel[]): boolean {
  return a.length === b.length && a.every((x, i) => String(x.value) === String(b[i].value) && x.label === b[i].label);
}

export function restructureToLong(ds: Dataset, spec: ToLongSpec): OpResult {
  const { vars, fixed } = spec;
  if (vars.length < 2) throw new DataError('Olgulara çevrilecek en az iki değişken seçin.');
  if (new Set(vars).size !== vars.length) throw new DataError('Aynı değişken iki kez seçilmiş.');
  const vi = vars.map((n) => varIndex(ds, n));
  const types = new Set(vi.map((j) => ds.variables[j].type));
  if (types.size > 1) throw new DataError('Birleştirilecek değişkenlerin hepsi sayısal ya da hepsi metin olmalı.');
  const idMode = spec.idMode;
  let idIdx = -1;
  if (idMode === 'variable') {
    if (!spec.idVar) throw new DataError('Kimlik değişkenini seçin.');
    idIdx = varIndex(ds, spec.idVar);
  }
  const fixedSet = [...new Set(fixed)].filter((f) => f !== spec.idVar);
  const fi = fixedSet.map((n) => varIndex(ds, n));
  if (fixedSet.some((f) => vars.includes(f))) throw new DataError('Sabit olarak kopyalanan değişken, olgulara çevrilen değişkenlerden biri olamaz.');
  if (spec.idVar && vars.includes(spec.idVar)) throw new DataError('Kimlik değişkeni, olgulara çevrilen değişkenlerden biri olamaz.');
  const n = ds.rows.length, k = vars.length;
  checkCells(n * k, 1 + fi.length + 3);
  // yeni değişken adları
  const taken = new NameSet();
  const take = (what: string, nm: string | undefined, existsOk = false): string => {
    const e = validateVarName(nm ?? '', existsOk ? [] : taken);
    if (e) throw new DataError(`${what}: ${e}`);
    taken.add(nm!); return nm!;
  };
  const outVars: Variable[] = [];
  let idName: string;
  if (idMode === 'rowno') { idName = take('Kimlik değişkeni adı', spec.idName ?? 'kimlik'); outVars.push(defaultVariable(idName, { measure: 'nominal', decimals: 0, label: 'Kimlik (özgün satır numarası)' })); }
  else { idName = ds.variables[idIdx].name; taken.add(idName); outVars.push({ ...ds.variables[idIdx] }); }
  fi.forEach((j) => { taken.add(ds.variables[j].name); outVars.push({ ...ds.variables[j] }); });
  const indexName = take('İndeks değişkeni adı', spec.indexName);
  const valueName = take('Değer değişkeni adı', spec.valueName);
  // indeks etiketleri
  const labels = vars.map((nm, t) => (spec.indexLabels?.[t]?.trim() ? spec.indexLabels[t].trim() : ds.variables[vi[t]].label.trim() || nm));
  if (new Set(labels).size !== labels.length) throw new DataError('İndeks değeri etiketleri birbirinden farklı olmalı.');
  outVars.push(defaultVariable(indexName, { measure: 'nominal', decimals: 0, label: 'İndeks', valueLabels: labels.map((l, t) => ({ value: t + 1, label: l })) }));
  // değer değişkeni özellikleri: ortak olanlar korunur
  const src = vi.map((j) => ds.variables[j]);
  const first = src[0];
  const allSame = <T>(f: (v: Variable) => T) => src.every((v) => JSON.stringify(f(v)) === JSON.stringify(f(first)));
  const measure = allSame((v) => v.measure) ? first.measure : first.type === 'string' ? 'nominal' : 'scale';
  outVars.push(defaultVariable(valueName, {
    type: first.type, measure, decimals: Math.max(...src.map((v) => v.decimals)), width: Math.max(...src.map((v) => v.width)),
    label: spec.valueLabel?.trim() || (allSame((v) => v.label) ? first.label : ''),
    valueLabels: src.every((v) => sameLabels(v.valueLabels, first.valueLabels)) ? first.valueLabels.map((l) => ({ ...l })) : [],
    missing: allSame((v) => v.missing) ? first.missing.slice() : [],
  }));
  const rows: CellValue[][] = [];
  for (let i = 0; i < n; i++) {
    const r = ds.rows[i];
    for (let t = 0; t < k; t++) {
      rows.push([idMode === 'rowno' ? i + 1 : r[idIdx] ?? null, ...fi.map((j) => r[j] ?? null), t + 1, r[vi[t]] ?? null]);
    }
  }
  const code = [
    `# Değişkenleri olgulara çevir (geniş -> uzun): ${vars.map(cm).join(', ')} tek sütuna (${cm(valueName)}) yığılır`,
    ...(idMode === 'rowno' ? [`veri[[${rString(idName)}]] <- seq_len(nrow(veri))   # kimlik: özgün satır numarası`] : []),
    `uzun <- reshape(veri, direction = "long", varying = ${rStrVec(vars)}, v.names = ${rString(valueName)},`,
    `                timevar = ${rString(indexName)}, times = ${rNumVec(vars.map((_, t) => t + 1))}, idvar = ${rString(idName)})`,
    `# SPSS gibi olgu olgu sıralı (önce kimlik, sonra indeks)`,
    `veri <- uzun[order(uzun[[${rString(idName)}]], uzun[[${rString(indexName)}]]), c(${[idName, ...fixedSet, indexName, valueName].map(rString).join(', ')})]`,
    'rownames(veri) <- NULL',
    `veri[[${rString(indexName)}]] <- factor(veri[[${rString(indexName)}]], levels = ${rNumVec(vars.map((_, t) => t + 1))}, labels = ${rStrVec(labels)})   # indeks etiketleri`,
  ].join('\n');
  return { dataset: { name: ds.name, sourceFile: ds.sourceFile, variables: outVars, rows }, code, note: `${n} olgu × ${k} değişken = ${rows.length} satır.` };
}

// ---------- uzun -> geniş ----------
export interface ToWideSpec {
  /** olguyu tanımlayan kimlik değişkenleri */
  idVars: string[];
  indexVar: string;
  /** yeni sütunlara yayılacak değişkenler (her indeks değeri için bir sütun) */
  valueVars: string[];
}

export function restructureToWide(ds: Dataset, spec: ToWideSpec): OpResult {
  const { idVars, valueVars } = spec;
  if (!idVars.length) throw new DataError('Olguyu tanımlayan en az bir kimlik değişkeni seçin.');
  if (!spec.indexVar) throw new DataError('İndeks değişkenini seçin.');
  if (!valueVars.length) throw new DataError('Sütunlara yayılacak en az bir değişken seçin.');
  const all = [...idVars, spec.indexVar, ...valueVars];
  if (new Set(all).size !== all.length) throw new DataError('Kimlik, indeks ve değer değişkenleri birbirinden farklı olmalı.');
  const ii = idVars.map((n) => varIndex(ds, n));
  const xi = varIndex(ds, spec.indexVar);
  const vi = valueVars.map((n) => varIndex(ds, n));
  const xv = ds.variables[xi];
  // indeks değerleri
  const levelMap = new Map<string, number | string>();
  ds.rows.forEach((r, i) => {
    const c = clean(xv, r[xi]);
    if (c === null) throw new DataError(`"${xv.name}" indeks değişkeninde eksik değer var (${i + 1}. gözlem); önce eksik gözlemleri çıkarın.`);
    const key = typeof c === 'number' ? `n${c}` : `s${c.trimEnd()}`;
    if (!levelMap.has(key)) levelMap.set(key, typeof c === 'number' ? c : c.trimEnd());
  });
  if (levelMap.size > MAX_INDEX_VALUES) throw new DataError(`İndeks değişkeninin ${levelMap.size} farklı değeri var; en fazla ${MAX_INDEX_VALUES} desteklenir.`);
  const levels = [...levelMap.entries()].sort(([, a], [, b]) => (typeof a === 'number' && typeof b === 'number' ? a - b : collator.compare(String(a), String(b))));
  const levelKey = new Map(levels.map(([k], t) => [k, t]));
  const lvLabel = (val: number | string) => xv.valueLabels.find((l) => (typeof val === 'number' ? Number(l.value) === val : String(l.value).trimEnd() === val))?.label;
  // olgular: kimlik değerleri (ilk görülme sırası)
  const caseMap = new Map<string, number>();
  const caseFirst: number[] = [];
  const cell: (CellValue | undefined)[][] = []; // [olgu][t*valueVars + m]
  const nv = vi.length;
  ds.rows.forEach((r, i) => {
    const key = JSON.stringify(ii.map((j) => { const c = clean(ds.variables[j], r[j]); return c === null ? null : typeof c === 'number' ? c : c.trimEnd(); }));
    let ci = caseMap.get(key);
    if (ci === undefined) { ci = caseFirst.length; caseMap.set(key, ci); caseFirst.push(i); cell.push(new Array(levels.length * nv).fill(undefined)); }
    const c = clean(xv, r[xi])!;
    const t = levelKey.get(typeof c === 'number' ? `n${c}` : `s${c.trimEnd()}`)!;
    for (let m = 0; m < nv; m++) {
      if (cell[ci][t * nv + m] !== undefined) throw new DataError(`Aynı kimlik ve indeks değerine sahip birden fazla gözlem var (${i + 1}. gözlem). Önce Yinelenen Olguları Bul ile denetleyin ya da Toplulaştır kullanın.`);
      cell[ci][t * nv + m] = r[vi[m]] ?? null;
    }
  });
  const ncase = caseFirst.length;
  checkCells(ncase, ii.length + levels.length * nv);
  // yeni değişkenler: <değer>_<indeks>
  const taken = new NameSet(idVars);
  const outVars: Variable[] = ii.map((j) => ({ ...ds.variables[j] }));
  const colNames: string[] = [];
  levels.forEach(([, val], t) => {
    valueVars.forEach((vn, m) => {
      const nm = makeVarName(`${vn}_${String(val)}`, taken, outVars.length + 1);
      taken.add(nm); colNames.push(nm);
      const sv = ds.variables[vi[m]];
      const lab = lvLabel(val) ?? String(val);
      outVars.push({ ...sv, name: nm, label: `${sv.label || sv.name} (${xv.name} = ${lab})` });
      void t;
    });
  });
  const rows: CellValue[][] = cell.map((c, ci) => [
    ...ii.map((j) => ds.rows[caseFirst[ci]][j] ?? null),
    ...c.map((x) => (x === undefined ? null : x)),
  ]);
  const code = [
    `# Olguları değişkenlere çevir (uzun -> geniş): kimlik = ${idVars.map(cm).join(', ')}; indeks = ${cm(spec.indexVar)}`,
    ...(idVars.length > 1 ? [`veri$.kimlik <- do.call(paste, c(veri[${rStrVec(idVars)}], sep = "_"))`] : []),
    `geni <- reshape(veri[c(${[...idVars, spec.indexVar, ...valueVars].map(rString).join(', ')}${idVars.length > 1 ? ', ".kimlik"' : ''})], direction = "wide",`,
    `                idvar = ${idVars.length > 1 ? '".kimlik"' : rString(idVars[0])}, timevar = ${rString(spec.indexVar)}, v.names = ${rStrVec(valueVars)}, sep = "_")`,
    ...(idVars.length > 1 ? ['geni$.kimlik <- NULL'] : []),
    'veri <- geni',
    'rownames(veri) <- NULL',
  ].join('\n');
  return { dataset: { name: ds.name, sourceFile: ds.sourceFile, variables: outVars, rows }, code, note: `${ncase} olgu × ${colNames.length} yeni değişken.` };
}
