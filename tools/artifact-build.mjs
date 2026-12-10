// claude.ai artifact olarak yayın için derleme: artifact sunucusu yalnızca bazı uzantıları sunar.
// .so → .so.wasm, .R → .R.txt, .rders → .rders.json, uzantısız dosya → .txt; fetch/XHR adresleri bir şimle eşlenir.
// Kullanım: node tools/artifact-build.mjs <dist> <çıktı>
import { cpSync, readdirSync, renameSync, rmSync, statSync, readFileSync, writeFileSync } from 'node:fs';
import { join, basename } from 'node:path';
const [src, out] = process.argv.slice(2);
rmSync(out, { recursive: true, force: true });
cpSync(src, out, { recursive: true });
for (const f of ['sw.js', '_headers']) rmSync(join(out, f), { force: true });
const SHIM = `(function(){var m=function(u){try{var s=String(u);return s.replace(/(\\.so|\\.R|\\.rders|\\/DESCRIPTION)(?=$|[?#])/,function(x){return x+(x==='.so'?'.wasm':x==='.rders'?'.json':'.txt')})}catch(e){return u}};var f=self.fetch;if(f){self.fetch=function(i,o){if(typeof i==='string'||i instanceof URL)i=m(i);else if(i&&i.url)i=new Request(m(i.url),i);return f.call(this,i,o)}}var X=self.XMLHttpRequest;if(X){var op=X.prototype.open;X.prototype.open=function(){var a=Array.prototype.slice.call(arguments);a[1]=m(a[1]);return op.apply(this,a)}}})();\n`;
const walk = (d) => readdirSync(d).flatMap((n) => { const p = join(d, n); return statSync(p).isDirectory() ? walk(p) : [p]; });
for (const p of walk(out)) {
  const b = basename(p);
  if (/\.so$/.test(b)) renameSync(p, p + '.wasm');
  else if (/\.R$/.test(b)) renameSync(p, p + '.txt');
  else if (/\.rders$/.test(b)) renameSync(p, p + '.json');
  else if (!b.includes('.')) renameSync(p, p + '.txt');
  else if (/^(webr-worker\.js|webr\.worker-.*\.js|import\.worker-.*\.js)$/.test(b)) writeFileSync(p, SHIM + readFileSync(p, 'utf8'));
}
const idx = join(out, 'index.html');
let html = readFileSync(idx, 'utf8');
html = html.replace('<title>R-Ders</title>', '<title>R-Ders</title>\n<meta name="claude:search" content="R-Ders, SPSS benzeri menülerle çalışan, arka planda R kullanan Türkçe istatistik öğretim aracı. Veri açılır, analiz menüden seçilir, sonuçlar SPSS düzeninde tablo ve grafik olarak çıkar. Hazır ders paketleri adım adım soru çözdürür.">');
html = html.replace('<head>', '<head>\n<meta name="rders:no-sw" content="1">\n<script>' + SHIM + '</script>'); // sw.js bu pakette yok: kayıt denemesi 404 konsol hatası üretmesin
writeFileSync(idx, html);
console.log('ok', walk(out).length, 'dosya');
