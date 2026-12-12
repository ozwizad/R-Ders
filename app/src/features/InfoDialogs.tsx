import { useState } from 'react';
import { Button } from '../components/Button';
import { Modal } from '../components/Modal';
import { recommendationTitle, wizardStep, type WizardAnswers } from '../lib/wizard';
import { catalog, closeDialog, openDialog, openSheet, toast } from '../state/actions';
import { useStore } from '../state/store';

export function WizardDialog() {
  const hasData = useStore((s) => !!s.dataset);
  const [answers, setAnswers] = useState<WizardAnswers>({});
  const [history, setHistory] = useState<WizardAnswers[]>([]);
  const step = wizardStep(answers);
  const answer = (key: string, value: string) => { setHistory([...history, answers]); setAnswers({ ...answers, [key]: value } as WizardAnswers); };
  const back = () => { const h = history.slice(); const prev = h.pop(); setHistory(h); setAnswers(prev ?? {}); };
  const open = (id: string) => {
    if (!hasData) { toast('Önce bir veri dosyası açın.', 'info'); return; }
    openDialog({ kind: 'analysis', id });
  };
  return (
    <Modal open onClose={closeDialog} title="Hangi testi seçmeliyim?" width={600}
      footer={<>{history.length > 0 && <Button className="mr-auto" onClick={back}>Geri</Button>}<Button onClick={() => { setAnswers({}); setHistory([]); }}>Baştan başla</Button><Button onClick={closeDialog}>Kapat</Button></>}>
      {'question' in step ? (
        <fieldset className="flex flex-col gap-2">
          <legend className="mb-2 text-base font-medium">{step.question.text}</legend>
          {step.question.options.map((o) => (
            <button key={o.value} type="button" onClick={() => answer(step.question.key, o.value)}
              className="rounded-md border border-line bg-panel px-3 py-2.5 text-left hover:border-accent hover:bg-accentsoft">
              <span className="block text-sm font-medium">{o.label}</span>{o.hint && <span className="block text-xs text-muted">{o.hint}</span>}
            </button>
          ))}
        </fieldset>
      ) : (
        <div className="flex flex-col gap-3" role="region" aria-label="Öneri">
          <p className="text-sm text-muted">Size önerimiz</p>
          <div className="rounded-md border border-accent bg-accentsoft p-3">
            <h3 className="m-0 text-lg font-semibold">{recommendationTitle(step.result.analysisId)}</h3>
            <p className="mt-1 text-sm">{step.result.why}</p>
            {step.result.warning && <p className="mt-2 text-sm text-warn">{step.result.warning}</p>}
            <div className="mt-3"><Button variant="primary" onClick={() => open(step.result.analysisId)}>Aç</Button>{!hasData && <span className="ml-2 text-xs text-muted">(önce veri açın)</span>}</div>
          </div>
          {step.result.alternatives.length > 0 && (
            <div><p className="mb-1 text-sm font-medium">Alternatifler</p>
              <ul className="m-0 flex list-none flex-col gap-1.5 p-0">
                {step.result.alternatives.map((a) => (
                  <li key={a.analysisId} className="flex items-center gap-3 rounded-md border border-line bg-panel px-3 py-2 text-sm">
                    <span className="flex-1"><b className="font-medium">{recommendationTitle(a.analysisId)}</b><br /><span className="text-muted">{a.why}</span></span>
                    <Button onClick={() => open(a.analysisId)}>Aç</Button>
                  </li>))}
              </ul></div>
          )}
        </div>
      )}
    </Modal>
  );
}

const SHORTCUTS: [string, string][] = [
  ['Ctrl + K', 'Analiz ara (adını yazıp Enter)'], ['Ctrl + O', 'Dosya aç'], ['Ctrl + S', 'Projeyi kaydet (.rders)'], ['Ctrl + Z / Ctrl + Y', 'Veri değişikliğini geri al / yinele'],
  ['Ctrl + Enter', 'Editördeki R kodunu çalıştır (seçili kısım varsa onu)'], ['Ok tuşları, Tab', 'Veri tablosunda gezin'],
  ['Enter ya da F2', 'Hücreyi düzenle; yazmaya başlamak da düzenler'], ['Delete', 'Seçili hücreleri boşalt (satır/sütun silmek için Düzenle menüsü)'],
  ['Shift + ok / Shift + tıkla / sürükle', 'Dikdörtgen hücre seçimi'], ['Ctrl + C / X / V', 'Seçimi kopyala / kes / yapıştır (Excel, Google E-Tablolar, LibreOffice ile uyumlu)'],
  ['Ctrl + D', 'Seçimi aşağı doldur'], ['Ctrl + F / Ctrl + H', 'Bul / Değiştir'], ['Ctrl + G', 'Gözleme git'],
  ['Alt + menü harfi / ok tuşları', 'Menülerde gezin'], ['Esc', 'Diyaloğu kapat'],
];
export function ShortcutsDialog() {
  return (
    <Modal open onClose={closeDialog} title="Klavye Kısayolları" width={520} footer={<Button onClick={closeDialog}>Kapat</Button>}>
      <dl className="m-0 grid grid-cols-[auto_1fr] gap-x-6 gap-y-2 text-sm">
        {SHORTCUTS.map(([k, d]) => (<><dt key={k} className="font-mono text-[0.8125rem]">{k}</dt><dd key={d} className="m-0">{d}</dd></>))}
      </dl>
    </Modal>
  );
}

export function SheetDialog() {
  const d = useStore((s) => s.dialog);
  const [pick, setPick] = useState(d && d.kind === 'sheet' ? d.current : '');
  if (!d || d.kind !== 'sheet') return null;
  const go = () => { const f = d.file; closeDialog(); if (pick !== d.current) void openSheet(f, pick); };
  return (
    <Modal open onClose={closeDialog} title="Excel sayfasını seçin" width={440}
      description={`Çalışma kitabında ${d.sheets.length} sayfa var. Şu an "${d.current}" sayfası açık.`}
      footer={<><Button onClick={closeDialog}>Kapat</Button><Button variant="primary" onClick={go} disabled={pick === d.current}>Bu sayfayı aç</Button></>}>
      <div role="radiogroup" aria-label="Sayfalar" className="flex max-h-72 flex-col gap-1 overflow-auto">
        {d.sheets.map((n) => (
          <label key={n} className={`flex cursor-pointer items-center gap-2 rounded-md border px-3 py-2 text-base ${pick === n ? 'border-accent bg-accentsoft' : 'border-line'}`}>
            <input type="radio" name="sheet" checked={pick === n} onChange={() => setPick(n)} /><span className="break-all">{n}</span>
          </label>
        ))}
      </div>
    </Modal>
  );
}

export function AboutDialog() {
  return (
    <Modal open onClose={closeDialog} title="R-Ders hakkında" width={500} footer={<Button onClick={closeDialog}>Kapat</Button>}>
      <div className="flex flex-col gap-2 text-sm">
        <p><b>R-Ders</b>, istatistik dersleri için Türkçe, SPSS tarzı bir öğretim aracıdır. Menüden yaptığınız her seçim temiz bir R koduna çevrilir; sonuçlar APA tablosu olarak gelir.</p>
        <p>Verileriniz bilgisayarınızdan ayrılmaz: hesaplama R'ın tarayıcıdaki sürümüyle (WebR) sizin cihazınızda yapılır, hiçbir sunucuya veri gönderilmez.</p>
        <p className="text-muted">Sürüm 1.8.1 · Analiz kataloğu {catalog.version}</p>
      </div>
    </Modal>
  );
}
