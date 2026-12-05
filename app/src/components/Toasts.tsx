import { useStore } from '../state/store';
import { dismissToast } from '../state/actions';
import { IconClose } from './Icons';

const tone = { info: 'border-line bg-panel', ok: 'border-ok bg-oksoft', warn: 'border-warn bg-warnsoft', error: 'border-danger bg-dangersoft' } as const;
/** Sağ alt köşe, küçük; çıktıyı örtmesin diye dar. Meşgul çubuğu varsa onun üstünde durur. */
export function Toasts() {
  const toasts = useStore((s) => s.toasts);
  const busy = useStore((s) => !!s.busy || s.loadingFile);
  return (
    <div className={`toast-host pointer-events-none fixed right-3 z-[60] flex w-[min(22rem,92vw)] flex-col items-end gap-2 ${busy ? 'bottom-16' : 'bottom-3'}`} role="status" aria-live="polite">
      {toasts.map((t) => (
        <div key={t.id} className={`fade-in pointer-events-auto flex max-w-full items-start gap-2 rounded-md border px-3 py-2 text-sm text-fg ${tone[t.tone]}`}>
          <span className="flex-1">{t.text}</span>
          {(t.count ?? 1) > 1 && <span className="mt-0.5 rounded bg-panel2 px-1.5 text-xs font-semibold text-fg tnum" aria-label={`${t.count} kez`}>×{t.count}</span>}
          <button aria-label="Bildirimi kapat" className="mt-0.5 text-muted" onClick={() => dismissToast(t.id)}><IconClose /></button>
        </div>
      ))}
    </div>
  );
}
