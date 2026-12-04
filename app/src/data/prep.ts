// Olguları Ağırlıklandır ve Dosyayı Böl (SPSS WEIGHT / SPLIT FILE). Saf işlevler; hata = DataError.
// Gerçek iş R tarafında yapılır (r/R/blocks.R: rders_apply_weight, rders_run_split); burası ayar, doğrulama,
// motora geçirilecek seçenekler ve üretilen R koduna ekleme satırlarıdır. Sözleşme: docs/json-sozlesmesi.md "Ağırlık ve dosya bölme (v0.3)".
import type { Dataset, SplitSpec, Variable } from '../engine/types.ts';
import { DataError } from './transforms.ts';
import { rString, rStringVector } from '../codegen/rstring.ts';

import { dataPrepOpts, MAX_SPLIT_VARS } from './refs.ts';
export { dataPrepOpts, MAX_SPLIT_VARS };
const fold = (s: string) => s.toLocaleLowerCase('tr');
const findVar = (ds: Dataset, name: string): Variable | undefined => ds.variables.find((v) => v.name === name);

/** Olguları Ağırlıklandır: name = null ağırlığı kapatır. Ağırlık değişkeni sayısal olmalıdır. */
export function setWeight(ds: Dataset, name: string | null): Dataset {
  if (name === null) { const { weightVar: _w, ...rest } = ds; void _w; return rest; }
  const v = findVar(ds, name);
  if (!v) throw new DataError(`"${String(name).slice(0, 64)}" adlı değişken bulunamadı.`);
  if (v.type !== 'numeric') throw new DataError(`Ağırlık değişkeni sayısal olmalı; "${v.name}" metin türünde.`);
  return { ...ds, weightVar: v.name };
}

/** Dosyayı Böl: spec = null bölmeyi kapatır; 1-3 benzersiz değişken. */
export function setSplit(ds: Dataset, spec: SplitSpec | null): Dataset {
  if (spec === null) { const { splitBy: _s, ...rest } = ds; void _s; return rest; }
  if (!Array.isArray(spec.vars) || spec.vars.length < 1) throw new DataError('Dosyayı bölmek için en az bir değişken seçin.');
  if (spec.vars.length > MAX_SPLIT_VARS) throw new DataError(`En fazla ${MAX_SPLIT_VARS} bölme değişkeni seçilebilir.`);
  if (spec.mode !== 'organize' && spec.mode !== 'compare') throw new DataError('Bölme kipi geçersiz.');
  const seen = new Set<string>();
  for (const n of spec.vars) {
    if (!findVar(ds, n)) throw new DataError(`"${String(n).slice(0, 64)}" adlı değişken bulunamadı.`);
    if (seen.has(fold(n))) throw new DataError(`"${n}" iki kez seçilmiş.`);
    seen.add(fold(n));
  }
  return { ...ds, splitBy: { vars: spec.vars.slice(), mode: spec.mode } };
}

export interface SplitGroup { label: string; n: number }

/** Önizleme: bölme değişkenlerine göre grup etiketleri ve gözlem sayıları (eksik değerliler hariç). */
export function previewSplit(ds: Dataset, vars: string[], maxGroups = 200): { groups: SplitGroup[]; missing: number; truncated: boolean } {
  const idx = vars.map((n) => ds.variables.findIndex((v) => v.name === n));
  if (idx.some((i) => i < 0) || !idx.length) return { groups: [], missing: 0, truncated: false };
  const coll = new Intl.Collator('tr');
  const map = new Map<string, { keys: (number | string)[]; n: number }>();
  let missing = 0;
  for (const r of ds.rows) {
    const keys: (number | string)[] = [];
    let bad = false;
    idx.forEach((j) => {
      const x = r[j];
      const v = ds.variables[j];
      if (x === null || x === undefined || (typeof x === 'string' && x.trim() === '') || v.missing.some((m) => (typeof x === 'number' ? Number(m) === x : String(m).trimEnd() === x.trimEnd()))) bad = true;
      else keys.push(x);
    });
    if (bad) { missing++; continue; }
    const k = JSON.stringify(keys);
    const e = map.get(k);
    if (e) e.n++; else map.set(k, { keys, n: 1 });
  }
  const arr = [...map.values()].sort((a, b) => {
    for (let i = 0; i < idx.length; i++) {
      const x = a.keys[i], y = b.keys[i];
      const c = typeof x === 'number' && typeof y === 'number' ? x - y : coll.compare(String(x), String(y));
      if (c !== 0) return c;
    }
    return 0;
  });
  const lab = (j: number, x: number | string) => {
    const v = ds.variables[j];
    const hit = v.valueLabels.find((l) => (typeof x === 'number' ? Number(l.value) === x : String(l.value).trimEnd() === x.trimEnd()));
    return hit ? hit.label : String(x);
  };
  const groups = arr.slice(0, maxGroups).map((g) => ({ label: idx.map((j, i) => `${ds.variables[j].name} = ${lab(j, g.keys[i])}`).join(', '), n: g.n }));
  return { groups, missing, truncated: arr.length > maxGroups };
}

/**
 * generateRunCode çıktısına ağırlık ve bölme ekler (K18: kod kendi başına çalışır).
 * Ağırlık: `veri_a` oluşturulur (yinelenen çalıştırmada `veri` bozulmaz) ve çağrı onu kullanır.
 * Bölme: `.split` / `.split_mode` seçenekleri eklenir (rders_run her grup için ayrı çalıştırır); eşdeğer split() döngüsü yorum olarak gösterilir.
 */
export function wrapRunCode(code: string, ds: Dataset | null): string {
  const o = dataPrepOpts(ds);
  const w = o['.weight'] as string | undefined;
  const sp = o['.split'] as string[] | undefined;
  if (!w && !sp) return code;
  const i = code.indexOf('sonuc <- rders_run(');
  if (i < 0) return code;
  const head = code.slice(0, i);
  let call = code.slice(i);
  const pre: string[] = [];
  let dataName = 'veri';
  if (w) {
    dataName = 'veri_a';
    pre.push(
      `# Olguları ağırlıklandır: ${rString(w).slice(1, -1).replace(/[\r\n]/g, ' ')}`,
      '# Satırlar yuvarlanmış ağırlık kadar çoğaltılır; ağırlığı eksik / 0 / negatif olanlar düşer.',
      `agirlik <- round(veri[[${rString(w)}]])`,
      'agirlik[is.na(agirlik) | agirlik < 0] <- 0',
      'veri_a <- veri[rep(seq_len(nrow(veri)), agirlik), , drop = FALSE]',
      '',
    );
    call = call.replace(/^(sonuc <- rders_run\("[a-z0-9_]+", )veri,/, (_m, a: string) => `${a}${dataName},`);
  }
  if (sp) {
    const mode = o['.split_mode'] as string;
    const modeTr = mode === 'compare' ? 'grupları karşılaştır' : 'çıktıyı gruplara göre düzenle';
    const keyList = sp.map((n) => `${dataName}[[${rString(n)}]]`).join(', ');
    pre.push(
      `# Dosyayı böl (${modeTr}): analiz her grup için ayrı çalışır, çıktı grup başlıklarıyla birleşir.`,
      '# Elle karşılığı (yorumu kaldırıp çalıştırabilirsiniz):',
      `#   gruplar <- split(${dataName}, list(${keyList}), drop = TRUE)`,
      '#   for (ad in names(gruplar)) { cat("\\n== ", ad, " ==\\n"); cat(rders_run("<analiz>", droplevels(gruplar[[ad]]), list(...))) }',
      '',
    );
    const extra = `.split = ${rStringVector(sp)}, .split_mode = ${rString(mode)}`;
    if (/list\(\)\)\n/.test(call)) call = call.replace('list())', () => `list(${extra}))`);
    else call = call.replace(/\n\)\)(\n|$)/, (_m, tail: string) => `,\n  ${extra}\n))${tail}`);
  }
  return head + pre.join('\n') + '\n' + call;
}

/** Olguları Ağırlıklandır penceresindeki "Kodu Yapıştır" için bağımsız R kodu. */
export function weightCode(name: string): string {
  return [
    `# Olguları ağırlıklandır: ${name.replace(/[\r\n]/g, ' ')}`,
    '# Satırlar yuvarlanmış ağırlık kadar çoğaltılır; ağırlığı eksik / 0 / negatif olanlar düşer.',
    `agirlik <- round(veri[[${rString(name)}]])`,
    'agirlik[is.na(agirlik) | agirlik < 0] <- 0',
    'veri <- veri[rep(seq_len(nrow(veri)), agirlik), , drop = FALSE]',
    'rownames(veri) <- NULL',
  ].join('\n');
}

/** Dosyayı Böl penceresindeki "Kodu Yapıştır" için R kodu (split + döngü). */
export function splitCode(vars: string[], mode: 'organize' | 'compare'): string {
  const keys = vars.map((n) => `veri[[${rString(n)}]]`).join(', ');
  return [
    `# Dosyayı böl: ${vars.join(', ')} (${mode === 'compare' ? 'grupları karşılaştır' : 'çıktıyı gruplara göre düzenle'})`,
    '# Bundan sonraki analizi her grup için ayrı çalıştırın:',
    `gruplar <- split(veri, list(${keys}), drop = TRUE)`,
    'for (ad in names(gruplar)) {',
    '  cat("\\n==== ", ad, " ====\\n")',
    '  d <- droplevels(gruplar[[ad]])',
    '  # buraya analizi yazın, ör.  print(summary(d))',
    '}',
  ].join('\n');
}
