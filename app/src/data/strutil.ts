// Doğrusal zamanlı dize yardımcıları (ReDoS önleme: `/x+$/` desenleri uzun tekrarlarda karesel olur).

/** Sondaki NUL karakterlerini keser. */
export function trimEndNul(s: string): string {
  let e = s.length;
  while (e > 0 && s.charCodeAt(e - 1) === 0) e--;
  return e === s.length ? s : s.slice(0, e);
}

/** Sondaki '.' ve '_' karakterlerini keser. */
export function trimEndDotUnderscore(s: string): string {
  let e = s.length;
  while (e > 0) {
    const c = s.charCodeAt(e - 1);
    if (c !== 46 && c !== 95) break;
    e--;
  }
  return e === s.length ? s : s.slice(0, e);
}
