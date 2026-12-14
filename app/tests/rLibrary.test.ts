import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { listRScripts, loadRScript, readRScript, removeRScript, saveRScript } from '../src/data/rLibrary';

describe('Yerel R dosyaları', () => {
  const script = { name: 'özet.R', code: 'ölç <- function(x) mean(x)' };

  beforeEach(() => {
    const values = new Map<string, string>();
    vi.stubGlobal('localStorage', {
      get length() { return values.size; },
      key: (i: number) => Array.from(values.keys())[i] ?? null,
      setItem: (key: string, value: string) => values.set(key, value),
      getItem: (key: string) => values.get(key) ?? null,
      removeItem: (key: string) => values.delete(key),
    });
  });
  afterEach(() => vi.unstubAllGlobals());

  it('UTF-8 BOM varsa çıkarır ve önizlemede saklamaz', async () => {
    expect(await readRScript(new File(['\uFEFF' + script.code], script.name))).toEqual(script);
    expect(listRScripts()).toEqual([]);
  });

  it('ikili, boş, bozuk UTF-8, aşırı büyük ve başka uzantılı dosyaları reddeder', async () => {
    for (const input of ['', ' \n', 'a\0b', new Uint8Array([0xff]), 'x'.repeat(256 * 1024 + 1)]) {
      await expect(readRScript(new File([input], 'a.r'))).rejects.toThrow();
    }
    await expect(readRScript(new File(['x'], 'a.r.txt'))).rejects.toThrow();
  });

  it('kaydı korur ve aynı adlı ikinci betiği reddeder', () => {
    localStorage.setItem('rders-font', 'medium');
    saveRScript(script);
    expect(() => saveRScript({ ...script, code: 'x <- 1' })).toThrow();
    expect(listRScripts()).toEqual([script.name]);
    expect(loadRScript(script.name)).toEqual(script);
    removeRScript(script);
    expect(listRScripts()).toEqual([]);
    expect(localStorage.getItem('rders-font')).toBe('medium');
  });

  it('başka sekmede değiştirilen kaydı eski önizlemeyle silmez', () => {
    saveRScript(script);
    removeRScript(script);
    saveRScript({ ...script, code: 'x <- 2' });
    expect(() => removeRScript(script)).toThrow();
    expect(loadRScript(script.name).code).toBe('x <- 2');
  });

  it('kota hatasını arayüze iletir ve kayıt göstermez', () => {
    vi.spyOn(localStorage, 'setItem').mockImplementation(() => { throw new DOMException('Kota'); });
    expect(() => saveRScript(script)).toThrow('Kota');
    expect(listRScripts()).toEqual([]);
  });
});
