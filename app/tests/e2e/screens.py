#!/usr/bin/env python3
"""docs/ekran/ için 1366x768 ekran görüntüleri (gerçek WebR). Kullanım: python3 tests/e2e/screens.py [hedef_klasör]"""
import sys, time, re, shutil
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import lib
from lib import *
import flows

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else APP.parent / 'docs' / 'ekran'
OUT.mkdir(parents=True, exist_ok=True)
for f in OUT.glob('*.png'):
    f.unlink()
lib.SHOTS = OUT
import lib as L
ensure_server()


def shot(s, name, settle=0.5):
    time.sleep(settle)
    s.page.screenshot(path=str(OUT / name))


def run(s, aid, slots, opts=True, enum=None):
    dlg = s.open_analysis(aid); s.assign(dlg, aid, slots)
    if opts:
        s.set_options(dlg, aid, enum=enum)
    n = s.outputs().count(); s.ok(dlg); s.wait_new_output(n); time.sleep(0.6)


with sync_playwright() as pw:
    s = Session(pw).goto(); p = s.page
    time.sleep(0.5); shot(s, '01-hosgeldin.png')
    p.get_by_role('button', name=re.compile('Örnek veriyle dene')).click(); p.wait_for_selector('[role=grid]'); s.wait_ready(); shot(s, '02-ornek-veri.png')
    p.get_by_role('tab', name='Değişken Görünümü').click(); shot(s, '03-degisken-gorunumu.png')
    p.get_by_role('tab', name='Veri Görünümü').click()
    p.get_by_role('menuitem', name='Analiz', exact=True).click(); p.get_by_role('menuitem', name='Ortalamaları Karşılaştır').hover(); shot(s, '04-analiz-menusu.png', 0.8)
    p.keyboard.press('Escape'); p.keyboard.press('Escape')
    dlg = s.open_analysis('ttest_ind'); s.assign(dlg, 'ttest_ind', {'dv': ['final_notu'], 'group': ['cinsiyet']}); shot(s, '05-ttest-diyalogu.png')
    s.ok(dlg); s.wait_new_output(0); time.sleep(0.8); shot(s, '06-ttest-cikti.png')
    p.get_by_text('APA', exact=True).first.scroll_into_view_if_needed(); shot(s, '07-ttest-apa-yorum.png')
    p.get_by_role('button', name='Temizle').click()
    run(s, 'anova_oneway', {'dv': ['final_notu'], 'factor': ['bolum']}, opts=False); p.locator('table.apa-table').first.scroll_into_view_if_needed(); shot(s, '08-anova-cikti.png')
    p.get_by_role('button', name='Temizle').click()
    run(s, 'graph_scatter', {'x': ['ders_calisma_saati'], 'y': ['final_notu'], 'group': ['cinsiyet']}, opts=True); shot(s, '09-grafik-sacilim.png')
    p.get_by_role('button', name='Temizle').click()
    run(s, 'linreg', {'dv': ['final_notu'], 'ivs': ['ders_calisma_saati', 'devamsizlik', 'onceki_not', 'cinsiyet']}, opts=False); shot(s, '10-regresyon-cikti.png')
    p.get_by_role('button', name='R kodu', exact=True).click(); shot(s, '11-kod-paneli.png')
    p.get_by_role('button', name='Analiz', exact=True).click()
    p.get_by_role('button', name='Temizle').click()
    dlg = s.open_analysis('ttest_one'); s.assign(dlg, 'ttest_one', {'vars': ['cinsiyet']}); s.ok(dlg); s.wait_new_output(0); time.sleep(0.6); shot(s, '12-hata-karti.png')
    p.get_by_role('button', name='Temizle').click()
    s.menu('Yardım', 'Hangi testi seçmeliyim?'); shot(s, '13-sihirbaz.png')
    p.keyboard.press('Escape')
    s.menu('Dönüştür', 'Değişken hesapla…'); d = p.get_by_role('dialog'); d.get_by_label('Hedef değişken').fill('fark'); d.get_by_label('Sayısal ifade').fill('son_test - on_test'); time.sleep(0.5); shot(s, '14-degisken-hesapla.png')
    p.keyboard.press('Escape')
    # koyu tema + büyük yazı
    run(s, 'correlation', {'vars': ['ders_calisma_saati', 'devamsizlik', 'onceki_not', 'final_notu']}, opts=False)
    p.get_by_role('button', name='Koyu temaya geç').click(); time.sleep(0.5); shot(s, '15-koyu-tema-cikti.png')
    p.get_by_label('Görünüm ayarları').click()
    p.get_by_label('Yazı boyutu').select_option('large'); shot(s, '16-koyu-buyuk-yazi.png')
    p.get_by_label('Yazı boyutu').select_option('medium'); p.get_by_role('button', name='Açık temaya geç').click()
    s.errors and print('KONSOL HATALARI', s.errors)
    s.close()
print('tamam ->', OUT)
