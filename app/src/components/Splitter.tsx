import { useRef } from 'react';

/** Sürüklenebilir ve klavyeyle (←/→) ayarlanabilir ayırıcı. onDelta: piksel. */
export function Splitter({ onDelta, label }: { onDelta: (px: number) => void; label: string }) {
  const last = useRef<number | null>(null);
  return (
    <div
      role="separator" aria-orientation="vertical" aria-label={label} tabIndex={0}
      className="splitter group relative z-10 w-1.5 shrink-0 cursor-col-resize bg-line/60 hover:bg-accent/60 focus-visible:bg-accent"
      onPointerDown={(e) => { (e.target as HTMLElement).setPointerCapture(e.pointerId); last.current = e.clientX; }}
      onPointerMove={(e) => { if (last.current === null) return; onDelta(e.clientX - last.current); last.current = e.clientX; }}
      onPointerUp={() => { last.current = null; }}
      onKeyDown={(e) => {
        if (e.key === 'ArrowLeft') { e.preventDefault(); onDelta(-24); }
        if (e.key === 'ArrowRight') { e.preventDefault(); onDelta(24); }
      }}
    />
  );
}
