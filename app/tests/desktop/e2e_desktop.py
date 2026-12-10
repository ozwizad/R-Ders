"""R-Ders masaüstü (Tauri/WebView2) uçtan uca testi — Windows CI'da çalışır (yalnızca standart kütüphane).

Kullanım:
  python e2e_desktop.py --exe <rders.exe> --shots <klasör> --label <etiket> [--driver-bin <msedgedriver.exe>]

tauri-driver'ı kendisi başlatır; W3C WebDriver'ı doğrudan HTTP ile konuşur (selenium gerekmez).
Kaydetme köprüsü RDERS_TEST_SAVE_DIR ile iletişim kutusunu atlar ve dosyaları o klasöre yazar.
Çıkış kodu 0 = tüm adımlar geçti.
"""
import argparse, base64, json, os, shutil, socket, subprocess, sys, tempfile, time, traceback, urllib.error, urllib.request, zipfile
from pathlib import Path

PORT = 4444
BASE = f'http://127.0.0.1:{PORT}'


class WD:
    def __init__(self, base=BASE):
        self.sid = None
        self.base = base

    def _req(self, method, path, body=None, timeout=180):
        data = None if body is None else json.dumps(body).encode()
        r = urllib.request.Request(self.base + path, data=data, method=method, headers={'Content-Type': 'application/json'})
        try:
            with urllib.request.urlopen(r, timeout=timeout) as f:
                raw = f.read()
        except urllib.error.HTTPError as e:
            raw = e.read()
            try:
                v = json.loads(raw).get('value', {})
                raise RuntimeError(f"{v.get('error')}: {v.get('message')}") from None
            except json.JSONDecodeError:
                raise RuntimeError(f'HTTP {e.code}: {raw[:300]!r}') from None
        return json.loads(raw).get('value') if raw else None

    def start(self, exe, args=(), native=False):
        if native:  # tauri-driver `args` değerini Windows'ta iletmiyor: doğrudan msedgedriver'a ms:edgeOptions ver
            caps = {'capabilities': {'alwaysMatch': {'browserName': 'webview2', 'ms:edgeOptions': {'binary': str(exe), 'args': list(args), 'webviewOptions': {}}}}}
        else:
            caps = {'capabilities': {'alwaysMatch': {'browserName': 'wry', 'tauri:options': {'application': str(exe), 'args': list(args)}}}}
        v = self._req('POST', '/session', caps, timeout=120)
        self.sid = v['sessionId']

    def stop(self):
        if self.sid:
            try:
                self._req('DELETE', f'/session/{self.sid}', timeout=30)
            except Exception:
                pass
            self.sid = None

    def s(self, path):
        return f'/session/{self.sid}{path}'

    def find_all(self, using, value):
        try:
            els = self._req('POST', self.s('/elements'), {'using': using, 'value': value}, timeout=30)
        except RuntimeError:
            return []
        return [list(e.values())[0] for e in els]

    def xp(self, xpath):
        return self.find_all('xpath', xpath)

    def css(self, sel):
        return self.find_all('css selector', sel)

    def wait(self, finder, what, timeout=30):
        end = time.time() + timeout
        last = None
        while time.time() < end:
            els = finder()
            if els:
                return els[0]
            time.sleep(0.4)
        raise TimeoutError(f'bekleme zaman aşımı ({timeout} sn): {what}')

    def click(self, el):
        self._req('POST', self.s(f'/element/{el}/click'), {}, timeout=30)

    def hover(self, el):
        acts = {'actions': [{'type': 'pointer', 'id': 'm', 'parameters': {'pointerType': 'mouse'},
                             'actions': [{'type': 'pointerMove', 'duration': 100, 'x': 0, 'y': 0, 'origin': {'element-6066-11e4-a52e-4f735466cecf': el}}]}]}
        self._req('POST', self.s('/actions'), acts, timeout=30)

    def js(self, script, *args):
        return self._req('POST', self.s('/execute/sync'), {'script': script, 'args': list(args)}, timeout=120)

    def js_async(self, script, *args, timeout=60):
        return self._req('POST', self.s('/execute/async'), {'script': script, 'args': list(args)}, timeout=timeout)

    def text(self, el):
        return self._req('GET', self.s(f'/element/{el}/text'), timeout=30)

    def shot(self, path):
        try:
            png = self._req('GET', self.s('/screenshot'), timeout=60)
            Path(path).write_bytes(base64.b64decode(png))
        except Exception as e:  # noqa
            print(f'  (ekran görüntüsü alınamadı: {e})')


def q(s):  # XPath dizgisi
    return "'" + s + "'" if "'" not in s else '"' + s + '"'


class Run:
    def __init__(self, wd, shots, label, save_dir):
        self.wd, self.shots, self.label, self.save_dir = wd, Path(shots), label, Path(save_dir)
        self.n = 0
        self.results = []

    def shot(self, name):
        self.n += 1
        self.wd.shot(self.shots / f'{self.label}-{self.n:02d}-{name}.png')

    def step(self, name, fn):
        t = time.time()
        try:
            fn()
            self.results.append((name, True, ''))
            print(f'[{self.label}] OK    {name} ({time.time() - t:.1f} sn)', flush=True)
        except Exception as e:  # noqa
            self.results.append((name, False, str(e)))
            print(f'[{self.label}] HATA  {name}: {e}', flush=True)
            traceback.print_exc()
            self.shot('HATA-' + name.replace(' ', '_')[:30])
            raise

    # ---- arayüz yardımcıları ----
    def menu(self, top, *path):
        wd = self.wd
        wd.click(wd.wait(lambda: wd.xp(f"//*[@role='menuitem' and normalize-space(.)={q(top)}]"), f'menü {top}'))
        for i, label in enumerate(path):
            xp = f"//*[@role='menuitem' and contains(normalize-space(.),{q(label)})]"
            it = wd.wait(lambda: wd.xp(xp), f'menü öğesi {label}')
            if i < len(path) - 1:
                wd.hover(it)
                time.sleep(0.3)
            wd.click(it)
            time.sleep(0.2)

    def ready(self, timeout=120):
        """"R hazır" çipini bekler; durum metni değiştikçe günlüğe yazar (yükleme ilerlemesi / R hatası görünsün)."""
        wd = self.wd
        end = time.time() + timeout
        last = None
        while time.time() < end:
            txt = wd.js("return Array.from(document.querySelectorAll('[role=status]')).map(e => e.innerText.trim()).filter(Boolean).join(' | ')") or ''
            if txt != last:
                print(f'[{self.label}]   durum: {txt[:200]}', flush=True)
                last = txt
            if 'R hazır' in txt:
                return
            if 'R hatası' in txt:
                self.diagnose()
                body = wd.js("return document.body.innerText.slice(0, 1500)")
                raise RuntimeError(f'R motoru hata verdi: {txt[:300]}\n{body}')
            time.sleep(1.0)
        raise TimeoutError(f'R hazır olmadı ({timeout} sn); son durum: {last}')

    def diagnose(self):
        """R açılmazsa: işçi betiği başlıkları ve ana iş parçacığından işçi oluşturma denemesi."""
        try:
            out = self.wd.js_async("""
              const done = arguments[arguments.length - 1];
              (async () => {
                const out = {};
                const res = performance.getEntriesByType('resource').map(e => e.name).filter(n => /worker/i.test(n));
                out.workerResources = res.slice(0, 6);
                for (const p of ['/webr/webr-worker.js', ...res.map(u => new URL(u).pathname).slice(0, 2)]) {
                  try { const r = await fetch(p); out[p] = {status: r.status, ct: r.headers.get('content-type'), coep: r.headers.get('cross-origin-embedder-policy'),
                    corp: r.headers.get('cross-origin-resource-policy'), csp: (r.headers.get('content-security-policy') || '').slice(0, 60)}; } catch (e) { out[p] = 'fetch hata: ' + e; }
                }
                out.mainThreadWorker = await new Promise((resolve) => {
                  try { const w = new Worker('/webr/webr-worker.js'); w.onerror = (e) => resolve('error ' + e.type + ' ' + (e.message || ''));
                        setTimeout(() => { resolve('hata yok (3 sn)'); w.terminate(); }, 3000); } catch (e) { resolve('throw ' + e); }
                });
                done(out);
              })();""")
            print(f'[{self.label}]   TANI: {json.dumps(out, ensure_ascii=False)}', flush=True)
        except Exception as e:  # noqa
            print(f'[{self.label}]   tanı alınamadı: {e}', flush=True)

    def n_outputs(self):
        return len(self.wd.css('section.output-item'))

    def assign(self, var, slot_label):
        wd = self.wd
        wd.click(wd.wait(lambda: wd.css(f'[role=dialog] [data-var="{var}"]'), f'değişken {var}'))
        wd.click(wd.wait(lambda: wd.xp(f"//button[contains(@aria-label,{q(chr(34) + slot_label + chr(34) + ' kutusuna taşı')})]"), f'taşı düğmesi {slot_label}'))

    def dialog_ok(self):
        wd = self.wd
        wd.click(wd.wait(lambda: wd.xp("//*[@role='dialog']//button[normalize-space(.)='Tamam']"), 'Tamam'))

    def wait_file(self, pattern, minsize=200, timeout=60):
        end = time.time() + timeout
        while time.time() < end:
            for f in self.save_dir.glob(pattern):
                if f.is_file() and f.stat().st_size >= minsize:
                    time.sleep(0.3)
                    return f
            time.sleep(0.5)
        self.diagnose_save()
        raise TimeoutError(f'dosya oluşmadı: {self.save_dir}/{pattern} (var olanlar: {[p.name for p in self.save_dir.glob("*")]})')

    def diagnose_save(self):
        """Kaydetme köprüsü çalışmıyorsa: bildirim metinleri ve doğrudan invoke denemesi."""
        try:
            toasts = self.wd.js("return Array.from(document.querySelectorAll('.fixed')).map(e => e.innerText.trim()).filter(Boolean)")
            print(f'[{self.label}]   TANI bildirimler: {toasts}', flush=True)
            res = self.wd.js_async("""
              const done = arguments[arguments.length - 1];
              (async () => {
                const out = {};
                const nm = new TextEncoder().encode('tani.txt');
                const body = new Uint8Array(4 + nm.length + 3); new DataView(body.buffer).setUint32(0, nm.length); body.set(nm, 4); body.set([65, 66, 67], 4 + nm.length);
                try { out.ipcUrl = window.__TAURI_INTERNALS__.convertFileSrc('save_file', 'ipc'); } catch (e) { out.ipcUrl = 'hata ' + e; }
                try { const r = await fetch(out.ipcUrl, {method: 'POST', body: new Uint8Array([1, 2]), headers: {'Content-Type': 'application/octet-stream'}}); out.fetch = r.status + ' ' + (await r.text()).slice(0, 80); }
                catch (e) { out.fetch = 'fetch hata: ' + e; }
                try { out.invoke = await window.__TAURI_INTERNALS__.invoke('save_file', body); } catch (e) { out.invoke = 'hata: ' + String((e && e.message) || e); }
                done(out);
              })();""")
            print(f'[{self.label}]   TANI invoke(save_file): {res}', flush=True)
        except Exception as e:  # noqa
            print(f'[{self.label}]   kaydetme tanısı alınamadı: {e}', flush=True)


def wait_port(port, timeout=30):
    end = time.time() + timeout
    while time.time() < end:
        try:
            socket.create_connection(('127.0.0.1', port), 0.5).close()
            return
        except OSError:
            time.sleep(0.3)
    raise RuntimeError('tauri-driver başlamadı')


def kill_app_leftovers(drivers=False):
    """Kalan uygulama süreçlerini kapatır (tek örnek kilidi bir sonraki oturumu engellemesin). msedgedriver yalnızca en sonda."""
    if os.name == 'nt':
        for im in ('rders.exe', 'R-Ders.exe') + (('msedgedriver.exe',) if drivers else ()):
            subprocess.run(['taskkill', '/F', '/IM', im], capture_output=True)
    time.sleep(1.5)


def main():
    for st in (sys.stdout, sys.stderr):
        st.reconfigure(encoding='utf-8', errors='replace')  # Windows CI konsolu cp1252
    ap = argparse.ArgumentParser()
    ap.add_argument('--exe', required=True)
    ap.add_argument('--shots', required=True)
    ap.add_argument('--label', required=True)
    ap.add_argument('--driver-bin', default=shutil.which('msedgedriver') or 'msedgedriver')
    ap.add_argument('--ready-timeout', type=int, default=120)
    a = ap.parse_args()

    shots = Path(a.shots); shots.mkdir(parents=True, exist_ok=True)
    save_dir = Path(tempfile.mkdtemp(prefix='rders-save-'))
    os.environ['RDERS_TEST_SAVE_DIR'] = str(save_dir)  # app, tauri-driver/msedgedriver üzerinden bu ortamı devralır
    kill_app_leftovers()
    drv = subprocess.Popen(['tauri-driver', '--port', str(PORT), '--native-driver', a.driver_bin], stdout=sys.stdout, stderr=sys.stderr)
    wd = WD()
    nat = None
    app = None
    ok = False
    try:
        wait_port(PORT)
        r = Run(wd, shots, a.label, save_dir)
        wd.start(a.exe)

        def t_boot():
            wd.wait(lambda: wd.xp("//*[contains(.,'R-Ders')]"), 'arayüz', 60)
            info = wd.js("return {origin: location.origin, secure: window.isSecureContext, coi: window.crossOriginIsolated, sab: typeof SharedArrayBuffer, tauri: '__TAURI_INTERNALS__' in window, title: document.title, ua: navigator.userAgent}")
            print(f'[{a.label}] ortam: {json.dumps(info, ensure_ascii=False)}', flush=True)
            ipc = wd.js_async("""
              const done = arguments[arguments.length - 1];
              (async () => {
                const out = {};
                try { out.url = window.__TAURI_INTERNALS__.convertFileSrc('pending_open_name', 'ipc'); } catch (e) { out.url = 'hata ' + e; }
                try { const r = await fetch(out.url, {method: 'POST', body: '{}', headers: {'Content-Type': 'application/json'}}); out.fetch = r.status + ' ' + r.type; }
                catch (e) { out.fetch = 'fetch hata: ' + e; }
                try { out.invoke = await window.__TAURI_INTERNALS__.invoke('pending_open_name'); } catch (e) { out.invoke = 'hata ' + String((e && e.message) || e); }
                done(out);
              })();""")
            print(f'[{a.label}] IPC tanısı: {json.dumps(ipc, ensure_ascii=False)}', flush=True)
            assert info['tauri'], 'Tauri köprüsü yok'
            r.shot('acilis')

        def t_ready():
            # Karşılama ekranında R durumu çipi de görünür; yükleme ilerlemesi gelir
            r.ready(a.ready_timeout)
            r.shot('r-hazir')

        def t_sample():
            wd.click(wd.wait(lambda: wd.xp("//button[contains(.,'Örnek veriyle dene')]"), 'örnek veri düğmesi', 30))
            wd.wait(lambda: wd.css('.panel-data'), 'veri paneli', 30)
            wd.wait(lambda: wd.css('[role=grid]'), 'veri tablosu', 30)
            r.ready(a.ready_timeout)
            r.shot('ornek-veri')

        def t_ttest():
            before = r.n_outputs()
            r.menu('Analiz', 'Ortalamaları Karşılaştır', 'Bağımsız Örneklemler t Testi')
            wd.wait(lambda: wd.css('[role=dialog]'), 'diyalog', 15)
            r.assign('final_notu', 'Test Değişkenleri')
            r.assign('cinsiyet', 'Gruplama Değişkeni')
            r.shot('ttest-diyalog')
            r.dialog_ok()
            wd.wait(lambda: [1] if r.n_outputs() > before else [], 't testi çıktısı', 120)
            r.ready(a.ready_timeout)
            txt = wd.js("return Array.from(document.querySelectorAll('section.output-item')).map(e => e.innerText).join('\\n')")
            assert 't' in txt and ('Levene' in txt or 'Bağımsız' in txt or 'p' in txt), 'çıktı metni beklenen içerikte değil'
            r.shot('ttest-cikti')

        def t_chart():
            before = r.n_outputs()
            r.menu('Grafikler', 'Histogram')
            wd.wait(lambda: wd.css('[role=dialog]'), 'grafik diyaloğu', 15)
            r.assign('final_notu', 'Değişken')
            r.dialog_ok()
            wd.wait(lambda: [1] if r.n_outputs() > before else [], 'grafik çıktısı', 120)
            wd.wait(lambda: wd.css('section.output-item svg'), 'grafik SVG', 30)
            r.ready(a.ready_timeout)
            r.shot('grafik')

        def t_save_project():
            r.menu('Dosya', 'Kaydet (.rders)')
            f = r.wait_file('*.rders')
            d = json.loads(f.read_bytes().decode('utf-8'))  # .rders = JSON
            assert d.get('format') == 'rders', 'proje biçimi yanlış'
            wd.wait(lambda: wd.css('[data-testid=saved-chip]'), '"Kaydedildi" çipi', 15)
            shutil.copy(f, shots / f'{a.label}-kaydedilen.rders')
            r.shot('kaydedildi')

        def t_word():
            r.menu('Dosya', 'Çıktıyı dışa aktar', 'Word (.docx)')
            f = r.wait_file('*.docx', 2000)
            with zipfile.ZipFile(f) as z:
                assert 'word/document.xml' in z.namelist(), 'docx içinde document.xml yok'
                assert any(n.startswith('word/media/') for n in z.namelist()), 'docx içinde grafik (media) yok'

        def t_html_csv_sav():
            r.menu('Dosya', 'Çıktıyı dışa aktar', 'HTML (.html)')
            h = r.wait_file('*.html', 1000)
            assert '<table' in h.read_text(encoding='utf-8'), 'HTML çıktıda tablo yok'
            r.menu('Dosya', 'Veriyi dışa aktar', 'CSV (.csv)')
            c = r.wait_file('*.csv', 100)
            assert 'final_notu' in c.read_text(encoding='utf-8-sig'), 'CSV içeriği yanlış'
            r.menu('Dosya', 'Veriyi dışa aktar', 'SPSS (.sav)')
            r.wait_file('*.sav', 100)

        def t_lesson():
            r.menu('Dosya', 'Ders Paketleri')
            btn = wd.wait(lambda: wd.css('[role=dialog] [data-lesson-pack]'), 'ders paketi listesi', 30)
            title = wd.js("return arguments[0].querySelector('span').innerText", {'element-6066-11e4-a52e-4f735466cecf': btn})
            r.shot('ders-listesi')
            wd.click(btn)
            wd.wait(lambda: [1] if not wd.css('[role=dialog]') else [], 'diyaloğun kapanması', 30)
            wd.wait(lambda: wd.xp(f"//*[contains(normalize-space(.),{q(title)})]"), f'ders paketi başlığı "{title}"', 60)
            r.shot('ders-paketi')

        for name, fn in [('açılış', t_boot), ('R hazır', t_ready), ('örnek veri', t_sample), ('t testi', t_ttest), ('grafik', t_chart),
                         ('.rders kaydet', t_save_project), ('Word dışa aktar', t_word), ('HTML/CSV/SAV dışa aktar', t_html_csv_sav), ('ders paketi aç', t_lesson)]:
            r.step(name, fn)
        wd.stop()

        saved = next(save_dir.glob('*.rders'))
        arg_file = shots / 'argumanla-ac.rders'
        shutil.copy(saved, arg_file)

        # ---- A) Uygulama AÇIKKEN ikinci başlatma (açıkken .rders çift tıklama): tek örnek eklentisi dosyayı çalışan pencereye iletir ----
        def t_second_instance():
            p2 = subprocess.Popen([a.exe, str(arg_file)], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                code = p2.wait(timeout=20)
            except subprocess.TimeoutExpired:
                code = None
            print(f'[{a.label}]   ikinci örnek çıkış kodu: {code}', flush=True)
            if os.name == 'nt':
                tl = subprocess.run(['tasklist', '/FO', 'CSV', '/NH'], capture_output=True, text=True).stdout
                print(f'[{a.label}]   süreçler: {[l for l in tl.splitlines() if "ders" in l.lower()]}', flush=True)
            if code is None:
                p2.kill()
            end = time.time() + 40
            seen = False
            while time.time() < end and not seen:
                t = wd.js("return Array.from(document.querySelectorAll('.fixed')).map(e => e.innerText).join(' | ')") or ''
                seen = 'argumanla-ac.rders' in t and 'açıldı' in t
                time.sleep(0.25)
            if not seen:
                log = wd.js("return window.__rdersLaunch || null")
                raise AssertionError(f'ikinci örnekle gönderilen dosya açılmadı; günlük: {log}')
            wd.wait(lambda: wd.css('[role=grid]'), 'veri tablosu', 20)
            assert r.n_outputs() >= 2, f'.rders içindeki çıktılar yüklenmedi ({r.n_outputs()})'
            r.shot('ikinci-ornek-acildi')

        r.step('çalışan pencereye ikinci başlatma (.rders)', t_second_instance)
        wd.stop()
        time.sleep(2)
        kill_app_leftovers()

        # ---- B) Soğuk başlatma argümanı: uygulama dosyayla başlatılır, msedgedriver `debuggerAddress` ile bağlanır ----
        # (tauri-driver/msedgedriver `args` değerini uygulamaya iletmez; WebView2 uzaktan hata ayıklama portu kullanılır)
        env = dict(os.environ, WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS='--remote-debugging-port=9444',
                   WEBVIEW2_USER_DATA_FOLDER=str(Path(tempfile.mkdtemp(prefix='rders-udf-'))))
        app = subprocess.Popen([a.exe, str(arg_file)], env=env)
        nat = subprocess.Popen([a.driver_bin, '--port=4445'], stdout=sys.stdout, stderr=sys.stderr)
        wait_port(4445)
        wd = WD('http://127.0.0.1:4445')
        r.wd = wd
        end = time.time() + 60
        while True:  # uygulama portu açana kadar dene
            try:
                sess = wd._req('POST', '/session', {'capabilities': {'alwaysMatch': {'browserName': 'webview2', 'ms:edgeOptions': {'debuggerAddress': '127.0.0.1:9444'}}}}, timeout=90)
                wd.sid = sess['sessionId']
                break
            except RuntimeError as e:
                if time.time() > end:
                    raise
                print(f'[{a.label}]   bağlanma yeniden deneniyor: {str(e)[:120]}', flush=True)
                time.sleep(3)

        def t_open_arg():
            try:
                wd.wait(lambda: wd.css('[role=grid]'), 'komut satırı dosyası açıldı (veri tablosu)', 60)
            except TimeoutError:
                print(f'[{a.label}]   TANI günlük: {wd.js("return window.__rdersLaunch || null")}', flush=True)
                raise
            r.ready(a.ready_timeout)
            r.shot('argumanla-acildi')
            assert r.n_outputs() >= 2, f'.rders içindeki çıktılar yüklenmedi ({r.n_outputs()})'

        r.step('.rders soğuk başlatma argümanı', t_open_arg)
        ok = True
    finally:
        wd.stop()
        drv.terminate()
        if app:
            app.terminate()
        if nat:
            nat.terminate()
        kill_app_leftovers(drivers=True)
        (shots / f'{a.label}-sonuc.json').write_text(json.dumps({'ok': ok}), encoding='utf-8')
    print(f'[{a.label}] TÜM ADIMLAR GEÇTİ' if ok else f'[{a.label}] BAŞARISIZ')
    sys.exit(0 if ok else 1)


if __name__ == '__main__':
    main()
