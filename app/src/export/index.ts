import { getState, setState } from '../state/store';
import { datasetBaseName, toast } from '../state/actions';
import { isTauri, tauriPrint } from '../platform/tauri';

/** Dışa aktarma modülleri ağırdır (docx ~ yüzlerce KB): yalnızca istenince yüklenir. */
export async function exportOutput(kind: 'docx' | 'html' | 'print') {
  const items = getState().outputs.filter((o) => !o.hidden);
  if (!items.length) { toast('Dışa aktarılacak çıktı yok. Önce bir analiz çalıştırın.', 'info'); return; }
  try {
    if (kind === 'print') {
      if (!document.getElementById('output-print-root')) {
        await import('../output/OutputViewer');
        setState({ dataTab: 'out' });
        await new Promise<void>((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve())));
        if (!document.getElementById('output-print-root')) {
          toast('Çıktı hazırlanıyor. Yüklenince PDF / Yazdır düğmesini kullanın.', 'info');
          return;
        }
      }
      if (isTauri()) await tauriPrint();
      else window.print();
      return;
    }
    const name = `${datasetBaseName()}-cikti`;
    if (kind === 'docx') { const m = await import('./docx'); await m.exportDocx(items, name); }
    else { const m = await import('./html'); await m.exportHtml(items, name); }
  } catch (e) { toast(`Dışa aktarılamadı: ${e instanceof Error ? e.message : String(e)}`, 'error', 8000); }
}
