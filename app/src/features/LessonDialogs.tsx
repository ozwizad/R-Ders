// Hazır ders paketleri: liste diyaloğu.
import { Button } from '../components/Button';
import { Modal } from '../components/Modal';
import { closeDialog } from '../state/actions';
import { openFilePicker } from '../components/MenuBar';
import { LessonCard, useBuiltinLessons } from './LessonCard';

export function LessonListDialog() {
  const list = useBuiltinLessons();
  return (
    <Modal open onClose={closeDialog} title="Ders paketleri" width={640}
      description="Hazır bir ders paketini seçin; sorular, veriler ve adımlar tek ekranda açılır."
      footer={<><Button onClick={() => { closeDialog(); openFilePicker(); }}>Dosyadan aç (.rders)…</Button><Button onClick={closeDialog}>Kapat</Button></>}>
      {list === null ? <p className="text-sm text-muted" role="status">Yükleniyor…</p>
        : list.length === 0 ? <p className="text-sm text-muted">Henüz uygulama içi hazır paket yok. Hocanızdan aldığınız .rders ders paketi dosyasını "Dosyadan aç" ile açabilirsiniz.</p>
        : <ul className="m-0 flex list-none flex-col gap-2 p-0">{list.map((e) => <LessonCard key={e.file} e={e} onOpen={closeDialog} />)}</ul>}
    </Modal>
  );
}
