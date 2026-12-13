#!/usr/bin/env node
import { spawnSync } from 'node:child_process';

const argv = process.argv.slice(2);

if (argv.length === 0) {
  console.error('Kullanim: node scripts/run-python.mjs <script.py> [args...]');
  process.exit(1);
}

const CANDIDATES = ['python3', 'python'];

function run(cmd) {
  return spawnSync(cmd, argv, { stdio: 'inherit' });
}

// Windows'ta "python3" gercek bir kurulum degil, Microsoft Store kisayolu olabilir.
function isStoreStub(result) {
  if (process.platform !== 'win32') return false;
  return result.status === 9009 || result.status === 4294967295;
}

let lastError = null;

for (const cmd of CANDIDATES) {
  let result;
  try {
    result = run(cmd);
  } catch (err) {
    lastError = err;
    continue;
  }

  if (result.error) {
    // Komut bulunamadi: siradaki adayi dene.
    if (result.error.code === 'ENOENT') continue;
    lastError = result.error;
    continue;
  }

  if (isStoreStub(result)) continue;

  process.exit(typeof result.status === 'number' ? result.status : 1);
}

console.error('Python bulunamadi (python3 veya python gerekli)');
if (lastError) console.error('Ayrinti: ' + (lastError.message || String(lastError)));
process.exit(1);
