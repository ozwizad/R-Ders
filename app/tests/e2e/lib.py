"""R-Ders e2e yardımcıları (Playwright + Chromium, gerçek WebR)."""
import json, os, re, socket, subprocess, sys, tempfile, time, atexit
from pathlib import Path
from playwright.sync_api import sync_playwright, expect

APP = Path(__file__).resolve().parents[2]
KATALOG = json.loads((APP.parent / 'shared' / 'katalog.json').read_text(encoding='utf-8'))
URL = os.environ.get('RDERS_URL', 'http://localhost:4173')
SHOTS = Path(os.environ.get('RDERS_SHOTS', Path(tempfile.gettempdir()) / 'rders-e2e'))
SHOTS.mkdir(parents=True, exist_ok=True)

_server = None


def ensure_server():
    """URL erişilebilir değilse `vite preview` başlatır (COOP/COEP + CSP başlıklarıyla; dist/ hazır olmalı)."""
    global _server
    host, port = URL.split('//')[1].split(':')[0], int(URL.rsplit(':', 1)[1])
    def up():
        try:
            socket.create_connection((host, port), 0.5).close(); return True
        except OSError:
            return False
    if up():
        return
    if not (APP / 'dist' / 'index.html').exists():
        subprocess.run(['npm.cmd' if os.name == 'nt' else 'npm', 'run', 'build'], cwd=APP, check=True)
    _server = subprocess.Popen(['node', str(APP / 'node_modules/vite/bin/vite.js'), 'preview',
                                '--port', str(port), '--strictPort', '--bypass-lock'],
                               cwd=APP, stdout=subprocess.DEVNULL)
    atexit.register(lambda: _server.terminate())
    for _ in range(60):
        if _server.poll() is not None:
            raise RuntimeError(f'vite preview hemen kapandı (çıkış kodu {_server.returncode})')
        if up():
            return
        time.sleep(0.5)
    raise RuntimeError('vite preview başlamadı')


class Session:
    def __init__(self, pw, width=1366, height=768, dark=False, accept_downloads=True):
        self.browser = pw.chromium.launch(channel=os.environ.get('RDERS_CHANNEL'))
        self.ctx = self.browser.new_context(viewport={'width': width, 'height': height}, accept_downloads=accept_downloads,
                                            color_scheme='dark' if dark else 'light', locale='tr-TR')
        self.page = self.ctx.new_page()
        self.errors = []  # konsol hataları + sayfa hataları
        self.page.on('console', lambda m: self.errors.append(f'console.{m.type}: {m.text}') if m.type in ('error',) else None)
        self.page.on('pageerror', lambda e: self.errors.append(f'pageerror: {e}'))
        self.page.on('dialog', lambda d: d.accept())

    def goto(self):
        self.page.goto(URL + '/')
        return self

    def sample(self, wait=True):
        p = self.page
        p.get_by_role('button', name=re.compile('Örnek veriyle dene')).click()
        p.wait_for_selector('.panel-data')
        if wait:
            self.wait_ready()
        return self

    def wait_ready(self, timeout=180000):
        self.page.get_by_role('status').filter(has_text='R hazır').first.wait_for(timeout=timeout)

    def close(self):
        self.browser.close()

    def shot(self, name):
        try:
            self.page.screenshot(path=str(SHOTS / name), timeout=15000)
        except Exception as e:  # noqa
            print('  (ekran görüntüsü alınamadı:', str(e).splitlines()[0], ')')

    # ---- menü ----
    def menu(self, top, *path):
        p = self.page
        p.get_by_role('menuitem', name=top, exact=True).first.click()
        for i, label in enumerate(path):
            it = p.get_by_role('menuitem', name=label).first  # alt dize: kısayol yazısı (Ctrl+S) adın parçası
            if i < len(path) - 1:
                it.hover(); it.click()
            else:
                it.click()

    def open_analysis(self, aid):
        title = KATALOG['analyses'][aid]['title']
        for m in KATALOG['menus']:
            if aid in m['items']:
                if m['id'] == 'grafik':
                    self.menu('Grafikler', title + '…')
                else:
                    self.menu('Analiz', m['label'], title + '…')
                break
        self.page.get_by_role('dialog').wait_for()
        return self.page.get_by_role('dialog')

    # ---- diyalog ----
    def assign(self, dlg, aid, slots):
        a = KATALOG['analyses'][aid]
        by_id = {s['id']: s for s in a['slots']}
        for sid, names in slots.items():
            lab = by_id[sid]['label']
            for n in names:
                dlg.locator(f'[data-var="{n}"]').first.click()
                dlg.get_by_role('button', name=f'"{lab}" kutusuna taşı').click()

    def expand_all(self, dlg):
        for _ in range(12):
            t = dlg.locator('button[aria-expanded="false"]')
            if t.count() == 0:
                break
            t.first.click()

    def set_options(self, dlg, aid, enum=None, skip=(), exclude=None, text=None):
        exclude = exclude or {}
        enum = enum or {}
        self.expand_all(dlg)
        for o in KATALOG['analyses'][aid]['options']:
            if o['id'] in skip:
                continue
            t = o['type']
            if t == 'bool':
                dlg.get_by_role('checkbox', name=o['label'], exact=True).set_checked(True)
            elif t == 'text' and text and o['id'] in text:
                dlg.get_by_label(o['label'], exact=True).fill(text[o['id']])
            elif t == 'multi':
                for v, l in o['choices']:
                    if v not in exclude.get(o['id'], ()):
                        dlg.get_by_role('checkbox', name=l, exact=True).set_checked(True)
            elif t == 'enum' and o['id'] in enum:
                v = enum[o['id']]; lbl = dict((a, b) for a, b in o['choices'])[v]
                if len(o['choices']) <= 4:
                    dlg.get_by_role('radio', name=lbl, exact=True).check()
                else:
                    dlg.get_by_label(o['label'], exact=True).select_option(label=lbl)

    def ok(self, dlg):
        dlg.get_by_role('button', name='Tamam', exact=True).click()

    # ---- çıktı ----
    def outputs(self):
        return self.page.locator('section.output-item')

    def wait_new_output(self, before, timeout=180000):
        self.page.wait_for_function('n => document.querySelectorAll("section.output-item").length > n', arg=before, timeout=timeout)
        self.page.get_by_role('status').filter(has_text=re.compile('R hazır')).first.wait_for(timeout=timeout)

    def project_json(self):
        with self.page.expect_download() as d:
            self.page.keyboard.press('Control+s')
        path = d.value.path()
        return json.loads(Path(path).read_text(encoding='utf-8'))
