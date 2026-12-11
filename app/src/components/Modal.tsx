import * as Dialog from '@radix-ui/react-dialog';
import type { ReactNode } from 'react';

// Diyalog kapanınca odak BODY'ye düşmesin (QA B8): menüden açılan diyalogda tetikleyici menü öğesi artık yok,
// bu yüzden menü/diyalog dışında en son odaklanan öğeyi (ör. "Analiz" menü başlığı, arama kutusu, veri tablosu) hatırlarız.
let lastStable: HTMLElement | null = null;
if (typeof document !== 'undefined') {
  document.addEventListener('focusin', (e) => {
    const t = e.target as HTMLElement | null;
    if (t && t !== document.body && !t.closest('[role="menu"],[role="dialog"],[role="listbox"]')) lastStable = t;
  }, true);
}
function restoreFocus(e: Event) {
  const el = lastStable;
  if (el && el.isConnected) { e.preventDefault(); el.focus({ preventScroll: true }); return; }
  const fallback = document.querySelector<HTMLElement>('[role="menubar"] [role="menuitem"], [role="grid"]');
  if (fallback) { e.preventDefault(); fallback.focus({ preventScroll: true }); }
}
import { IconClose } from './Icons';

export function Modal({ open, onClose, title, description, children, footer, width = 560, tall }: {
  open: boolean; onClose: () => void; title: string; description?: string; children: ReactNode; footer?: ReactNode; width?: number; tall?: boolean;
}) {
  return (
    <Dialog.Root open={open} onOpenChange={(o) => { if (!o) onClose(); }}>
      <Dialog.Portal>
        <Dialog.Overlay className="fixed inset-0 z-40 bg-black/35 fade-in" />
        <Dialog.Content
          onCloseAutoFocus={restoreFocus}
          aria-describedby={description ? undefined : undefined}
          className="fade-in fixed left-1/2 top-1/2 z-50 flex -translate-x-1/2 -translate-y-1/2 flex-col rounded-lg border border-line bg-panel text-fg shadow-sm"
          style={{ width: `min(${width}px, 96vw)`, maxHeight: '94vh', height: tall ? 'min(760px, 94vh)' : undefined }}
        >
          <div className="flex items-center border-b border-line px-4 py-2.5">
            <Dialog.Title className="text-[1.0625rem] font-semibold">{title}</Dialog.Title>
            <div className="flex-1" />
            <Dialog.Close aria-label="Kapat" className="grid h-8 w-8 place-items-center rounded text-muted hover:bg-panel2"><IconClose /></Dialog.Close>
          </div>
          {description ? <Dialog.Description className="px-4 pt-3 text-sm text-muted">{description}</Dialog.Description> : <Dialog.Description className="sr-only">{title}</Dialog.Description>}
          <div className="min-h-0 flex-1 overflow-auto p-4">{children}</div>
          {footer && <div className="flex flex-wrap items-center justify-end gap-2 border-t border-line px-4 py-3">{footer}</div>}
        </Dialog.Content>
      </Dialog.Portal>
    </Dialog.Root>
  );
}
