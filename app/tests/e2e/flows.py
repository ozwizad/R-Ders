"""Analiz dışındaki akışlar. Her akış sorun listesi (boş = geçti) döner."""
import json, re, time, zipfile
from pathlib import Path
from lib import *
import make_fixtures

FLOWS = []


def flow(fn):
    FLOWS.append((fn.__name__.replace('f_', ''), fn))
    return fn


def grid_info(s):
    s.page.wait_for_selector('[role=grid]', timeout=15000)
    return s.page.evaluate("""() => { const g = document.querySelector('[role=grid]'); return g ? {cols: g.getAttribute('aria-colcount') - 1, rows: g.getAttribute('aria-rowcount') - 1} : null }""")


def load_file(s, path):
    s.page.set_input_files('#rders-file-input', str(path))
    s.page.wait_for_selector('.panel-data')


def toast_text(s):
    return s.page.locator('.fixed').all_inner_texts()


@flow
def f_import_sav(pw):
    sav, xlsx, csv = make_fixtures.make(SHOTS / 'fixtures')
    s = Session(pw).goto(); pr = []
    load_file(s, sav); s.page.get_by_text('anket.sav').first.wait_for()
    g = grid_info(s)
    if g != {'cols': 4, 'rows': 10}:
        pr.append(f'sav boyut {g}')
    s.page.get_by_label('Değer etiketlerini göster').check()
    time.sleep(0.3)
    txt = s.page.locator('[role=grid]').inner_text()
    for w in ['Kadın', 'Erkek', 'Çok fazla', 'Ayşe']:
        if w not in txt:
            pr.append(f'etiket/metin yok: {w}')
    s.page.get_by_role('tab', name='Değişken Görünümü').click()
    s.page.wait_for_selector('.panel-data table input', timeout=15000)
    vt = s.page.evaluate("() => Array.from(document.querySelectorAll('.panel-data input')).map(i => i.value).join('|')")
    if 'Cinsiyet' not in vt or 'Memnuniyet düzeyi' not in vt:
        pr.append('değişken etiketleri Değişken Görünümü’nde yok')
    s.shot('flow-sav.png'); s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_import_xlsx(pw):
    sav, xlsx, csv = make_fixtures.make(SHOTS / 'fixtures')
    s = Session(pw).goto(); pr = []
    load_file(s, xlsx); s.page.get_by_text('liste.xlsx').first.wait_for()
    g = grid_info(s)
    if g != {'cols': 4, 'rows': 5}:
        pr.append(f'xlsx boyut {g}')
    if 'Ayşe' not in s.page.locator('[role=grid]').inner_text():
        pr.append('xlsx metin yok')
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_import_csv_semicolon_decimal_comma(pw):
    sav, xlsx, csv = make_fixtures.make(SHOTS / 'fixtures')
    s = Session(pw).goto(); pr = []
    load_file(s, csv); s.page.get_by_text('virgul.csv').first.wait_for()
    g = grid_info(s)
    if g != {'cols': 3, 'rows': 3}:
        pr.append(f'csv boyut {g}')
    txt = s.page.locator('[role=grid]').inner_text()
    if '85.5' not in txt and '85,5' not in txt:
        pr.append('ondalık virgül sayı olarak okunmadı: ' + txt[:200])
    if 'Ç;ağrı' not in txt:
        pr.append('tırnaklı ; yok')
    # sayı mı? analiz menüsünde Ölçek ikonlu mu: Değişken Görünümü
    s.page.get_by_role('tab', name='Değişken Görünümü').click()
    meas = s.page.locator('select[aria-label^="Ölçü: not"]').input_value()
    if meas != 'scale':
        pr.append(f'not ölçeği {meas}')
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


def compute(s, name, expr):
    s.menu('Dönüştür', 'Değişken hesapla…')
    d = s.page.get_by_role('dialog')
    d.get_by_label('Hedef değişken').fill(name)
    d.get_by_label('Sayısal ifade').fill(expr)
    d.get_by_text('İfade geçerli.').wait_for()
    d.get_by_role('button', name='Tamam').click()
    d.wait_for(state='detached')


@flow
def f_transforms_compute_recode_filter_sort_undo(pw):
    s = Session(pw).goto().sample(); pr = []
    p = s.page
    base = grid_info(s)['cols']
    compute(s, 'fark', 'final_notu - onceki_not')
    if grid_info(s)['cols'] != base + 1:
        pr.append('Değişken hesapla sütun eklemedi')
    # hatalı ifade -> Türkçe hata
    s.menu('Dönüştür', 'Değişken hesapla…')
    d = p.get_by_role('dialog'); d.get_by_label('Hedef değişken').fill('x1'); d.get_by_label('Sayısal ifade').fill('final_notu +* 2')
    time.sleep(0.3)
    msg = d.locator('[role=status]').inner_text()
    if not msg.strip() or re.search(r'SyntaxError|undefined|Unexpected', msg):
        pr.append(f'hatalı ifade mesajı: {msg!r}')
    d.get_by_label('Sayısal ifade').fill('kayip_degisken + 1'); time.sleep(0.3)
    msg2 = d.locator('[role=status]').inner_text()
    if not msg2.strip():
        pr.append('bilinmeyen değişken için mesaj yok')
    p.keyboard.press('Escape')
    # Yeniden kodla (farklı değişkene): devamsizlik 0-3 -> 1, 4-99 -> 2
    s.menu('Dönüştür', 'Yeniden kodla', 'Farklı değişkenlere…')
    d = p.get_by_role('dialog')
    d.locator('select').first.select_option('devamsizlik')
    d.get_by_label('Yeni değişken adı').fill('dev_grup')
    d.get_by_label('Kural türü').first.select_option('range')
    d.get_by_label('En küçük').first.fill('0'); d.get_by_label('En büyük').first.fill('3'); d.get_by_label('Yeni değer', exact=True).first.fill('1')
    d.get_by_role('button', name='+ Kural ekle').click()
    d.get_by_label('Kural türü').nth(1).select_option('else')
    d.get_by_label('Yeni değer', exact=True).nth(1).fill('2')
    d.get_by_role('button', name='Tamam').click(); d.wait_for(state='detached')
    if grid_info(s)['cols'] != base + 2:
        pr.append('Yeniden kodla sütun eklemedi')
    # Filtre
    s.menu('Veri', 'Gözlem seç / Filtre…')
    d = p.get_by_role('dialog'); d.get_by_label('Koşul').fill('final_notu >= 60'); d.get_by_text('Koşul geçerli.').wait_for()
    d.get_by_role('button', name='Tamam').click(); d.wait_for(state='detached')
    kept = grid_info(s)['rows']
    if not (0 < kept < 100):
        pr.append(f'filtre sonrası {kept} gözlem')
    # filtre analize yansır
    dlg = s.open_analysis('descriptives'); s.assign(dlg, 'descriptives', {'vars': ['final_notu']}); s.ok(dlg)
    s.wait_new_output(0)
    nmatch = re.search(r'final_notu\s+(\d+)', s.outputs().last.inner_text())
    if not nmatch or int(nmatch.group(1)) != kept:
        pr.append(f'filtreli betimsel N={nmatch and nmatch.group(1)} beklenen {kept}')
    # Sırala (azalan final_notu) + ilk satır en büyük
    s.menu('Veri', 'Gözlemleri sırala…')
    d = p.get_by_role('dialog'); d.get_by_label('1. sıralama değişkeni').select_option('final_notu'); d.get_by_label('Sıralama yönü').select_option('desc')
    d.get_by_role('button', name='Tamam').click(); d.wait_for(state='detached')
    top = float(p.locator('[role=gridcell][data-r="0"][data-c="3"]').inner_text())
    mx = max(float(x) for x in p.locator('[role=gridcell][data-c="3"]').all_inner_texts())
    if top < mx:
        pr.append(f'azalan sıralamada ilk hücre {top} < {mx}')
    # Geri al: sıralama, sonra filtre -> 100 gözlem
    for _ in range(2):
        p.get_by_role('menuitem', name='Düzenle').click(); p.get_by_role('menuitem', name='Geri al').click()
    if grid_info(s)['rows'] != 100:
        pr.append(f'geri al sonrası gözlem {grid_info(s)["rows"]}')
    if p.locator('[role=gridcell][data-r="0"][data-c="0"]').inner_text() != '4.2':
        pr.append('geri al sonrası sıra bozuk')
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_saved_columns_appended(pw):
    s = Session(pw).goto().sample(); pr = []
    base = grid_info(s)['cols']
    dlg = s.open_analysis('linreg'); s.assign(dlg, 'linreg', {'dv': ['final_notu'], 'ivs': ['ders_calisma_saati', 'onceki_not']})
    s.expand_all(dlg)
    for l in ['Tahmin edilen değerler', 'Artıklar', 'Standartlaştırılmış artıklar', 'Cook uzaklığı']:
        dlg.get_by_label(l, exact=True).check()
    n = s.outputs().count(); s.ok(dlg); s.wait_new_output(n)
    g = grid_info(s)
    if g['cols'] != base + 4:
        pr.append(f'linreg kayıt: sütun {g["cols"]} beklenen {base + 4}')
    names = s.page.locator('[role=columnheader]').all_inner_texts()
    s.page.get_by_role('tab', name='Değişken Görünümü').click()
    s.page.wait_for_selector('.panel-data table input', timeout=15000)
    vt = s.page.evaluate("() => Array.from(document.querySelectorAll('.panel-data input')).map(i => i.value).join('|')")
    if not re.search(r'PRE_1|RES_1|ZRE_1|COO_1', vt):
        pr.append('kaydedilen değişken adları görünmüyor: ' + vt[-300:])
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_friendly_errors(pw):
    s = Session(pw).goto().sample(); pr = []
    # 3 düzeyli grupla t testi
    dlg = s.open_analysis('ttest_one'); s.assign(dlg, 'ttest_one', {'vars': ['cinsiyet']}); s.ok(dlg); s.wait_new_output(0)
    t = s.outputs().last.inner_text()
    if 'Bu analiz çalıştırılamadı' not in t:
        pr.append('hata kartı yok (metin değişkenle t testi)')
    if re.search(r'Error in|object .* not found|argument|subscript|NULL|is not|undefined', t):
        pr.append('İngilizce/teknik ifade görünür: ' + t[:300])
    # Cochran, ikili olmayan değişkenler
    dlg = s.open_analysis('np_k_related'); s.assign(dlg, 'np_k_related', {'vars': ['on_test', 'son_test', 'takip']})
    s.expand_all(dlg); dlg.get_by_label('Cochran Q (iki düzeyli)').check(); s.ok(dlg); s.wait_new_output(1)
    t2 = s.outputs().last.inner_text()
    if 'Bu analiz çalıştırılamadı' not in t2:
        pr.append('Cochran hata kartı yok')
    s.shot('flow-hata-karti.png')
    # Tamam devre dışı: eksik atama
    s.open_analysis('anova_rm')
    if not s.page.get_by_role('button', name='Tamam', exact=True).is_disabled():
        pr.append('eksik atamada Tamam açık')
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_dialog_drag_dblclick_arrow_keyboard(pw):
    s = Session(pw).goto().sample(); pr = []
    dlg = s.open_analysis('ttest_ind')
    p = s.page
    # 1) sürükle-bırak
    src = dlg.locator('[data-var="final_notu"]'); tgt = dlg.get_by_role('listbox', name=KATALOG['analyses']['ttest_ind']['slots'][0]['label'])
    src.drag_to(tgt)
    if not tgt.locator('[data-var="final_notu"]').count():
        pr.append('sürükle-bırak çalışmadı')
    # 2) çift tıklama -> sıradaki boş kutu (Gruplama)
    dlg.locator('[data-var="cinsiyet"]').dblclick()
    if not dlg.get_by_role('listbox', name=KATALOG['analyses']['ttest_ind']['slots'][1]['label']).locator('[data-var="cinsiyet"]').count() and not dlg.locator('[role=listbox]:not([aria-label]) [data-var="cinsiyet"]').count():
        pr.append('çift tıklama ile atama çalışmadı')
    # 3) ok düğmesiyle geri al
    dlg.locator('[role=listbox] [data-var="final_notu"]').first.click()
    dlg.get_by_role('button', name=re.compile('kutusundan çıkar')).first.click()
    if tgt.locator('[data-var]').count():
        pr.append('ok ile çıkarma çalışmadı')
    # 4) klavye: ok tuşu + Enter
    dlg.locator('[data-var="onceki_not"]').focus(); p.keyboard.press('Enter')
    if not tgt.locator('[data-var="onceki_not"]').count():
        pr.append('klavye Enter ataması çalışmadı')
    # canlı kod önizlemesi güncel
    code = dlg.get_by_label('R kodu önizlemesi').inner_text()
    if 'onceki_not' not in code:
        pr.append('kod önizlemesi değişkeni içermiyor')
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_editor_run_and_cancel_infinite_loop(pw):
    s = Session(pw).goto().sample(); pr = []
    p = s.page
    p.get_by_role('button', name=re.compile('Kodu göster')).click()
    ed = p.locator('.cm-content'); ed.wait_for()
    ed.click(); p.keyboard.press('Control+a'); p.keyboard.type('x <- mean(veri$final_notu, na.rm = TRUE)\nprint(round(x, 2))')
    p.get_by_role('button', name='Çalıştır').click()
    p.get_by_text(re.compile(r'\[1\] 59\.82')).first.wait_for(timeout=60000)
    # sonsuz döngü
    ed.click(); p.keyboard.press('Control+a'); p.keyboard.type('while (TRUE) {}')
    p.get_by_role('button', name='Çalıştır').click()
    time.sleep(2)
    if p.locator('.panel-code').get_by_role('button', name='İptal').is_disabled():
        pr.append('döngü sırasında İptal etkin değil')
    t0 = time.time()
    p.locator('.panel-code').get_by_role('button', name='İptal').click()
    p.get_by_role('status').filter(has_text='R hazır').first.wait_for(timeout=120000)
    pr_t = time.time() - t0
    # motor kurtarıldı mı?
    ed.click(); p.keyboard.press('Control+a'); p.keyboard.type('print(nrow(veri))')
    p.get_by_role('button', name='Çalıştır').click()
    try:
        p.get_by_text(re.compile(r'\[1\] 100')).first.wait_for(timeout=90000)
    except Exception:
        pr.append('iptal sonrası motor yanıt vermiyor / veri yeniden yüklenmedi')
    # analiz de çalışıyor mu
    dlg = s.open_analysis('descriptives'); s.assign(dlg, 'descriptives', {'vars': ['final_notu']}); n = s.outputs().count(); s.ok(dlg); s.wait_new_output(n)
    if pr_t > 60:
        pr.append(f'iptal kurtarma {pr_t:.0f} sn')
    print(f'    (iptal -> hazır {pr_t:.1f} sn)')
    s.shot('flow-kod-paneli.png')
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_project_save_reload(pw):
    s = Session(pw).goto().sample(); pr = []
    for aid, sl in [('ttest_ind', {'dv': ['final_notu'], 'group': ['cinsiyet']}), ('graph_pie', {'var': ['bolum']})]:
        dlg = s.open_analysis(aid); s.assign(dlg, aid, sl); n = s.outputs().count(); s.ok(dlg); s.wait_new_output(n)
    compute(s, 'fark', 'final_notu - onceki_not')
    with s.page.expect_download() as d:
        s.menu('Dosya', 'Kaydet (.rders)')
    path = SHOTS / 'proje-test.rders'; d.value.save_as(path)
    s.close()
    s2 = Session(pw).goto()
    load_file(s2, path)
    s2.outputs().first.wait_for()
    g = grid_info(s2)
    if g != {'cols': 17, 'rows': 100}:
        pr.append(f'yüklenen veri {g}')
    if s2.outputs().count() != 2:
        pr.append(f'yüklenen çıktı sayısı {s2.outputs().count()}')
    if s2.page.locator('figure svg circle, figure svg path').count() < 3:
        pr.append('yüklenen grafik çizilmedi')
    if not s2.page.locator('table.apa-table').count():
        pr.append('tablo yok')
    # yüklendikten sonra yeniden analiz: veri motorla eşleşiyor
    s2.wait_ready()
    dlg = s2.open_analysis('descriptives'); s2.assign(dlg, 'descriptives', {'vars': ['fark']}); s2.ok(dlg); s2.wait_new_output(2)
    if 'Bu analiz çalıştırılamadı' in s2.outputs().last.inner_text():
        pr.append('yüklenen projede yeni analiz hata verdi')
    s2.errors and pr.append(str(s2.errors)); s2.close()
    return pr


@flow
def f_export_docx_html_print(pw):
    s = Session(pw).goto().sample(); pr = []
    for aid, sl in [('ttest_ind', {'dv': ['final_notu'], 'group': ['cinsiyet']}), ('graph_box', {'vars': ['final_notu'], 'group': ['bolum']})]:
        dlg = s.open_analysis(aid); s.assign(dlg, aid, sl); n = s.outputs().count(); s.ok(dlg); s.wait_new_output(n)
    nt = s.page.locator('table.apa-table').count()
    with s.page.expect_download() as d:
        s.page.get_by_role('button', name='Word (.docx)').click()
    f = SHOTS / 'cikti.docx'; d.value.save_as(f)
    import docx
    doc = docx.Document(str(f))
    if len(doc.tables) != nt:
        pr.append(f'docx tablo {len(doc.tables)} / ekranda {nt}')
    if not any(len(t.rows) > 1 for t in doc.tables):
        pr.append('docx tabloları boş')
    txt = '\n'.join(p.text for p in doc.paragraphs)
    if 'Tablo 1' not in txt:
        pr.append('docx’te Tablo 1 başlığı yok')
    z = zipfile.ZipFile(f)
    if not any(n.startswith('word/media/') for n in z.namelist()):
        pr.append('docx’te grafik görseli yok')
    with s.page.expect_download() as d:
        s.page.get_by_role('button', name='HTML', exact=True).click()
    h = SHOTS / 'cikti.html'; d.value.save_as(h)
    html = h.read_text(encoding='utf-8')
    if html.count('<table') != nt or '<svg' not in html:
        pr.append(f'html tablo {html.count("<table")} svg {html.count("<svg")}')
    if re.search(r'<script|src=["\']http|href=["\']http', html):
        pr.append('html dışa aktarma betik/harici kaynak içeriyor')
    # yazdır: window.print çağrısı yakala
    s.page.evaluate('window.__printed = 0; window.print = () => { window.__printed++; }; 0')
    s.page.get_by_role('button', name='PDF / Yazdır').click(); time.sleep(0.5)
    cnt = s.page.evaluate('window.__printed')
    if cnt != 1:
        pr.append(f'yazdır çağrı sayısı {cnt}')
    s.page.emulate_media(media='print')
    vis = s.page.evaluate("""() => { const q = (s) => document.querySelector(s); const o = q('.output-scroll') || q('#output-print-root');
      return {menubar: !!(q('.app-menubar') && getComputedStyle(q('.app-menubar')).display !== 'none'), data: !!(q('.panel-data') && getComputedStyle(q('.panel-data')).display !== 'none'),
      toolbar: !!(q('.output-toolbar') && getComputedStyle(q('.output-toolbar')).display !== 'none')} }""")
    if any(vis.values()):
        pr.append(f'yazdırmada arayüz görünür: {vis}')
    s.page.emulate_media(media='screen')
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_csv_export_roundtrip_and_injection(pw):
    s = Session(pw).goto(); pr = []
    s.page.get_by_role('button', name='Boş veri ile başla').click(); s.page.wait_for_selector('[role=grid]')
    # ilk değişkeni metin yap ve formül hücresi gir
    s.page.get_by_role('tab', name='Değişken Görünümü').click()
    s.page.locator('select[aria-label="Tür: degisken1"]').select_option('string')
    s.page.get_by_role('tab', name='Veri Görünümü').click()
    cell = s.page.locator('[role=gridcell][data-r="0"][data-c="0"]'); cell.dblclick(); s.page.keyboard.type('=1+1'); s.page.keyboard.press('Enter')
    cell = s.page.locator('[role=gridcell][data-r="1"][data-c="1"]'); cell.dblclick(); s.page.keyboard.type('-5'); s.page.keyboard.press('Enter')
    with s.page.expect_download() as d:
        s.menu('Dosya', 'Veriyi dışa aktar', 'CSV (.csv)')
    f = SHOTS / 'cikti.csv'; d.value.save_as(f)
    t = f.read_text(encoding='utf-8')
    if "'=1+1" not in t:
        pr.append('formül hücresi etkisizleştirilmedi: ' + t[:120])
    if ',-5' not in t:
        pr.append('negatif sayı bozuldu: ' + t[:200])
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


LESSON_FIXTURE = Path(__file__).resolve().parents[1] / 'fixtures' / 'ornek-ders.rders'


@flow
def f_ders_paketi(pw):
    s = Session(pw).goto(); pr = []
    p = s.page
    load_file(s, LESSON_FIXTURE)
    p.get_by_role('tab', name='Ders', exact=True).wait_for()
    if p.get_by_role('tab', name='Ders', exact=True).get_attribute('aria-selected') != 'true':
        pr.append('Ders sekmesi seçili açılmadı')
    s.wait_ready()
    p.get_by_role('heading', name='Örnek Ders · Uygulama 1').wait_for()
    # soru listesi: bölüm başlıkları
    for w in ['Giriş', 'k Örneklem']:
        if p.get_by_role('heading', name=w).count() == 0:
            pr.append(f'bölüm başlığı yok: {w}')
    # klavye ile seçim: düğmeye odak + Enter
    p.locator('[data-lesson-item=soru_1]').focus(); p.keyboard.press('Enter')
    p.get_by_role('heading', name='Soru 1 · Betimsel istatistikler').wait_for()
    p.get_by_role('tab', name='Veri Görünümü').click()
    g = grid_info(s)
    if g != {'cols': 2, 'rows': 12}:
        pr.append(f'ders verisi yüklenmedi: {g}')
    p.get_by_role('tab', name='Ders', exact=True).click()
    # yorum, kod, kontrol
    if p.get_by_text('Ortalama yaklaşık 18,67.').count():
        pr.append('yorum baştan görünüyor')
    p.get_by_role('button', name='Yorumu göster').click()
    p.get_by_text('Ortalama yaklaşık 18,67.').wait_for()
    p.get_by_text('Hocanın R kodu').click()
    p.get_by_role('button', name='Editöre kopyala').click()
    p.get_by_text('Kontrol', exact=True).wait_for()
    # action düğmesi: diyalog önceden doldurulmuş
    p.get_by_role('button', name=re.compile('Betimsel diyaloğunu aç')).click()
    dlg = p.get_by_role('dialog'); dlg.wait_for()
    chips = dlg.locator('[role=listbox][aria-labelledby=slot-vars] [data-var]')
    if chips.count() != 1 or chips.first.get_attribute('data-var') != 'puan':
        pr.append('diyalog değişkenleri önceden doldurulmadı')
    n = s.outputs().count()
    s.ok(dlg)
    s.wait_new_output(n)
    if s.outputs().count() != n + 1:
        pr.append('çıktı gelmedi')
    p.get_by_role('tab', name='Ders', exact=True).click()
    p.get_by_role('button', name='Sorular', exact=True).click()
    if p.locator('[data-lesson-item=soru_1] [aria-label="Tamamlandı"]').count() != 1:
        pr.append('tamamlandı işareti yok')
    # ikinci soru: çok değişkenli action
    p.locator('[data-lesson-item=soru_2]').click()
    p.get_by_role('button', name=re.compile('Diyaloğu aç')).click()
    dlg = p.get_by_role('dialog'); dlg.wait_for()
    if dlg.locator('[role=listbox][aria-labelledby=slot-group] [data-var=grup]').count() != 1:
        pr.append('gruplama değişkeni önceden doldurulmadı')
    p.keyboard.press('Escape')
    # hoca düzenleyicisi
    s.menu('Dosya', 'Ders Paketini Düzenle…')
    ed = p.get_by_role('dialog'); ed.wait_for()
    ed.get_by_role('button', name='+ Soru ekle').click()
    ed.get_by_label('Başlık').fill('Yeni soru')
    ed.get_by_role('button', name='Son çalıştırılan analizi adım olarak ekle').click()
    with p.expect_download() as d:
        ed.get_by_role('button', name=re.compile('Kaydet')).click()
    saved = json.loads(Path(d.value.path()).read_text(encoding='utf-8'))
    if saved.get('format') != 'rders-ders' or len(saved['items']) != 3:
        pr.append('hoca düzenleyicisi paketi yanlış kaydetti')
    elif not saved['items'][2]['steps'] or saved['items'][2]['steps'][0].get('action', {}).get('analysis') != 'descriptives':
        pr.append('son analiz adım olarak eklenmedi')
    s.shot('flow-ders.png')
    if s.errors:
        pr.append(str(s.errors)[:300])
    s.close()
    return pr
