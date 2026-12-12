// SPSS .sav YAZICISI: sıkıştırmasız, UTF-8, etiketler / eksik değerler / ölçek düzeyi ile.
import type { Dataset, Measure, Variable } from '../engine/types.ts';

const enc = new TextEncoder();

class Out {
  chunks: Uint8Array[] = [];
  size = 0;
  readonly le: boolean;
  constructor(le: boolean) { this.le = le; }
  push(b: Uint8Array) { this.chunks.push(b); this.size += b.length; }
  i32(v: number) { const b = new Uint8Array(4); new DataView(b.buffer).setInt32(0, v, this.le); this.push(b); }
  f64(v: number) { const b = new Uint8Array(8); new DataView(b.buffer).setFloat64(0, v, this.le); this.push(b); }
  fixed(s: string | Uint8Array, n: number, pad = 32) {
    const src = typeof s === 'string' ? enc.encode(s) : s;
    const b = new Uint8Array(n).fill(pad);
    b.set(src.subarray(0, n));
    this.push(b);
  }
  bytes(): Uint8Array {
    const out = new Uint8Array(this.size);
    let o = 0;
    for (const c of this.chunks) { out.set(c, o); o += c.length; }
    return out;
  }
}

/** UTF-8 baytlarını karakter sınırında keser. */
function truncUtf8(s: string, maxBytes: number): Uint8Array {
  let b = enc.encode(s);
  if (b.length <= maxBytes) return b;
  let end = maxBytes;
  while (end > 0 && (b[end] & 0xc0) === 0x80) end--;
  b = b.subarray(0, end);
  return b;
}

const MEASURE_CODE: Record<Measure, number> = { nominal: 1, ordinal: 2, scale: 3 };
const SYSMIS = -Number.MAX_VALUE;

function dateParts(d: Date) {
  const mon = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'][d.getUTCMonth()];
  const p = (n: number) => String(n).padStart(2, '0');
  return { date: `${p(d.getUTCDate())} ${mon} ${p(d.getUTCFullYear() % 100)}`, time: `${p(d.getUTCHours())}:${p(d.getUTCMinutes())}:${p(d.getUTCSeconds())}` };
}

export interface SavWriteOptions { littleEndian?: boolean; now?: Date }

export function encodeSav(ds: Dataset, opts: SavWriteOptions = {}): { bytes: Uint8Array; warnings: string[] } {
  const le = opts.littleEndian !== false;
  const warnings: string[] = [];
  const o = new Out(le);
  const vars = ds.variables;

  // yuva düzeni
  const widths = vars.map((v, j) => {
    if (v.type === 'numeric') return 0;
    let w = 1;
    for (const row of ds.rows) {
      const c = row[j];
      if (c !== null && c !== undefined) w = Math.max(w, enc.encode(String(c)).length);
    }
    if (w > 255) { warnings.push(`"${v.name}" metin değişkeni 255 bayta kısaltıldı.`); w = 255; }
    return w;
  });
  const nslots = widths.map((w) => (w === 0 ? 1 : Math.ceil(w / 8)));
  const startSlot: number[] = [];
  let total = 0;
  for (const n of nslots) { startSlot.push(total); total += n; }
  const shortNames = vars.map((_, i) => 'V' + String(i + 1).padStart(7, '0'));

  // başlık
  const { date, time } = dateParts(opts.now ?? new Date());
  o.fixed('$FL2', 4);
  o.fixed('@(#) SPSS DATA FILE R-Ders', 60);
  o.i32(2);
  o.i32(total);
  o.i32(0);
  const wIdx = ds.weightVar ? vars.findIndex((v) => v.name === ds.weightVar && v.type === 'numeric') : -1;
  o.i32(wIdx >= 0 ? startSlot[wIdx] + 1 : 0); // ağırlık değişkeninin 1 tabanlı yuva sırası
  o.i32(ds.rows.length);
  o.f64(100);
  o.fixed(date, 9);
  o.fixed(time, 8);
  o.fixed('', 64);
  o.fixed('', 3);

  // değişken kayıtları
  vars.forEach((v, j) => {
    const w = widths[j];
    const label = truncUtf8(v.label ?? '', 255);
    const miss: (number | string)[] = (v.missing ?? []).filter((m) => (v.type === 'numeric' ? typeof m === 'number' && Number.isFinite(m) : typeof m === 'string' && enc.encode(m).length <= 8));
    if (miss.length > 3) warnings.push(`"${v.name}" için yalnızca ilk 3 eksik değer yazıldı (SPSS sınırı).`);
    const m = miss.slice(0, 3);
    const decimals = Math.max(0, Math.min(16, Math.floor(v.decimals ?? 2)));
    const fw = Math.max(1, Math.min(40, Math.floor(v.width || 8), 255));
    const fmt = w === 0 ? (5 << 16) | (Math.max(fw, decimals + 2) << 8) | decimals : (1 << 16) | (Math.min(w, 255) << 8);
    o.i32(2);
    o.i32(w);
    o.i32(label.length ? 1 : 0);
    o.i32(m.length);
    o.i32(fmt);
    o.i32(fmt);
    o.fixed(shortNames[j], 8);
    if (label.length) {
      o.i32(label.length);
      o.fixed(label, Math.ceil(label.length / 4) * 4);
    }
    for (const x of m) {
      if (w === 0) o.f64(x as number);
      else o.fixed(String(x), 8);
    }
    for (let k = 1; k < nslots[j]; k++) {
      o.i32(2); o.i32(-1); o.i32(0); o.i32(0); o.i32(0); o.i32(0); o.fixed('', 8);
    }
  });

  // değer etiketleri (≤ 8 bayt anahtarlar: kayıt 3/4; uzun metinler: uzantı 21)
  const longLabelVars: number[] = [];
  vars.forEach((v, j) => {
    if (!v.valueLabels?.length) return;
    if (v.type === 'string' && widths[j] > 8) { longLabelVars.push(j); return; }
    const entries = v.valueLabels.filter((l) => (v.type === 'numeric' ? Number.isFinite(Number(l.value)) : true));
    if (!entries.length) return;
    o.i32(3);
    o.i32(entries.length);
    for (const l of entries) {
      if (v.type === 'numeric') o.f64(Number(l.value)); else o.fixed(String(l.value), 8);
      const lb = truncUtf8(l.label, 120);
      o.push(Uint8Array.of(lb.length));
      o.fixed(lb, Math.ceil((lb.length + 1) / 8) * 8 - 1);
    }
    o.i32(4);
    o.i32(1);
    o.i32(startSlot[j] + 1);
  });

  const ext = (sub: number, size: number, count: number, data: Uint8Array) => {
    o.i32(7); o.i32(sub); o.i32(size); o.i32(count); o.push(data);
  };
  const i32s = (vals: number[]) => {
    const b = new Uint8Array(vals.length * 4);
    const dv = new DataView(b.buffer);
    vals.forEach((x, i) => dv.setInt32(i * 4, x, le));
    return b;
  };

  ext(3, 4, 8, i32s([20, 0, 0, -1, 1, 1, le ? 2 : 1, 65001]));
  {
    const b = new Uint8Array(24);
    const dv = new DataView(b.buffer);
    dv.setFloat64(0, SYSMIS, le);
    dv.setFloat64(8, Number.MAX_VALUE, le);
    dv.setBigUint64(16, 0xffefffffffffffffn - 1n, le);
    ext(4, 8, 3, b);
  }
  ext(11, 4, vars.length * 3, i32s(vars.flatMap((v: Variable, j) => [MEASURE_CODE[v.measure] ?? 3, v.type === 'string' ? Math.min(widths[j], 255) : 8, v.type === 'string' ? 0 : 1])));
  {
    const txt = enc.encode(vars.map((v, j) => `${shortNames[j]}=${v.name}`).join('\t'));
    ext(13, 1, txt.length, txt);
  }
  ext(20, 1, 5, enc.encode('UTF-8'));
  if (longLabelVars.length) {
    const parts: Uint8Array[] = [];
    const w32 = (x: number) => i32s([x]);
    for (const j of longLabelVars) {
      const v = vars[j];
      const nm = enc.encode(shortNames[j]);
      parts.push(w32(nm.length), nm, w32(widths[j]), w32(v.valueLabels.length));
      for (const l of v.valueLabels) {
        const kv = enc.encode(String(l.value));
        const lb = truncUtf8(l.label, 120);
        parts.push(w32(kv.length), kv, w32(lb.length), lb);
      }
    }
    const len = parts.reduce((a, p) => a + p.length, 0);
    const data = new Uint8Array(len);
    let off = 0;
    for (const p of parts) { data.set(p, off); off += p.length; }
    ext(21, 1, len, data);
  }
  o.i32(999);
  o.i32(0);

  // veri
  for (const row of ds.rows) {
    vars.forEach((v, j) => {
      const c = row[j];
      if (widths[j] === 0) {
        const x = typeof c === 'number' ? c : c === null || c === undefined || c === '' ? NaN : Number(c);
        o.f64(Number.isFinite(x) ? x : SYSMIS);
      } else {
        const s = c === null || c === undefined ? '' : String(c);
        o.fixed(truncUtf8(s, widths[j]), nslots[j] * 8);
      }
    });
  }
  return { bytes: o.bytes(), warnings };
}
