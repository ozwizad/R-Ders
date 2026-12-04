// Ders paketi tamamlanma işaretlerinin kalıcılığı: yerel depolama (paket başlığı anahtarlı), yoksa/hata verirse bellek.
// Tarayıcı depolaması güvenilmeyen girdidir: yalnızca paketteki geçerli soru kimlikleri kabul edilir.
const PREFIX = 'rders-ders-ilerleme:';
const ID_RE = /^[a-z0-9_]{1,40}$/;
const mem = new Map<string, string>();

const key = (title: string) => PREFIX + title.slice(0, 300);

function read(k: string): string | null {
  try { const v = localStorage.getItem(k); if (v !== null) return v; } catch { /* depolama yok */ }
  return mem.get(k) ?? null;
}
function write(k: string, v: string | null) {
  if (v === null) mem.delete(k); else mem.set(k, v);
  try { if (v === null) localStorage.removeItem(k); else localStorage.setItem(k, v); } catch { /* sessizce yalnızca bellek */ }
}

/** Kayıtlı tamamlanmış soru kimlikleri (yalnızca `valid` içindekiler). */
export function loadProgress(title: string, valid: Iterable<string>): Record<string, true> {
  const ok = new Set(valid);
  const out: Record<string, true> = {};
  try {
    const raw = read(key(title));
    if (!raw) return out;
    const list: unknown = JSON.parse(raw);
    if (!Array.isArray(list)) return out;
    for (const id of list.slice(0, 500)) if (typeof id === 'string' && ID_RE.test(id) && ok.has(id)) out[id] = true;
  } catch { /* bozuk kayıt: yok say */ }
  return out;
}

export function saveProgress(title: string, done: Record<string, true>): void {
  const ids = Object.keys(done).filter((i) => ID_RE.test(i));
  write(key(title), ids.length ? JSON.stringify(ids) : null);
}

export function clearProgress(title: string): void { write(key(title), null); }

/** Yalnızca testler için. */
export function _resetProgressMemory(): void { mem.clear(); }
