// İST367 .sav dosyalarını uygulamanın kendi içe aktarıcısıyla Dataset'e çevirip tek JSON'a yazar.
import { readFileSync, writeFileSync } from 'node:fs';
import { importSavBytes } from '/home/claude/rders/app/src/data/sav.ts';
const B = '/home/claude/ist367/';
const map: Record<string, string> = {
  u1q1: 'u1/Uygulama 1-20261204/Soru1.sav', u1q2: 'u1/Uygulama 1-20261204/Soru2.sav', u1q3: 'u1/Uygulama 1-20261204/Soru3.sav',
  u3q1: 'u3/Uygulama 3-20261204/Soru1.sav', u3q2: 'u3/Uygulama 3-20261204/Soru2.sav',
  u4q1: 'u4/Uygulama 4-20261204/Soru1.sav', u4q2: 'u4/Uygulama 4-20261204/Soru2.sav', u4q3: 'u4/Uygulama 4-20261204/Soru3.sav',
  u5q1: 'u5/Uygulama 5-20261204/soru 1.sav', u5q2: 'u5/Uygulama 5-20261204/soru2.sav',
  u6q1: 'u6/Uygulama 6-20261204/Soru1.sav', u6q2: 'u6/Uygulama 6-20261204/Soru2.sav',
  u7q1: 'u7/Uygulama 7-20261204/Soru1.sav', u7q2: 'u7/Uygulama 7-20261204/Soru2.sav',
};
const out: Record<string, unknown> = {};
for (const [k, f] of Object.entries(map)) {
  const r = importSavBytes(new Uint8Array(readFileSync(B + f)), { fileName: f.split('/').pop()! });
  out[k] = r.dataset; if (r.warnings.length) console.log(k, r.warnings.join('|'));
}
writeFileSync('/home/claude/build/ist367_data.json', JSON.stringify(out));
console.log('ok', Object.keys(out).length);
