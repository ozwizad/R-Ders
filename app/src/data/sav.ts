// SPSS .sav (sistem dosyası) okuyucusu — sıfırdan, bağımlılıksız. Bozuk girdiye dayanıklı:
// her okuma sınır denetimli, tüm sayılar makul üst sınırlarla doğrulanır.
import type { CellValue, Dataset, Measure, ValueLabel, Variable } from '../engine/types.ts';
import { trimEndNul } from './strutil.ts';
import { checkCells, ImportError, MAX_CELLS, MAX_VARIABLES } from './limits.ts';
import { defaultVariable, makeVarName, NameSet, validateVarName } from './names.ts';

class SavError extends ImportError {}
const MAX_LABELS_TOTAL = 100_000;
const MAX_LABELS_PER_VAR = 10_000;
const bad = (why: string): never => { throw new SavError(`SPSS (.sav) dosyası okunamadı: ${why}`); };

class Reader {
  readonly dv: DataView;
  readonly bytes: Uint8Array;
  pos = 0;
  le = true;
  constructor(bytes: Uint8Array) {
    this.bytes = bytes;
    this.dv = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  }
  get left() { return this.bytes.length - this.pos; }
  need(n: number) { if (n < 0 || n > this.left) bad('dosya beklenenden erken bitti (bozuk ya da kesilmiş).'); }
  i32(): number { this.need(4); const v = this.dv.getInt32(this.pos, this.le); this.pos += 4; return v; }
  f64(): number { this.need(8); const v = this.dv.getFloat64(this.pos, this.le); this.pos += 8; return v; }
  u8(): number { this.need(1); return this.bytes[this.pos++]; }
  raw(n: number): Uint8Array { this.need(n); const v = this.bytes.subarray(this.pos, this.pos + n); this.pos += n; return v; }
  skip(n: number) { this.need(n); this.pos += n; }
}

const SYSMIS_DEFAULT = -1.7976931348623157e308;

interface DictVar {
  slot: number;          // başlangıç yuvası (8 baytlık birim)
  width: number;         // 0 sayısal; >0 metin genişliği (bayt)
  nslots: number;
  shortName: string;
  name: string;
  label: string;
  nMissing: number;      // işaretli (-2,-3 aralık)
  missing: (number | string)[]; // ham 8 baytlık/f64 değerler
  printFmt: number;
  writeFmt: number;
  measure: number;       // 0 bilinmiyor 1 nominal 2 ordinal 3 scale
  displayWidth: number;
  valueLabels: { key: number | string; label: string }[];
  hidden: boolean;       // çok uzun metin ek parçaları
  trueWidth: number;     // çok uzun metinlerde gerçek genişlik
  range?: [number, number];
}

function makeDecoder(label: string): TextDecoder {
  try { return new TextDecoder(label); } catch { return new TextDecoder('utf-8'); }
}

function encodingFromCodepage(cp: number): string | null {
  if (cp === 65001) return 'utf-8';
  if (cp === 1200) return 'utf-16le';
  if (cp === 20127 || cp === 367) return 'ascii';
  if (cp === 28591 || cp === 819) return 'iso-8859-1';
  if (cp === 28599) return 'iso-8859-9';
  if (cp >= 1250 && cp <= 1258) return `windows-${cp}`;
  if (cp === 932) return 'shift_jis';
  if (cp === 936) return 'gbk';
  if (cp === 950) return 'big5';
  if (cp === 949) return 'euc-kr';
  return null;
}

function normEncoding(name: string): string {
  const n = name.trim().toLowerCase().replace(/^cp/, 'windows-');
  if (n === 'utf8') return 'utf-8';
  if (n === 'us-ascii' || n === 'ansi_x3.4-1968') return 'windows-1252';
  if (n === 'iso-8859-9' || n === 'latin5') return 'windows-1254';
  return n;
}

const SPSS_EPOCH_MS = Date.UTC(1582, 9, 14);
const DATE_FMTS = new Set([20, 22, 23, 38, 39, 24, 28, 29]);

function spssDate(sec: number, fmtType: number): string | null {
  if (!Number.isFinite(sec) || Math.abs(sec) > 1e13) return null;
  const d = new Date(SPSS_EPOCH_MS + sec * 1000);
  if (isNaN(d.getTime())) return null;
  const iso = d.toISOString();
  return fmtType === 22 ? iso.slice(0, 19).replace('T', ' ') : iso.slice(0, 10);
}

export interface SavImport { dataset: Dataset; warnings: string[] }

export function importSavBytes(bytes: Uint8Array, opts: { fileName?: string } = {}): SavImport {
  const warnings: string[] = [];
  const r = new Reader(bytes);
  if (bytes.length < 176) bad('dosya çok küçük.');
  const magic = String.fromCharCode(bytes[0], bytes[1], bytes[2], bytes[3]);
  if (magic === '$FL3') bad('sıkıştırılmış .zsav biçimi desteklenmiyor. SPSS\'te "Farklı kaydet" ile normal .sav olarak kaydedin.');
  if (magic !== '$FL2') bad('bu bir SPSS .sav dosyası değil (başlık tanınmadı).');
  r.pos = 4 + 60;
  const layoutLE = r.dv.getInt32(r.pos, true);
  if (layoutLE === 2 || layoutLE === 3) r.le = true;
  else if (r.dv.getInt32(r.pos, false) === 2 || r.dv.getInt32(r.pos, false) === 3) r.le = false;
  else bad('dosya düzeni (endian) tanınamadı.');
  r.i32(); // layout
  const caseSize = r.i32();
  const compression = r.i32();
  const weightIndex = r.i32();
  let ncases = r.i32();
  const bias = r.f64();
  r.skip(9 + 8);
  r.skip(64);
  r.skip(3);
  if (compression === 2) bad('ZLIB sıkıştırmalı (.zsav) dosyalar desteklenmiyor.');
  if (compression !== 0 && compression !== 1) bad('bilinmeyen sıkıştırma türü.');
  if (!(caseSize >= 0 && caseSize <= 1_000_000)) { /* -1 olabilir */ }

  let encoding: string | null = null;
  let sysmis = SYSMIS_DEFAULT;
  let highest = Number.MAX_VALUE;
  let lowest = -Number.MAX_VALUE;
  let longNames = new Map<string, string>();
  let veryLong = new Map<string, number>();
  const vars: DictVar[] = [];
  const slotVar: (DictVar | null)[] = []; // yuva dizini (1 tabanlı => slotVar[i-1]) -> değişken
  let totalSlots = 0;
  const labelSets: { rawKeys: Uint8Array[]; rawLabs: Uint8Array[]; idx: number[] }[] = [];
  const longStrLabels: { name: string; width: number; entries: { value: Uint8Array; label: Uint8Array }[] }[] = [];
  const longStrMissing: { name: string; values: Uint8Array[] }[] = [];
  const measureInfo: { measure: number; width: number }[] = [];
  const nameBytes: Uint8Array[] = [];
  const labelBytes: Uint8Array[] = [];
  let sawTerminator = false;

  // ---- sözlük kayıtları ----
  const MAX_RECORDS = 5_000_000;
  for (let rec = 0; rec < MAX_RECORDS; rec++) {
    const type = r.i32();
    if (type === 2) {
      const width = r.i32();
      const hasLabel = r.i32();
      const nMissing = r.i32();
      const printFmt = r.i32();
      const writeFmt = r.i32();
      const nm = r.raw(8);
      if (width < -1 || width > 32767) bad('geçersiz değişken genişliği.');
      let lab: Uint8Array = new Uint8Array(0);
      if (hasLabel === 1) {
        const len = r.i32();
        if (len < 0 || len > 65536) bad('geçersiz değişken etiketi uzunluğu.');
        lab = r.raw(len);
        const pad = (4 - (len % 4)) % 4;
        r.skip(pad);
      } else if (hasLabel !== 0) bad('değişken kaydı bozuk.');
      if (!(nMissing >= -3 && nMissing <= 3)) bad('geçersiz eksik değer sayısı.');
      const missRaw: Uint8Array[] = [];
      const nm_ = Math.abs(nMissing);
      for (let k = 0; k < nm_; k++) missRaw.push(r.raw(8).slice());
      if (width === -1) {
        // uzun metnin devam yuvası
        const prev = slotVar[slotVar.length - 1];
        if (!prev) bad('beklenmeyen devam kaydı.');
        slotVar.push(prev);
        totalSlots++;
        continue;
      }
      if (vars.length >= MAX_VARIABLES * 2) bad('çok fazla değişken.');
      const dv: DictVar = {
        slot: slotVar.length, width, nslots: width === 0 ? 1 : Math.ceil(width / 8),
        shortName: '', name: '', label: '', nMissing, missing: [], printFmt, writeFmt,
        measure: 0, displayWidth: 0, valueLabels: [], hidden: false, trueWidth: width,
      };
      nameBytes.push(nm.slice());
      labelBytes.push(lab.slice());
      // eksik değerler (ham): baytları sakla; çözümü kodlama bilindikten sonra
      (dv as DictVar & { _miss?: Uint8Array[] })._miss = missRaw;
      vars.push(dv);
      slotVar.push(dv);
      totalSlots++;
      if (totalSlots > 5_000_000) bad('çok fazla yuva.');
    } else if (type === 3) {
      const n = r.i32();
      if (n < 0 || n > 10_000_000) bad('geçersiz değer etiketi sayısı.');
      const keys: Uint8Array[] = [];
      const labs: Uint8Array[] = [];
      for (let k = 0; k < n; k++) {
        keys.push(r.raw(8).slice());
        const len = r.u8();
        const lb = r.raw(len);
        labs.push(lb.slice());
        const pad = (8 - ((len + 1) % 8)) % 8;
        r.skip(pad);
      }
      const t4 = r.i32();
      if (t4 !== 4) bad('değer etiketi kaydının ardından değişken listesi gelmedi.');
      const nv = r.i32();
      if (nv < 0 || nv > 1_000_000 || nv * 4 > r.left) bad('geçersiz değer etiketi değişken sayısı.');
      const idx: number[] = [];
      for (let k = 0; k < nv; k++) idx.push(r.i32());
      labelSets.push({ rawKeys: keys, rawLabs: labs, idx });
    } else if (type === 6) {
      const n = r.i32();
      if (n < 0 || n > 1_000_000) bad('geçersiz belge kaydı.');
      r.skip(n * 80);
    } else if (type === 7) {
      const sub = r.i32();
      const size = r.i32();
      const count = r.i32();
      if (size < 0 || count < 0 || (size > 0 && count > 0x7fffffff / size)) bad('geçersiz uzantı kaydı.');
      const total = size * count;
      const data = r.raw(total);
      const ex = new DataView(data.buffer, data.byteOffset, data.byteLength);
      if (sub === 3 && size === 4 && count >= 8) {
        const cp = ex.getInt32(28, r.le);
        encoding ??= encodingFromCodepage(cp);
      } else if (sub === 4 && size === 8 && count >= 3) {
        sysmis = ex.getFloat64(0, r.le);
        highest = ex.getFloat64(8, r.le);
        lowest = ex.getFloat64(16, r.le);
      } else if (sub === 11 && size === 4) {
        const per = count % 3 === 0 ? 3 : count % 2 === 0 ? 2 : 3;
        const nv = Math.floor(count / per);
        for (let k = 0; k < nv; k++) {
          const m = ex.getInt32(k * per * 4, r.le);
          const w = per >= 3 ? ex.getInt32((k * per + 1) * 4, r.le) : 0;
          measureInfo.push({ measure: m, width: w });
        }
      } else if (sub === 13 && size === 1) {
        longNames = new Map();
        const txt = makeDecoder('utf-8').decode(data);
        for (const pair of txt.split('\t')) {
          const eq = pair.indexOf('=');
          if (eq > 0) longNames.set(pair.slice(0, eq).trim(), pair.slice(eq + 1));
        }
      } else if (sub === 14 && size === 1) {
        veryLong = new Map();
        const txt = makeDecoder('latin1').decode(data);
        for (const pair of txt.split('\t')) {
          const eq = pair.indexOf('=');
          if (eq > 0) {
            const w = parseInt(pair.slice(eq + 1).replace(/\0/g, ''), 10);
            if (Number.isFinite(w) && w > 0 && w <= 1_000_000) veryLong.set(pair.slice(0, eq).trim(), w);
          }
        }
      } else if (sub === 20 && size === 1) {
        encoding = normEncoding(new TextDecoder('ascii').decode(data));
      } else if (sub === 21 && size === 1) {
        let p = 0;
        const rd = () => {
          if (p + 4 > data.length) throw new SavError('SPSS (.sav) dosyası okunamadı: uzun metin etiket kaydı bozuk.');
          const v = ex.getInt32(p, r.le); p += 4; return v;
        };
        const take = (n: number) => {
          if (n < 0 || p + n > data.length) throw new SavError('SPSS (.sav) dosyası okunamadı: uzun metin etiket kaydı bozuk.');
          const v = data.subarray(p, p + n); p += n; return v.slice();
        };
        try {
          while (p < data.length) {
            const nl = rd();
            const nameB = take(nl);
            const width = rd();
            const nlab = rd();
            if (nlab < 0 || nlab > 1_000_000) break;
            const entries: { value: Uint8Array; label: Uint8Array }[] = [];
            for (let k = 0; k < nlab; k++) {
              const vl = rd(); const val = take(vl);
              const ll = rd(); const lab = take(ll);
              entries.push({ value: val, label: lab });
            }
            longStrLabels.push({ name: new TextDecoder('latin1').decode(nameB), width, entries });
          }
        } catch (e) { if (!(e instanceof SavError)) throw e; warnings.push('Uzun metin değişkenlerin değer etiketleri okunamadı.'); }
      } else if (sub === 22 && size === 1) {
        let p = 0;
        try {
          while (p + 4 <= data.length) {
            const nl = ex.getInt32(p, r.le); p += 4;
            if (nl < 0 || p + nl + 1 + 4 > data.length) break;
            const nameB = data.subarray(p, p + nl); p += nl;
            const nmv = data[p]; p += 1;
            const vl = ex.getInt32(p, r.le); p += 4;
            if (vl < 0 || nmv > 3 || p + nmv * vl > data.length) break;
            const vals: Uint8Array[] = [];
            for (let k = 0; k < nmv; k++) { vals.push(data.subarray(p, p + vl).slice()); p += vl; }
            longStrMissing.push({ name: new TextDecoder('latin1').decode(nameB), values: vals });
          }
        } catch { /* yoksay */ }
      }
      // diğer alt türler (ör. 16 vaka sayısı, 17, 18 öznitelikler, 19) yok sayılır
    } else if (type === 999) {
      r.i32();
      sawTerminator = true;
      break;
    } else bad(`bilinmeyen kayıt türü (${type}).`);
  }
  if (!sawTerminator) bad('sözlük sonlandırma kaydı bulunamadı.');
  if (vars.length === 0) bad('dosyada değişken yok.');

  // ---- kodlama ----
  const encLabel = encoding ?? 'utf-8';
  let dec = makeDecoder(encLabel);
  // Bildirilmemişse UTF-8 geçerli mi bak, değilse Windows-1254/1252
  if (!encoding) {
    let utf8ok = true;
    const probe = new TextDecoder('utf-8', { fatal: true });
    for (const b of [...nameBytes, ...labelBytes]) { try { probe.decode(b); } catch { utf8ok = false; break; } }
    if (!utf8ok) { dec = makeDecoder('windows-1254'); warnings.push('Dosyanın kodlaması bildirilmemiş; Windows-1254 varsayıldı.'); }
  }
  const str = (b: Uint8Array) => trimEndNul(dec.decode(b)).trimEnd();
  const rawStr = (b: Uint8Array) => trimEndNul(dec.decode(b));

  // ---- değişken adları / etiketleri ----
  vars.forEach((v, i) => {
    v.shortName = str(nameBytes[i]).trim();
    v.label = str(labelBytes[i]);
    const ln = longNames.get(v.shortName) ?? v.shortName;
    v.name = ln;
  });

  const byShort = new Map<string, DictVar>();
  for (const v of vars) if (!byShort.has(v.shortName)) byShort.set(v.shortName, v);

  // çok uzun metinler (>255 bayt): sözlükte 255 genişlikli parçalar + son parça. Parça sayısı sözlükten sayılır;
  // parça başına veri boyutu üreticiye göre 255 ya da 252'dir.
  // ReadStat/haven/pyreadstat veriyi 255'lik parçalara yazar (denendi); PSPP belgesi ve SPSS 252 kullanır.
  const prodName = new TextDecoder('latin1').decode(bytes.subarray(4, 64));
  const readstatLike = /readstat|haven|pyreadstat/i.test(prodName);
  const segInfo = new Map<DictVar, { chunk: number }>();
  for (let i = 0; i < vars.length; i++) {
    const w = veryLong.get(vars[i].shortName);
    if (w && vars[i].width > 0) {
      let n = 1;
      while (vars[i].width === 255 && i + n < vars.length && vars[i + n - 1].width === 255 && vars[i + n].width > 0 && n < 200) {
        n++;
        if (vars[i + n - 1].width !== 255) break;
      }
      vars[i].trueWidth = w;
      segInfo.set(vars[i], { chunk: readstatLike ? 255 : 252 });
      for (let k = 1; k < n; k++) vars[i + k].hidden = true;
    }
  }

  // ---- eksik değerler ----
  for (const v of vars as (DictVar & { _miss?: Uint8Array[] })[]) {
    const raw = v._miss ?? [];
    if (v.width === 0) {
      const dvs = raw.map((b) => new DataView(b.buffer, b.byteOffset, 8).getFloat64(0, r.le));
      if (v.nMissing < 0) {
        const lo = dvs[0], hi = dvs[1];
        v.range = [lo <= lowest ? -Infinity : lo, hi >= highest ? Infinity : hi];
        if (v.nMissing === -3) v.missing.push(dvs[2]);
      } else v.missing.push(...dvs);
    } else {
      v.missing.push(...raw.map((b) => rawStr(b.subarray(0, Math.min(8, v.width))).trimEnd()));
    }
  }
  for (const m of longStrMissing) {
    const v = byShort.get(m.name);
    if (v) v.missing.push(...m.values.map((b) => rawStr(b).trimEnd()));
  }

  // ---- değer etiketleri ----
  // Y3: etiket kümesi x değişken indeksi çarpımı bellek patlatabilir; indeksleri tekilleştir, sert üst sınır koy.
  let totalLabels = 0;
  const addLabels = (v: DictVar, n: number) => {
    totalLabels += n;
    if (totalLabels > MAX_LABELS_TOTAL) bad(`çok fazla değer etiketi (en fazla ${MAX_LABELS_TOTAL.toLocaleString('tr-TR')}).`);
    if (v.valueLabels.length + n > MAX_LABELS_PER_VAR) bad(`bir değişkende çok fazla değer etiketi (en fazla ${MAX_LABELS_PER_VAR.toLocaleString('tr-TR')}).`);
  };
  for (const set of labelSets) {
    for (const ix of new Set(set.idx)) {
      const v = slotVar[ix - 1];
      if (!v) { continue; }
      addLabels(v, set.rawKeys.length);
      for (let k = 0; k < set.rawKeys.length; k++) {
        const kb = set.rawKeys[k];
        const key: number | string = v.width === 0
          ? new DataView(kb.buffer, kb.byteOffset, 8).getFloat64(0, r.le)
          : rawStr(kb).trimEnd();
        v.valueLabels.push({ key, label: str(set.rawLabs[k]) });
      }
    }
  }
  for (const ls of longStrLabels) {
    const v = byShort.get(ls.name);
    if (!v) continue;
    addLabels(v, ls.entries.length);
    for (const e of ls.entries) v.valueLabels.push({ key: rawStr(e.value).trimEnd(), label: str(e.label) });
  }

  // ---- ölçek düzeyi ----
  const visible = vars.filter((v) => !v.hidden);
  visible.forEach((v, i) => {
    const mi = measureInfo[i];
    if (mi) { v.measure = mi.measure; v.displayWidth = mi.width; }
  });

  // ---- veri ----
  const nslotsPerCase = vars.reduce((a, v) => a + v.nslots, 0);
  if (caseSize > 0 && caseSize !== nslotsPerCase) {
    // bazı yazılımlar farklı bildirir; sözlükten hesaplananı kullan
    if (caseSize < nslotsPerCase) warnings.push('Vaka boyutu başlıkla tutarsız; sözlükten hesaplanan değer kullanıldı.');
  }
  const perCase = nslotsPerCase;
  const dataStart = r.pos;
  const dataBytes = bytes.length - dataStart;
  if (ncases < 0) {
    ncases = compression === 0 ? Math.floor(dataBytes / (perCase * 8)) : -1;
  }
  const nvisible = visible.length;
  if (ncases >= 0) checkCells(ncases, nvisible);
  if (compression === 0 && ncases >= 0 && ncases * perCase * 8 > dataBytes) {
    warnings.push('Dosya, başlıkta bildirilen vaka sayısından daha az veri içeriyor; okunabilen vakalar alındı.');
    ncases = Math.floor(dataBytes / (perCase * 8));
  }
  const maxCases = Math.floor(MAX_CELLS / Math.max(1, nvisible));
  const slotValues = new Float64Array(perCase);
  const slotBytes: (Uint8Array | null)[] = new Array(perCase).fill(null);
  const rows: CellValue[][] = [];

  const slotOffset = new Map<DictVar, number>();
  { let o = 0; for (const v of vars) { slotOffset.set(v, o); o += v.nslots; } }

  const isSysmis = (x: number) => x === sysmis || (Number.isNaN(x));
  const decodeCase = (): CellValue[] => {
    const row: CellValue[] = new Array(nvisible);
    let oi = 0;
    for (let vi = 0; vi < vars.length; vi++) {
      const v = vars[vi];
      if (v.hidden) continue;
      const off = slotOffset.get(v)!;
      if (v.width === 0) {
        const x = slotValues[off];
        row[oi++] = isSysmis(x) ? null : x;
      } else {
        // metin: parçaları birleştir
        let s = '';
        const tw = v.trueWidth;
        const si = segInfo.get(v);
        if (tw > 255 && si) {
          let segs = 1;
          while (vars[vi + segs]?.hidden) segs++;
          let remaining = tw;
          for (let sIdx = 0; sIdx < segs; sIdx++) {
            const seg = vars[vi + sIdx];
            if (!seg) break;
            const eff = sIdx < segs - 1 ? si.chunk : remaining;
            const segOff = slotOffset.get(seg)!;
            const parts: number[] = [];
            let got = 0;
            for (let k = 0; k < seg.nslots && got < eff; k++) {
              const b = slotBytes[segOff + k];
              const take = Math.min(8, eff - got);
              if (b) for (let q = 0; q < take; q++) parts.push(b[q]);
              else for (let q = 0; q < take; q++) parts.push(32);
              got += take;
            }
            s += dec.decode(Uint8Array.from(parts));
            remaining -= eff;
          }
        } else {
          const buf = new Uint8Array(v.nslots * 8);
          for (let k = 0; k < v.nslots; k++) {
            const b = slotBytes[off + k];
            if (b) buf.set(b, k * 8); else buf.fill(32, k * 8, k * 8 + 8);
          }
          s = dec.decode(buf.subarray(0, v.width));
        }
        s = trimEndNul(s).trimEnd();
        row[oi++] = s === '' ? null : s;
      }
    }
    return row;
  };

  if (compression === 0) {
    const need = perCase * 8;
    for (let c = 0; c < ncases && c < maxCases; c++) {
      const base = dataStart + c * need;
      for (let k = 0; k < perCase; k++) {
        const p = base + k * 8;
        slotValues[k] = r.dv.getFloat64(p, r.le);
        slotBytes[k] = bytes.subarray(p, p + 8);
      }
      rows.push(decodeCase());
    }
  } else {
    // bayt kodu sıkıştırması
    r.pos = dataStart;
    let opcodes: Uint8Array = new Uint8Array(8);
    let opPos = 8;
    let slotIdx = 0;
    let done = false;
    const isStrSlot = new Uint8Array(perCase);
    for (const v of vars) if (v.width > 0) for (let k = 0; k < v.nslots; k++) isStrSlot[slotOffset.get(v)! + k] = 1;
    const nextOp = (): number => {
      if (opPos >= 8) {
        if (r.left < 8) return 252;
        opcodes = r.raw(8);
        opPos = 0;
      }
      return opcodes[opPos++];
    };
    let guard = 0;
    while (!done) {
      if (rows.length >= maxCases) { warnings.push('Hücre sınırı nedeniyle veri kısaltıldı.'); break; }
      if (ncases >= 0 && rows.length >= ncases) break;
      const op = nextOp();
      guard++;
      if (guard > 4_000_000_000) break;
      if (op === 0) continue;
      if (op === 252) { done = true; break; }
      const strSlot = isStrSlot[slotIdx] === 1;
      if (op >= 1 && op <= 251) {
        if (strSlot) { slotValues[slotIdx] = NaN; slotBytes[slotIdx] = null; /* geçersiz: boşluk say */ }
        else { slotValues[slotIdx] = op - bias; slotBytes[slotIdx] = null; }
      } else if (op === 253) {
        if (r.left < 8) { done = true; break; }
        const p = r.pos;
        r.pos += 8;
        slotValues[slotIdx] = r.dv.getFloat64(p, r.le);
        slotBytes[slotIdx] = bytes.subarray(p, p + 8);
      } else if (op === 254) {
        slotValues[slotIdx] = NaN;
        slotBytes[slotIdx] = null; // boşluklar
      } else { // 255 sistem eksik
        slotValues[slotIdx] = sysmis;
        slotBytes[slotIdx] = null;
      }
      slotIdx++;
      if (slotIdx === perCase) {
        rows.push(decodeCase());
        slotIdx = 0;
      }
    }
    if (ncases >= 0 && rows.length < ncases && !done) warnings.push('Veri bölümü beklenenden kısa; okunabilen vakalar alındı.');
    if (slotIdx !== 0) warnings.push('Son vaka eksik olduğundan atıldı.');
  }

  // ---- Dataset kur ----
  const variables: Variable[] = [];
  const keepCols: number[] = [];
  const dateCols = new Map<number, number>(); // çıktı sütunu -> format tipi
  const usedNames = new NameSet();
  visible.forEach((v, oi) => {
    let name = v.name;
    const err = validateVarName(name, usedNames);
    if (err) {
      const fixed = makeVarName(name, usedNames, oi + 1);
      if (fixed !== name) warnings.push(`"${name}" değişken adı geçersiz olduğundan "${fixed}" yapıldı.`);
      name = fixed;
    }
    usedNames.add(name);
    const fmtType = (v.printFmt >> 16) & 0xff;
    const decimals = v.printFmt & 0xff;
    const isDate = v.width === 0 && DATE_FMTS.has(fmtType);
    const type = v.width === 0 && !isDate ? 'numeric' : 'string';
    let measure: Measure = v.measure === 1 ? 'nominal' : v.measure === 2 ? 'ordinal' : v.measure === 3 ? 'scale' : type === 'string' ? 'nominal' : 'scale';
    if (v.measure === 0 && type === 'numeric' && v.valueLabels.length) measure = 'nominal';
    // eksik değerler: aralık varsa tam sayı ise açılımı, değilse veriye uygula
    const missing: (number | string)[] = [...v.missing].filter((x) => type === 'string' ? true : typeof x === 'number');
    if (v.range && type === 'numeric') {
      const [lo, hi] = v.range;
      if (Number.isFinite(lo) && Number.isFinite(hi) && Number.isInteger(lo) && Number.isInteger(hi) && hi - lo <= 20) {
        for (let x = lo; x <= hi; x++) if (!missing.includes(x)) missing.push(x);
      } else {
        const col = oi;
        let hit = 0;
        for (const row of rows) {
          const x = row[col];
          if (typeof x === 'number' && x >= lo && x <= hi) { row[col] = null; hit++; }
        }
        warnings.push(`"${name}" için tanımlı eksik değer aralığı [${lo}, ${hi}] verideki ${hit} değere sistem eksik olarak uygulandı.`);
      }
    }
    const valueLabels: ValueLabel[] = v.valueLabels.map((l) => ({ value: l.key, label: l.label }));
    if (isDate) dateCols.set(oi, fmtType);
    variables.push(defaultVariable(name, {
      type, label: v.label, valueLabels: isDate ? [] : valueLabels, missing: isDate ? [] : missing,
      measure: isDate ? 'nominal' : measure,
      decimals: type === 'numeric' ? Math.min(decimals, 16) : 0,
      width: type === 'string' ? (isDate ? 10 : v.trueWidth) : Math.max(1, (v.writeFmt >> 8) & 0xff) || 8,
    }));
    keepCols.push(oi);
  });
  for (const [col, ft] of dateCols) {
    for (const row of rows) {
      const x = row[col];
      row[col] = typeof x === 'number' ? spssDate(x, ft) : null;
    }
    warnings.push(`"${variables[col].name}" tarih değişkeni metin (YYYY-AA-GG) olarak aktarıldı.`);
  }
  let weightVar: string | undefined;
  if (weightIndex > 0) {
    const wdv = slotVar[weightIndex - 1];
    const wi = wdv ? visible.indexOf(wdv) : -1;
    if (wi >= 0 && variables[wi]?.type === 'numeric') {
      weightVar = variables[wi].name;
      warnings.push(`Dosyada tanımlı ağırlık değişkeni "${weightVar}" ağırlık olarak ayarlandı (Veri > Olguları Ağırlıklandır'dan kapatılabilir).`);
    } else warnings.push('Dosyada ağırlık değişkeni tanımlı ama sayısal bir sütuna denk gelmedi; yok sayıldı.');
  }
  if (encoding && !/^utf-?8$/i.test(encoding)) warnings.push(`Dosya kodlaması: ${encoding}.`);
  const base = (opts.fileName ?? 'veri').replace(/\.[^.]+$/, '');
  return { dataset: { name: base, sourceFile: opts.fileName, variables, rows, ...(weightVar ? { weightVar } : {}) }, warnings };
}
