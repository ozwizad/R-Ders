// Dosya → Ders Paketini Yazdır / PDF…: öğrenci föyü ya da çözüm anahtarı.
import { useState } from 'react';
import { Button } from '../components/Button';
import { Modal } from '../components/Modal';
import { downloadText } from '../lib/download';
import { safeFileName } from '../lib/apa';
import { closeDialog, toast } from '../state/actions';
import { getState } from '../state/store';
import { printHtml, renderLessonSheet, SHEET_MAX_ROWS, type SheetMode } from '../export/lessonSheet';

export function LessonPrintDialog() {
  const [mode, setMode] = useState<SheetMode>('foy');
  const [busy, setBusy] = useState(false);
  const pack = getState().lesson?.pack;
  if (!pack) return null;
  const go = async (kind: 'print' | 'html') => {
    setBusy(true);
    try {
      const html = await renderLessonSheet(pack, mode);
      if (kind === 'print') { printHtml(html); closeDialog(); }
      else { if (!(await downloadText(html, `${safeFileName(pack.title, 'ders-paketi')}-${mode === 'foy' ? 'foy' : 'cozum'}.html`, 'text/html'))) return; toast('HTML dosyası kaydedildi (tarayıcıdan PDF olarak yazdırabilirsiniz).', 'ok'); }
    } catch (e) { toast(`Oluşturulamadı: ${e instanceof Error ? e.message : String(e)}`, 'error', 8000); }
    finally { setBusy(false); }
  };
  const opt = (v: SheetMode, title: string, desc: string) => (
    <label className={`flex cursor-pointer items-start gap-2 rounded-md border p-3 text-sm ${mode === v ? 'border-accent bg-accentsoft' : 'border-line bg-panel'}`}>
      <input type="radio" name="sheet-mode" value={v} checked={mode === v} onChange={() => setMode(v)} className="mt-1" />
      <span><b className="block font-semibold">{title}</b><span className="text-muted">{desc}</span></span>
    </label>
  );
  return (
    <Modal open onClose={closeDialog} title="Ders paketini yazdır / PDF" width={560}
      description={`"${pack.title}" paketinden yazdırılabilir çıktı hazırlanır. PDF için yazdırma penceresinde "PDF olarak kaydet"i seçin.`}
      footer={<>
        <Button variant="primary" disabled={busy} onClick={() => void go('print')}>Yazdır / PDF</Button>
        <Button disabled={busy} onClick={() => void go('html')}>HTML olarak indir</Button>
        <Button onClick={closeDialog}>Kapat</Button>
      </>}>
      <fieldset className="m-0 flex flex-col gap-2 border-0 p-0">
        <legend className="sr-only">Çıktı türü</legend>
        {opt('foy', 'Öğrenci föyü', 'Soru metni, hipotezler, veri tablosu ve adımlar. Cevap, yorum ve R kodu yoktur.')}
        {opt('cozum', 'Çözüm anahtarı', 'Föydeki her şey artı beklenen değerler, otomatik kontroller, yorum, notlar ve hocanın R kodu.')}
      </fieldset>
      <p className="m-0 mt-3 text-xs text-muted">Veri tabloları en çok {SHEET_MAX_ROWS} satır için tam basılır; daha büyük veriler özet olarak yazılır.</p>
    </Modal>
  );
}
