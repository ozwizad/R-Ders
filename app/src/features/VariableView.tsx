import { useState } from 'react';
import type { Measure, Role, ValueLabel, VarType, Variable } from '../engine/types';
import { Button } from '../components/Button';
import { MeasureIcon } from '../components/Icons';
import { Modal } from '../components/Modal';
import { MEASURE_LABEL, MEASURE_R } from '../lib/measure';
import { closeDialog, openDialog, toast, updateVariable } from '../state/actions';
import { getState, setState, useStore } from '../state/store';

const ROLES: Record<Role, string> = { input: 'Girdi', target: 'Hedef', both: 'Her ikisi', none: 'Hiçbiri' };
const cell = 'border-b border-r border-line px-1.5 py-1 align-middle';
const field = 'w-full rounded border border-transparent bg-transparent px-1.5 py-0.5 hover:border-line focus:border-accent';

function NameInput({ col, value }: { col: number; value: string }) {
  const [v, setV] = useState(value);
  const [err, setErr] = useState<string | null>(null);
  const commit = () => {
    if (v === value) { setErr(null); return; }
    const e = updateVariable(col, { name: v });
    if (e) { setErr(e); toast(e, 'warn'); } else setErr(null);
  };
  return (
    <input value={v} aria-label={`Ad: ${value}`} aria-invalid={!!err} title={err ?? undefined} onChange={(e) => setV(e.target.value)} onBlur={commit}
      onKeyDown={(e) => { if (e.key === 'Enter') (e.target as HTMLInputElement).blur(); if (e.key === 'Escape') { setV(value); setErr(null); } }}
      className={`${field} font-medium ${err ? '!border-danger' : ''}`} />
  );
}
function TextInput({ col, field: f, value, label, number }: { col: number; field: 'label' | 'width' | 'decimals'; value: string | number; label: string; number?: boolean }) {
  const [v, setV] = useState(String(value));
  const commit = () => {
    if (v === String(value)) return;
    if (number) { const n = Math.max(0, Math.min(f === 'decimals' ? 8 : 64, Math.round(Number(v)))); if (Number.isFinite(n)) updateVariable(col, { [f]: n } as Partial<Variable>); else setV(String(value)); }
    else updateVariable(col, { [f]: v } as Partial<Variable>);
  };
  return <input value={v} aria-label={label} inputMode={number ? 'numeric' : undefined} onChange={(e) => setV(e.target.value)} onBlur={commit} onKeyDown={(e) => { if (e.key === 'Enter') (e.target as HTMLInputElement).blur(); }} className={`${field} ${number ? 'w-16 text-right tnum' : ''}`} />;
}

export function summarizeLabels(v: Variable): string {
  if (!v.valueLabels.length) return 'Yok';
  const s = v.valueLabels.slice(0, 3).map((l) => `${l.value}=${l.label}`).join(', ');
  return v.valueLabels.length > 3 ? `${s}…` : s;
}

export function VariableView() {
  const ds = useStore((s) => s.dataset)!;
  const sel = useStore((s) => s.sel);
  return (
    <div className="h-full overflow-auto">
      <table className="w-full min-w-[62rem] table-fixed border-collapse text-[0.8125rem]">
        <colgroup>{['3rem', '10rem', '6.5rem', '5rem', '5rem', '12rem', '9rem', '6rem', '10rem', '6rem'].map((w, i) => <col key={i} style={{ width: w }} />)}</colgroup>
        <thead className="sticky top-0 z-[1] bg-panel2 text-left">
          <tr>
            {['', 'Ad', 'Tür', 'Genişlik', 'Ondalık', 'Etiket', 'Değerler', 'Eksik', 'Ölçü', 'Rol'].map((h, i) => <th key={i} scope="col" className={`${cell} font-medium`}>{h}</th>)}
          </tr>
        </thead>
        <tbody>
          {ds.variables.map((v, c) => (
            <tr key={c} className={sel?.kind === 'col' && sel.col === c ? 'bg-sel' : c % 2 ? 'bg-rowalt' : 'bg-panel'} onClick={() => setState({ sel: { kind: 'col', col: c } })}>
              <th scope="row" className={`${cell} w-12 bg-panel2 text-right font-normal text-muted tnum`}>{c + 1}</th>
              <td className={cell}><div className="flex items-center gap-1.5"><MeasureIcon measure={v.measure} type={v.type} /><NameInput key={v.name} col={c} value={v.name} /></div></td>
              <td className={cell}>
                <select aria-label={`Tür: ${v.name}`} className={field} value={v.type} onChange={(e) => updateVariable(c, { type: e.target.value as VarType })}>
                  <option value="numeric">Sayısal</option><option value="string">Metin</option>
                </select>
              </td>
              <td className={cell}><TextInput key={`w${v.width}`} col={c} field="width" value={v.width} label={`Genişlik: ${v.name}`} number /></td>
              <td className={cell}><TextInput key={`d${v.decimals}`} col={c} field="decimals" value={v.decimals} label={`Ondalık: ${v.name}`} number /></td>
              <td className={cell}><TextInput key={`l${v.label}`} col={c} field="label" value={v.label} label={`Etiket: ${v.name}`} /></td>
              <td className={cell}><button className={`${field} truncate text-left`} onClick={() => openDialog({ kind: 'valuelabels', col: c })} aria-label={`Değer etiketleri: ${v.name}`}>{summarizeLabels(v)}</button></td>
              <td className={cell}><button className={`${field} truncate text-left`} onClick={() => openDialog({ kind: 'missing', col: c })} aria-label={`Eksik değerler: ${v.name}`}>{v.missing.length ? v.missing.join(', ') : 'Yok'}</button></td>
              <td className={cell}>
                <select aria-label={`Ölçü: ${v.name}`} className={field} value={v.measure} title={`R tipi: ${MEASURE_R[v.measure]}`} disabled={v.type === 'string' && false}
                  onChange={(e) => updateVariable(c, { measure: e.target.value as Measure })}>
                  {(Object.keys(MEASURE_LABEL) as Measure[]).map((m) => <option key={m} value={m}>{MEASURE_LABEL[m]} ({MEASURE_R[m]})</option>)}
                </select>
              </td>
              <td className={cell}>
                <select aria-label={`Rol: ${v.name}`} className={field} value={v.role} onChange={(e) => updateVariable(c, { role: e.target.value as Role })}>
                  {(Object.keys(ROLES) as Role[]).map((r) => <option key={r} value={r}>{ROLES[r]}</option>)}
                </select>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

export function ValueLabelsDialog({ col }: { col: number }) {
  const v = getState().dataset!.variables[col];
  const [rows, setRows] = useState<{ value: string; label: string }[]>(v.valueLabels.map((l) => ({ value: String(l.value), label: l.label })));
  const [err, setErr] = useState<string | null>(null);
  const save = () => {
    const out: ValueLabel[] = []; const seen = new Set<string>();
    for (const r of rows) {
      if (!r.value.trim() && !r.label.trim()) continue;
      if (!r.value.trim()) { setErr('Her etiketin bir değeri olmalı.'); return; }
      const key = r.value.trim();
      if (seen.has(key)) { setErr(`"${key}" değeri iki kez tanımlı.`); return; }
      seen.add(key);
      if (v.type === 'numeric') {
        const n = Number(key.replace(',', '.'));
        if (!Number.isFinite(n)) { setErr(`"${key}" sayı değil; bu değişken sayısal.`); return; }
        out.push({ value: n, label: r.label });
      } else out.push({ value: key, label: r.label });
    }
    updateVariable(col, { valueLabels: out });
    closeDialog();
  };
  return (
    <Modal open onClose={closeDialog} title={`Değer Etiketleri: ${v.name}`} description="Örn. değer 1, etiket Kadın. Veri Görünümü'nde 'Değer etiketlerini göster' ile görünür; analizde kategori adı olur."
      footer={<><Button onClick={closeDialog}>İptal</Button><Button variant="primary" onClick={save}>Tamam</Button></>}>
      <div className="flex flex-col gap-2">
        {rows.map((r, i) => (
          <div key={i} className="flex items-center gap-2">
            <input aria-label={`Değer ${i + 1}`} placeholder="Değer" value={r.value} className="w-24 rounded border border-line bg-panel px-2 py-1 tnum" onChange={(e) => setRows(rows.map((x, j) => (j === i ? { ...x, value: e.target.value } : x)))} />
            <span aria-hidden>=</span>
            <input aria-label={`Etiket ${i + 1}`} placeholder="Etiket" value={r.label} className="flex-1 rounded border border-line bg-panel px-2 py-1" onChange={(e) => setRows(rows.map((x, j) => (j === i ? { ...x, label: e.target.value } : x)))} />
            <Button variant="ghost" aria-label="Satırı sil" onClick={() => setRows(rows.filter((_, j) => j !== i))}>Sil</Button>
          </div>
        ))}
        <div><Button onClick={() => setRows([...rows, { value: '', label: '' }])}>+ Etiket ekle</Button></div>
        {err && <p role="alert" className="text-sm text-danger">{err}</p>}
      </div>
    </Modal>
  );
}

export function MissingDialog({ col }: { col: number }) {
  const v = getState().dataset!.variables[col];
  const [text, setText] = useState(v.missing.join(', '));
  const [err, setErr] = useState<string | null>(null);
  const save = () => {
    const parts = text.split(/[,;]/).map((x) => x.trim()).filter(Boolean);
    const vals: (number | string)[] = [];
    for (const p of parts) {
      if (v.type === 'numeric') { const n = Number(p.replace(',', '.')); if (!Number.isFinite(n)) { setErr(`"${p}" sayı değil.`); return; } vals.push(n); } else vals.push(p);
    }
    updateVariable(col, { missing: vals });
    closeDialog();
  };
  return (
    <Modal open onClose={closeDialog} title={`Eksik Değerler: ${v.name}`} description="Bu değerler analizde NA (eksik) sayılır. Virgülle ayırın; örn. 99, -1. Boş bırakırsanız tanım yoktur."
      footer={<><Button onClick={closeDialog}>İptal</Button><Button variant="primary" onClick={save}>Tamam</Button></>}>
      <label className="flex flex-col gap-1 text-sm">Eksik değer kodları
        <input value={text} onChange={(e) => setText(e.target.value)} placeholder="99, -1" className="rounded border border-line bg-panel px-2 py-1.5 tnum" autoFocus onKeyDown={(e) => { if (e.key === 'Enter') save(); }} />
      </label>
      {err && <p role="alert" className="mt-2 text-sm text-danger">{err}</p>}
    </Modal>
  );
}
