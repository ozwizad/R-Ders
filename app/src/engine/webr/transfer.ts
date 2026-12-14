// Veri kümesi -> R data.frame aktarımı (K24): değerler ASLA R kod metnine yazılmaz.
// Bu dosya hem Web Worker'da hem Node smoke testinde (scripts/smoke-webr.mjs) kullanılır:
// yalnızca `import type` kullanır, çalışma zamanı bağımlılığı yoktur.
import type { CellValue, Dataset, Variable } from '../types.ts';

export type ColKind = 'numeric' | 'factor' | 'ordered';

export interface PreparedColumn {
  name: string;
  kind: ColKind;
  /** numeric: değerler (eksik = null). factor/ordered: 1 tabanlı düzey kodu (eksik = null). */
  values: (number | null)[];
  /** factor/ordered için düzey etiketleri (değere göre sıralı, benzersiz). */
  levels: string[];
}

export interface PreparedData {
  nrow: number;
  columns: PreparedColumn[];
}

const collator = (() => {
  try { return new Intl.Collator('tr'); } catch { return null; }
})();
const cmpStr = (a: string, b: string) => (collator ? collator.compare(a, b) : a < b ? -1 : a > b ? 1 : 0);

function isUserMissing(v: Variable, x: number | string): boolean {
  for (const m of v.missing) {
    if (typeof x === 'number') {
      if (typeof m === 'number' ? m === x : Number(m) === x && String(m).trim() !== '') return true;
    } else if (String(m).trimEnd() === x.trimEnd()) return true;
  }
  return false;
}

/** Hücreyi (kullanıcı eksik kodları uygulanmış) temiz değere çevirir; eksik = null. */
function cleanCell(v: Variable, c: CellValue | undefined): number | string | null {
  if (c === null || c === undefined) return null;
  if (v.type === 'numeric') {
    const n = typeof c === 'number' ? c : Number(String(c).replace(',', '.'));
    if (!Number.isFinite(n) || (typeof c === 'string' && c.trim() === '')) return null;
    return isUserMissing(v, n) ? null : n;
  }
  const s = typeof c === 'string' ? c : String(c);
  if (s.trim() === '') return null;
  return isUserMissing(v, s) ? null : s;
}

function fmtNum(n: number): string {
  return Object.is(n, -0) ? '0' : String(n);
}

export function prepareTransfer(ds: Dataset): PreparedData {
  const nrow = ds.rows.length;
  const columns: PreparedColumn[] = ds.variables.map((v, j) => {
    const raw: (number | string | null)[] = new Array(nrow);
    for (let i = 0; i < nrow; i++) raw[i] = cleanCell(v, ds.rows[i]?.[j]);

    // Ağırlık değişkeni ölçeği ne olursa olsun sayısal gider (R tarafında round(w) ile satır çoğaltılır).
    const treatAsNumber = v.type === 'numeric' && (v.measure === 'scale' || v.name === ds.weightVar);
    if (treatAsNumber) {
      return { name: v.name, kind: 'numeric', values: raw.map((x) => (typeof x === 'number' ? x : null)), levels: [] };
    }

    // nominal / ordinal (ve metin değişkenleri): düzeyler değere göre sıralı, etiketler valueLabels'tan
    const labelOf = new Map<string, string>();
    for (const vl of v.valueLabels) {
      labelOf.set(v.type === 'numeric' ? 'n:' + fmtNum(Number(vl.value)) : 's:' + String(vl.value).trimEnd(), vl.label);
    }
    const distinct = new Map<string, number | string>();
    for (const x of raw) {
      if (x === null) continue;
      const key = typeof x === 'number' ? 'n:' + fmtNum(x) : 's:' + x.trimEnd();
      if (!distinct.has(key)) distinct.set(key, x);
    }
    const entries = [...distinct.entries()].sort(([, a], [, b]) =>
      typeof a === 'number' && typeof b === 'number' ? a - b : cmpStr(String(a), String(b)),
    );
    const used = new Set<string>();
    const levels: string[] = [];
    const codeOf = new Map<string, number>();
    for (const [key, val] of entries) {
      let label = labelOf.get(key) ?? (typeof val === 'number' ? fmtNum(val) : val.trimEnd());
      if (used.has(label)) label = `${label} (${typeof val === 'number' ? fmtNum(val) : val})`;
      let k = 2;
      const base = label;
      while (used.has(label)) label = `${base} #${k++}`;
      used.add(label);
      levels.push(label);
      codeOf.set(key, levels.length);
    }
    const values = raw.map((x) => {
      if (x === null) return null;
      return codeOf.get(typeof x === 'number' ? 'n:' + fmtNum(x) : 's:' + x.trimEnd()) ?? null;
    });
    return { name: v.name, kind: v.measure === 'ordinal' ? 'ordered' : 'factor', values, levels };
  });
  return { nrow, columns };
}

/** R tarafı: sabit (veri içermeyen) kod. Yalnızca bind edilen nesneleri okur. */
export const R_MAKE_DF = `
.rders_make_df <- function(inp) {
  n <- as.integer(inp$nrow)
  nm <- inp$names
  k <- length(nm)
  cols <- vector("list", k)
  off <- 0L
  for (j in seq_len(k)) {
    x <- inp$cols[[j]][seq_len(n)]
    if (inp$kinds[j] == "numeric") {
      x <- as.numeric(x)
      x[is.nan(x)] <- NA_real_
    } else {
      cnt <- inp$nlev[j]
      lv <- if (cnt > 0L) inp$levels[off + seq_len(cnt)] else character(0)
      off <- off + cnt
      x <- structure(as.integer(x), levels = lv,
                     class = if (inp$kinds[j] == "ordered") c("ordered", "factor") else "factor")
    }
    cols[[j]] <- x
  }
  names(cols) <- nm
  structure(cols, class = "data.frame", row.names = .set_row_names(n))
}
`;

/** Asgari WebR yüzeyi (tip bağımsızlığı için). */
export interface WebRLike {
  destroy(obj: unknown): Promise<void>;
  RDouble: new (v: (number | null)[]) => Promise<unknown>;
  RInteger: new (v: (number | null)[]) => Promise<unknown>;
  RCharacter: new (v: (string | null)[]) => Promise<unknown>;
  RList: new (v: unknown) => Promise<unknown>;
  objs: { globalEnv: { bind(name: string, value: unknown): Promise<void> } };
  evalRVoid(code: string): Promise<void>;
}

/** Hazırlanmış veriyi R'a yapılandırılmış nesne olarak yollar ve `veri` / `.rders_data` oluşturur. */
export async function sendPrepared(webR: WebRLike, p: PreparedData): Promise<void> {
  const k = p.columns.length;
  const allocated: unknown[] = [];
  const track = <T>(obj: T): T => {
    allocated.push(obj);
    return obj;
  };
  try {
    const colObjs: unknown[] = [];
    for (const c of p.columns) {
      const vals = p.nrow === 0 ? [null] : c.values; // boş vektör WebR'da hata verir; R tarafı n'e kırpar
      colObjs.push(track(c.kind === 'numeric' ? await new webR.RDouble(vals) : await new webR.RInteger(vals)));
    }
    const flatLevels = p.columns.flatMap((c) => c.levels);
    const inp = track(await new webR.RList({
      nrow: p.nrow,
      names: track(k ? await new webR.RCharacter(p.columns.map((c) => c.name)) : await new webR.RCharacter([null])),
      kinds: track(k ? await new webR.RCharacter(p.columns.map((c) => c.kind)) : await new webR.RCharacter([null])),
      nlev: track(await new webR.RInteger(k ? p.columns.map((c) => c.levels.length) : [0])),
      levels: track(await new webR.RCharacter(flatLevels.length ? flatLevels : [null])),
      cols: track(await new webR.RList(colObjs.length ? colObjs : [track(await new webR.RDouble([null]))])),
    }));
    await webR.objs.globalEnv.bind('.rders_in', inp);
    // Dönüşümler veri, bağımsız analiz örnekleri data adını kullanıyor.
    const frame = k === 0 ? 'data.frame()' : '.rders_make_df(.rders_in)';
    await webR.evalRVoid(`.rders_data <- ${frame}; veri <- .rders_data; data <- veri; rm(.rders_in)`);
  } finally {
    // R ortamındaki veri kalır, JS tarafındaki geçici tutamaçlar serbest bırakılır.
    await Promise.allSettled(allocated.map((obj) => webR.destroy(obj)));
  }
}

/** Seçenekler: düz JS değerleri -> R listesi (kod metni yok). Boş dizi/undefined atlanır. */
export function cleanOpts(opts: Record<string, unknown>): Record<string, string | number | boolean | string[]> {
  const out: [string, string | number | boolean | string[]][] = [];
  for (const [k, v] of Object.entries(opts)) {
    if (v === undefined || v === null) continue;
    if (Array.isArray(v)) {
      if (v.length) out.push([k, v.map((x) => String(x))]);
    } else if (typeof v === 'number') {
      if (Number.isFinite(v)) out.push([k, v]);
    } else if (typeof v === 'boolean' || typeof v === 'string') out.push([k, v]);
  }
  return Object.fromEntries(out); // fromEntries: '__proto__' gibi anahtarlar sıradan özellik olur
}
