import { getState } from '../state/store';
import { datasetBaseName, toast } from '../state/actions';

/** Dışa aktarma modülleri ağırdır (docx ~ yüzlerce KB): yalnızca istenince yüklenir. */
export async function exportOutput(kind: 'docx' | 'html' | 'print') {
  const items = getState().outputs.filter((o) => !o.hidden);
  if (!items.length) { toast('Dışa aktarılacak çıktı yok. Önce bir analiz çalıştırın.', 'info'); return; }
  try {
    if (kind === 'print') { window.print(); return; }
    const name = `${datasetBaseName()}-cikti`;
    if (kind === 'docx') { const m = await import('./docx'); await m.exportDocx(items, name); }
    else { const m = await import('./html'); await m.exportHtml(items, name); }
  } catch (e) { toast(`Dışa aktarılamadı: ${e instanceof Error ? e.message : String(e)}`, 'error', 8000); }
}
