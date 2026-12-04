// Menü seçimlerinden, editörde gösterilen Türkçe yorum satırlı R kodunu üretir (K16/K18/K24).
import type { AnalysisOptions, Catalog, Dataset } from '../engine/types.ts';
import katalogJson from '../generated/katalog.json' with { type: 'json' };
import { commentText, rBool, rNumber, rString, rStringVector } from './rstring.ts';

export * from './rstring.ts';

const catalog = katalogJson as unknown as Catalog;
const KEY_RE = /^[a-z][a-z0-9_]*$/;

function valueCode(v: unknown): string | null {
  if (typeof v === 'boolean') return rBool(v);
  if (typeof v === 'number') return Number.isFinite(v) ? rNumber(v) : null;
  if (typeof v === 'string') return rString(v);
  if (Array.isArray(v)) {
    const s = v.filter((x): x is string => typeof x === 'string');
    return s.length ? rStringVector(s) : null;
  }
  return null;
}

const same = (a: unknown, b: unknown) => JSON.stringify(a) === JSON.stringify(b);

/**
 * `sonuc <- rders_run("<id>", veri, list(...))` çağrısını yorumlarıyla üretir.
 * `ds` verilirse (isteğe bağlı) veri hakkında bilgi yorumu eklenir; veri değerleri koda GİRMEZ.
 */
export function generateRunCode(id: string, opts: AnalysisOptions, ds?: Dataset | null, cat: Catalog = catalog): string {
  if (!Object.prototype.hasOwnProperty.call(cat.analyses, id) || !KEY_RE.test(id)) throw new Error(`Bilinmeyen analiz: ${commentText(id).slice(0, 40)}`);
  const a = cat.analyses[id];
  const lines: string[] = [];
  const bar = '# ' + '─'.repeat(58);
  lines.push(bar, `# ${commentText(a.title)}`, `# ${commentText(a.help)}`, bar);
  if (ds) {
    lines.push(`# Veri: "veri" adlı data.frame (${ds.rows.length} gözlem, ${ds.variables.length} değişken).`);
    lines.push('# Ölçek düzeyleri uygulanmıştır: scale -> sayı, ordinal -> sıralı faktör, nominal -> faktör;');
    lines.push('# tanımlı eksik değer kodları NA yapılmıştır.');
  }
  lines.push('# Belirtilmeyen seçenekler varsayılan değerlerini kullanır.', '');

  const entries: string[] = [];
  const o = opts as Record<string, unknown>;
  for (const s of a.slots) {
    if (!KEY_RE.test(s.id)) continue;
    const c = valueCode(o[s.id]);
    if (c !== null) entries.push(`${s.id} = ${c}`);
  }
  for (const op of a.options) {
    if (!KEY_RE.test(op.id)) continue;
    const v = o[op.id];
    if (v === undefined || v === null || same(v, op.default)) continue;
    if (typeof v === 'string' && v === '' && (op.default === '' || op.default === undefined)) continue;
    const c = valueCode(v);
    if (c !== null) entries.push(`${op.id} = ${c}`);
  }
  if (entries.length === 0) lines.push(`sonuc <- rders_run(${rString(id)}, veri, list())`);
  else {
    lines.push(`sonuc <- rders_run(${rString(id)}, veri, list(`);
    entries.forEach((e, i) => lines.push(`  ${e}${i < entries.length - 1 ? ',' : ''}`));
    lines.push('))');
  }
  lines.push('cat(sonuc)', '');
  return lines.join('\n');
}

/** Çıktı penceresinde gösterilecek tek satırlık çağrı metni. */
export function generateCallCode(id: string, opts: AnalysisOptions, cat: Catalog = catalog): string {
  const full = generateRunCode(id, opts, null, cat);
  const i = full.indexOf('sonuc <-');
  return full.slice(i, full.indexOf('\ncat(sonuc)')).trim();
}
