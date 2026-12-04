import { describe, it, expect } from 'vitest';
import { generateRunCode, generateCallCode, rString, rNumber, commentText } from '../src/codegen/index.ts';

/** Üretilen R dizesini JS ile geri çöz (R kaçış kuralları: \\ \" \n \r \t \uXXXX \U{..}). */
function unR(lit: string): string {
  expect(lit.startsWith('"') && lit.endsWith('"')).toBe(true);
  const body = lit.slice(1, -1);
  let out = '';
  for (let i = 0; i < body.length; i++) {
    const ch = body[i];
    if (ch !== '\\') { expect(ch).not.toBe('"'); expect(ch).not.toBe('\n'); out += ch; continue; }
    const n = body[++i];
    if (n === 'n') out += '\n'; else if (n === 'r') out += '\r'; else if (n === 't') out += '\t';
    else if (n === '\\') out += '\\'; else if (n === '"') out += '"';
    else if (n === 'u') { out += String.fromCharCode(parseInt(body.slice(i + 1, i + 5), 16)); i += 4; }
    else if (n === 'U') { const e = body.indexOf('}', i); out += String.fromCodePoint(parseInt(body.slice(i + 2, e), 16)); i = e; }
    else throw new Error('bilinmeyen kaçış \\' + n);
  }
  return out;
}

describe('R dize kaçışı', () => {
  const evil = ['a"); system("x', 'a\\", system("x")', 'x\nsystem("y")', 'x\r\n# ', '\\', '\\\\"', '"', 'ç ğ ş İ ö ü', '\u0001\u001f\u007f', '😀', 'a b', '#', "'; DROP", '%s%d', '${x}', '`x`', '\u0000zz'];
  it('dizeden çıkış imkânsız: geri çözüm özgün metni verir', () => {
    for (const s of evil) {
      const lit = rString(s);
      expect(unR(lit)).toBe(s.replace(/\u0000/g, ''));
      expect(lit).not.toMatch(/\n|\r/);
    }
  });
  it('rastgele (fuzz) metinler', () => {
    let a = 12345;
    const rnd = () => { a = (a * 1103515245 + 12345) & 0x7fffffff; return a / 0x7fffffff; };
    for (let i = 0; i < 2000; i++) {
      const s = Array.from({ length: Math.floor(rnd() * 20) }, () => String.fromCodePoint(Math.floor(rnd() * (rnd() < 0.5 ? 128 : 0x10000)) % 0x10ffff)).join('');
      const clean = s.replace(/\u0000/g, '').replace(/[\ud800-\udfff]/g, '�');
      expect(unR(rString(s))).toBe(clean);
    }
  });
  it('sayılar: NaN/Infinity reddedilir, -0 -> 0', () => {
    expect(rNumber(95)).toBe('95');
    expect(rNumber(0.05)).toBe('0.05');
    expect(rNumber(1e-7)).toBe('1e-7');
    expect(rNumber(-0)).toBe('0');
    expect(() => rNumber(NaN)).toThrow();
    expect(() => rNumber(Infinity)).toThrow();
  });
  it('yorum metni tek satıra iner', () => {
    expect(commentText('a\nsystem("x")\r\n')).not.toMatch(/[\r\n]/);
  });
});

describe('generateRunCode', () => {
  it('biçim: başlık yorumu, rders_run çağrısı, cat(sonuc)', () => {
    const code = generateRunCode('descriptives', { vars: ['a', 'b'], stats: ['n', 'mean'], save_z: true });
    expect(code).toMatch(/^# ─+\n# Betimsel İstatistikler/);
    expect(code).toContain('sonuc <- rders_run("descriptives", veri, list(');
    expect(code).toContain('vars = c("a", "b")');
    expect(code).toContain('stats = c("n", "mean")');
    expect(code).toContain('save_z = TRUE');
    expect(code.trimEnd().endsWith('cat(sonuc)')).toBe(true);
  });
  it('varsayılan seçenekler yazılmaz; sayılar ve boş list()', () => {
    expect(generateRunCode('descriptives', { vars: ['x'], save_z: false })).not.toContain('save_z');
    expect(generateRunCode('explore', { dv: ['y'], conf: 99 })).toContain('conf = 99');
    expect(generateRunCode('descriptives', {})).toContain('veri, list())');
  });
  it('kötü değişken adları kodun yapısını bozamaz', () => {
    const evil = 'a"); system("x';
    const code = generateRunCode('descriptives', { vars: [evil, 'b\\', 'c\nd'] });
    // her mantıksal satır: yorum, çağrı, vars=..., kapanış ya da cat
    const lines = code.split('\n').filter((l) => l.trim() !== '');
    for (const l of lines) expect(l).toMatch(/^(#|sonuc <- rders_run\(|  vars = c\(|\)\)$|cat\(sonuc\)$)/);
    const m = /vars = (c\(.*\))/.exec(code)!;
    expect(m[1]).toContain(rString(evil));
    expect(generateCallCode('descriptives', { vars: [evil] })).toContain(rString(evil));
  });
  it('bilinmeyen analiz ve kötü id reddedilir; bilinmeyen anahtarlar yok sayılır', () => {
    expect(() => generateRunCode('x"); system("y', {})).toThrow();
    expect(() => generateRunCode('nope', {})).toThrow();
    expect(generateRunCode('descriptives', { vars: ['a'], ['zz"); system("']: ['q'] } as never)).not.toContain('system');
  });
  it('veri bilgisi yalnızca sayı olarak girer', () => {
    const code = generateRunCode('descriptives', { vars: ['a'] }, { name: 'x"\nsystem("', variables: [], rows: [] });
    expect(code).not.toContain('system(');
  });
});
