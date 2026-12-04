import { openFilePicker } from '../components/MenuBar';
import { newDataset, openDialog, openSample } from '../state/actions';
import { useStore } from '../state/store';
import { LessonCard, useBuiltinLessons } from './LessonCard';

function Big({ title, desc, onClick, primary }: { title: string; desc: string; onClick: () => void; primary?: boolean }) {
  return (
    <button type="button" onClick={onClick}
      className={`flex min-h-[7.5rem] flex-1 basis-[13rem] flex-col items-start justify-center gap-1 rounded-lg border px-5 py-4 text-left ${primary ? 'border-accent bg-accent text-accentfg hover:brightness-95' : 'border-line bg-panel hover:border-accent hover:bg-accentsoft'}`}>
      <span className="text-lg font-semibold">{title}</span>
      <span className={`text-sm ${primary ? 'opacity-95' : 'text-muted'}`}>{desc}</span>
    </button>
  );
}

export function Welcome() {
  const loading = useStore((s) => s.loadingFile);
  const packs = useBuiltinLessons();
  return (
    <div className="h-full overflow-auto">
      <div className="mx-auto flex max-w-3xl flex-col gap-8 px-6 py-12">
        <header>
          <h1 className="m-0 text-3xl font-semibold">R-Ders'e hoş geldiniz</h1>
          <p className="mt-2 text-base text-muted">İstatistik derslerinde SPSS gibi menülerle analiz yapın; arka planda size temiz bir R kodu yazılır ve sonuçlar APA tablosu olarak gelir.</p>
        </header>
        <div className="flex flex-wrap gap-4" role="group" aria-label="Başlangıç">
          <Big primary title="Veri dosyası aç" desc=".csv, .xlsx, .sav ya da .rders dosyası" onClick={openFilePicker} />
          <Big title="Örnek veriyle dene" desc="Öğrenci notları: 100 gözlem, 16 değişken; tüm analizler denenebilir" onClick={() => void openSample()} />
          <Big title="Boş veri ile başla" desc="Tabloya verilerinizi elle girin" onClick={newDataset} />
        </div>
        {packs && packs.length > 0 && (
          <section aria-label="Ders paketleri">
            <h2 className="mb-1 text-base font-semibold">Ders paketleri</h2>
            <p className="mb-3 mt-0 text-sm text-muted">Sorular, veriler ve adım adım yönergeler tek dosyada. Bir paket seçin.</p>
            <ul className="m-0 flex list-none flex-col gap-2 p-0">{packs.map((e) => <LessonCard key={e.file} e={e} />)}</ul>
          </section>
        )}
        {loading && <p role="status" className="text-sm text-muted">Dosya okunuyor…</p>}
        <section aria-label="Üç adımda kullanım">
          <h2 className="mb-3 text-base font-semibold">Üç adımda</h2>
          <ol className="m-0 grid list-none gap-3 p-0 sm:grid-cols-3">
            {[['1', 'Veriyi açın', 'Dosyanızı seçin; sütunlar Veri Görünümü\'nde görünür. Değişken türlerini Değişken Görünümü\'nden düzeltin.'],
              ['2', 'Analizi seçin', 'Analiz menüsünden testi seçin, değişkenleri kutulara taşıyın. Emin değilseniz sihirbaza sorun.'],
              ['3', 'Sonucu okuyun', 'APA tablosunu Word\'e kopyalayın; üstteki "Bu çıktıyı üreten kod" ile R kodunu öğrenin.']].map(([n, t, d]) => (
              <li key={n} className="rounded-md border border-line bg-panel p-3"><div className="mb-1 flex items-center gap-2"><span className="grid h-6 w-6 place-items-center rounded-full bg-accent text-sm font-semibold text-accentfg">{n}</span><b className="font-medium">{t}</b></div><p className="m-0 text-sm text-muted">{d}</p></li>
            ))}
          </ol>
        </section>
        <p className="text-sm">Hangi testi kullanacağınızı bilmiyor musunuz? <button className="text-accent underline" onClick={() => openDialog({ kind: 'wizard' })}>"Hangi testi seçmeliyim?" sihirbazını açın</button>.</p>
        <p className="text-xs text-muted">Verileriniz bu bilgisayardan çıkmaz; hesaplama tarayıcınızda yapılır.</p>
      </div>
    </div>
  );
}
