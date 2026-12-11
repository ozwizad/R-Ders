// "Analiz ara" kutusu: katalogdaki analizleri ad, menü ve açıklamaya göre bulur (Türkçe harf-duyarsız).
import type { Catalog } from '../engine/types';

export const fold = (s: string): string => s.toLocaleLowerCase('tr').replace(/ç/g, 'c').replace(/ğ/g, 'g').replace(/ı/g, 'i').replace(/ö/g, 'o').replace(/ş/g, 's').replace(/ü/g, 'u').trim();

export interface SearchEntry { id: string; title: string; menu: string; help: string; hay: string; titleFold: string }

export function buildEntries(cat: Catalog): SearchEntry[] {
  const menuOf = new Map<string, string>();
  for (const m of cat.menus) for (const id of m.items) if (!menuOf.has(id)) menuOf.set(id, m.label);
  return Object.entries(cat.analyses).map(([id, a]) => {
    const menu = menuOf.get(id) ?? '';
    return { id, title: a.title, menu, help: a.help, titleFold: fold(a.title), hay: fold(`${a.title} ${menu} ${a.help} ${id.replace(/_/g, ' ')}`) };
  });
}

/** Sıralama: ad başı eşleşmesi > ad içi > menü/açıklama; tüm sözcükler bulunmalı. En çok `limit` sonuç. */
export function searchAnalyses(entries: SearchEntry[], query: string, limit = 8): SearchEntry[] {
  const words = fold(query).split(/\s+/).filter(Boolean);
  if (!words.length) return [];
  const scored: [number, SearchEntry][] = [];
  for (const e of entries) {
    if (!words.every((w) => e.hay.includes(w))) continue;
    let sc = 0;
    for (const w of words) {
      if (e.titleFold.startsWith(w)) sc += 6;
      else if (e.titleFold.split(/[\s(),/-]+/).some((t) => t.startsWith(w))) sc += 4;
      else if (e.titleFold.includes(w)) sc += 3;
      else sc += 1;
    }
    scored.push([sc, e]);
  }
  scored.sort((a, b) => b[0] - a[0] || a[1].title.localeCompare(b[1].title, 'tr'));
  return scored.slice(0, limit).map((x) => x[1]);
}
