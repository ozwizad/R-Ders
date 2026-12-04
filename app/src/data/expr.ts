// Güvenli ifade dili (K25): eval / Function YOK. Kendi tokenizer + ayrıştırıcı + yorumlayıcı.
// Değer türleri: sayı | metin | null (eksik). Mantıksal değerler 1/0'dır.
import type { CellValue } from '../engine/types.ts';

export class ExprError extends Error {
  readonly pos: number;
  constructor(message: string, pos: number) {
    super(pos >= 0 ? `${message} (konum ${pos + 1})` : message);
    this.name = 'ExprError';
    this.pos = pos;
  }
}

type Tok =
  | { t: 'num'; v: number; pos: number }
  | { t: 'str'; v: string; pos: number }
  | { t: 'id'; v: string; pos: number }
  | { t: 'op'; v: string; pos: number }
  | { t: 'end'; pos: number };

const MAX_LEN = 10_000;
const MAX_DEPTH = 100;

function tokenize(src: string): Tok[] {
  if (src.length > MAX_LEN) throw new ExprError('İfade çok uzun', 0);
  const out: Tok[] = [];
  let i = 0;
  const n = src.length;
  while (i < n) {
    const ch = src[i];
    if (/\s/u.test(ch)) { i++; continue; }
    const pos = i;
    if (/[0-9]/.test(ch) || (ch === '.' && /[0-9]/.test(src[i + 1] ?? ''))) {
      const m = /^(\d+(\.\d*)?|\.\d+)([eE][+-]?\d+)?/.exec(src.slice(i, i + 64));
      if (!m) throw new ExprError('Geçersiz sayı', pos);
      const v = Number(m[0]);
      if (!Number.isFinite(v)) throw new ExprError('Sayı çok büyük', pos);
      i += m[0].length;
      if (/^[\p{L}_]/u.test(src[i] ?? '')) throw new ExprError('Sayının hemen ardından harf gelemez', i);
      out.push({ t: 'num', v, pos });
      continue;
    }
    if (ch === '"' || ch === "'") {
      let j = i + 1;
      let s = '';
      while (j < n && src[j] !== ch) {
        if (src[j] === '\\' && j + 1 < n) { s += src[j + 1]; j += 2; } else s += src[j++];
      }
      if (j >= n) throw new ExprError('Metin tırnağı kapatılmamış', pos);
      out.push({ t: 'str', v: s, pos });
      i = j + 1;
      continue;
    }
    if (/[\p{L}_]/u.test(ch)) {
      let j = i + 1;
      while (j < n && /[\p{L}\p{N}._]/u.test(src[j])) j++;
      out.push({ t: 'id', v: src.slice(i, j), pos });
      i = j;
      continue;
    }
    const two = src.slice(i, i + 2);
    if (['<=', '>=', '==', '!=', '<>', '&&', '||'].includes(two)) { out.push({ t: 'op', v: two, pos }); i += 2; continue; }
    if ('+-*/^%()<>=&|!,'.includes(ch)) { out.push({ t: 'op', v: ch, pos }); i++; continue; }
    throw new ExprError(`Beklenmeyen karakter "${ch}"`, pos);
  }
  out.push({ t: 'end', pos: n });
  return out;
}

export type Node =
  | { k: 'num'; v: number }
  | { k: 'str'; v: string }
  | { k: 'var'; name: string; pos: number }
  | { k: 'un'; op: string; a: Node; pos: number }
  | { k: 'bin'; op: string; a: Node; b: Node; pos: number }
  | { k: 'call'; fn: string; args: Node[]; pos: number };

class Parser {
  private i = 0;
  private depth = 0;
  private toks: Tok[];
  constructor(toks: Tok[]) { this.toks = toks; }
  private get cur() { return this.toks[this.i]; }
  private isOp(v: string) { const c = this.cur; return c.t === 'op' && c.v === v; }
  private isWord(...w: string[]) { const c = this.cur; return c.t === 'id' && w.includes(c.v.toLowerCase()); }

  parse(): Node {
    const n = this.or();
    if (this.cur.t !== 'end') throw new ExprError(`Beklenmeyen "${this.describe(this.cur)}"`, this.cur.pos);
    return n;
  }
  private describe(t: Tok): string { return t.t === 'end' ? 'ifade sonu' : String((t as { v: unknown }).v); }
  private enter(pos: number) { if (++this.depth > MAX_DEPTH) throw new ExprError('İfade çok derin iç içe', pos); }
  private leave() { this.depth--; }

  private or(): Node {
    let a = this.and();
    while (this.isOp('|') || this.isOp('||') || this.isWord('or')) {
      const pos = this.cur.pos; this.i++;
      a = { k: 'bin', op: '|', a, b: this.and(), pos };
    }
    return a;
  }
  private and(): Node {
    let a = this.not();
    while (this.isOp('&') || this.isOp('&&') || this.isWord('and')) {
      const pos = this.cur.pos; this.i++;
      a = { k: 'bin', op: '&', a, b: this.not(), pos };
    }
    return a;
  }
  private not(): Node {
    const c = this.cur;
    if ((c.t === 'op' && c.v === '!') || this.isWord('not')) {
      this.i++;
      this.enter(c.pos);
      const a = this.not();
      this.leave();
      return { k: 'un', op: '!', a, pos: c.pos };
    }
    return this.cmp();
  }
  private cmp(): Node {
    let a = this.add();
    for (;;) {
      const c = this.cur;
      const ops = ['<', '<=', '>', '>=', '==', '!=', '<>', '='];
      if (c.t === 'op' && ops.includes(c.v)) {
        this.i++;
        const op = c.v === '<>' ? '!=' : c.v === '=' ? '==' : c.v;
        a = { k: 'bin', op, a, b: this.add(), pos: c.pos };
      } else return a;
    }
  }
  private add(): Node {
    let a = this.mul();
    while (this.isOp('+') || this.isOp('-')) {
      const c = this.cur as Tok & { v: string }; this.i++;
      a = { k: 'bin', op: c.v, a, b: this.mul(), pos: c.pos };
    }
    return a;
  }
  private mul(): Node {
    let a = this.unary();
    while (this.isOp('*') || this.isOp('/') || this.isOp('%')) {
      const c = this.cur as Tok & { v: string }; this.i++;
      a = { k: 'bin', op: c.v, a, b: this.unary(), pos: c.pos };
    }
    return a;
  }
  private unary(): Node {
    const c = this.cur;
    if (c.t === 'op' && (c.v === '-' || c.v === '+')) {
      this.i++;
      this.enter(c.pos);
      const a = this.unary();
      this.leave();
      return { k: 'un', op: c.v, a, pos: c.pos };
    }
    return this.pow();
  }
  private pow(): Node {
    const a = this.primary();
    if (this.isOp('^')) {
      const pos = this.cur.pos; this.i++;
      this.enter(pos);
      const b = this.unary(); // sağdan birleşimli; -x^-y desteklenir
      this.leave();
      return { k: 'bin', op: '^', a, b, pos };
    }
    return a;
  }
  private primary(): Node {
    const c = this.cur;
    if (c.t === 'num') { this.i++; return { k: 'num', v: c.v }; }
    if (c.t === 'str') { this.i++; return { k: 'str', v: c.v }; }
    if (c.t === 'op' && c.v === '(') {
      this.i++;
      this.enter(c.pos);
      const n = this.or();
      this.leave();
      if (!this.isOp(')')) throw new ExprError('Kapanış parantezi ")" eksik', this.cur.pos);
      this.i++;
      return n;
    }
    if (c.t === 'id') {
      this.i++;
      if (this.isOp('(')) {
        this.i++;
        this.enter(c.pos);
        const args: Node[] = [];
        if (!this.isOp(')')) {
          for (;;) {
            args.push(this.or());
            if (this.isOp(',')) { this.i++; continue; }
            break;
          }
        }
        this.leave();
        if (!this.isOp(')')) throw new ExprError('Kapanış parantezi ")" eksik', this.cur.pos);
        this.i++;
        return { k: 'call', fn: c.v.toLowerCase(), args, pos: c.pos };
      }
      return { k: 'var', name: c.v, pos: c.pos };
    }
    if (c.t === 'end') throw new ExprError('İfade beklenmedik şekilde bitti', c.pos);
    throw new ExprError(`Beklenmeyen "${this.describe(c)}"`, c.pos);
  }
}

export type Val = number | string | null;

const FN_ARITY: Record<string, [number, number]> = {
  abs: [1, 1], sqrt: [1, 1], exp: [1, 1], ln: [1, 1], log10: [1, 1], round: [1, 2], trunc: [1, 1],
  min: [1, 255], max: [1, 255], mean: [1, 255], sum: [1, 255], sd: [2, 255],
  ifelse: [3, 3], missing: [1, 1],
};
const CONSTS: Record<string, number> = { pi: Math.PI };

export interface Compiled {
  /** Bir satır için değeri hesaplar (eksik = null). */
  evaluate(row: readonly CellValue[]): Val;
  /** İfadede geçen değişken adları (çözülmüş). */
  usedVariables: string[];
}

const fold = (s: string) => s.toLocaleLowerCase('tr');

function num(v: Val, pos: number, what: string): number | null {
  if (v === null) return null;
  if (typeof v === 'string') throw new ExprError(`${what} sayı bekliyor, metin verildi`, pos);
  return v;
}
const fin = (x: number): number | null => (Number.isFinite(x) ? x : null);

function roundHalfAway(x: number, d: number): number {
  const f = 10 ** d;
  const y = Math.abs(x) * f;
  const r = Math.floor(y + 0.5 + Number.EPSILON * y);
  return (Math.sign(x) * r) / f;
}

/**
 * `names`: veri kümesindeki değişken adları (sütun sırasıyla). Bilinmeyen ad ayrıştırma sırasında hata verir.
 * `types`: isteğe bağlı değişken türleri; metin sütunları sayısal işlemlerde kullanılırsa anlamlı hata verilir.
 */
export function compileExpression(src: string, names: readonly string[]): Compiled {
  if (typeof src !== 'string' || src.trim() === '') throw new ExprError('İfade boş', -1);
  const ast = new Parser(tokenize(src)).parse();
  const exact = new Map<string, number>();
  const folded = new Map<string, number>();
  names.forEach((nm, i) => { exact.set(nm, i); if (!folded.has(fold(nm))) folded.set(fold(nm), i); });
  const used = new Set<string>();

  type Ev = (row: readonly CellValue[]) => Val;
  const build = (n: Node): Ev => {
    switch (n.k) {
      case 'num': { const v = n.v; return () => v; }
      case 'str': { const v = n.v; return () => v; }
      case 'var': {
        let idx = exact.get(n.name);
        idx ??= folded.get(fold(n.name));
        if (idx === undefined) {
          const key = n.name.toLowerCase();
          if (Object.hasOwn(CONSTS, key)) { const c = CONSTS[key]; return () => c; }
          throw new ExprError(`Bilinmeyen değişken "${n.name}"`, n.pos);
        }
        used.add(names[idx]);
        const j = idx;
        return (row) => {
          const x = row[j];
          if (x === undefined || x === null) return null;
          if (typeof x === 'string') { const t = x.trimEnd(); return t === '' ? null : t; }
          return Number.isFinite(x) ? x : null;
        };
      }
      case 'un': {
        const a = build(n.a);
        const pos = n.pos;
        if (n.op === '!') return (row) => { const v = a(row); if (v === null) return null; return (typeof v === 'string' ? v !== '' : v !== 0) ? 0 : 1; };
        const sign = n.op === '-' ? -1 : 1;
        return (row) => { const v = num(a(row), pos, `Birli "${n.op}"`); return v === null ? null : sign * v; };
      }
      case 'bin': {
        const a = build(n.a);
        const b = build(n.b);
        const pos = n.pos;
        const op = n.op;
        if (op === '&') return (row) => {
          const x = a(row), y = b(row);
          const tx = x === null ? null : x !== 0 && x !== '';
          const ty = y === null ? null : y !== 0 && y !== '';
          if (tx === false || ty === false) return 0;
          if (tx === null || ty === null) return null;
          return 1;
        };
        if (op === '|') return (row) => {
          const x = a(row), y = b(row);
          const tx = x === null ? null : x !== 0 && x !== '';
          const ty = y === null ? null : y !== 0 && y !== '';
          if (tx === true || ty === true) return 1;
          if (tx === null || ty === null) return null;
          return 0;
        };
        if (['<', '<=', '>', '>=', '==', '!='].includes(op)) return (row) => {
          const x = a(row), y = b(row);
          if (x === null || y === null) return null;
          if (typeof x !== typeof y) throw new ExprError('Metin ile sayı karşılaştırılamaz', pos);
          const c = typeof x === 'string' ? (x as string).localeCompare(y as string, 'tr') : (x as number) - (y as number);
          switch (op) {
            case '<': return c < 0 ? 1 : 0;
            case '<=': return c <= 0 ? 1 : 0;
            case '>': return c > 0 ? 1 : 0;
            case '>=': return c >= 0 ? 1 : 0;
            case '==': return typeof x === 'string' ? ((x as string) === (y as string) ? 1 : 0) : c === 0 ? 1 : 0;
            default: return typeof x === 'string' ? ((x as string) !== (y as string) ? 1 : 0) : c !== 0 ? 1 : 0;
          }
        };
        return (row) => {
          const x = num(a(row), pos, `"${op}" işlemi`);
          const y = num(b(row), pos, `"${op}" işlemi`);
          if (x === null || y === null) return null;
          switch (op) {
            case '+': return fin(x + y);
            case '-': return fin(x - y);
            case '*': return fin(x * y);
            case '/': return y === 0 ? null : fin(x / y);
            case '%': return y === 0 ? null : fin(x - y * Math.floor(x / y));
            case '^': return fin(x ** y);
          }
          return null;
        };
      }
      case 'call': {
        const ar = Object.hasOwn(FN_ARITY, n.fn) ? FN_ARITY[n.fn] : undefined;
        if (!ar) throw new ExprError(`Bilinmeyen işlev "${n.fn}"`, n.pos);
        if (n.args.length < ar[0] || n.args.length > ar[1]) {
          throw new ExprError(`"${n.fn}" işlevi ${ar[0] === ar[1] ? ar[0] : `${ar[0]}-${ar[1] === 255 ? 'çok' : ar[1]}`} bağımsız değişken alır, ${n.args.length} verildi`, n.pos);
        }
        const args = n.args.map(build);
        const pos = n.pos;
        const fn = n.fn;
        const nums = (row: readonly CellValue[]) => args.map((f) => num(f(row), pos, `"${fn}" işlevi`));
        switch (fn) {
          case 'missing': return (row) => (args[0](row) === null ? 1 : 0);
          case 'ifelse': return (row) => {
            const c = args[0](row);
            if (c === null) return null;
            return (typeof c === 'string' ? c !== '' : c !== 0) ? args[1](row) : args[2](row);
          };
          case 'abs': return (row) => { const x = nums(row)[0]; return x === null ? null : Math.abs(x); };
          case 'sqrt': return (row) => { const x = nums(row)[0]; return x === null || x < 0 ? null : Math.sqrt(x); };
          case 'exp': return (row) => { const x = nums(row)[0]; return x === null ? null : fin(Math.exp(x)); };
          case 'ln': return (row) => { const x = nums(row)[0]; return x === null || x <= 0 ? null : Math.log(x); };
          case 'log10': return (row) => { const x = nums(row)[0]; return x === null || x <= 0 ? null : Math.log10(x); };
          case 'trunc': return (row) => { const x = nums(row)[0]; return x === null ? null : Math.trunc(x); };
          case 'round': return (row) => {
            const v = nums(row);
            if (v[0] === null) return null;
            const d = v.length > 1 ? v[1] : 0;
            if (d === null || !Number.isInteger(d) || d < 0 || d > 15) return null;
            return fin(roundHalfAway(v[0], d));
          };
          default: return (row) => {
            const xs = nums(row).filter((x): x is number => x !== null);
            if (xs.length === 0) return null;
            switch (fn) {
              case 'min': return Math.min(...xs);
              case 'max': return Math.max(...xs);
              case 'sum': return fin(xs.reduce((a, c) => a + c, 0));
              case 'mean': return fin(xs.reduce((a, c) => a + c, 0) / xs.length);
              case 'sd': {
                if (xs.length < 2) return null;
                const m = xs.reduce((a, c) => a + c, 0) / xs.length;
                return fin(Math.sqrt(xs.reduce((a, c) => a + (c - m) ** 2, 0) / (xs.length - 1)));
              }
            }
            return null;
          };
        }
      }
    }
  };
  const evaluate = build(ast);
  return { evaluate, usedVariables: [...used] };
}
