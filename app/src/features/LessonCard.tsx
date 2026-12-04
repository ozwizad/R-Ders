import { useEffect, useState } from 'react';
import type { LessonIndexEntry } from '../engine/types';
import { fetchLessonIndex } from '../data/lesson';
import { openBuiltinLesson } from '../state/actions';

let cache: LessonIndexEntry[] | null = null;
export function useBuiltinLessons(): LessonIndexEntry[] | null {
  const [list, setList] = useState<LessonIndexEntry[] | null>(cache);
  useEffect(() => {
    if (cache) return;
    let alive = true;
    void fetchLessonIndex().then((l) => { cache = l; if (alive) setList(l); });
    return () => { alive = false; };
  }, []);
  return list;
}

export function LessonCard({ e, onOpen }: { e: LessonIndexEntry; onOpen?: () => void }) {
  return (
    <li>
      <button type="button" data-lesson-pack={e.file} onClick={() => { onOpen?.(); void openBuiltinLesson(e.file); }}
        className="flex w-full flex-col items-start gap-0.5 rounded-lg border border-line bg-panel px-4 py-3 text-left hover:border-accent hover:bg-accentsoft">
        <span className="break-words text-base font-semibold">{e.title}</span>
        {e.course && <span className="break-words text-sm text-muted">{e.course}</span>}
        {e.description && <span className="break-words text-sm">{e.description}</span>}
        <span className="text-xs text-muted tnum">{e.items} soru</span>
      </button>
    </li>
  );
}

