// WebR çekirdeği: hem Web Worker (tarayıcı) hem Node (smoke testi) tarafından kullanılır.
// Tüm R çağrıları sıraya dizilir (tek iş parçacıklı R).
import type { AnalysisOptions, AnalysisResult, Catalog, Dataset, RError, RResult } from '../types.ts';
import { prepareTransfer, sendPrepared, R_MAKE_DF, cleanOpts, type WebRLike } from './transfer.ts';
import { validateRun } from './validate.ts';
import { dataPrepOpts } from '../../data/refs.ts';

export interface WebRFull extends WebRLike {
  FS: { mkdir(p: string): Promise<unknown>; writeFile(p: string, d: Uint8Array): Promise<unknown> };
  evalRString(code: string): Promise<string>;
  evalR(code: string): Promise<{ toArray(): Promise<(string | null)[]> }>;
  RList: new (v: unknown) => Promise<unknown>;
}

export const MAX_JSON_BYTES = 64 * 1024 * 1024;
const R_DIR = '/home/web_user/rders/R';

/** Editör kodunu yakalayarak çalıştırır. WebR'ın shelter/captureR'ı (vfs'deki 'webr' paketi) KULLANILMAZ: böylece vfs gerekmez.
 *  Kullanıcı kodu yalnızca bind edilen `.rders_code` dizgisi olarak girer; sonuç 4 elemanlı karakter vektörü:
 *  stdout, stderr, hata iletisi (NA = yok), son değer (tek elemanlı karakter ise; yoksa NA). */
const R_EVAL = `
.rders_eval <- function(code) {
  out <- character(0); err <- character(0); errmsg <- NA_character_; last <- NA_character_
  exprs <- tryCatch(parse(text = code, keep.source = FALSE),
                    error = function(e) { errmsg <<- paste0("Error: ", conditionMessage(e)); NULL })
  env <- globalenv()
  for (ex in exprs) {
    if (!is.na(errmsg)) break
    o <- tryCatch(
      withCallingHandlers(
        utils::capture.output({
          v <- withVisible(eval(ex, env))
          if (v$visible) print(v$value)
          last <<- if (is.character(v$value) && length(v$value) == 1L && !is.na(v$value)) v$value else NA_character_
        }),
        message = function(m) { err <<- c(err, sub("\n$", "", conditionMessage(m))); invokeRestart("muffleMessage") },
        warning = function(w) { err <<- c(err, paste0("Warning: ", conditionMessage(w))); invokeRestart("muffleWarning") }),
      error = function(e) {
        cl <- conditionCall(e)
        errmsg <<- if (is.null(cl) || identical(deparse(cl, nlines = 1L), "eval(ex, env)")) paste0("Error: ", conditionMessage(e))
                   else paste0("Error in ", paste(deparse(cl, nlines = 1L), collapse = ""), " : ", conditionMessage(e))
        character(0)
      })
    out <- c(out, o)
  }
  if (!is.na(errmsg)) err <- c(err, errmsg)
  c(paste(out, collapse = "\n"), paste(err, collapse = "\n"), errmsg, last)
}
`;

export function engineError(message: string, code = 'ENGINE', trMessage?: string): RError {
  return { code, message, trMessage: trMessage ?? message };
}

export function errorResult(id: string, title: string, message: string, code = 'ENGINE'): AnalysisResult {
  return { analysis: id, title, blocks: [], error: engineError(message, code) };
}

/** Sözleşmeye uyan JSON mu? (analiz sonucu ya da hata) */
export function parseContractJson(text: string): AnalysisResult | null {
  const t = text.trim();
  if (!t.startsWith('{') || t.length > MAX_JSON_BYTES) return null;
  let j: unknown;
  try { j = JSON.parse(t); } catch { return null; }
  if (!j || typeof j !== 'object' || Array.isArray(j)) return null;
  const o = j as Record<string, unknown>;
  if (o.error && typeof o.error === 'object') {
    const e = o.error as Record<string, unknown>;
    return {
      analysis: typeof o.analysis === 'string' ? o.analysis : 'error',
      title: typeof o.title === 'string' ? o.title : 'Hata',
      blocks: [],
      error: {
        code: String(e.code ?? 'UNKNOWN'),
        message: String(e.message ?? ''),
        trMessage: typeof e.trMessage === 'string' ? e.trMessage : undefined,
        fix: typeof e.fix === 'string' ? e.fix : undefined,
      },
    };
  }
  if (typeof o.analysis === 'string' && Array.isArray(o.blocks)) return j as AnalysisResult;
  return null;
}

export class RCore {
  private chain: Promise<unknown> = Promise.resolve();
  private data: Dataset | null = null;
  private webR: WebRFull;
  private catalog: Catalog;

  constructor(webR: WebRFull, catalog: Catalog) {
    this.webR = webR;
    this.catalog = catalog;
  }

  /** Çağrıları sıraya dizer; bir hata sonraki çağrıları etkilemez. */
  private serial<T>(fn: () => Promise<T>): Promise<T> {
    const p = this.chain.then(fn, fn);
    this.chain = p.catch(() => undefined);
    return p;
  }

  private async bind(name: string, value: unknown) {
    try {
      await this.webR.objs.globalEnv.bind(name, value);
    } finally {
      await this.webR.destroy(value);
    }
  }

  /** R-Ders R dosyalarını VFS'ye yazar ve (UTF-8) source eder. Paket kurulumu YOK (K20). */
  async boot(files: { name: string; text: string }[], onProgress?: (msg: string) => void): Promise<void> {
    const { webR } = this;
    const enc = new TextEncoder();
    onProgress?.('R-Ders işlevleri yükleniyor…');
    for (const d of ['/home/web_user/rders', R_DIR]) { try { await webR.FS.mkdir(d); } catch { /* var */ } }
    for (const f of files) {
      if (!/^[A-Za-z0-9_.-]+\.R$/.test(f.name)) throw new Error(`Geçersiz R dosya adı: ${f.name}`);
      await webR.FS.writeFile(`${R_DIR}/${f.name}`, enc.encode(f.text));
    }
    await this.bind('.rders_files', await new webR.RCharacter(files.map((f) => f.name)));
    await webR.evalRVoid('options(warn = 1, stringsAsFactors = FALSE)');
    const err = await webR.evalRString(
      `local({ msg <- character(0)
        for (f in .rders_files) {
          r <- tryCatch({ source(file.path("${R_DIR}", f), encoding = "UTF-8"); NULL },
                        error = function(e) paste0(f, ": ", conditionMessage(e)))
          if (!is.null(r)) msg <- c(msg, r)
        }
        paste(msg, collapse = "\\n") })`,
    );
    await webR.evalRVoid('rm(.rders_files)');
    if (err) throw new Error(`R dosyaları yüklenemedi: ${err}`);
    await webR.evalRVoid(R_MAKE_DF);
    await webR.evalRVoid(R_EVAL);
  }

  /** Y1: R'ın çalıştığı iç işçide ağ/eval kilidini UYGULAR (boot'tan sonra, bir kez). Başarısızsa hata fırlatır (fail closed).
   *  `source`: lockdown.ts > lockdownSource(). Kilitten sonra `webr::eval_js` artık JS çalıştıramamalıdır (iç eval süzgeci atar); bu da doğrulanır. */
  async lockRWorker(source: string): Promise<void> {
    const { webR } = this;
    await this.bind('.rders_lock', await new webR.RCharacter([source]));
    const res = await webR.evalRString(
      'local({ r <- tryCatch(as.character(webr::eval_js(.rders_lock, FALSE)), error = function(e) paste0("fail:", conditionMessage(e))); rm(.rders_lock, envir = globalenv()); r })',
    );
    if (res !== 'ok') throw new Error(`Güvenlik kilidi uygulanamadı (R işçisi): ${res}`);
    const still = await webR.evalRString('tryCatch({ webr::eval_js("1", FALSE); "open" }, error = function(e) "closed")');
    if (still !== 'closed') throw new Error('Güvenlik kilidi doğrulanamadı: R hâlâ JavaScript çalıştırabiliyor.');
  }

  hasFunction(id: string): Promise<boolean> {
    if (!/^[a-z][a-z0-9_]*$/.test(id)) return Promise.resolve(false);
    return this.serial(async () => (await this.webR.evalRString(`as.character(exists(paste0("rders_", ${JSON.stringify(id)}), mode = "function"))`)) === 'TRUE');
  }

  setData(ds: Dataset): Promise<void> {
    return this.serial(async () => {
      this.data = ds;
      await sendPrepared(this.webR, prepareTransfer(ds));
    });
  }

  runAnalysis(id: string, opts: AnalysisOptions): Promise<AnalysisResult> {
    const title = this.catalog.analyses[id]?.title ?? String(id).slice(0, 40);
    const v = validateRun(this.catalog, this.data, id, opts);
    if (!v.ok) return Promise.resolve(errorResult(id, title, v.message, 'BAD_OPTION'));
    if (!this.data) return Promise.resolve(errorResult(id, title, 'Önce bir veri kümesi yükleyin.', 'ENGINE'));
    return this.serial(async () => {
      try {
        const { webR } = this;
        await this.bind('.rders_id', await new webR.RCharacter([id]));
        // Olguları Ağırlıklandır / Dosyayı Böl: kullanıcı seçeneklerinden SONRA, doğrulamadan sonra eklenir (yalnızca motor ekler; paketlerden gelemez)
        const clean = cleanOpts({ ...v.opts, ...dataPrepOpts(this.data) });
        if (Object.keys(clean).length) await this.bind('.rders_opts', await new webR.RList(clean));
        else await webR.evalRVoid('.rders_opts <- list()');
        const text = await webR.evalRString('rders_run(.rders_id, .rders_data, .rders_opts)');
        const parsed = parseContractJson(text);
        if (!parsed) return errorResult(id, title, 'R çıktısı JSON sözleşmesine uymuyor.', 'UNKNOWN');
        return parsed;
      } catch (e) {
        return errorResult(id, title, e instanceof Error ? e.message : String(e));
      }
    });
  }

  /** Editör kodu: stdout/stderr yakalanır; son değer sözleşme JSON'u ise analiz olarak döner. */
  run(code: string): Promise<RResult> {
    return this.serial(async () => {
      const { webR } = this;
      try {
        await this.bind('.rders_code', await new webR.RCharacter([String(code)]));
        const res = await webR.evalR('.rders_eval(.rders_code)');
        const values = await res.toArray().finally(() => webR.destroy(res));
        const [stdout, stderr, errmsg, last] = values.map((x) => x ?? '');
        let analysis: AnalysisResult | undefined = parseContractJson(stdout) ?? undefined;
        if (!analysis && last) analysis = parseContractJson(last) ?? undefined; // son değer tek elemanlı karakter + sözleşme JSON'u
        const error = errmsg && !analysis ? engineError(errmsg, 'UNKNOWN', errmsg) : undefined;
        return { stdout, stderr, analysis, error };
      } catch (e) {
        const msg = e instanceof Error ? e.message : String(e);
        return { stdout: '', stderr: msg, error: engineError(msg, 'UNKNOWN', msg) };
      }
    });
  }
}
