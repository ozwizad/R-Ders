// .rders proje dosyası: katı doğrulama. Dosyadan hiçbir şey ÇALIŞTIRILMAZ; editorCode yalnızca editöre konur.
import type { ProjectFile } from '../engine/types.ts';
import { ImportError, MAX_CELLS, MAX_EDIT_ENTRIES, MAX_EDIT_FOOTNOTES, MAX_EDIT_FOOTNOTE_LEN, MAX_EDIT_TEXT, MAX_PROJECT_BYTES, MAX_VARIABLES } from './limits.ts';
import { NameSet, validateVarName } from './names.ts';

export class ProjectError extends ImportError {}
export const fail = (path: string, why: string): never => { throw new ProjectError(`Proje dosyası geçersiz: ${path} ${why}.`); };

export const BAD_KEYS = new Set(['__proto__', 'constructor', 'prototype']);
const MAX_DEPTH = 32;
const MAX_STR = 20_000_000;
const MAX_NODES = 30_000_000;
const MAX_EDITOR = 2_000_000;
const MAX_OUTPUTS = 2000;
const MAX_BLOCKS = 5000;

export type O = Record<string, unknown>;
export const isObj = (x: unknown): x is O => typeof x === 'object' && x !== null && !Array.isArray(x);

/** Tüm JSON ağacı: derinlik, düğüm sayısı, dize boyutu ve tehlikeli anahtarlar. */
export function walk(root: unknown): void {
  let nodes = 0;
  const stack: [unknown, number][] = [[root, 0]];
  while (stack.length) {
    const [v, d] = stack.pop()!;
    if (++nodes > MAX_NODES) fail('dosya', 'çok fazla öğe içeriyor');
    if (d > MAX_DEPTH) fail('dosya', 'çok derin iç içe');
    if (typeof v === 'string') { if (v.length > MAX_STR) fail('dosya', 'aşırı uzun metin içeriyor'); }
    else if (typeof v === 'number') { if (!Number.isFinite(v)) fail('dosya', 'geçersiz sayı içeriyor'); }
    else if (Array.isArray(v)) { for (const x of v) stack.push([x, d + 1]); }
    else if (isObj(v)) {
      for (const k of Object.keys(v)) {
        if (BAD_KEYS.has(k)) fail('dosya', `yasaklı anahtar "${k}" içeriyor`);
        stack.push([v[k], d + 1]);
      }
    } else if (v !== null && typeof v !== 'boolean') fail('dosya', 'desteklenmeyen değer türü içeriyor');
  }
}

export function onlyKeys(o: O, allowed: string[], path: string) {
  for (const k of Object.keys(o)) if (!allowed.includes(k)) fail(path, `bilinmeyen alan "${k.slice(0, 40)}" içeriyor`);
}
export const str = (x: unknown, path: string, max = 100_000): string => {
  if (typeof x !== 'string') return fail(path, 'metin olmalı');
  if (x.length > max) return fail(path, 'çok uzun');
  return x;
};
export const optStr = (x: unknown, path: string, max?: number) => (x === undefined ? undefined : str(x, path, max));
export const num = (x: unknown, path: string): number => (typeof x === 'number' && Number.isFinite(x) ? x : fail(path, 'sayı olmalı'));
export const bool = (x: unknown, path: string): boolean => (typeof x === 'boolean' ? x : fail(path, 'true/false olmalı'));
export const arr = (x: unknown, path: string, max: number): unknown[] => {
  if (!Array.isArray(x)) return fail(path, 'liste olmalı');
  if (x.length > max) return fail(path, 'çok uzun');
  return x;
};
export const obj = (x: unknown, path: string): O => (isObj(x) ? x : fail(path, 'nesne olmalı'));
export const oneOf = <T extends string>(x: unknown, set: readonly T[], path: string): T =>
  (typeof x === 'string' && (set as readonly string[]).includes(x) ? (x as T) : fail(path, `şunlardan biri olmalı: ${set.join(', ')}`));

const MEASURES = ['nominal', 'ordinal', 'scale'] as const;
const ROLES = ['input', 'target', 'both', 'none'] as const;
const COLTYPES = ['text', 'number', 'integer', 'pvalue', 'percent', 'ci'] as const;
const PLOTKINDS = ['histogram', 'bar', 'pie', 'box', 'scatter', 'line', 'qq', 'scree'] as const;

export function checkDataset(x: unknown): void {
  const d = obj(x, 'dataset');
  onlyKeys(d, ['name', 'sourceFile', 'weightVar', 'splitBy', 'variables', 'rows'], 'dataset');
  str(d.name, 'dataset.name', 500);
  optStr(d.sourceFile, 'dataset.sourceFile', 1000);
  const vars = arr(d.variables, 'dataset.variables', MAX_VARIABLES);
  const names = new NameSet();
  vars.forEach((v, i) => {
    const p = `dataset.variables[${i}]`;
    const o = obj(v, p);
    onlyKeys(o, ['name', 'type', 'label', 'valueLabels', 'missing', 'measure', 'decimals', 'width', 'role'], p);
    const nm = str(o.name, `${p}.name`, 200);
    // Y2 (güvenlik): ad R'a veri çerçevesi sütun adı olarak gider; yalnızca harf/rakam/./_ (≤64) kabul edilir.
    // Dosya reddedilir (sessizce düzeltilmez): ters tırnak, $, parantez vb. içeren ad R kodu enjeksiyonu girişimidir.
    const nameErr = validateVarName(nm);
    if (nameErr) fail(`${p}.name`, `geçersiz (${nameErr.replace(/\.$/, '')}); güvenlik nedeniyle dosya açılmadı`);
    if (names.has(nm)) fail(`${p}.name`, `"${nm.slice(0, 64)}" tekrarlanıyor`);
    names.add(nm);
    oneOf(o.type, ['numeric', 'string'] as const, `${p}.type`);
    str(o.label, `${p}.label`, 2000);
    oneOf(o.measure, MEASURES, `${p}.measure`);
    oneOf(o.role, ROLES, `${p}.role`);
    num(o.decimals, `${p}.decimals`);
    num(o.width, `${p}.width`);
    arr(o.valueLabels, `${p}.valueLabels`, 100_000).forEach((l, k) => {
      const lo = obj(l, `${p}.valueLabels[${k}]`);
      onlyKeys(lo, ['value', 'label'], `${p}.valueLabels[${k}]`);
      if (typeof lo.value !== 'string' && typeof lo.value !== 'number') fail(`${p}.valueLabels[${k}].value`, 'sayı ya da metin olmalı');
      str(lo.label, `${p}.valueLabels[${k}].label`, 2000);
    });
    arr(o.missing, `${p}.missing`, 1000).forEach((m, k) => {
      if (typeof m !== 'string' && typeof m !== 'number') fail(`${p}.missing[${k}]`, 'sayı ya da metin olmalı');
    });
  });
  // Olguları Ağırlıklandır / Dosyayı Böl: adlar veri kümesindeki (sayısal) değişkenlere işaret etmeli
  const byName = new Map((d.variables as O[]).map((v) => [String(v.name), v]));
  if (d.weightVar !== undefined) {
    const wv = byName.get(str(d.weightVar, 'dataset.weightVar', 200));
    if (!wv) fail('dataset.weightVar', 'veri kümesinde olmayan bir değişkene işaret ediyor');
    else if (wv.type !== 'numeric') fail('dataset.weightVar', 'sayısal bir değişken olmalı');
  }
  if (d.splitBy !== undefined) {
    const sp = obj(d.splitBy, 'dataset.splitBy');
    onlyKeys(sp, ['vars', 'mode'], 'dataset.splitBy');
    oneOf(sp.mode, ['organize', 'compare'] as const, 'dataset.splitBy.mode');
    const sv = arr(sp.vars, 'dataset.splitBy.vars', 3);
    if (sv.length < 1) fail('dataset.splitBy.vars', 'en az bir değişken içermeli');
    sv.forEach((n, i) => { if (!byName.has(str(n, `dataset.splitBy.vars[${i}]`, 200))) fail(`dataset.splitBy.vars[${i}]`, 'veri kümesinde olmayan bir değişkene işaret ediyor'); });
    if (new Set(sv).size !== sv.length) fail('dataset.splitBy.vars', 'aynı değişken tekrarlanıyor');
  }
  const rows = arr(d.rows, 'dataset.rows', MAX_CELLS);
  if (rows.length * Math.max(1, vars.length) > MAX_CELLS) fail('dataset', `çok büyük (en fazla ${MAX_CELLS} hücre)`);
  const types = (d.variables as O[]).map((v) => v.type);
  rows.forEach((r, i) => {
    const row = arr(r, `dataset.rows[${i}]`, MAX_VARIABLES);
    if (row.length !== vars.length) fail(`dataset.rows[${i}]`, `${vars.length} hücre olmalı, ${row.length} var`);
    for (let j = 0; j < row.length; j++) {
      const c = row[j];
      if (c === null) continue;
      if (types[j] === 'numeric' ? typeof c !== 'number' : typeof c !== 'string') fail(`dataset.rows[${i}][${j}]`, 'değişken türüne uymuyor');
    }
  });
}

function checkCell(c: unknown, path: string): void {
  if (c === null || typeof c === 'string' || typeof c === 'number' || typeof c === 'boolean') return;
  if (Array.isArray(c)) {
    if (c.length !== 2 || c.some((x) => x !== null && typeof x !== 'number')) fail(path, 'aralık hücresi [alt, üst] olmalı');
    return;
  }
  if (isObj(c)) {
    onlyKeys(c, ['v', 'flag'], path);
    if (c.v !== null && typeof c.v !== 'number') fail(`${path}.v`, 'sayı olmalı');
    optStr(c.flag, `${path}.flag`, 20);
    return;
  }
  fail(path, 'geçersiz hücre');
}

function checkBlock(b: unknown, path: string): void {
  const o = obj(b, path);
  switch (o.type) {
    case 'heading':
      onlyKeys(o, ['type', 'text'], path); str(o.text, `${path}.text`, 10_000); return;
    case 'text':
      onlyKeys(o, ['type', 'style', 'text'], path);
      oneOf(o.style, ['apa', 'interpretation', 'note', 'console'] as const, `${path}.style`);
      str(o.text, `${path}.text`, 5_000_000); return;
    case 'assumptions':
      onlyKeys(o, ['type', 'items'], path);
      arr(o.items, `${path}.items`, 1000).forEach((it, k) => {
        const p = `${path}.items[${k}]`;
        const io = obj(it, p);
        onlyKeys(io, ['name', 'statistic', 'p', 'passed', 'message'], p);
        str(io.name, `${p}.name`, 1000); str(io.message, `${p}.message`, 5000); bool(io.passed, `${p}.passed`);
        for (const f of ['statistic', 'p'] as const) if (io[f] !== undefined && io[f] !== null) num(io[f], `${p}.${f}`);
      });
      return;
    case 'table': {
      onlyKeys(o, ['type', 'id', 'title', 'apaNumber', 'columnGroups', 'columnGroups2', 'columns', 'rows', 'footnotes', 'note'], path);
      str(o.id, `${path}.id`, 500); str(o.title, `${path}.title`, 2000);
      if (o.apaNumber !== undefined) num(o.apaNumber, `${path}.apaNumber`);
      optStr(o.note, `${path}.note`, 10_000);
      if (o.footnotes !== undefined) arr(o.footnotes, `${path}.footnotes`, 200).forEach((f, k) => str(f, `${path}.footnotes[${k}]`, 5000));
      if (o.columnGroups !== undefined) arr(o.columnGroups, `${path}.columnGroups`, 200).forEach((g, k) => {
        const go = obj(g, `${path}.columnGroups[${k}]`);
        onlyKeys(go, ['label', 'span'], `${path}.columnGroups[${k}]`);
        str(go.label, `${path}.columnGroups[${k}].label`, 1000); num(go.span, `${path}.columnGroups[${k}].span`);
      });
      if (o.columnGroups2 !== undefined) arr(o.columnGroups2, `${path}.columnGroups2`, 200).forEach((g, k) => {
        const go = obj(g, `${path}.columnGroups2[${k}]`);
        onlyKeys(go, ['label', 'span'], `${path}.columnGroups2[${k}]`);
        str(go.label, `${path}.columnGroups2[${k}].label`, 1000); num(go.span, `${path}.columnGroups2[${k}].span`);
      });
      const cols = arr(o.columns, `${path}.columns`, 2000);
      const keys = new Set<string>();
      cols.forEach((c, k) => {
        const p = `${path}.columns[${k}]`;
        const co = obj(c, p);
        onlyKeys(co, ['key', 'label', 'type', 'digits', 'italic', 'bounded'], p);
        const key = str(co.key, `${p}.key`, 200);
        keys.add(key);
        str(co.label, `${p}.label`, 1000);
        oneOf(co.type, COLTYPES, `${p}.type`);
        if (co.digits !== undefined) num(co.digits, `${p}.digits`);
        if (co.italic !== undefined) bool(co.italic, `${p}.italic`);
        if (co.bounded !== undefined) bool(co.bounded, `${p}.bounded`);
      });
      arr(o.rows, `${path}.rows`, 500_000).forEach((r, k) => {
        const p = `${path}.rows[${k}]`;
        const ro = obj(r, p);
        for (const [key, val] of Object.entries(ro)) {
          if (key === '_group') str(val, `${p}._group`, 1000);
          else if (key === '_indent') num(val, `${p}._indent`);
          else if (key === '_bold') bool(val, `${p}._bold`);
          else checkCell(val, `${p}.${key.slice(0, 40)}`);
        }
      });
      return;
    }
    case 'plot':
      onlyKeys(o, ['type', 'id', 'title', 'kind', 'xLabel', 'yLabel', 'data'], path);
      str(o.id, `${path}.id`, 500); str(o.title, `${path}.title`, 2000);
      oneOf(o.kind, PLOTKINDS, `${path}.kind`);
      optStr(o.xLabel, `${path}.xLabel`, 1000); optStr(o.yLabel, `${path}.yLabel`, 1000);
      obj(o.data, `${path}.data`);
      return;
    default:
      fail(`${path}.type`, 'bilinmeyen blok türü');
  }
}

function checkResult(x: unknown, path: string): void {
  const r = obj(x, path);
  onlyKeys(r, ['analysis', 'title', 'code', 'blocks', 'warnings', 'saved', 'error'], path);
  str(r.analysis, `${path}.analysis`, 200); str(r.title, `${path}.title`, 2000);
  optStr(r.code, `${path}.code`, MAX_EDITOR);
  arr(r.blocks, `${path}.blocks`, MAX_BLOCKS).forEach((b, i) => checkBlock(b, `${path}.blocks[${i}]`));
  if (r.warnings !== undefined) arr(r.warnings, `${path}.warnings`, 1000).forEach((w, i) => {
    const wo = obj(w, `${path}.warnings[${i}]`);
    onlyKeys(wo, ['code', 'message'], `${path}.warnings[${i}]`);
    str(wo.code, `${path}.warnings[${i}].code`, 200); str(wo.message, `${path}.warnings[${i}].message`, 5000);
  });
  if (r.saved !== undefined) {
    const so = obj(r.saved, `${path}.saved`);
    onlyKeys(so, ['columns'], `${path}.saved`);
    arr(so.columns, `${path}.saved.columns`, 1000).forEach((c, i) => {
      const p = `${path}.saved.columns[${i}]`;
      const co = obj(c, p);
      onlyKeys(co, ['name', 'label', 'measure', 'values'], p);
      str(co.name, `${p}.name`, 200); optStr(co.label, `${p}.label`, 2000);
      if (co.measure !== undefined) oneOf(co.measure, MEASURES, `${p}.measure`);
      arr(co.values, `${p}.values`, MAX_CELLS).forEach((v) => { if (v !== null && typeof v !== 'number' && typeof v !== 'string') fail(p, 'değerler sayı/metin/null olmalı'); });
    });
  }
  if (r.error !== undefined) {
    const eo = obj(r.error, `${path}.error`);
    onlyKeys(eo, ['code', 'message', 'trMessage', 'fix'], `${path}.error`);
    str(eo.code, `${path}.error.code`, 100); str(eo.message, `${path}.error.message`, 20_000);
    optStr(eo.trMessage, `${path}.error.trMessage`, 20_000); optStr(eo.fix, `${path}.error.fix`, 20_000);
  }
}

function checkOptions(x: unknown, path: string): void {
  const o = obj(x, path);
  for (const [k, v] of Object.entries(o)) {
    const p = `${path}.${k.slice(0, 40)}`;
    if (typeof v === 'string' || typeof v === 'number' || typeof v === 'boolean') continue;
    if (Array.isArray(v) && v.length <= 1000 && v.every((s) => typeof s === 'string')) continue;
    fail(p, 'geçersiz seçenek değeri');
  }
}

const idxKey = /^\d{1,6}$/;
function strMap(x: unknown, path: string, keyRe: RegExp, max = MAX_EDIT_TEXT): void {
  const o = obj(x, path);
  const ks = Object.keys(o);
  if (ks.length > MAX_EDIT_ENTRIES) fail(path, 'çok fazla düzenleme içeriyor');
  for (const k of ks) { if (!keyRe.test(k)) fail(path, `geçersiz anahtar "${k.slice(0, 20)}"`); str(o[k], `${path}.${k}`, max); }
}
function numMap(x: unknown, path: string, keyRe: RegExp): void {
  const o = obj(x, path);
  const ks = Object.keys(o);
  if (ks.length > MAX_EDIT_ENTRIES) fail(path, 'çok fazla düzenleme içeriyor');
  for (const k of ks) { if (!keyRe.test(k)) fail(path, `geçersiz anahtar "${k.slice(0, 20)}"`); const v = num(o[k], `${path}.${k}`); if (!Number.isInteger(v) || v < 0 || v > 10) fail(`${path}.${k}`, '0-10 arası tam sayı olmalı'); }
}
function idxList(x: unknown, path: string): void {
  arr(x, path, MAX_EDIT_ENTRIES).forEach((v, i) => { if (typeof v !== 'number' || !Number.isInteger(v) || v < 0 || v > 1_000_000) fail(`${path}[${i}]`, 'geçersiz dizin'); });
}
/** Tablo düzenlemeleri (OutputItem.edits): anahtar = blok dizini; yalnızca metin/sayı, sınırlı. */
export function checkEdits(x: unknown, path: string, nBlocks: number): void {
  const eo = obj(x, path);
  const bk = Object.keys(eo);
  if (bk.length > MAX_BLOCKS) fail(path, 'çok fazla tablo düzenlemesi');
  for (const k of bk) {
    if (!idxKey.test(k) || Number(k) >= Math.max(nBlocks, 1)) fail(path, `geçersiz blok dizini "${k.slice(0, 20)}"`);
    const p = `${path}.${k}`;
    const o = obj(eo[k], p);
    onlyKeys(o, ['title', 'headers', 'groups', 'cells', 'colDigits', 'rowDigits', 'hiddenRows', 'hiddenCols', 'footnotes', 'pivot'], p);
    optStr(o.title, `${p}.title`, MAX_EDIT_TEXT);
    if (o.headers !== undefined) strMap(o.headers, `${p}.headers`, idxKey);
    if (o.groups !== undefined) strMap(o.groups, `${p}.groups`, /^[12]:\d{1,6}$/);
    if (o.cells !== undefined) strMap(o.cells, `${p}.cells`, /^\d{1,7},\d{1,6}$/);
    if (o.colDigits !== undefined) numMap(o.colDigits, `${p}.colDigits`, /^[^\u0000]{1,500}$/);
    if (o.rowDigits !== undefined) numMap(o.rowDigits, `${p}.rowDigits`, idxKey);
    if (o.hiddenRows !== undefined) idxList(o.hiddenRows, `${p}.hiddenRows`);
    if (o.hiddenCols !== undefined) idxList(o.hiddenCols, `${p}.hiddenCols`);
    if (o.footnotes !== undefined) arr(o.footnotes, `${p}.footnotes`, MAX_EDIT_FOOTNOTES).forEach((f, i) => str(f, `${p}.footnotes[${i}]`, MAX_EDIT_FOOTNOTE_LEN));
    if (o.pivot !== undefined) bool(o.pivot, `${p}.pivot`);
  }
}

/** Ayrıştırılmış JSON'u doğrular; geçerliyse aynı nesneyi ProjectFile olarak döndürür. */
export function validateProject(x: unknown): ProjectFile {
  walk(x);
  const p = obj(x, 'proje');
  onlyKeys(p, ['format', 'version', 'dataset', 'outputs', 'editorCode', 'savedAt'], 'proje');
  if (p.format !== 'rders') fail('format', '"rders" olmalı (bu bir R-Ders proje dosyası değil)');
  if (p.version !== 1) fail('version', `desteklenmiyor (bu sürüm yalnızca 1'i okur, dosya: ${String(p.version).slice(0, 10)})`);
  checkDataset(p.dataset);
  str(p.editorCode, 'editorCode', MAX_EDITOR);
  str(p.savedAt, 'savedAt', 100);
  arr(p.outputs, 'outputs', MAX_OUTPUTS).forEach((it, i) => {
    const path = `outputs[${i}]`;
    const o = obj(it, path);
    onlyKeys(o, ['id', 'analysisId', 'title', 'opts', 'callCode', 'result', 'createdAt', 'hidden', 'edits'], path);
    str(o.id, `${path}.id`, 200); str(o.analysisId, `${path}.analysisId`, 200); str(o.title, `${path}.title`, 2000);
    optStr(o.callCode, `${path}.callCode`, MAX_EDITOR); str(o.createdAt, `${path}.createdAt`, 100);
    if (o.hidden !== undefined) bool(o.hidden, `${path}.hidden`);
    if (o.opts !== undefined) checkOptions(o.opts, `${path}.opts`);
    checkResult(o.result, `${path}.result`);
    if (o.edits !== undefined) checkEdits(o.edits, `${path}.edits`, (o.result as { blocks?: unknown[] } | undefined)?.blocks?.length ?? 0);
  });
  return p as unknown as ProjectFile;
}

export function saveProject(p: ProjectFile): Blob {
  return new Blob([JSON.stringify(p)], { type: 'application/json' });
}

export async function loadProject(file: File | Blob): Promise<ProjectFile> {
  if (file.size > MAX_PROJECT_BYTES) throw new ProjectError('Proje dosyası çok büyük.');
  let text: string;
  try {
    text = new TextDecoder('utf-8', { fatal: true }).decode(new Uint8Array(await file.arrayBuffer()));
  } catch {
    throw new ProjectError('Proje dosyası geçerli bir UTF-8 metin değil.');
  }
  if (text.charCodeAt(0) === 0xfeff) text = text.slice(1);
  let json: unknown;
  try { json = JSON.parse(text); } catch { throw new ProjectError('Proje dosyası geçerli bir JSON değil (bozuk olabilir).'); }
  return validateProject(json);
}
