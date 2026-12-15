import { useMemo } from 'react';
import { openFilePicker } from '../components/MenuBar';
import type { LessonIndexEntry } from '../engine/types';
import { isTauri } from '../platform/tauri';
import { newDataset, openBuiltinLesson, openDialog, openSample } from '../state/actions';
import { useStore } from '../state/store';
import { useBuiltinLessons } from './LessonCard';

interface ActionCardProps {
  title: string;
  desc: string;
  onClick: () => void;
  primary?: boolean;
}

function ActionCard({ title, desc, onClick, primary }: ActionCardProps) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={`flex min-h-[6.5rem] flex-col items-start justify-between gap-2 rounded-lg border px-5 py-4 text-left transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-accent focus-visible:ring-offset-2 ${
        primary
          ? 'border-accent bg-accent text-accentfg hover:brightness-95'
          : 'border-line bg-panel hover:border-accent hover:bg-accentsoft'
      }`}
    >
      <span className="text-base font-semibold tracking-tight">{title}</span>
      <span className={`text-sm leading-snug ${primary ? 'opacity-90' : 'text-muted'}`}>{desc}</span>
    </button>
  );
}

function groupByCourse(packs: LessonIndexEntry[]): Array<[string, LessonIndexEntry[]]> {
  const map = new Map<string, LessonIndexEntry[]>();
  for (const pack of packs) {
    const course = pack.course?.trim() || 'Genel';
    const list = map.get(course);
    if (list) {
      list.push(pack);
    } else {
      map.set(course, [pack]);
    }
  }
  return Array.from(map.entries());
}

export function Welcome({ onStartEditor }: { onStartEditor: () => void }) {
  const loading = useStore((s) => s.loadingFile);
  const packs = useBuiltinLessons();
  const courseGroups = useMemo(() => (packs ? groupByCourse(packs) : []), [packs]);

  return (
    <div className="h-full overflow-auto">
      <div className="mx-auto flex max-w-5xl flex-col gap-7 px-4 py-6 sm:px-8 sm:py-9">
        <header className="flex flex-col gap-3 border-b border-line pb-8 sm:flex-row sm:items-end sm:justify-between">
          <div className="max-w-2xl">
            <h1 className="m-0 text-3xl font-semibold tracking-tight">Nasıl başlamak istersiniz?</h1>
            <p className="mb-0 mt-2 text-base leading-relaxed text-muted">
              Bir ders seçin, kendi verinizi analiz edin veya R kodu çalıştırın.
            </p>
          </div>
          <div className="flex flex-wrap items-center gap-x-5 gap-y-2 text-sm">
            <button
              type="button"
              onClick={onStartEditor}
              className="rounded-md border border-line bg-panel px-3.5 py-2 font-medium transition-colors hover:border-accent hover:bg-accentsoft focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-accent"
            >
              R kodu yaz
            </button>
            <button
              type="button"
              onClick={() => openDialog({ kind: 'wizard' })}
              className="text-accent underline underline-offset-4 hover:opacity-80 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-accent"
            >
              Hangi testi seçmeliyim?
            </button>
          </div>
        </header>

        <section aria-label="Veri ile başla" className="flex flex-col gap-3">
          <h2 className="m-0 text-sm font-semibold uppercase tracking-wider text-muted">Veri ile başla</h2>
          <div className="grid gap-4 sm:grid-cols-3" role="group" aria-label="Veri seçenekleri">
            <ActionCard
              primary
              title="Veri dosyası aç"
              desc=".csv, .xlsx, .sav veya .rders dosyası seçin"
              onClick={openFilePicker}
            />
            <ActionCard
              title="Boş veri ile başla"
              desc="Veri tablosuna değerleri elle girin"
              onClick={newDataset}
            />
            <ActionCard
              title="Örnek veriyle dene"
              desc="100 öğrenci, 16 değişkenle tüm analizleri test edin"
              onClick={() => void openSample()}
            />
          </div>
          {loading && (
            <p role="status" className="m-0 text-sm text-muted">
              Dosya okunuyor…
            </p>
          )}
        </section>

        {courseGroups.length > 0 && (
          <section aria-label="Ders paketleri" className="flex flex-col gap-3">
            <div className="flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1">
              <h2 className="m-0 text-sm font-semibold uppercase tracking-wider text-muted">Ders paketleri</h2>
              {!isTauri() && (
                <a
                  className="text-sm text-accent underline underline-offset-4 hover:opacity-80 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-accent"
                  href={`${import.meta.env.BASE_URL}pilot.html`}
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  15 dakikalık örnek ders<span className="sr-only"> (yeni sekmede açılır)</span>
                </a>
              )}
            </div>
            <div className="flex flex-col divide-y divide-line rounded-lg border border-line bg-panel">
              {courseGroups.map(([course, items], index) => (
                <details key={course} open={index === 0} className="group">
                  <summary className="flex cursor-pointer list-none items-center justify-between gap-4 px-4 py-3 text-sm font-semibold hover:bg-accentsoft focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-accent [&::-webkit-details-marker]:hidden">
                    <span><span className="mr-2 inline-block text-accent group-open:rotate-90" aria-hidden="true">›</span>{course}</span>
                    <span className="text-xs font-normal text-muted tnum">{items.length} paket</span>
                  </summary>
                  <ul className="m-0 grid list-none gap-1.5 border-t border-line px-3 py-3 sm:grid-cols-1">
                    {items.map((pack) => (
                      <li key={pack.file}>
                        <button
                          type="button"
                          data-lesson-pack={pack.file}
                          onClick={() => void openBuiltinLesson(pack.file)}
                          className="flex w-full items-baseline justify-between gap-3 rounded-md border border-transparent px-3 py-2 text-left text-sm transition-colors hover:border-accent hover:bg-accentsoft focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-accent"
                        >
                          <span className="min-w-0 break-words font-medium">{pack.title}</span>
                          <span className="shrink-0 text-xs text-muted tnum">{pack.items} soru</span>
                        </button>
                      </li>
                    ))}
                  </ul>
                </details>
              ))}
            </div>
          </section>
        )}

        <footer className="flex flex-col gap-2 border-t border-line pt-6 text-xs text-muted sm:flex-row sm:items-center sm:justify-between">
          <p className="m-0">Hesaplamalar tarayıcınızda yapılır.</p>
        </footer>
      </div>
    </div>
  );
}
