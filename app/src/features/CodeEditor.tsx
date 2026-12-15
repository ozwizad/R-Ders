import { useEffect, useRef } from 'react';
import { EditorState, Compartment } from '@codemirror/state';
import { EditorView, keymap, lineNumbers, highlightActiveLine, highlightActiveLineGutter } from '@codemirror/view';
import { defaultKeymap, history, historyKeymap, indentWithTab } from '@codemirror/commands';
import { StreamLanguage, syntaxHighlighting, HighlightStyle, bracketMatching } from '@codemirror/language';
import { r } from '@codemirror/legacy-modes/mode/r';
import { tags as t } from '@lezer/highlight';

const light = HighlightStyle.define([
  { tag: t.comment, color: '#5F6A6B', fontStyle: 'italic' },
  { tag: [t.keyword, t.operatorKeyword], color: '#8A4B14' },
  { tag: t.string, color: '#2B6B3C' },
  { tag: [t.number, t.bool, t.atom], color: '#6B3FA0' },
  { tag: [t.variableName], color: '#22262B' },
  { tag: t.operator, color: '#2B5A96' },
]);
const dark = HighlightStyle.define([
  { tag: t.comment, color: '#9AA4A8', fontStyle: 'italic' },
  { tag: [t.keyword, t.operatorKeyword], color: '#E5A66E' },
  { tag: t.string, color: '#9BCB9F' },
  { tag: [t.number, t.bool, t.atom], color: '#C3A6E8' },
  { tag: [t.variableName], color: '#E3E1DC' },
  { tag: t.operator, color: '#8DB4E8' },
]);

const theme = EditorView.theme({
  '&': { height: '100%', backgroundColor: 'var(--panel)', color: 'var(--fg)', fontSize: '0.8125rem' },
  '.cm-scroller': { fontFamily: 'var(--font-mono)', lineHeight: '1.6' },
  '.cm-content': { caretColor: 'var(--fg)' },
  '.cm-gutters': { backgroundColor: 'var(--panel-2)', color: 'var(--muted)', border: 'none' },
  '.cm-activeLine': { backgroundColor: 'var(--row-alt)' },
  '.cm-activeLineGutter': { backgroundColor: 'var(--sel)' },
  '&.cm-focused': { outline: '2px solid var(--accent)', outlineOffset: '-2px' },
  '.cm-selectionBackground, &.cm-focused .cm-selectionBackground': { backgroundColor: 'var(--sel) !important' },
  '.cm-cursor': { borderLeftColor: 'var(--fg)' },
});

/** K3: CodeMirror 6 (R sözdizimi). Bu modül tembel yüklenir. */
export default function CodeEditor({ value, onChange, onRun, isDark, readOnly, onReady }: {
  onReady?: (editor: EditorView | null) => void;
  value: string; onChange?: (v: string) => void; onRun?: (selection?: string) => void; isDark: boolean; readOnly?: boolean;
}) {
  const host = useRef<HTMLDivElement>(null);
  const view = useRef<EditorView | null>(null);
  const hl = useRef(new Compartment());
  const cb = useRef({ onChange, onRun });
  cb.current = { onChange, onRun };

  useEffect(() => {
    const v = new EditorView({
      parent: host.current!,
      state: EditorState.create({
        doc: value,
        extensions: [
          lineNumbers(), highlightActiveLine(), highlightActiveLineGutter(), history(), bracketMatching(), theme,
          StreamLanguage.define(r),
          hl.current.of(syntaxHighlighting(isDark ? dark : light)),
          EditorState.readOnly.of(!!readOnly), EditorView.editable.of(!readOnly),
          EditorView.contentAttributes.of({ 'aria-label': 'R kodu düzenleyici' }),
          keymap.of([
            { key: 'Mod-Enter', run: (view) => { const s = view.state.selection.main; cb.current.onRun?.(s.empty ? undefined : view.state.sliceDoc(s.from, s.to)); return true; } },
            indentWithTab, ...defaultKeymap, ...historyKeymap,
          ]),
          EditorView.updateListener.of((u) => { if (u.docChanged) cb.current.onChange?.(u.state.doc.toString()); }),
        ],
      }),
    });
    view.current = v;
    onReady?.(v);
    return () => {
      onReady?.(null);
      v.destroy();
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    const v = view.current;
    if (v && v.state.doc.toString() !== value) v.dispatch({ changes: { from: 0, to: v.state.doc.length, insert: value } });
  }, [value]);
  useEffect(() => { view.current?.dispatch({ effects: hl.current.reconfigure(syntaxHighlighting(isDark ? dark : light)) }); }, [isDark]);

  return <div ref={host} className="h-full min-h-0" />;
}
