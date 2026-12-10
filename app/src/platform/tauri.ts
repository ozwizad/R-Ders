// Tauri (Windows .exe) köprüsü. Web sürümünde hiçbir şey çağrılmaz; `isTauri()` false döner.
// Güvenlik (K25): JS tarafına fs/dialog/shell eklentisi izni verilmez; yalnızca src-tauri/src/main.rs
// içindeki dar komutlar (save_file, pending_open_name, take_pending_open, print_page) çağrılır.
import { invoke } from '@tauri-apps/api/core';
import { listen } from '@tauri-apps/api/event';

export function isTauri(): boolean {
  return typeof window !== 'undefined' && '__TAURI_INTERNALS__' in window;
}

/** "Kaydet" iletişim kutusu ile dosyayı yazar. Dönüş: yazılan yol; kullanıcı iptal ettiyse null.
 *  Gövde: [4 bayt BE ad uzunluğu][ad UTF-8][dosya baytları] (bkz. main.rs split_payload). */
export async function tauriSave(blob: Blob, fileName: string): Promise<string | null> {
  const name = new TextEncoder().encode(fileName);
  const data = new Uint8Array(await blob.arrayBuffer());
  const body = new Uint8Array(4 + name.length + data.length);
  new DataView(body.buffer).setUint32(0, name.length);
  body.set(name, 4);
  body.set(data, 4 + name.length);
  return invoke<string | null>('save_file', body);
}

/** Sistem yazdırma / PDF iletişim kutusu; başarısız olursa window.print(). */
export async function tauriPrint(): Promise<void> {
  try { await invoke('print_page'); } catch { window.print(); }
}

/** Hata ayıklama günlüğü (e2e testi `window.__rdersLaunch` değerini okur). */
function note(msg: string): void {
  const w = window as unknown as { __rdersLaunch?: string[] };
  (w.__rdersLaunch ??= []).push(msg);
}

/** Komut satırı / çift tıklama ile gelen dosyayı (varsa) File olarak verir. */
async function takePending(): Promise<File | null> {
  const name = await invoke<string | null>('pending_open_name');
  note(`pending_open_name -> ${String(name)}`);
  if (!name) return null;
  // IPC özel protokolü (fetch) yerine postMessage yedeği kullanılırsa ham yanıt sayı dizisi olarak gelir
  const raw = await invoke<ArrayBuffer | number[]>('take_pending_open');
  note(`take_pending_open -> ${Array.isArray(raw) ? `dizi(${raw.length})` : `ArrayBuffer(${(raw as ArrayBuffer).byteLength})`}`);
  return new File([Array.isArray(raw) ? new Uint8Array(raw) : raw], name);
}

/** Açılışta ve çalışan pencereye ikinci başlatmada gelen dosyaları `onFile`'a iletir. Dönüş: aboneliği iptal eder. */
export function watchLaunchFiles(onFile: (f: File) => void): () => void {
  if (!isTauri()) return () => undefined;
  let off: (() => void) | null = null;
  let dead = false;
  const pull = () => { takePending().then((f) => { if (f) { note(`onFile ${f.name} ${f.size}`); onFile(f); } }).catch((e) => note(`hata: ${String(e)}`)); };
  void listen('rders://open', pull).then((u) => { if (dead) u(); else off = u; }).catch((e) => note(`listen hata: ${String(e)}`));
  pull();
  return () => { dead = true; off?.(); };
}
