// Ders paketi (.rders, format "rders-ders"): katı doğrulama (docs/ders-paketi.md, K25).
// Paket güvenilmeyen girdidir: hiçbir şey çalıştırılmaz; rCode yalnızca gösterilir; tüm metin düz metindir.
import type { AnalysisOptions, Catalog, Dataset, LessonCheck, LessonIndexEntry, LessonItem, LessonPack, LessonStep, ProjectFile } from '../engine/types.ts';
import katalog from '../generated/katalog.json';
import { ImportError, MAX_CELLS, MAX_PROJECT_BYTES } from './limits.ts';
import { validateVarName } from './names.ts';
import {
  ProjectError, arr, checkDataset, fail, isObj, num, obj, onlyKeys, oneOf, optStr, str, validateProject, walk, type O,
} from './project.ts';

export class LessonError extends ImportError {}

export const LESSON_LIMITS = {
  items: 200, steps: 30, datasets: 50, notes: 30, rCode: 30, expected: 100,
  title: 300, section: 200, description: 3000, text: 20_000, step: 2000, note: 5000, hyp: 2000,
  check: 50, checkKey: 200, checkValue: 1e12, checkTol: 1e6,
  codeTitle: 200, code: 200_000, expLabel: 300, expValue: 1000, answer: 20_000, label: 100, textOpt: 1000, optList: 1000,
} as const;
const ID_RE = /^[a-z0-9_]{1,40}$/;
const ALPHAS = [0.001, 0.01, 0.05, 0.1];

const defaultCatalog = katalog as unknown as Catalog;
const has = (o: object, k: string) => Object.prototype.hasOwnProperty.call(o, k);

/** Türkçe hata iletisi öneki: ortak denetleyiciler "Proje dosyası" der. */
function relabel(e: unknown, ctx?: string): never {
  if (e instanceof ProjectError) {
    let m = e.message.replace(/^Proje dosyası geçersiz/, 'Ders paketi geçersiz');
    if (ctx) m = m.replace('geçersiz: dataset', `geçersiz: ${ctx}`);
    throw new LessonError(m);
  }
  throw e;
}
const lfail = (path: string, why: string): never => { throw new LessonError(`Ders paketi geçersiz: ${path} ${why}.`); };

/** action.opts'u katalogdaki analize karşı denetler; sorun varsa Türkçe neden, yoksa null. Temiz kopyayı `out`a yazar. */
function checkAction(a: unknown, cat: Catalog): { value: NonNullable<LessonStep['action']> } | { reason: string } {
  if (!isObj(a)) return { reason: 'action nesne olmalı' };
  for (const k of Object.keys(a)) if (!['analysis', 'opts', 'label'].includes(k)) return { reason: `bilinmeyen alan "${k.slice(0, 40)}"` };
  const id = a.analysis;
  if (typeof id !== 'string' || !has(cat.analyses, id)) return { reason: `analiz "${String(id).slice(0, 60)}" katalogda yok` };
  const an = cat.analyses[id];
  if (!isObj(a.opts)) return { reason: 'opts nesne olmalı' };
  let label: string | undefined;
  if (a.label !== undefined) {
    if (typeof a.label !== 'string' || a.label.length > LESSON_LIMITS.label) return { reason: 'label metin olmalı (≤ 100 karakter)' };
    label = a.label;
  }
  const slots = new Map(an.slots.map((s) => [s.id, s]));
  const options = new Map(an.options.map((o) => [o.id, o]));
  const clean: AnalysisOptions = {};
  const seen = new Set<string>();
  for (const [k, v] of Object.entries(a.opts)) {
    const slot = slots.get(k);
    const opt = options.get(k);
    if (slot) {
      if (!Array.isArray(v) || !v.every((x) => typeof x === 'string')) return { reason: `"${k}" değişken adları listesi olmalı` };
      if (v.length > slot.max) return { reason: `"${k}" en çok ${slot.max} değişken alır` };
      for (const n of v as string[]) {
        if (validateVarName(n)) return { reason: `"${k}" içinde geçersiz değişken adı` };
        if (seen.has(n.toLocaleLowerCase('tr'))) return { reason: `"${n}" birden fazla kutuda` };
        seen.add(n.toLocaleLowerCase('tr'));
      }
      clean[k] = [...(v as string[])];
    } else if (opt) {
      switch (opt.type) {
        case 'bool':
          if (typeof v !== 'boolean') return { reason: `"${k}" true/false olmalı` };
          clean[k] = v; break;
        case 'number':
          if (typeof v !== 'number' || !Number.isFinite(v) || (opt.min !== undefined && v < opt.min) || (opt.max !== undefined && v > opt.max)) return { reason: `"${k}" ${opt.min ?? ''}–${opt.max ?? ''} aralığında bir sayı olmalı` };
          clean[k] = v; break;
        case 'text':
          if (typeof v !== 'string' || v.length > LESSON_LIMITS.textOpt) return { reason: `"${k}" metin olmalı` };
          clean[k] = v; break;
        case 'enum':
          if (typeof v !== 'string' || !(opt.choices ?? []).some((c) => c[0] === v)) return { reason: `"${k}" değeri seçenekler arasında değil` };
          clean[k] = v; break;
        case 'multi':
          if (!Array.isArray(v) || v.length > LESSON_LIMITS.optList || !v.every((x) => typeof x === 'string' && (opt.choices ?? []).some((c) => c[0] === x))) return { reason: `"${k}" değerleri seçenekler arasında olmalı` };
          clean[k] = [...(v as string[])]; break;
        default: return { reason: `"${k}" desteklenmeyen seçenek türü` };
      }
    } else return { reason: `"${k.slice(0, 40)}" bu analizin slot/seçeneği değil` };
  }
  return { value: { analysis: id, opts: clean, ...(label !== undefined ? { label } : {}) } };
}

export interface LessonLoad { pack: LessonPack; warnings: string[] }

/** Ayrıştırılmış JSON'u doğrular. Bozuk yapı: LessonError. Uymayan action: atılır, uyarı listesine yazılır. */
export function validateLesson(x: unknown, cat: Catalog = defaultCatalog): LessonLoad {
  try { return validateInner(x, cat); } catch (e) { return relabel(e); }
}

function validateInner(x: unknown, cat: Catalog): LessonLoad {
  walk(x);
  const p = obj(x, 'paket');
  onlyKeys(p, ['format', 'version', 'title', 'course', 'author', 'description', 'datasets', 'items'], 'paket');
  if (p.format !== 'rders-ders') fail('format', '"rders-ders" olmalı (bu bir ders paketi değil)');
  if (p.version !== 1) fail('version', `desteklenmiyor (bu sürüm yalnızca 1'i okur, dosya: ${String(p.version).slice(0, 10)})`);
  const L = LESSON_LIMITS;
  const title = str(p.title, 'title', L.title);
  if (!title.trim()) fail('title', 'boş olamaz');
  const course = optStr(p.course, 'course', L.title);
  const author = optStr(p.author, 'author', L.title);
  const description = optStr(p.description, 'description', L.description);

  // Veri kümeleri
  const dsObj = obj(p.datasets, 'datasets');
  const dsKeys = Object.keys(dsObj);
  if (dsKeys.length > L.datasets) fail('datasets', `çok fazla (en fazla ${L.datasets})`);
  let cells = 0;
  const datasets: Record<string, Dataset> = {};
  const varNames = new Map<string, Set<string>>();
  for (const k of dsKeys) {
    if (!ID_RE.test(k)) fail(`datasets.${k.slice(0, 40)}`, 'anahtar [a-z0-9_] ve en çok 40 karakter olmalı');
    try { checkDataset(dsObj[k]); } catch (e) { relabel(e, `datasets.${k}`); }
    const d = dsObj[k] as unknown as Dataset;
    cells += d.rows.length * Math.max(1, d.variables.length);
    if (cells > MAX_CELLS) fail('datasets', `toplam çok büyük (en fazla ${MAX_CELLS} hücre)`);
    datasets[k] = d;
    varNames.set(k, new Set(d.variables.map((v) => v.name.toLocaleLowerCase('tr'))));
  }

  // Sorular
  const rawItems = arr(p.items, 'items', L.items);
  if (rawItems.length < 1) fail('items', 'en az 1 öğe içermeli');
  const ids = new Set<string>();
  const warnings: string[] = [];
  const items: LessonItem[] = rawItems.map((ri, i) => {
    const path = `items[${i}]`;
    const o = obj(ri, path);
    onlyKeys(o, ['id', 'kind', 'title', 'section', 'text', 'hypotheses', 'alpha', 'dataset', 'steps', 'rCode', 'notes', 'expected', 'check', 'answer'], path);
    const id = str(o.id, `${path}.id`, 40);
    if (!ID_RE.test(id)) fail(`${path}.id`, 'yalnızca [a-z0-9_] ve en çok 40 karakter olabilir');
    if (ids.has(id)) fail(`${path}.id`, `"${id}" tekrarlanıyor`);
    ids.add(id);
    const item: LessonItem = {
      id,
      kind: oneOf(o.kind, ['soru', 'ornek'] as const, `${path}.kind`),
      title: str(o.title, `${path}.title`, L.title),
      text: str(o.text, `${path}.text`, L.text),
      steps: [],
    };
    if (!item.title.trim()) fail(`${path}.title`, 'boş olamaz');
    const section = optStr(o.section, `${path}.section`, L.section);
    if (section !== undefined) item.section = section;
    if (o.hypotheses !== undefined) {
      const h = obj(o.hypotheses, `${path}.hypotheses`);
      onlyKeys(h, ['h0', 'h1'], `${path}.hypotheses`);
      item.hypotheses = { h0: str(h.h0, `${path}.hypotheses.h0`, L.hyp), h1: str(h.h1, `${path}.hypotheses.h1`, L.hyp) };
    }
    if (o.alpha !== undefined) {
      const a = num(o.alpha, `${path}.alpha`);
      if (!ALPHAS.includes(a)) fail(`${path}.alpha`, `şunlardan biri olmalı: ${ALPHAS.join(', ')}`);
      item.alpha = a;
    }
    if (o.dataset !== undefined) {
      const d = str(o.dataset, `${path}.dataset`, 40);
      if (!has(datasets, d)) fail(`${path}.dataset`, `"${d.slice(0, 40)}" paketin veri kümeleri arasında yok`);
      item.dataset = d;
    }
    const steps = arr(o.steps, `${path}.steps`, L.steps);
    item.steps = steps.map((rs, j) => {
      const sp = `${path}.steps[${j}]`;
      const so = obj(rs, sp);
      onlyKeys(so, ['text', 'action'], sp);
      const step: LessonStep = { text: str(so.text, `${sp}.text`, L.step) };
      if (so.action !== undefined) {
        const r = checkAction(so.action, cat);
        if ('reason' in r) warnings.push(`"${item.title.slice(0, 60)}" ${j + 1}. adım: ${r.reason}; analiz düğmesi kaldırıldı.`);
        else {
          step.action = r.value;
          // Değişken bu sorunun veri kümesinde yoksa düğme arayüzde devre dışı kalır; burada yalnızca uyarı.
          if (item.dataset) {
            const names = varNames.get(item.dataset)!;
            const slotIds = new Set(cat.analyses[r.value.analysis].slots.map((s) => s.id));
            const miss: string[] = [];
            for (const [k, v] of Object.entries(r.value.opts)) if (slotIds.has(k) && Array.isArray(v)) for (const n of v) if (!names.has(n.toLocaleLowerCase('tr'))) miss.push(n);
            if (miss.length) warnings.push(`"${item.title.slice(0, 60)}" ${j + 1}. adım: veride bulunmayan değişken: ${miss.slice(0, 5).join(', ')}.`);
          }
        }
      }
      return step;
    });
    if (o.rCode !== undefined) {
      item.rCode = arr(o.rCode, `${path}.rCode`, L.rCode).map((rc, k) => {
        const rp = `${path}.rCode[${k}]`;
        const ro = obj(rc, rp);
        onlyKeys(ro, ['title', 'code'], rp);
        return { title: str(ro.title, `${rp}.title`, L.codeTitle), code: str(ro.code, `${rp}.code`, L.code) };
      });
    }
    if (o.notes !== undefined) item.notes = arr(o.notes, `${path}.notes`, L.notes).map((n, k) => str(n, `${path}.notes[${k}]`, L.note));
    if (o.expected !== undefined) {
      item.expected = arr(o.expected, `${path}.expected`, L.expected).map((e, k) => {
        const ep = `${path}.expected[${k}]`;
        const eo = obj(e, ep);
        onlyKeys(eo, ['label', 'value'], ep);
        return { label: str(eo.label, `${ep}.label`, L.expLabel), value: str(eo.value, `${ep}.value`, L.expValue) };
      });
    }
    if (o.check !== undefined) {
      const list: LessonCheck[] = [];
      arr(o.check, `${path}.check`, L.check).forEach((c, k) => {
        const cp = `${path}.check[${k}]`;
        const co = obj(c, cp);
        onlyKeys(co, ['analysis', 'table', 'row', 'column', 'value', 'tol', 'label'], cp);
        const analysis = str(co.analysis, `${cp}.analysis`, 60);
        const column = str(co.column, `${cp}.column`, L.checkKey);
        if (!column.trim()) fail(`${cp}.column`, 'boş olamaz');
        const label = str(co.label, `${cp}.label`, L.expLabel);
        if (!label.trim()) fail(`${cp}.label`, 'boş olamaz');
        const value = num(co.value, `${cp}.value`);
        if (!Number.isFinite(value) || Math.abs(value) > L.checkValue) fail(`${cp}.value`, `sonlu bir sayı olmalı (|değer| ≤ ${L.checkValue})`);
        const ck: LessonCheck = { analysis, column, value, label };
        const table = optStr(co.table, `${cp}.table`, L.checkKey);
        if (table !== undefined && table.trim()) ck.table = table;
        const row = optStr(co.row, `${cp}.row`, L.checkKey);
        if (row !== undefined && row.trim()) ck.row = row;
        if (co.tol !== undefined) {
          const tol = num(co.tol, `${cp}.tol`);
          if (!Number.isFinite(tol) || tol < 0 || tol > L.checkTol) fail(`${cp}.tol`, `0 ile ${L.checkTol} arasında olmalı`);
          ck.tol = tol;
        }
        // Katalogda olmayan analiz: kontrol atılır, paket yine açılır (action ile aynı kural).
        if (!has(cat.analyses, analysis)) { warnings.push(`"${item.title.slice(0, 60)}" ${k + 1}. kontrol: analiz "${analysis.slice(0, 60)}" katalogda yok; kontrol kaldırıldı.`); return; }
        list.push(ck);
      });
      if (list.length) item.check = list;
    }
    const answer = optStr(o.answer, `${path}.answer`, L.answer);
    if (answer !== undefined) item.answer = answer;
    return item;
  });

  const pack: LessonPack = { format: 'rders-ders', version: 1, title, datasets, items };
  if (course !== undefined) pack.course = course;
  if (author !== undefined) pack.author = author;
  if (description !== undefined) pack.description = description;
  return { pack, warnings };
}

/** Kaydetmeden önce doğrular (bozuk paket yazılmaz). */
export function saveLesson(p: LessonPack): Blob {
  const { pack } = validateLesson(JSON.parse(JSON.stringify(p)));
  return new Blob([JSON.stringify(pack)], { type: 'application/json' });
}

async function readJsonBlob(file: { size: number; arrayBuffer(): Promise<ArrayBuffer> }, what: string): Promise<unknown> {
  if (file.size > MAX_PROJECT_BYTES) throw new LessonError(`${what} çok büyük.`);
  let text: string;
  try {
    text = new TextDecoder('utf-8', { fatal: true }).decode(new Uint8Array(await file.arrayBuffer()));
  } catch {
    throw new LessonError(`${what} geçerli bir UTF-8 metin değil.`);
  }
  if (text.charCodeAt(0) === 0xfeff) text = text.slice(1);
  try { return JSON.parse(text); } catch { throw new LessonError(`${what} geçerli bir JSON değil (bozuk olabilir).`); }
}

export async function loadLesson(file: { size: number; arrayBuffer(): Promise<ArrayBuffer> }): Promise<LessonLoad> {
  return validateLesson(await readJsonBlob(file, 'Ders paketi'));
}

export type RdersFile = { kind: 'project'; project: ProjectFile } | { kind: 'lesson'; pack: LessonPack; warnings: string[] };

/** .rders dosyası: üst düzey "format" alanına göre proje ya da ders paketi. */
export async function parseRdersFile(file: { size: number; arrayBuffer(): Promise<ArrayBuffer> }): Promise<RdersFile> {
  const json = await readJsonBlob(file, 'Dosya');
  if (isObj(json) && json.format === 'rders-ders') {
    const r = validateLesson(json);
    return { kind: 'lesson', pack: r.pack, warnings: r.warnings };
  }
  return { kind: 'project', project: validateProject(json) };
}

// ---------- Uygulama içi hazır paketler (public/dersler) ----------
const FILE_RE = /^[A-Za-z0-9_][A-Za-z0-9_.-]{0,79}\.rders$/;

export function parseLessonIndex(x: unknown): LessonIndexEntry[] {
  if (!Array.isArray(x)) throw new LessonError('Ders paketi listesi geçersiz: liste olmalı.');
  if (x.length > 100) throw new LessonError('Ders paketi listesi geçersiz: çok uzun.');
  const out: LessonIndexEntry[] = [];
  for (const e of x) {
    if (!isObj(e) || typeof e.file !== 'string' || !FILE_RE.test(e.file) || e.file.includes('..')) continue; // bozuk satır atlanır
    const s = (v: unknown, max: number) => (typeof v === 'string' ? v.slice(0, max) : '');
    const n = typeof e.items === 'number' && Number.isFinite(e.items) ? Math.max(0, Math.min(LESSON_LIMITS.items, Math.trunc(e.items))) : 0;
    out.push({ file: e.file, title: s(e.title, LESSON_LIMITS.title) || e.file, course: s(e.course, LESSON_LIMITS.title), description: s(e.description, LESSON_LIMITS.description), items: n });
  }
  return out;
}

const base = () => ((import.meta as unknown as { env?: { BASE_URL?: string } }).env?.BASE_URL ?? '/');

/** Aynı origin'den (connect-src 'self') hazır paket listesi. Bulunamazsa/bozuksa boş liste. */
export async function fetchLessonIndex(): Promise<LessonIndexEntry[]> {
  try {
    const r = await fetch(`${base()}dersler/index.json`, { credentials: 'omit', cache: 'no-cache' });
    if (!r.ok) return [];
    return parseLessonIndex(await r.json());
  } catch { return []; }
}

export async function fetchLessonPack(file: string): Promise<LessonLoad> {
  if (!FILE_RE.test(file) || file.includes('..')) throw new LessonError('Geçersiz ders paketi dosya adı.');
  let r: Response;
  try { r = await fetch(`${base()}dersler/${file}`, { credentials: 'omit' }); } catch { throw new LessonError('Ders paketi indirilemedi.'); }
  if (!r.ok) throw new LessonError('Ders paketi bulunamadı.');
  return loadLesson(await r.blob());
}
