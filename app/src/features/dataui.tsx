// Veri menüsü diyalogları için ortak küçük bileşenler (TransformDialogs ile aynı stil).
import { useState, type ReactNode } from 'react';
import { Button } from '../components/Button';
import { MeasureIcon } from '../components/Icons';
import { Modal } from '../components/Modal';
import type { Dataset } from '../engine/types';
import type { OpResult } from '../data/columns';
import { FILTER_VAR } from '../lib/ext';
import { applyOp, closeDialog, pasteOpCode } from '../state/actions';
import { useStore } from '../state/store';

export const input = 'rounded border border-line bg-panel px-2 py-1.5 text-sm';

export function useVars() {
  const ds = useStore((s) => s.dataset)!;
  return ds.variables.filter((v) => v.name !== FILTER_VAR);
}

/** Onay kutulu çoklu değişken listesi; seçim sırası korunur. */
export function VarChecks({ label, vars, selected, onChange, max, height = 'h-40', disabled = [] }: {
  label: string; vars: Dataset['variables']; selected: string[]; onChange: (s: string[]) => void; max?: number; height?: string; disabled?: string[];
}) {
  const toggle = (n: string) => onChange(selected.includes(n) ? selected.filter((x) => x !== n) : max && selected.length >= max ? selected : [...selected, n]);
  return (
    <fieldset className="flex min-w-0 flex-col gap-1">
      <legend className="mb-1 text-sm font-medium">{label}{max ? <span className="font-normal text-muted"> (en fazla {max})</span> : null}</legend>
      <div role="group" aria-label={label} className={`${height} overflow-auto rounded-md border border-line bg-panel p-1`}>
        {vars.map((v) => (
          <label key={v.name} className={`flex cursor-pointer items-center gap-2 rounded px-2 py-1 text-sm hover:bg-panel2 ${disabled.includes(v.name) ? 'opacity-40' : ''}`} title={v.label}>
            <input type="checkbox" className="accent-[var(--accent)]" checked={selected.includes(v.name)} disabled={disabled.includes(v.name)} onChange={() => toggle(v.name)} />
            <MeasureIcon measure={v.measure} type={v.type} title={false} /><span className="truncate">{v.name}</span>
            {selected.includes(v.name) && selected.length > 1 && <span className="ml-auto text-xs text-muted tnum">{selected.indexOf(v.name) + 1}</span>}
          </label>
        ))}
      </div>
    </fieldset>
  );
}

export function VarSelect({ label, vars, value, onChange, none }: { label: string; vars: Dataset['variables']; value: string; onChange: (v: string) => void; none?: string }) {
  return (
    <label className="flex flex-col gap-1 text-sm">{label}
      <select value={value} onChange={(e) => onChange(e.target.value)} className={input}>
        {none !== undefined && <option value="">{none}</option>}
        {vars.map((v) => <option key={v.name} value={v.name}>{v.name}{v.label ? ` — ${v.label.slice(0, 40)}` : ''}</option>)}
      </select>
    </label>
  );
}

export function TextField({ label, value, onChange, error, width = 'w-full', hint }: { label: string; value: string; onChange: (v: string) => void; error?: string | null; width?: string; hint?: string }) {
  return (
    <label className="flex flex-col gap-1 text-sm">{label}
      <input value={value} onChange={(e) => onChange(e.target.value)} className={`${input} ${width} ${error ? 'border-danger' : ''}`} aria-invalid={!!error} spellCheck={false} />
      {error ? <span className="text-xs text-danger">{error}</span> : hint ? <span className="text-xs text-muted">{hint}</span> : null}
    </label>
  );
}

/** Ortak pencere: Tamam (uygular) / Kodu Yapıştır (yalnızca kodu editöre koyar) / İptal. `build` hata fırlatabilir. */
export function OpModal({ title, description, width = 640, label, build, ready = true, children, extraFooter, tall }: {
  title: string; description?: string; width?: number; label: string; ready?: boolean; tall?: boolean;
  build: (ds: Dataset) => OpResult; children: ReactNode; extraFooter?: ReactNode;
}) {
  const ds = useStore((s) => s.dataset)!;
  const [err, setErr] = useState<string | null>(null);
  const ok = () => { const e = applyOp(label, build); if (e) setErr(e); else closeDialog(); };
  const paste = () => { try { const r = build(ds); pasteOpCode(r.code); closeDialog(); } catch (e) { setErr(e instanceof Error ? e.message : String(e)); } };
  return (
    <Modal open onClose={closeDialog} title={title} description={description} width={width} tall={tall}
      footer={<>
        {extraFooter}
        <Button variant="primary" disabled={!ready} onClick={ok}>Tamam</Button>
        <Button disabled={!ready} onClick={paste}>Kodu Yapıştır</Button>
        <Button onClick={closeDialog}>İptal</Button>
      </>}>
      <div className="flex flex-col gap-3">
        {children}
        {err && <p role="alert" className="text-sm text-danger">{err}</p>}
      </div>
    </Modal>
  );
}
