import { useStore } from '../state/store';

export function StatusChip({ compact = false }: { compact?: boolean }) {
  const st = useStore((s) => s.engineStatus);
  const busy = useStore((s) => s.busy);
  let dot = 'bg-muted'; let text = 'R motoru bekliyor'; let pct: number | undefined;
  if (busy) { dot = 'bg-warn'; text = busy.label; }
  else if (st.state === 'loading') { dot = 'bg-warn'; text = `R yükleniyor: ${st.message}`; pct = st.progress === undefined ? undefined : st.progress > 1 ? st.progress / 100 : st.progress; }
  // Motorun kendi 'busy' durumu gösterilmez: işleri uygulama düzeyindeki `busy` izler (İptal sonrası motor sayacı kayıp 'çalışıyor'da takılabiliyordu).
  else if (st.state === 'ready' || st.state === 'busy') { dot = 'bg-ok'; text = 'R hazır'; }
  else if (st.state === 'error') { dot = 'bg-danger'; text = `R hatası: ${st.message}`; }
  return (
    <span className={`flex items-center gap-2 rounded-full border border-line bg-panel px-3 py-1 text-[0.8125rem] text-fg ${compact ? 'max-w-[8.5rem]' : 'max-w-[22rem]'}`} role="status" aria-live="polite" title={text}>
      <span className={`h-2 w-2 shrink-0 rounded-full ${dot}`} />
      <span className="truncate">{compact && st.state === 'loading' ? 'R yükleniyor' : text}</span>
      {pct !== undefined && st.state === 'loading' && !compact && (
        <span className="h-1.5 w-14 shrink-0 overflow-hidden rounded bg-panel2" role="progressbar" aria-valuenow={Math.round(pct * 100)} aria-valuemin={0} aria-valuemax={100}>
          <span className="block h-full bg-accent" style={{ width: `${Math.round(Math.min(1, Math.max(0, pct)) * 100)}%` }} />
        </span>
      )}
    </span>
  );
}
