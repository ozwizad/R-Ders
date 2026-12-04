import { useMemo, useRef, useState } from 'react';
import { Button } from '../components/Button';
import { MeasureIcon } from '../components/Icons';
import { Modal } from '../components/Modal';
import { dataApi, FILTER_VAR, type RecodeRule, type SortKey } from '../lib/ext';
import { closeDialog, doCompute, doFilter, doRandom, doRecode, doSort, toast, validateCompute } from '../state/actions';
import { getState, useStore } from '../state/store';
import { FUNCTIONS } from './functions';

const input = 'rounded border border-line bg-panel px-2 py-1.5 text-sm';
const useVars = () => {
  const ds = useStore((s) => s.dataset)!;
  return ds.variables.filter((v) => v.name !== FILTER_VAR);
};

function VarPicker({ onPick, height = 'h-40' }: { onPick: (name: string) => void; height?: string }) {
  const vars = useVars();
  return (
    <div role="listbox" aria-label="Değişkenler" className={`${height} overflow-auto rounded-md border border-line bg-panel p-1`}>
      {vars.map((v) => (
        <div key={v.name} role="option" aria-selected="false" tabIndex={0} onDoubleClick={() => onPick(v.name)} onClick={() => onPick(v.name)}
          onKeyDown={(e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); onPick(v.name); } }}
          className="flex cursor-pointer items-center gap-2 rounded px-2 py-1 text-sm hover:bg-panel2" title={v.label}>
          <MeasureIcon measure={v.measure} type={v.type} title={false} /><span className="truncate">{v.name}</span>
        </div>
      ))}
    </div>
  );
}

export function ComputeDialog() {
  const ds = getState().dataset!;
  const ta = useRef<HTMLTextAreaElement>(null);
  const [target, setTarget] = useState('yeni_degisken');
  const [label, setLabel] = useState('');
  const [expr, setExpr] = useState('');
  const [err, setErr] = useState<string | null>(null);
  const nameErr = useMemo(() => dataApi.validateVarName(target, ds.variables.map((v) => v.name)), [target, ds.variables]);
  const exprErr = useMemo(() => (nameErr ? null : validateCompute(expr, target)), [expr, target, nameErr]);
  const insert = (t: string) => {
    const el = ta.current; const a = el?.selectionStart ?? expr.length; const b = el?.selectionEnd ?? expr.length;
    setExpr(expr.slice(0, a) + t + expr.slice(b));
    requestAnimationFrame(() => { el?.focus(); el?.setSelectionRange(a + t.length, a + t.length); });
  };
  const ok = !nameErr && expr.trim() && !exprErr;
  const submit = () => { const e = doCompute(target, expr, label || undefined); if (e) setErr(e); else { toast(`"${target}" değişkeni oluşturuldu.`, 'ok'); closeDialog(); } };
  const groups = Array.from(new Set(FUNCTIONS.map((f) => f.group)));
  return (
    <Modal open onClose={closeDialog} title="Değişken Hesapla" width={760}
      footer={<><Button variant="primary" disabled={!ok} onClick={submit}>Tamam</Button><Button onClick={closeDialog}>İptal</Button></>}>
      <div className="grid gap-4 md:grid-cols-[13rem_1fr_14rem]">
        <div className="flex flex-col gap-1.5"><span className="text-sm font-medium">Değişkenler</span><VarPicker onPick={insert} height="h-64" /></div>
        <div className="flex flex-col gap-3">
          <label className="flex flex-col gap-1 text-sm">Hedef değişken<input value={target} onChange={(e) => setTarget(e.target.value)} className={`${input} ${nameErr ? 'border-danger' : ''}`} aria-invalid={!!nameErr} />
            {nameErr && <span className="text-xs text-danger">{nameErr}</span>}</label>
          <label className="flex flex-col gap-1 text-sm">Etiket (isteğe bağlı)<input value={label} onChange={(e) => setLabel(e.target.value)} className={input} /></label>
          <label className="flex flex-col gap-1 text-sm">Sayısal ifade
            <textarea ref={ta} value={expr} onChange={(e) => setExpr(e.target.value)} rows={5} spellCheck={false} placeholder="örn. (ders_calisma_saati * 2) + onceki_not / 10" className={`${input} font-mono ${exprErr ? 'border-danger' : ''}`} aria-invalid={!!exprErr} /></label>
          <div role="status" aria-live="polite" className="min-h-[1.5rem] text-sm">
            {expr.trim() && !nameErr && (exprErr ? <span className="text-danger">{exprErr}</span> : <span className="text-ok">İfade geçerli.</span>)}
            {err && <span className="text-danger">{err}</span>}
          </div>
          <div className="flex flex-wrap gap-1" aria-label="İşleçler">{['+', '-', '*', '/', '^', '(', ')', '==', '!=', '<', '<=', '>', '>=', 'AND', 'OR', 'NOT'].map((o) => <button key={o} type="button" className="min-w-8 rounded border border-line bg-panel px-2 py-0.5 text-sm hover:bg-panel2" onClick={() => insert(/^[A-Z]/.test(o) ? ` ${o} ` : o)}>{o}</button>)}</div>
        </div>
        <div className="flex flex-col gap-1.5"><span className="text-sm font-medium">İşlevler</span>
          <div className="h-64 overflow-auto rounded-md border border-line bg-panel p-1 text-sm">
            {groups.map((g) => (
              <div key={g}><div className="px-2 pt-1 text-xs font-medium text-muted">{g}</div>
                {FUNCTIONS.filter((f) => f.group === g).map((f) => <button key={f.name} type="button" title={f.help} onClick={() => insert(f.sig)} className="block w-full rounded px-2 py-0.5 text-left font-mono text-[0.8125rem] hover:bg-panel2">{f.sig}</button>)}
              </div>
            ))}
          </div>
        </div>
      </div>
    </Modal>
  );
}

function parseVal(s: string): number | string { const t = s.trim(); const n = Number(t.replace(',', '.')); return t !== '' && Number.isFinite(n) ? n : t; }
type RuleRow = { kind: RecodeRule['kind']; a: string; b: string; to: string; toKind: 'value' | 'sysmis' | 'copy' };

export function RecodeDialog({ same }: { same: boolean }) {
  const ds = getState().dataset!;
  const vars = useVars();
  const [source, setSource] = useState(vars[0]?.name ?? '');
  const [target, setTarget] = useState('');
  const [rows, setRows] = useState<RuleRow[]>([{ kind: 'value', a: '', b: '', to: '', toKind: 'value' }]);
  const [err, setErr] = useState<string | null>(null);
  const nameErr = same || !target ? null : dataApi.validateVarName(target, ds.variables.map((v) => v.name));
  const upd = (i: number, p: Partial<RuleRow>) => setRows(rows.map((r, j) => (j === i ? { ...r, ...p } : r)));
  const toRule = (r: RuleRow): RecodeRule | null => {
    const to = r.toKind === 'sysmis' ? null : r.toKind === 'copy' ? 'copy' : parseVal(r.to);
    switch (r.kind) {
      case 'value': return r.a.trim() === '' ? null : { kind: 'value', value: parseVal(r.a), to: to === 'copy' ? null : to };
      case 'range': { const lo = r.a.trim() === '' ? null : Number(r.a.replace(',', '.')); const hi = r.b.trim() === '' ? null : Number(r.b.replace(',', '.')); return lo === null && hi === null ? null : { kind: 'range', lo, hi, to: to === 'copy' ? null : to }; }
      case 'missing': return { kind: 'missing', to: to === 'copy' ? null : to };
      default: return { kind: 'else', to };
    }
  };
  const rules = rows.map(toRule).filter((r): r is RecodeRule => !!r);
  const ok = !!source && rules.length > 0 && (same || (target && !nameErr));
  const submit = () => {
    const e = doRecode(source, same ? null : target, rules);
    if (e) setErr(e); else { toast(same ? `"${source}" yeniden kodlandı.` : `"${target}" oluşturuldu.`, 'ok'); closeDialog(); }
  };
  return (
    <Modal open onClose={closeDialog} title={same ? 'Aynı Değişkenlere Yeniden Kodla' : 'Farklı Değişkenlere Yeniden Kodla'} width={760}
      description={same ? 'Seçilen değişkenin değerleri yerinde değişir (Geri al ile döndürebilirsiniz).' : 'Özgün değişken korunur; sonuç yeni bir değişkene yazılır.'}
      footer={<><Button variant="primary" disabled={!ok} onClick={submit}>Tamam</Button><Button onClick={closeDialog}>İptal</Button></>}>
      <div className="flex flex-col gap-3">
        <div className="flex flex-wrap gap-3">
          <label className="flex flex-col gap-1 text-sm">Değişken
            <select value={source} onChange={(e) => setSource(e.target.value)} className={input}>{vars.map((v) => <option key={v.name}>{v.name}</option>)}</select></label>
          {!same && <label className="flex flex-col gap-1 text-sm">Yeni değişken adı
            <input value={target} onChange={(e) => setTarget(e.target.value)} className={`${input} ${nameErr ? 'border-danger' : ''}`} />{nameErr && <span className="text-xs text-danger">{nameErr}</span>}</label>}
        </div>
        <table className="w-full text-sm"><thead><tr className="text-left text-muted"><th className="pb-1 font-medium">Eski değer</th><th className="pb-1 font-medium">Yeni değer</th><th /></tr></thead>
          <tbody>{rows.map((r, i) => (
            <tr key={i} className="align-top">
              <td className="pb-2 pr-3"><div className="flex flex-wrap items-center gap-1.5">
                <select aria-label="Kural türü" value={r.kind} onChange={(e) => upd(i, { kind: e.target.value as RuleRow['kind'] })} className={input}>
                  <option value="value">Değer</option><option value="range">Aralık</option><option value="missing">Eksik değer</option><option value="else">Diğer tümü</option></select>
                {r.kind === 'value' && <input aria-label="Eski değer" value={r.a} onChange={(e) => upd(i, { a: e.target.value })} className={`${input} w-24`} />}
                {r.kind === 'range' && <><input aria-label="En küçük" placeholder="en küçük" value={r.a} onChange={(e) => upd(i, { a: e.target.value })} className={`${input} w-20`} /><span>–</span><input aria-label="En büyük" placeholder="en büyük" value={r.b} onChange={(e) => upd(i, { b: e.target.value })} className={`${input} w-20`} /></>}
              </div></td>
              <td className="pb-2 pr-3"><div className="flex flex-wrap items-center gap-1.5">
                <select aria-label="Yeni değer türü" value={r.toKind} onChange={(e) => upd(i, { toKind: e.target.value as RuleRow['toKind'] })} className={input}>
                  <option value="value">Değer</option><option value="sysmis">Sistem eksik</option>{r.kind === 'else' && <option value="copy">Eskiyi koru</option>}</select>
                {r.toKind === 'value' && <input aria-label="Yeni değer" value={r.to} onChange={(e) => upd(i, { to: e.target.value })} className={`${input} w-24`} />}
              </div></td>
              <td><Button variant="ghost" aria-label="Kuralı sil" onClick={() => setRows(rows.filter((_, j) => j !== i))}>Sil</Button></td>
            </tr>))}</tbody></table>
        <div><Button onClick={() => setRows([...rows, { kind: 'value', a: '', b: '', to: '', toKind: 'value' }])}>+ Kural ekle</Button></div>
        {err && <p role="alert" className="text-sm text-danger">{err}</p>}
      </div>
    </Modal>
  );
}

export function FilterDialog() {
  const ds = getState().dataset!;
  const active = ds.variables.some((v) => v.name === FILTER_VAR);
  const [expr, setExpr] = useState('');
  const [err, setErr] = useState<string | null>(null);
  const ta = useRef<HTMLTextAreaElement>(null);
  const liveErr = useMemo(() => {
    if (!expr.trim()) return null;
    try { dataApi.filterCases({ ...ds, rows: ds.rows.slice(0, 30) }, expr); return null; } catch (e) { return e instanceof Error ? e.message : String(e); }
  }, [expr, ds]);
  const submit = () => { const e = doFilter(expr); if (e) setErr(e); else closeDialog(); };
  return (
    <Modal open onClose={closeDialog} title="Gözlem Seç (Filtre)" width={640}
      description="Yalnızca koşulu sağlayan gözlemler tutulur; diğerleri veriden çıkarılır (Düzenle > Geri al ile döndürebilirsiniz). Örn. final_notu >= 50 AND devamsizlik < 8"
      footer={<>
        {active && <Button className="mr-auto" onClick={() => { doFilter(null); closeDialog(); toast('Filtre kaldırıldı.', 'ok'); }}>Tüm gözlemleri kullan</Button>}
        <Button variant="primary" disabled={!expr.trim() || !!liveErr} onClick={submit}>Tamam</Button><Button onClick={closeDialog}>İptal</Button></>}>
      <div className="grid gap-3 md:grid-cols-[13rem_1fr]">
        <VarPicker onPick={(n) => { setExpr((e) => e + n); ta.current?.focus(); }} height="h-44" />
        <div className="flex flex-col gap-2">
          <textarea ref={ta} aria-label="Koşul" value={expr} onChange={(e) => setExpr(e.target.value)} rows={4} spellCheck={false} className={`${input} font-mono ${liveErr ? 'border-danger' : ''}`} placeholder="final_notu >= 50" />
          <div role="status" className="min-h-[1.5rem] text-sm">{expr.trim() && (liveErr ? <span className="text-danger">{liveErr}</span> : <span className="text-ok">Koşul geçerli.</span>)}{err && <span className="text-danger">{err}</span>}</div>
        </div>
      </div>
    </Modal>
  );
}

export function SortDialog() {
  const vars = useVars();
  const [keys, setKeys] = useState<SortKey[]>([{ name: vars[0]?.name ?? '', order: 'asc' }]);
  const [err, setErr] = useState<string | null>(null);
  const upd = (i: number, p: Partial<SortKey>) => setKeys(keys.map((k, j) => (j === i ? { ...k, ...p } : k)));
  const submit = () => { const e = doSort(keys.filter((k) => k.name)); if (e) setErr(e); else { toast('Gözlemler sıralandı.', 'ok'); closeDialog(); } };
  return (
    <Modal open onClose={closeDialog} title="Gözlemleri Sırala" width={520}
      footer={<><Button variant="primary" onClick={submit}>Tamam</Button><Button onClick={closeDialog}>İptal</Button></>}>
      <div className="flex flex-col gap-2">
        {keys.map((k, i) => (
          <div key={i} className="flex items-center gap-2">
            <span className="w-16 text-sm text-muted">{i === 0 ? 'Önce' : 'Sonra'}</span>
            <select aria-label={`${i + 1}. sıralama değişkeni`} value={k.name} onChange={(e) => upd(i, { name: e.target.value })} className={`${input} flex-1`}>{vars.map((v) => <option key={v.name}>{v.name}</option>)}</select>
            <select aria-label="Sıralama yönü" value={k.order} onChange={(e) => upd(i, { order: e.target.value as 'asc' | 'desc' })} className={input}><option value="asc">Artan</option><option value="desc">Azalan</option></select>
            {keys.length > 1 && <Button variant="ghost" aria-label="Anahtarı sil" onClick={() => setKeys(keys.filter((_, j) => j !== i))}>Sil</Button>}
          </div>
        ))}
        <div><Button onClick={() => setKeys([...keys, { name: vars[0]?.name ?? '', order: 'asc' }])}>+ Anahtar ekle</Button></div>
        {err && <p role="alert" className="text-sm text-danger">{err}</p>}
      </div>
    </Modal>
  );
}

export function RandomDialog() {
  const [pct, setPct] = useState(50);
  const [seed, setSeed] = useState('');
  const [err, setErr] = useState<string | null>(null);
  const bad = !(pct > 0 && pct < 100);
  const submit = () => { const e = doRandom(pct, seed.trim() ? Number(seed) : undefined); if (e) setErr(e); else closeDialog(); };
  return (
    <Modal open onClose={closeDialog} title="Rastgele Örneklem" width={460} description="Gözlemlerin belirtilen yüzdesi rastgele seçilir; kalanlar veriden çıkarılır (Geri al ile döndürebilirsiniz)."
      footer={<><Button variant="primary" disabled={bad} onClick={submit}>Tamam</Button><Button onClick={closeDialog}>İptal</Button></>}>
      <div className="flex flex-col gap-3">
        <label className="flex flex-col gap-1 text-sm">Seçilecek yüzde (%)<input type="number" min={1} max={99} value={pct} onChange={(e) => setPct(Number(e.target.value))} className={`${input} w-28 tnum`} /></label>
        <label className="flex flex-col gap-1 text-sm">Tohum (isteğe bağlı; aynı tohum aynı örneklemi verir)<input type="number" value={seed} onChange={(e) => setSeed(e.target.value)} className={`${input} w-40 tnum`} /></label>
        {err && <p role="alert" className="text-sm text-danger">{err}</p>}
      </div>
    </Modal>
  );
}
