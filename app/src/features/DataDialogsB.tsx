// Veri / Dönüştür diyalogları (2): Değişken Özelliklerini Tanımla, Tablodan Veri Gir, Olguları Sırala, Görsel Gruplama.
import { useMemo, useState } from 'react';
import { Button } from '../components/Button';
import { Modal } from '../components/Modal';
import type { Measure } from '../engine/types';
import { clean } from '../data/columns';
import { rankCases, type TieMethod } from '../data/rank';
import { binVariable, defaultBinLabels, suggestCutpoints, type BinMethod } from '../data/binning';
import { applyDefinitions, scanValues, type ScanResult, type VarDef } from '../data/defprops';
import { datasetFromFreqTable, MAX_CATS } from '../data/freqdata';
import { validateVarName } from '../data/names';
import { adoptDataset, closeDialog, pasteOpCode } from '../state/actions';
import { useStore } from '../state/store';
import { MEASURE_LABEL } from '../lib/measure';
import { input, OpModal, TextField, useVars, VarChecks, VarSelect } from './dataui';

// ---------- Olguları Sırala (Rank Cases) ----------
export function RankDialog() {
  const all = useVars();
  const nums = all.filter((v) => v.type === 'numeric');
  const [vars, setVars] = useState<string[]>([]);
  const [by, setBy] = useState<string[]>([]);
  const [ties, setTies] = useState<TieMethod>('mean');
  const [order, setOrder] = useState<'asc' | 'desc'>('asc');
  return (
    <OpModal title="Olguları Sırala (Sıra Sayıları)" label="Olguları Sırala" width={720}
      ready={vars.length > 0}
      description="Seçilen sayısal değişkenlerin sıra sayılarını yeni değişkenler olarak ekler (R<ad>). R'daki rank() ile aynı sonucu verir; eksik değerler eksik kalır."
      build={(d) => rankCases(d, { vars, by, ties, order })}>
      <div className="grid gap-3 md:grid-cols-2">
        <VarChecks label="Sıralanacak değişkenler" vars={nums} selected={vars} onChange={setVars} height="h-40" disabled={by} />
        <VarChecks label="Gruplara göre (isteğe bağlı)" vars={all} selected={by} onChange={setBy} max={5} height="h-40" disabled={vars} />
      </div>
      <div className="flex flex-wrap gap-4 text-sm">
        <label className="flex flex-col gap-1">Bağ (eşit değer) yöntemi
          <select value={ties} onChange={(e) => setTies(e.target.value as TieMethod)} className={input}>
            <option value="mean">Ortalama sıra</option><option value="low">En küçük sıra</option><option value="high">En büyük sıra</option><option value="dense">Sıralı (1, 2, 3 … boşluksuz)</option>
          </select></label>
        <label className="flex flex-col gap-1">Sıra
          <select value={order} onChange={(e) => setOrder(e.target.value as 'asc' | 'desc')} className={input}>
            <option value="asc">Artan (en küçük = 1)</option><option value="desc">Azalan (en büyük = 1)</option>
          </select></label>
      </div>
    </OpModal>
  );
}

// ---------- Görsel Gruplama ----------
function Histogram({ values, cuts }: { values: number[]; cuts: number[] }) {
  const W = 360, H = 90, nb = 20;
  if (values.length < 2) return null;
  let lo = Infinity, hi = -Infinity;
  for (const v of values) { if (v < lo) lo = v; if (v > hi) hi = v; }
  if (hi === lo) return null;
  const cnt = new Array<number>(nb).fill(0);
  for (const v of values) cnt[Math.min(nb - 1, Math.floor(((v - lo) / (hi - lo)) * nb))]++;
  const mx = Math.max(...cnt);
  const x = (v: number) => ((v - lo) / (hi - lo)) * W;
  return (
    <svg viewBox={`0 0 ${W} ${H + 14}`} className="w-full max-w-md" role="img" aria-label="Histogram ve kesim noktaları">
      {cnt.map((c, i) => <rect key={i} x={(i * W) / nb + 1} width={W / nb - 2} y={H - (c / mx) * H} height={(c / mx) * H} fill="var(--accent)" opacity={0.55} />)}
      {cuts.filter((c) => c >= lo && c <= hi).map((c, i) => <line key={i} x1={x(c)} x2={x(c)} y1={0} y2={H} stroke="currentColor" strokeWidth={1.5} strokeDasharray="4 3" />)}
      <text x={0} y={H + 12} fontSize={10} fill="currentColor">{Number(lo.toPrecision(4))}</text>
      <text x={W} y={H + 12} fontSize={10} textAnchor="end" fill="currentColor">{Number(hi.toPrecision(4))}</text>
    </svg>
  );
}

export function parseNumberList(t: string): number[] {
  return t.split(/[\s;]+|,(?!\d)/).map((x) => x.trim().replace(',', '.')).filter(Boolean).map(Number);
}

export function BinningDialog() {
  const ds = useStore((s) => s.dataset)!;
  const nums = useVars().filter((v) => v.type === 'numeric');
  const [source, setSource] = useState(nums[0]?.name ?? '');
  const [method, setMethod] = useState<BinMethod>('width');
  const [bins, setBins] = useState(4);
  const [cutText, setCutText] = useState('');
  const [target, setTarget] = useState('');
  const [labelOv, setLabelOv] = useState<Record<number, string>>({});
  const [err, setErr] = useState<string | null>(null);
  const j = ds.variables.findIndex((v) => v.name === source);
  const vals = useMemo(() => (j < 0 ? [] : ds.rows.map((r) => clean(ds.variables[j], r[j]) as number | null)), [ds, j]);
  const present = useMemo(() => vals.filter((v): v is number => v !== null), [vals]);
  const cuts = parseNumberList(cutText);
  const cutsOk = cuts.length > 0 && cuts.every(Number.isFinite) && cuts.every((c, i) => i === 0 || c > cuts[i - 1]);
  const autoLabels = cutsOk ? defaultBinLabels(cuts) : [];
  const labels = autoLabels.map((l, i) => labelOv[i] ?? l);
  const tgt = target || `${source}_grup`;
  const tErr = validateVarName(tgt, ds.variables.map((v) => v.name));
  const calc = () => {
    try { setCutText(suggestCutpoints(vals, method === 'percentile' ? 'percentile' : 'width', bins).join(', ')); setLabelOv({}); setErr(null); }
    catch (e) { setErr(e instanceof Error ? e.message : String(e)); }
  };
  const result = useMemo(() => {
    if (!cutsOk || tErr || !source) return null;
    try { return binVariable(ds, { source, target: tgt, cutpoints: cuts, labels }); } catch { return null; }
  }, [ds, source, tgt, cutText, labelOv, cutsOk, tErr]); // eslint-disable-line react-hooks/exhaustive-deps
  return (
    <OpModal title="Görsel Gruplama" label="Görsel Gruplama" width={760} tall ready={!!result}
      description="Sayısal bir değişkeni kesim noktalarıyla sıralı gruplara böler. Kesim noktası, grubun üst sınırıdır (dahil). Sonuç yeni bir sıralı değişken olur."
      build={(d) => binVariable(d, { source, target: tgt, cutpoints: cuts, labels })}>
      <div className="grid gap-3 md:grid-cols-2">
        <VarSelect label="Gruplanacak değişken" vars={nums} value={source} onChange={(v) => { setSource(v); setCutText(''); setLabelOv({}); setTarget(''); }} />
        <TextField label="Yeni değişken adı" value={target || tgt} onChange={setTarget} error={tErr} />
      </div>
      <div role="radiogroup" aria-label="Yöntem" className="flex flex-col gap-1.5 text-sm">
        <label className="flex items-center gap-2"><input type="radio" name="bm" className="accent-[var(--accent)]" checked={method === 'width'} onChange={() => setMethod('width')} />Eşit genişlikli gruplar</label>
        <label className="flex items-center gap-2"><input type="radio" name="bm" className="accent-[var(--accent)]" checked={method === 'percentile'} onChange={() => setMethod('percentile')} />Eşit sayıda gözlemli gruplar (yüzdelik)</label>
        <label className="flex items-center gap-2"><input type="radio" name="bm" className="accent-[var(--accent)]" checked={method === 'manual'} onChange={() => setMethod('manual')} />Kesim noktalarını kendim yazarım</label>
      </div>
      {method !== 'manual' && (
        <div className="flex items-end gap-2 text-sm">
          <label className="flex flex-col gap-1">Grup sayısı<input type="number" min={2} max={50} value={bins} onChange={(e) => setBins(Math.round(Number(e.target.value)))} className={`${input} w-24 tnum`} /></label>
          <Button onClick={calc}>Kesim noktalarını hesapla</Button>
        </div>
      )}
      <label className="flex flex-col gap-1 text-sm">Kesim noktaları (virgül ya da boşlukla ayırın; artan sırada)
        <input value={cutText} onChange={(e) => { setCutText(e.target.value); setLabelOv({}); }} className={`${input} ${cutText && !cutsOk ? 'border-danger' : ''}`} placeholder="örn. 50, 70, 85" aria-invalid={!!cutText && !cutsOk} /></label>
      {cutText && !cutsOk && <p className="text-xs text-danger">Kesim noktaları sayı ve kesinlikle artan olmalı.</p>}
      <Histogram values={present} cuts={cutsOk ? cuts : []} />
      {cutsOk && (
        <table className="w-full text-sm">
          <thead><tr className="text-left text-muted"><th className="pb-1 pr-2 font-medium">Değer</th><th className="pb-1 pr-2 font-medium">Etiket</th><th className="pb-1 text-right font-medium">Gözlem</th></tr></thead>
          <tbody>{labels.map((l, i) => (
            <tr key={i}><td className="pr-2 tnum">{i + 1}</td>
              <td className="pr-2"><input aria-label={`${i + 1}. grup etiketi`} className={`${input} w-full`} value={l} onChange={(e) => setLabelOv({ ...labelOv, [i]: e.target.value })} /></td>
              <td className="text-right tnum">{result ? result.counts[i] : '—'}</td></tr>))}</tbody>
        </table>
      )}
      {err && <p role="alert" className="text-sm text-danger">{err}</p>}
    </OpModal>
  );
}

// ---------- Değişken Özelliklerini Tanımla ----------
interface EditRow { value: number | string; count: number; label: string; missing: boolean }
interface EditVar { label: string; measure: Measure; rows: EditRow[]; scan: ScanResult }

export function DefPropsDialog() {
  const ds = useStore((s) => s.dataset)!;
  const all = useVars();
  const [sel, setSel] = useState<string[]>([]);
  const [cur, setCur] = useState('');
  const [edits, setEdits] = useState<Record<string, EditVar>>({});
  const init = (name: string): EditVar => {
    const v = ds.variables.find((x) => x.name === name)!;
    const scan = scanValues(ds, name);
    const rows: EditRow[] = scan.values.map((x) => ({ value: x.value, count: x.count, label: x.label, missing: x.missing }));
    // veride geçmeyen ama tanımlı etiket / eksik kodlar da korunur
    const has = (val: number | string) => rows.some((r) => String(r.value) === String(val));
    for (const l of v.valueLabels) if (!has(l.value)) rows.push({ value: l.value, count: 0, label: l.label, missing: false });
    for (const m of v.missing) { const r = rows.find((x) => String(x.value) === String(m)); if (r) r.missing = true; else rows.push({ value: m, count: 0, label: '', missing: true }); }
    return { label: v.label, measure: v.measure, rows, scan };
  };
  const onSel = (next: string[]) => {
    const e = { ...edits };
    for (const n of next) if (!e[n]) e[n] = init(n);
    setEdits(e); setSel(next);
    if (!next.includes(cur)) setCur(next[next.length - 1] ?? '');
    else if (!cur && next.length) setCur(next[0]);
  };
  const ev = cur ? edits[cur] : undefined;
  const setRow = (i: number, p: Partial<EditRow>) => setEdits({ ...edits, [cur]: { ...ev!, rows: ev!.rows.map((r, k) => (k === i ? { ...r, ...p } : r)) } });
  const defs: VarDef[] = sel.map((n) => {
    const e = edits[n];
    return { name: n, label: e.label, measure: e.measure, valueLabels: e.rows.filter((r) => r.label.trim()).map((r) => ({ value: r.value, label: r.label })), missing: e.rows.filter((r) => r.missing).map((r) => r.value) };
  });
  const curVar = ds.variables.find((v) => v.name === cur);
  return (
    <OpModal title="Değişken Özelliklerini Tanımla" label="Değişken Özellikleri" width={860} tall ready={sel.length > 0}
      description="Değişkenleri seçin; veride geçen değerler ve sayıları listelenir. Değer etiketi, ölçü ve eksik değer tanımlayıp tek adımda uygulayın (Geri al ile döner)."
      build={(d) => applyDefinitions(d, defs)}>
      <div className="grid gap-3 md:grid-cols-[14rem_1fr]">
        <VarChecks label="Değişkenler" vars={all} selected={sel} onChange={onSel} height="h-72" />
        <div className="min-w-0">
          {!ev || !curVar ? <p className="text-sm text-muted">Soldan bir ya da daha fazla değişken seçin.</p> : (
            <div className="flex flex-col gap-2">
              {sel.length > 1 && (
                <div role="tablist" aria-label="Seçilen değişkenler" className="flex flex-wrap gap-1">
                  {sel.map((n) => <button key={n} role="tab" aria-selected={n === cur} onClick={() => setCur(n)} className={`rounded border px-2 py-0.5 text-xs ${n === cur ? 'border-accent bg-accentsoft text-accent' : 'border-line'}`}>{n}</button>)}
                </div>
              )}
              <div className="flex flex-wrap items-end gap-3">
                <label className="flex min-w-0 flex-1 flex-col gap-1 text-sm">Değişken etiketi<input value={ev.label} onChange={(e) => setEdits({ ...edits, [cur]: { ...ev, label: e.target.value } })} className={input} /></label>
                <label className="flex flex-col gap-1 text-sm">Ölçü
                  <select value={curVar.type === 'string' ? 'nominal' : ev.measure} disabled={curVar.type === 'string'} onChange={(e) => setEdits({ ...edits, [cur]: { ...ev, measure: e.target.value as Measure } })} className={input}>
                    {(['scale', 'ordinal', 'nominal'] as Measure[]).map((m) => <option key={m} value={m}>{MEASURE_LABEL[m]}</option>)}</select></label>
              </div>
              <div className="text-xs text-muted tnum">{ev.scan.n} gözlem{ev.scan.systemMissing ? `; ${ev.scan.systemMissing} boş (sistem eksik)` : ''}{ev.scan.truncated ? `; yalnızca ilk ${ev.scan.values.length} farklı değer gösteriliyor` : ''}</div>
              <div className="max-h-64 overflow-auto rounded-md border border-line">
                <table className="w-full text-sm">
                  <thead className="sticky top-0 bg-panel2 text-left text-muted"><tr><th className="px-2 py-1 font-medium">Değer</th><th className="px-2 py-1 text-right font-medium">Sayı</th><th className="px-2 py-1 font-medium">Etiket</th><th className="px-2 py-1 font-medium">Eksik</th></tr></thead>
                  <tbody>{ev.rows.map((r, i) => (
                    <tr key={`${typeof r.value}${r.value}`} className="border-t border-line">
                      <td className="px-2 py-0.5 tnum">{String(r.value)}</td>
                      <td className="px-2 py-0.5 text-right tnum">{r.count || <span className="text-muted" title="Veride yok">—</span>}</td>
                      <td className="px-2 py-0.5"><input aria-label={`${String(r.value)} etiketi`} className={`${input} w-full py-0.5`} value={r.label} onChange={(e) => setRow(i, { label: e.target.value })} /></td>
                      <td className="px-2 py-0.5"><input type="checkbox" aria-label={`${String(r.value)} eksik değer`} className="accent-[var(--accent)]" checked={r.missing} onChange={(e) => setRow(i, { missing: e.target.checked })} /></td>
                    </tr>))}</tbody>
                </table>
              </div>
              {!ev.rows.length && <p className="text-sm text-muted">Bu değişkende değer yok.</p>}
            </div>
          )}
        </div>
      </div>
    </OpModal>
  );
}

// ---------- Tablodan Veri Gir ----------
const toNum = (s: string): number | null => { const t = s.trim().replace(',', '.'); if (t === '') return null; const n = Number(t); return Number.isFinite(n) ? n : NaN; };

export function TableEntryDialog() {
  const [kind, setKind] = useState<'cross' | 'single'>('cross');
  const [rowName, setRowName] = useState('satir');
  const [colName, setColName] = useState('sutun');
  const [freqName, setFreqName] = useState('frekans');
  const [rowCats, setRowCats] = useState(['Kategori 1', 'Kategori 2']);
  const [colCats, setColCats] = useState(['Kategori 1', 'Kategori 2']);
  const [cells, setCells] = useState<string[][]>([['', ''], ['', '']]);
  const [weight, setWeight] = useState(true);
  const [err, setErr] = useState<string | null>(null);
  const nc = kind === 'cross' ? colCats.length : 1;
  const resize = (nr: number, ncol: number) => {
    setCells(Array.from({ length: nr }, (_, i) => Array.from({ length: ncol }, (_, j) => cells[i]?.[j] ?? '')));
  };
  const addRow = () => { if (rowCats.length < MAX_CATS) { setRowCats([...rowCats, `Kategori ${rowCats.length + 1}`]); resize(rowCats.length + 1, nc); } };
  const delRow = () => { if (rowCats.length > 2) { setRowCats(rowCats.slice(0, -1)); resize(rowCats.length - 1, nc); } };
  const addCol = () => { if (colCats.length < MAX_CATS) { setColCats([...colCats, `Kategori ${colCats.length + 1}`]); resize(rowCats.length, colCats.length + 1); } };
  const delCol = () => { if (colCats.length > 2) { setColCats(colCats.slice(0, -1)); resize(rowCats.length, colCats.length - 1); } };
  const build = () => datasetFromFreqTable({
    kind, rowName, rowCats, colName, colCats, freqName, weight,
    counts: rowCats.map((_, i) => Array.from({ length: nc }, (_, j) => { const v = toNum(cells[i]?.[j] ?? ''); return v === null ? null : v; })),
  });
  const ok = () => { try { adoptDataset('Tablodan Veri Gir', build()); closeDialog(); } catch (e) { setErr(e instanceof Error ? e.message : String(e)); } };
  const paste = () => { try { pasteOpCode(build().code); closeDialog(); } catch (e) { setErr(e instanceof Error ? e.message : String(e)); } };
  const hasDs = useStore((s) => !!s.dataset);
  const ready = !validateVarName(rowName) && (kind === 'single' || (!validateVarName(colName) && colName !== rowName)) && !validateVarName(freqName);
  return (
    <Modal open onClose={closeDialog} title="Tablodan Veri Gir" width={760} tall
      description={`Ders kitabındaki ya da sınavdaki bir frekans tablosunu doğrudan yazın; kategori değişkenleri ve frekans sütunuyla yeni bir veri kümesi kurulur${hasDs ? ' (mevcut veri bunun yerine geçer; Geri al ile döner)' : ''}. Ki-kare, McNemar, uyum iyiliği testleri için.`}
      footer={<><Button variant="primary" disabled={!ready} onClick={ok}>Tamam</Button><Button disabled={!ready} onClick={paste}>Kodu Yapıştır</Button><Button onClick={closeDialog}>İptal</Button></>}>
      <div className="flex flex-col gap-3">
        <div role="radiogroup" aria-label="Tablo türü" className="flex flex-wrap gap-4 text-sm">
          <label className="flex items-center gap-2"><input type="radio" name="tk" className="accent-[var(--accent)]" checked={kind === 'cross'} onChange={() => { setKind('cross'); resize(rowCats.length, colCats.length); }} />Çapraz tablo (satır × sütun)</label>
          <label className="flex items-center gap-2"><input type="radio" name="tk" className="accent-[var(--accent)]" checked={kind === 'single'} onChange={() => { setKind('single'); resize(rowCats.length, 1); }} />Tek değişkenli frekans listesi</label>
        </div>
        <div className="flex flex-wrap gap-3">
          <TextField label={kind === 'cross' ? 'Satır değişkeni adı' : 'Değişken adı'} value={rowName} onChange={setRowName} error={validateVarName(rowName)} width="w-44" />
          {kind === 'cross' && <TextField label="Sütun değişkeni adı" value={colName} onChange={setColName} error={validateVarName(colName) ?? (colName === rowName ? 'Satır adıyla aynı olamaz.' : null)} width="w-44" />}
          <TextField label="Frekans değişkeni adı" value={freqName} onChange={setFreqName} error={validateVarName(freqName)} width="w-44" />
        </div>
        <div className="overflow-auto rounded-md border border-line">
          <table className="text-sm" aria-label="Frekans tablosu">
            <thead>
              <tr className="bg-panel2"><th className="px-2 py-1 text-left font-medium text-muted">{kind === 'cross' ? `${rowName} ↓ / ${colName} →` : rowName}</th>
                {kind === 'cross' ? colCats.map((c, j) => <th key={j} className="px-1 py-1"><input aria-label={`Sütun ${j + 1} kategorisi`} className={`${input} w-28 py-0.5 text-center`} value={c} onChange={(e) => setColCats(colCats.map((x, k) => (k === j ? e.target.value : x)))} /></th>) : <th className="px-2 py-1 text-left font-medium text-muted">{freqName}</th>}</tr>
            </thead>
            <tbody>{rowCats.map((r, i) => (
              <tr key={i} className="border-t border-line">
                <th className="px-1 py-1"><input aria-label={`Satır ${i + 1} kategorisi`} className={`${input} w-36 py-0.5`} value={r} onChange={(e) => setRowCats(rowCats.map((x, k) => (k === i ? e.target.value : x)))} /></th>
                {Array.from({ length: nc }, (_, j) => (
                  <td key={j} className="px-1 py-1"><input aria-label={`Frekans: ${r} ${kind === 'cross' ? colCats[j] : ''}`} inputMode="decimal" className={`${input} w-28 py-0.5 text-right tnum`} value={cells[i]?.[j] ?? ''}
                    onChange={(e) => setCells(cells.map((row, a) => (a === i ? row.map((x, b) => (b === j ? e.target.value : x)) : row)))} /></td>))}
              </tr>))}</tbody>
          </table>
        </div>
        <div className="flex flex-wrap gap-2">
          <Button onClick={addRow} disabled={rowCats.length >= MAX_CATS}>+ Satır</Button><Button onClick={delRow} disabled={rowCats.length <= 2}>− Satır</Button>
          {kind === 'cross' && <><Button onClick={addCol} disabled={colCats.length >= MAX_CATS}>+ Sütun</Button><Button onClick={delCol} disabled={colCats.length <= 2}>− Sütun</Button></>}
        </div>
        <label className="flex items-center gap-2 text-sm"><input type="checkbox" className="accent-[var(--accent)]" checked={weight} onChange={(e) => setWeight(e.target.checked)} />Olguları frekans değişkenine göre otomatik ağırlıklandır (önerilir)</label>
        {err && <p role="alert" className="text-sm text-danger">{err}</p>}
      </div>
    </Modal>
  );
}
