import { lazy, Suspense, useState } from 'react';
import { Button } from '../components/Button';
import { useStore, setState } from '../state/store';
import { cancelRun, isDarkNow, runEditor } from '../state/actions';

const CodeEditor = lazy(() => import('./CodeEditor'));
const RLibrary = lazy(() => import('./RLibrary'));

export function CodePanel() {
  const [libraryOpen, setLibraryOpen] = useState(false);
  const code = useStore((s) => s.editorCode);
  const busy = useStore((s) => s.busy);
  const out = useStore((s) => s.consoleOut);
  const theme = useStore((s) => s.theme);
  const dark = isDarkNow() || theme === 'dark';
  return (
    <section className="panel-code flex h-full min-h-0 min-w-0 flex-col bg-panel" aria-label="R kod düzenleyici"
      onKeyDown={(event) => {
        // Önizlemede Ctrl+Enter, pencerenin arkasındaki düzenleyiciyi çalıştırmasın.
        if (libraryOpen && (event.ctrlKey || event.metaKey)) {
          event.stopPropagation();
          if (event.key === 'Enter') event.preventDefault();
        }
      }}>
      <div className="flex flex-wrap items-center gap-1.5 border-b border-line px-2 py-2">
        <h2 className="text-sm font-semibold">R Kodu</h2>
        <div className="flex-1" />
        <Button aria-haspopup="dialog" onClick={() => setLibraryOpen(true)}>Kütüphane</Button>
        <Button variant="primary" onClick={() => void runEditor()} disabled={!!busy} title="Ctrl+Enter">Çalıştır</Button>
        <Button onClick={() => void cancelRun()} disabled={!busy}>İptal</Button>
      </div>
      {libraryOpen && (
        <Suspense fallback={<p role="status">Kütüphane açılıyor…</p>}>
          <RLibrary onClose={() => setLibraryOpen(false)} />
        </Suspense>
      )}
      <div className="min-h-0 flex-1 border-b border-line">
        <Suspense fallback={<p className="p-3 text-sm text-muted">Düzenleyici yükleniyor…</p>}>
          <CodeEditor value={code} isDark={dark} onChange={(v) => setState({ editorCode: v })} onRun={(sel) => void runEditor(sel)} />
        </Suspense>
      </div>
      <div className="flex h-[28%] min-h-[5rem] flex-col">
        <div className="border-b border-line bg-panel2 px-3 py-1 text-xs font-medium text-muted">Konsol</div>
        <pre className={`m-0 min-h-0 flex-1 overflow-auto whitespace-pre-wrap px-3 py-2 font-mono text-[0.8125rem] ${out?.error ? 'text-danger' : 'text-fg'}`} aria-live="polite">{out?.text ?? 'Çıktı burada görünür. Ctrl+Enter ile çalıştırın; kod, seçili kısmı ya da tamamını çalıştırır.'}</pre>
      </div>
    </section>
  );
}
