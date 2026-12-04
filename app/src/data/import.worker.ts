/// <reference lib="webworker" />
// O4: dosya ayrıştırma (csv/xlsx/sav) arayüz iş parçacığının DIŞINDA. Zaman aşımını api.ts uygular (işçiyi öldürür).
import { ImportError } from './limits.ts';
import { parseImport, parseSheets, type ImportOptions } from './importCore.ts';

type Req = { op: 'import'; name: string; opts: ImportOptions; bytes: Uint8Array } | { op: 'sheets'; bytes: Uint8Array };

self.onmessage = (ev: MessageEvent<Req>) => {
  const r = ev.data;
  try {
    const value = r.op === 'import' ? parseImport(r.name, r.bytes, r.opts) : parseSheets(r.bytes);
    (self as unknown as Worker).postMessage({ ok: true, value });
  } catch (e) {
    const message = e instanceof ImportError ? e.message : 'Dosya okunamadı; bozuk ya da desteklenmeyen bir biçimde olabilir.';
    (self as unknown as Worker).postMessage({ ok: false, message });
  }
};
