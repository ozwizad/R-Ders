import { useStore } from '../state/store';
import { dismissToast } from '../state/actions';
import { IconClose } from './Icons';

const tone = { info: 'border-line bg-panel', ok: 'border-ok bg-oksoft', warn: 'border-warn bg-warnsoft', error: 'border-danger bg-dangersoft' } as const;
export function Toasts() {
  const toasts = useStore((s) => s.toasts);
  return (
    <div className="toast-host pointer-events-none fixed bottom-3 left-1/2 z-[60] flex -translate-x-1/2 flex-col gap-2" role="status" aria-live="polite">
      {toasts.map((t) => (
        <div key={t.id} className={`fade-in pointer-events-auto flex max-w-[min(560px,92vw)] items-start gap-2 rounded-md border px-3 py-2 text-sm text-fg ${tone[t.tone]}`}>
          <span className="flex-1">{t.text}</span>
          <button aria-label="Bildirimi kapat" className="mt-0.5 text-muted" onClick={() => dismissToast(t.id)}><IconClose /></button>
        </div>
      ))}
    </div>
  );
}
