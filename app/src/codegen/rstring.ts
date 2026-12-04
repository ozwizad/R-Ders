// R sabit değerleri için güvenli biçimlendiriciler (K24/K25): kullanıcı metni R KODUNA yalnızca buradan geçerek girer.

/** Herhangi bir JS metnini tek bir R çift tırnaklı dize sabitine çevirir; dizeden dışarı çıkış imkânsızdır. */
export function rString(s: string): string {
  let out = '"';
  for (const ch of String(s)) {
    const cp = ch.codePointAt(0)!;
    if (ch === '\\') out += '\\\\';
    else if (ch === '"') out += '\\"';
    else if (ch === '\n') out += '\\n';
    else if (ch === '\r') out += '\\r';
    else if (ch === '\t') out += '\\t';
    else if (cp === 0) continue; // R dizelerinde NUL olamaz
    else if (cp < 0x20 || (cp >= 0x7f && cp <= 0x9f) || cp === 0x2028 || cp === 0x2029 || cp === 0xfeff || (cp >= 0xd800 && cp <= 0xdfff)) {
      out += cp >= 0xd800 && cp <= 0xdfff ? '\\ufffd' : `\\u${cp.toString(16).padStart(4, '0')}`;
    } else if (cp > 0xffff) out += `\\U{${cp.toString(16).padStart(8, '0')}}`;
    else out += ch;
  }
  return out + '"';
}

/** Sonlu sayıyı R sabitine çevirir. NaN/Infinity için hata fırlatır. */
export function rNumber(x: number): string {
  if (typeof x !== 'number' || !Number.isFinite(x)) throw new Error('R için geçersiz sayı');
  if (Object.is(x, -0)) return '0';
  return String(x);
}

export const rBool = (b: boolean): string => (b ? 'TRUE' : 'FALSE');

export function rStringVector(v: readonly string[]): string {
  return v.length === 1 ? `c(${rString(v[0])})` : `c(${v.map(rString).join(', ')})`;
}

/** Yorum satırına yazılacak kullanıcı metnini tek satıra indirger (yorumdan çıkış imkânsız). */
export function commentText(s: string): string {
  return String(s).replace(/[\u0000-\u001f\u007f-\u009f\u2028\u2029]+/g, ' ').trim();
}
