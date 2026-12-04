import * as Dialog from '@radix-ui/react-dialog';
import type { ReactNode } from 'react';
import { IconClose } from './Icons';

export function Modal({ open, onClose, title, description, children, footer, width = 560, tall }: {
  open: boolean; onClose: () => void; title: string; description?: string; children: ReactNode; footer?: ReactNode; width?: number; tall?: boolean;
}) {
  return (
    <Dialog.Root open={open} onOpenChange={(o) => { if (!o) onClose(); }}>
      <Dialog.Portal>
        <Dialog.Overlay className="fixed inset-0 z-40 bg-black/35 fade-in" />
        <Dialog.Content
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
