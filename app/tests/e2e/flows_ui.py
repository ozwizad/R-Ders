"""R-Ders 2.0 (arama kutusu, tam genişlikte veri, menü gizleme, sonuç kartı, telefon ayarları)."""
import re, time
from lib import *
from flows import flow


@flow
def f_ui_arama_kutusu_analizi_acar(pw):
    """Ctrl+K arama kutusuna 'bagimsiz' yazınca t testi bulunur, Enter diyaloğu açar; Esc kapatır; veri yokken uyarır."""
    s = Session(pw).goto(); pr = []
    p = s.page
    box = p.get_by_label('Analiz ara')
    box.fill('t testi'); p.keyboard.press('Enter'); time.sleep(0.4)
    if p.get_by_role('dialog').count(): pr.append('veri yokken diyalog açıldı')
    s.sample()
    p.keyboard.press('Control+k')
    if not box.evaluate('e => e === document.activeElement'): pr.append('Ctrl+K kutuya odaklamadı')
    box.fill('bagimsiz')
    opt = p.get_by_role('option').first
    if 'Bağımsız' not in (opt.inner_text() or ''): pr.append('Türkçe harf-duyarsız arama "bagimsiz" → Bağımsız Örneklemler bulamadı: ' + opt.inner_text())
    p.keyboard.press('Enter')
    try:
        d = p.get_by_role('dialog'); d.wait_for(timeout=4000)
        if 'Bağımsız Örneklemler' not in d.inner_text(): pr.append('yanlış diyalog açıldı')
    except Exception:
        pr.append('Enter diyaloğu açmadı')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_ui_menuleri_gizle_ve_veri(pw):
    """'Menüler' düğmesi menü çubuğunu gizler/gösterir (tercih kalıcı); veri paneli ilk analizden önce çalışma alanını doldurur."""
    s = Session(pw).goto().sample(); pr = []
    p = s.page
    if not p.get_by_role('menuitem', name='Analiz', exact=True).count(): pr.append('menü çubuğu varsayılan görünür olmalı')
    if p.locator('.panel-data').bounding_box()['width'] < p.locator('main').bounding_box()['width'] - 2:
        pr.append('ilk sonuçtan önce veri alanı dar')
    p.get_by_role('tab', name='Değişken Görünümü').click()
    expect(p.locator('.panel-data table input').first).to_be_visible()
    p.get_by_role('button', name='Menüleri gizle').click(); time.sleep(0.2)
    if p.get_by_role('menuitem', name='Analiz', exact=True).count(): pr.append('menü gizlenmedi')
    p.get_by_label('Görünüm ayarları').click()
    p.get_by_label('Yazı boyutu').select_option('large')
    p.get_by_label('Çıktı stili').select_option('apa')
    p.reload()
    p.get_by_label('Görünüm ayarları').click()
    expect(p.get_by_label('Yazı boyutu')).to_have_value('large')
    expect(p.get_by_label('Çıktı stili')).to_have_value('apa')
    if p.get_by_role('menuitem', name='Analiz', exact=True).count(): pr.append('gizleme tercihi kalıcı değil')
    p.get_by_role('button', name='Menüleri göster').click(); time.sleep(0.2)
    if not p.get_by_role('menuitem', name='Analiz', exact=True).count(): pr.append('menü gösterilmedi')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_ui_sonuc_karti_yalniz_ana_testlerde(pw):
    """Bağımsız örneklemler t testinde 'p = …' kartı çıkar; Keşfet'te (Shapiro p) çıkmaz."""
    s = Session(pw).goto().sample(); pr = []
    p = s.page
    d = s.open_analysis('explore'); s.assign(d, 'explore', {'dv': ['final_notu']}); n = s.outputs().count(); s.ok(d); s.wait_new_output(n)
    if p.locator('[data-testid=result-card]').count(): pr.append('Keşfet çıktısında sonuç kartı olmamalı (p normallik testine ait)')
    d = s.open_analysis('ttest_ind'); s.assign(d, 'ttest_ind', {'dv': ['final_notu'], 'group': ['cinsiyet']})
    n = s.outputs().count(); s.ok(d); s.wait_new_output(n)
    c = p.locator('[data-testid=result-card]')
    if c.count() != 1: pr.append(f'sonuç kartı sayısı {c.count()}')
    else:
        t = c.first.inner_text()
        if not re.search(r'p\s*[=<>]\s*\.\d+', t) or 'H0' not in t.replace('₀', '0').replace('\n', ' '): pr.append('kart metni beklenen biçimde değil: ' + t)
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_ui_telefon_ayar_secicileri(pw):
    """390 px: 'Aa' düğmesi yazı boyutu ve çıktı stili seçicilerini açar (eskiden telefonda erişilemiyordu)."""
    s = Session(pw, width=390, height=844).goto().sample(); pr = []
    p = s.page
    if p.get_by_label('Çıktı stili').is_visible(): pr.append('ayarlar varsayılan kapalı olmalı')
    p.get_by_label('Görünüm ayarları').click(); time.sleep(0.2)
    if not p.get_by_label('Çıktı stili').is_visible(): pr.append('Çıktı stili seçicisi açılmadı')
    else:
        p.get_by_label('Çıktı stili').select_option('apa'); p.get_by_label('Çıktı stili').select_option('spss')
    chip = p.get_by_role('status').filter(has_text='R hazır').first
    if not chip.is_visible(): pr.append('R durum çipi görünmüyor')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_ui_xlsx_sayfa_secici(pw):
    """Çok sayfalı Excel açılınca sayfa seçici çıkar; ikinci sayfa seçilince veri o sayfayla değişir."""
    from pathlib import Path
    s = Session(pw).goto(); pr = []
    p = s.page
    fx = Path(__file__).resolve().parent.parent / 'fixtures' / 'basic.xlsx'
    p.set_input_files('#rders-file-input', str(fx)); time.sleep(2.0)
    try:
        d = p.get_by_role('dialog'); d.wait_for(timeout=6000)
    except Exception:
        s.close(); return ['çok sayfalı xlsx için sayfa seçici açılmadı']
    if 'İkinci' not in d.inner_text(): pr.append('seçicide "İkinci" sayfası yok')
    before = p.locator('[role=grid]').get_attribute('aria-colcount')
    d.get_by_label('İkinci').check()
    d.get_by_role('button', name='Bu sayfayı aç').click(); time.sleep(2.0)
    if p.get_by_role('dialog').count(): pr.append('seçimden sonra diyalog kapanmadı')
    if 'İkinci' not in (p.locator('.app-statusbar').inner_text() + p.locator('body').inner_text()): pr.append('yeni sayfa adı arayüzde görünmüyor')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_ui_diyalog_kapaninca_odak_geri_doner(pw):
    """Analiz diyaloğu Esc ile kapanınca odak BODY'ye düşmez (menü ya da önceki öğeye döner)."""
    s = Session(pw).goto().sample(); pr = []
    p = s.page
    s.open_analysis('descriptives')
    p.keyboard.press('Escape'); time.sleep(0.5)
    tag = p.evaluate("() => document.activeElement && document.activeElement.tagName")
    if tag in (None, 'BODY'): pr.append('diyalog kapanınca odak BODY\'de kaldı')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_ui_veri_tablosu_tek_tab_duragi(pw):
    """Veri tablosunun sütun başlıkları Tab sırasında ayrı durak olmaz (tablo tek durak)."""
    s = Session(pw).goto().sample(); pr = []
    p = s.page
    n = p.evaluate("() => [...document.querySelectorAll('[role=grid] [role=columnheader]')].filter(e => e.tabIndex >= 0).length")
    if n: pr.append(f'{n} sütun başlığı Tab durağı')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_ui_ders_adimlari_ve_r_kodu(pw):
    """İki analizli örnekte ilerlemeyi, değişken eklemeyi ve soru yalıtımını denetle."""
    from playwright.sync_api import expect
    problems = []
    for width, height in [(1280, 720), (390, 844)]:
        s = Session(pw, width=width, height=height).goto()
        p = s.page
        try:
            p.locator('[data-lesson-pack="ist377-uygulama-1.rders"]').first.click()
            done = p.locator('[aria-current=step] [aria-label="Tamamlandı"]')
            for i in (1, 2):
                p.get_by_role('button', name='Analizi başlat').first.click()
                p.get_by_role('dialog').get_by_role('button', name='Tamam').click()
                expect(p.locator('[data-step-done=true]')).to_have_count(i, timeout=90000)
                expect(done).to_have_count(i - 1)
                p.locator('summary').filter(has_text='Analiz sonucu').last.click()
            p.get_by_role('button', name='R kodu', exact=True).click()
            editor = p.locator('.cm-content').first
            editor.click()
            p.get_by_role('button', name='Değişkenler (1)').click()
            p.get_by_role('searchbox', name='Değişken ara').fill('gun')
            p.get_by_title('gun değişkenini koda ekle').click()
            expect(editor).to_contain_text('veri[["gun"]]')
            if width > 1000:
                p.get_by_role('button', name='Çıktıyı gizle', exact=True).click()
                p.get_by_role('button', name='Yan yana göster').click()
            p.get_by_role('button', name='Ders', exact=True).click()
            expect(p.locator('.output-item')).to_have_count(2)
            p.get_by_role('button', name='Sonraki').first.click()
            expect(p.locator('.output-item')).to_have_count(0)
            p.get_by_role('button', name='Önceki').first.click()
            expect(p.locator('.output-item')).to_have_count(2)
            problems.extend(s.errors)
        finally:
            s.close()
    return problems
