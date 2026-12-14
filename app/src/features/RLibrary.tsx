import { useRef, useState } from 'react';
import { Button } from '../components/Button';
import { Modal } from '../components/Modal';
import { listRScripts, loadRScript, readRScript, removeRScript, saveRScript, type RScript } from '../data/rLibrary';
import { downloadText } from '../lib/download';
import { runEditor } from '../state/actions';
import { useStore } from '../state/store';

const example: RScript = {
  name: 'standart-hata.R',
  code: `# Çalıştırdıktan sonra düzenleyicide deneyin
# standart_hata(c(2, 4, 6, NA))
standart_hata <- function(x) {
  x <- x[!is.na(x)]
  if (length(x) < 2) stop("En az iki gözlem gerekli.")
  sd(x) / sqrt(length(x))
}`,
};

function storedNames() {
  try { return listRScripts(); } catch { return []; }
}

export default function RLibrary({ onClose }: { onClose: () => void }) {
  const picker = useRef<HTMLInputElement>(null);
  const busy = useStore((s) => s.busy);
  const editor = useStore((s) => s.editorCode);
  const [names, setNames] = useState(storedNames);
  const [script, setScript] = useState(example);
  const [saved, setSaved] = useState(false);
  const [reading, setReading] = useState(false);
  const [error, setError] = useState('');

  function showFailure(err: unknown) {
    setError(err instanceof Error && !(err instanceof DOMException)
      ? err.message : 'Dosya işlemi başarısız. Tarayıcı izinlerini ve boş alanı kontrol edin.');
  }

  async function preview(file: File) {
    setReading(true);
    setError('');
    try {
      setScript(await readRScript(file));
      setSaved(false);
    } catch (err) {
      showFailure(err);
    } finally {
      setReading(false);
    }
  }

  function choose(name: string) {
    setError('');
    try {
      setScript(name === 'example' ? example : loadRScript(name));
      setSaved(name !== 'example');
    } catch (err) {
      showFailure(err);
    }
  }

  function toggleSaved() {
    setError('');
    try {
      if (saved) {
        if (!window.confirm(`“${script.name}” bu tarayıcıdan kaldırılsın mı? Çalışan R oturumundaki işlevler korunur.`)) return;
        removeRScript(script);
      } else {
        saveRScript(script);
      }
      setSaved(!saved);
      setNames(storedNames());
    } catch (err) {
      showFailure(err);
    }
  }

  return (
    <Modal open onClose={onClose} title="R kütüphanesi" width={650}
      description="UTF-8 biçiminde bir .R dosyası seçin (en fazla 256 KB). Tüm kodu inceleyin. Çalıştırdığınız işlevleri R motoru yeniden başlayana kadar kullanabilirsiniz."
      footer={<>
        <Button onClick={onClose}>Kapat</Button>
        <Button variant="primary" disabled={!!busy || reading} onClick={() => {
          onClose();
          void runEditor(script.code);
        }}>Bu kodu çalıştır</Button>
      </>}>
      <div className="flex flex-col gap-3 text-sm">
        <div className="flex flex-wrap gap-2">
          <input hidden ref={picker} type="file" accept=".R,.r" onChange={(event) => {
            const file = event.target.files?.[0];
            event.target.value = '';
            if (file) void preview(file);
          }} />
          <Button disabled={reading} onClick={() => picker.current?.click()}>.R dosyası aç</Button>
          <Button disabled={!editor.trim()} onClick={() => {
            void downloadText(editor, 'kod.R').catch(showFailure);
          }}>Düzenleyicideki kodu indir</Button>
        </div>
        <label className="flex flex-col gap-1">Bu tarayıcıdaki dosyalar
          <select className="w-full rounded border border-line bg-panel p-2" disabled={reading}
            value={saved ? script.name : script === example ? 'example' : ''} onChange={(e) => choose(e.target.value)}>
            {!saved && script !== example && <option value="">Önizleme · {script.name}</option>}
            <option value="example">Örnek · {example.name}</option>
            {names.map((name) => <option key={name} value={name}>{name}</option>)}
          </select>
        </label>
        {error && <p role="alert" className="text-danger">{error}</p>}
        <pre key={script.name} tabIndex={0} aria-label="R kodu önizlemesi"
          className="max-h-[38vh] overflow-auto rounded border border-line bg-panel2 p-3 font-mono text-[0.8125rem]">{script.code}</pre>
        <div className="flex flex-wrap gap-2">
          <Button variant={saved ? 'danger' : 'secondary'} disabled={reading} onClick={toggleSaved}>
            {saved ? 'Kaydı kaldır' : 'Tarayıcıya kaydet'}
          </Button>
          <Button disabled={reading} onClick={() => void downloadText(script.code, script.name).catch(showFailure)}>
            Dosyayı indir
          </Button>
        </div>
      </div>
    </Modal>
  );
}
