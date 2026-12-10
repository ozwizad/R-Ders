import { describe, it, expect } from 'vitest';
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { execFileSync } from 'node:child_process';

describe('tools/artifact-build.mjs', () => {
  it('sw.js yok; index.html servis çalışanı kaydını kapatan meta içerir; R/.rders dosyaları yeniden adlandırılır', () => {
    const src = mkdtempSync(join(tmpdir(), 'rders-art-src-'));
    const out = join(mkdtempSync(join(tmpdir(), 'rders-art-out-')), 'o');
    mkdirSync(join(src, 'r', 'R'), { recursive: true }); mkdirSync(join(src, 'dersler'), { recursive: true });
    writeFileSync(join(src, 'index.html'), '<!doctype html><html><head><title>R-Ders</title></head><body></body></html>');
    writeFileSync(join(src, 'sw.js'), '//'); writeFileSync(join(src, 'r', 'R', 'a.R'), 'x <- 1'); writeFileSync(join(src, 'dersler', 'p.rders'), '{}');
    execFileSync('node', [join(__dirname, '..', '..', 'tools', 'artifact-build.mjs'), src, out]);
    expect(existsSync(join(out, 'sw.js'))).toBe(false);
    expect(existsSync(join(out, 'r', 'R', 'a.R.txt'))).toBe(true);
    expect(existsSync(join(out, 'dersler', 'p.rders.json'))).toBe(true);
    expect(readFileSync(join(out, 'index.html'), 'utf8')).toContain('name="rders:no-sw"');
  });
});
