import { lazy, memo, Suspense, useRef, useState } from 'react';
import type { EditorView } from '@codemirror/view';
import { rString } from '../codegen/rstring';
import { Button } from '../components/Button';
import { IconChevron } from '../components/Icons';
import { useStore, setState } from '../state/store';
import { cancelRun, isDarkNow, runEditor } from '../state/actions';

const CodeEditor = lazy(() => import('./CodeEditor'));
const RLibrary = lazy(() => import('./RLibrary'));

const VariableBrowser = memo(function VariableBrowser({ editor }: { editor: EditorView | null }) {
  const variables = useStore((s) => s.dataset?.variables);
  const toggle = useRef<HTMLButtonElement>(null);
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState('');
  const term = query.trim().toLocaleLowerCase('tr');
  const matches = open && variables
    ? variables.filter((v) => !term || (v.name + ' ' + v.label).toLocaleLowerCase('tr').includes(term))
    : [];

  function insert(name: string) {
    if (!editor) return;
    const reference = 'veri[[' + rString(name) + ']]';
    editor.dispatch({ ...editor.state.replaceSelection(reference), scrollIntoView: true, userEvent: 'input' });
    setOpen(false);
    editor.focus();
  }

  return (
    <div className="flex max-h-[36%] flex-col border-b border-line" onKeyDown={(event) => {
      if (open && event.key === 'Escape') {
        setOpen(false);
        toggle.current?.focus();
      }
      if ((event.ctrlKey || event.metaKey) && event.key === 'Enter') {
        event.preventDefault();
        event.stopPropagation();
      }
    }}>
      <button ref={toggle} type="button" aria-expanded={open} onClick={() => setOpen(!open)}
        className="flex shrink-0 items-center gap-2 bg-panel2 px-3 py-1.5 text-xs font-medium hover:text-accent">
        <IconChevron open={open} /> Değişkenler ({variables?.length ?? 0})
      </button>
      {open && <div className="min-h-0 overflow-auto text-sm">
        {!variables?.length ? <p className="px-3 py-2 text-muted">Önce bir veri dosyası açın.</p> : <>
          <div className="sticky top-0 bg-panel px-2 py-1.5">
            <input type="search" aria-label="Değişken ara" placeholder="Ad veya etiket ara" value={query}
              onChange={(event) => setQuery(event.target.value)}
              onKeyDown={(event) => {
                if (event.key === 'Enter' && !event.ctrlKey && !event.metaKey && matches.length === 1) insert(matches[0].name);
              }}
              className="w-full rounded border border-line bg-panel px-2 py-1" />
          </div>
          {!matches.length && <p className="px-3 py-2 text-muted">Eşleşen değişken yok.</p>}
          {matches.map(({ name, label }) => (
            <button key={name} type="button" disabled={!editor} title={name + ' değişkenini koda ekle'}
              className="block w-full px-3 py-1.5 text-left break-words hover:bg-panel2 focus-visible:bg-panel2"
              onClick={() => insert(name)}>
              <span className="font-mono text-[0.8125rem] text-accent">{name}</span>
              {label && label !== name && <span className="ml-2 text-xs text-muted">{label}</span>}
            </button>
          ))}
        </>}
      </div>}
    </div>
  );
});

export function CodePanel() {
  const [editor, setEditor] = useState<EditorView | null>(null);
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
      <div className="flex shrink-0 flex-wrap items-center gap-1 border-b border-line px-2 py-1.5 [&>button]:px-2 [&>button]:text-xs">
        <h2 className="mr-auto whitespace-nowrap text-sm font-semibold">R Kodu</h2>
        <Button variant="ghost" aria-haspopup="dialog" onClick={() => setLibraryOpen(true)}>Kütüphane</Button>
        <div className="flex items-center gap-1 [&>button]:px-2 [&>button]:text-xs">
          <Button variant="primary" onClick={() => void runEditor()} disabled={!!busy} title="Ctrl+Enter">Çalıştır</Button>
          <Button onClick={() => void cancelRun()} disabled={!busy}>İptal</Button>
        </div>
      </div>
      <VariableBrowser editor={editor} />
      {libraryOpen && (
        <Suspense fallback={<p role="status">Kütüphane açılıyor…</p>}>
          <RLibrary onClose={() => setLibraryOpen(false)} />
        </Suspense>
      )}
      <div className="min-h-0 flex-1 border-b border-line">
        <Suspense fallback={<p className="p-3 text-sm text-muted">Düzenleyici yükleniyor…</p>}>
          <CodeEditor value={code} isDark={dark} onReady={setEditor} onChange={(v) => setState({ editorCode: v })} onRun={(sel) => void runEditor(sel)} />
        </Suspense>
      </div>
      <div className="flex h-[28%] min-h-[5rem] flex-col">
        <div className="border-b border-line bg-panel2 px-3 py-1 text-xs font-medium text-muted">Konsol</div>
        <pre className={`m-0 min-h-0 flex-1 overflow-auto whitespace-pre-wrap px-3 py-2 font-mono text-[0.8125rem] ${out?.error ? 'text-danger' : 'text-fg'}`} aria-live="polite">{out?.text ?? 'Çıktı burada görünür. Ctrl+Enter ile çalıştırın; kod, seçili kısmı ya da tamamını çalıştırır.'}</pre>
      </div>
    </section>
  );
}
