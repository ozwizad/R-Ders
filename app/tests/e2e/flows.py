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
    s.page.wait_for_selector('.panel-data, .lesson-workspace')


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
    p.get_by_role('button', name='R kodu', exact=True).click()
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
    # Varsayılan çıktı stili SPSS: tablo başlığı numarasız (kalın, ortalı); "Tablo n" yalnızca APA stilinde.
    if 'Tablo 1' in txt:
        pr.append('docx SPSS stilinde "Tablo 1" numarası içeriyor')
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
    p.get_by_role('button', name='Ders', exact=True).wait_for()
    if p.get_by_role('button', name='Ders', exact=True).get_attribute('aria-pressed') != 'true':
        pr.append('Ders sekmesi seçili açılmadı')
    s.wait_ready()
    p.get_by_role('heading', name='Örnek Ders · Uygulama 1').wait_for()
    expect(p.locator('#lesson-item-title')).to_have_text('Soru 1 · Betimsel istatistikler')
    # soru listesi: bölüm başlıkları
    for w in ['Giriş', 'k Örneklem']:
        if p.get_by_role('heading', name=w).count() == 0:
            pr.append(f'bölüm başlığı yok: {w}')
    # klavye ile seçim: düğmeye odak + Enter
    p.locator('[data-lesson-item=soru_1]').focus(); p.keyboard.press('Enter')
    p.get_by_role('heading', name='Soru 1 · Betimsel istatistikler').wait_for()
    p.get_by_role('button', name='Analiz', exact=True).click()
    p.get_by_role('tab', name='Veri Görünümü').click()
    g = grid_info(s)
    if g != {'cols': 2, 'rows': 12}:
        pr.append(f'ders verisi yüklenmedi: {g}')
    p.get_by_role('button', name='Ders', exact=True).click()
    # yorum, kod, kontrol
    if p.get_by_text('Ortalama yaklaşık 18,67.').count():
        pr.append('yorum baştan görünüyor')
    p.get_by_role('button', name='Yorumu göster').click()
    p.get_by_text('Ortalama yaklaşık 18,67.').wait_for()
    p.get_by_text('Hocanın R kodu').click()
    p.get_by_role('button', name='Editöre kopyala').click()
    expect(p.locator('.cm-content')).to_contain_text('mean(d$puan)')
    p.get_by_role('button', name='Ders', exact=True).click()
    p.get_by_text('Kontrol', exact=True).wait_for()
    # action düğmesi: diyalog önceden doldurulmuş
    p.get_by_role('button', name='Analizi başlat', exact=True).click()
    dlg = p.get_by_role('dialog'); dlg.wait_for()
    dlg.get_by_role('button', name='Ayarları düzenle').click()
    chips = dlg.locator('[role=listbox][aria-labelledby=slot-vars] [data-var]')
    if chips.count() != 1 or chips.first.get_attribute('data-var') != 'puan':
        pr.append('diyalog değişkenleri önceden doldurulmadı')
    n = s.outputs().count()
    s.ok(dlg)
    s.wait_new_output(n)
    if s.outputs().count() != n + 1:
        pr.append('çıktı gelmedi')
    step = p.locator('[data-step-done=true]')
    expect(step.locator('section.output-item table').first).to_be_visible()
    p.get_by_role('button', name='Çıktı (1)', exact=True).click()
    expect(s.outputs()).to_have_count(1)
    p.get_by_role('button', name='Ders', exact=True).click()
    expect(step.get_by_role('button', name='Tekrar çalıştır')).to_be_visible()
    if p.locator('[data-lesson-item=soru_1] [aria-label="Tamamlandı"]').count() != 1:
        pr.append('tamamlandı işareti yok')
    # ikinci soru: çok değişkenli action
    p.locator('[data-lesson-item=soru_2]').click()
    p.get_by_role('button', name='Analizi başlat', exact=True).click()
    dlg = p.get_by_role('dialog'); dlg.wait_for()
    dlg.get_by_role('button', name='Ayarları düzenle').click()
    if dlg.locator('[role=listbox][aria-labelledby=slot-group] [data-var=grup]').count() != 1:
        pr.append('gruplama değişkeni önceden doldurulmadı')
    p.keyboard.press('Escape')
    p.get_by_role('button', name='Menüleri göster').click()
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


# ---------- Faz D: ders paketi ekosistemi (alıştırma modu, kalıcılık, yazdırma, düzenleyiciye veri) ----------
ALISTIRMA_FIXTURE = Path(__file__).resolve().parents[1] / 'fixtures' / 'ornek-alistirma.rders'
FIX = Path(__file__).resolve().parents[1] / 'fixtures'


def _open_item(p, item):
    p.get_by_role('button', name='Ders', exact=True).click()
    p.locator(f'[data-lesson-item={item}]').click()


@flow
def f_ders_alistirma(pw):
    s = Session(pw).goto(); pr = []
    p = s.page
    load_file(s, ALISTIRMA_FIXTURE)
    s.wait_ready()
    p.get_by_role('heading', name='Örnek Alıştırma · Uygulama 1').wait_for()
    p.locator('[data-lesson-item=soru_1]').click()
    chk = lambda i: p.locator(f'[data-check-index="{i}"] [data-check-status]')
    chk(0).wait_for()
    if chk(0).get_attribute('data-check-status') != 'pending' or 'çalıştırmadınız' not in chk(0).inner_text():
        pr.append('çalıştırmadan önce "pending" durumu yok')
    # elle yazılan cevap: yanlış, sonra doğru; geçersiz giriş
    box = p.get_by_label('Cevabın: Ortalama (çıktıdan)')
    st = p.locator('[data-check-index="0"] [data-answer-status]')
    box.fill('5'); box.press('Enter')
    if st.get_attribute('data-answer-status') != 'wrong' or '✗' not in st.inner_text():
        pr.append('yanlış cevap ✗ göstermedi')
    box.fill('abc'); box.press('Enter')
    if st.get_attribute('data-answer-status') != 'invalid':
        pr.append('geçersiz sayı uyarısı yok')
    box.fill('18,67'); box.press('Enter')
    if st.get_attribute('data-answer-status') != 'ok' or '✓' not in st.inner_text():
        pr.append('doğru cevap ✓ göstermedi')
    # beklenen değer tablosundaki cevap kutusu
    eb = p.get_by_label('Cevabın: Ortalama', exact=True)
    eb.fill('18.67'); eb.press('Tab')
    if p.locator('[data-answer-input=exp-0]').locator('xpath=ancestor::td//*[@data-answer-status]').get_attribute('data-answer-status') != 'ok':
        pr.append('expected cevap kutusu ✓ vermedi')
    # öğrenci beklenen değeri çıktı olmadan göremez (check.value arayüzde yok)
    if '0,001' in p.locator('[aria-label=Kontrol]').inner_text():
        pr.append('check toleransı arayüzde görünüyor')
    # analizi çalıştır: çıktıdaki hücre ✓ / ✗
    p.get_by_role('button', name='Analizi başlat', exact=True).click()
    dlg = p.get_by_role('dialog'); dlg.wait_for()
    n = s.outputs().count()
    s.ok(dlg); s.wait_new_output(n)
    p.get_by_role('button', name='Ders', exact=True).click()
    for _ in range(40):
        if chk(0).get_attribute('data-check-status') != 'pending':
            break
        time.sleep(0.25)
    a, b = chk(0).get_attribute('data-check-status'), chk(1).get_attribute('data-check-status')
    if a != 'ok' or '✓' not in chk(0).inner_text():
        pr.append(f'çıktıdaki doğru hücre ✓ olmadı ({a})')
    if b != 'wrong' or '✗' not in chk(1).inner_text() or 'İpucu' not in chk(1).inner_text():
        pr.append(f'çıktıdaki yanlış hücre ✗ + ipucu olmadı ({b})')
    s.shot('flow-ders-alistirma.png')
    # klavye: Alt+→ sonraki soru, Alt+← önceki
    p.keyboard.press('Alt+ArrowRight')
    p.get_by_role('heading', name=re.compile('Örnek 2')).wait_for()
    p.keyboard.press('Alt+ArrowLeft')
    p.get_by_role('heading', name=re.compile('Soru 1')).wait_for()
    # kalıcılık: sayfayı yenile, paketi yeniden aç → ✓ geri gelir
    p.reload(); load_file(s, ALISTIRMA_FIXTURE)
    p.get_by_role('heading', name='Örnek Alıştırma · Uygulama 1').wait_for()
    if p.locator('[data-lesson-item=soru_1] [aria-label="Tamamlandı"]').count() != 1:
        pr.append('tamamlanma işareti yenilemeden sonra kalıcı değil')
    # sıfırla
    p.get_by_text('Ders bilgileri ve ayarlar').click()
    p.get_by_role('button', name='İlerlemeyi sıfırla').click()
    p.wait_for_selector('[data-lesson-item=soru_1] [aria-label="Henüz yapılmadı"]')
    p.reload(); load_file(s, ALISTIRMA_FIXTURE)
    p.get_by_role('heading', name='Örnek Alıştırma · Uygulama 1').wait_for()
    if p.locator('[data-lesson-item=soru_1] [aria-label="Tamamlandı"]').count() != 0:
        pr.append('sıfırlama kalıcı olmadı')
    if s.errors:
        pr.append(str(s.errors)[:300])
    s.close()
    return pr


@flow
def f_ders_yazdir(pw):
    s = Session(pw).goto(); pr = []
    p = s.page
    load_file(s, ALISTIRMA_FIXTURE)
    s.wait_ready()
    p.get_by_role('heading', name='Örnek Alıştırma · Uygulama 1').wait_for()

    p.get_by_role('button', name='Menüleri göster').click()

    def sheet(mode_label):
        s.menu('Dosya', 'Ders Paketini Yazdır / PDF…')
        dlg = p.get_by_role('dialog'); dlg.wait_for()
        dlg.get_by_label(mode_label).check()
        with p.expect_download() as d:
            dlg.get_by_role('button', name='HTML olarak indir').click()
        html = Path(d.value.path()).read_text(encoding='utf-8')
        p.keyboard.press('Escape')
        return html

    foy = sheet('Öğrenci föyü')
    for need in ['Öğrenci föyü', 'Soru 1 · Betimsel istatistikler', 'Sınav puanlarının ortalamasını', 'Grup dağılımları aynı.', 'Ad Soyad', '<table']:
        if need not in foy:
            pr.append(f'föy eksik: {need}')
    for leak in ['Ortalama yaklaşık 18,67.', 'mean(d$puan)', 'Eksik değer yok.', 'Çözüm anahtarı', '18,67']:
        if leak in foy:
            pr.append(f'föyde cevap sızıntısı: {leak}')
    sol = sheet('Çözüm anahtarı')
    for need in ['Çözüm anahtarı', 'Ortalama yaklaşık 18,67.', 'mean(d$puan)', 'Eksik değer yok.', '18,67']:
        if need not in sol:
            pr.append(f'çözüm anahtarı eksik: {need}')
    if '<script' in foy.lower() or '<script' in sol.lower():
        pr.append('yazdırma çıktısında script var')
    # Yazdır: gizli iframe (srcdoc)
    s.menu('Dosya', 'Ders Paketini Yazdır / PDF…')
    dlg = p.get_by_role('dialog'); dlg.wait_for()
    dlg.get_by_role('button', name='Yazdır / PDF').click()
    p.wait_for_selector('iframe[data-lesson-print]', state='attached', timeout=10000)
    src = p.locator('iframe[data-lesson-print]').get_attribute('srcdoc') or ''
    if 'Öğrenci föyü' not in src or 'Ortalama yaklaşık' in src:
        pr.append('yazdırma iframe içeriği yanlış')
    if s.errors:
        pr.append(str(s.errors)[:300])
    s.close()
    return pr


@flow
def f_ders_editor_veri(pw):
    s = Session(pw).goto(); pr = []
    p = s.page
    load_file(s, ALISTIRMA_FIXTURE)
    s.wait_ready()
    p.get_by_role('heading', name='Örnek Alıştırma · Uygulama 1').wait_for()
    # çıktı üret (hücre seçici için)
    p.locator('[data-lesson-item=soru_1]').click()
    p.get_by_role('button', name='Analizi başlat', exact=True).click()
    dlg = p.get_by_role('dialog'); dlg.wait_for()
    n = s.outputs().count(); s.ok(dlg); s.wait_new_output(n)
    p.get_by_role('button', name='Menüleri göster').click()
    s.menu('Dosya', 'Ders Paketini Düzenle…')
    ed = p.get_by_role('dialog'); ed.wait_for()
    ed.get_by_role('button', name='+ Soru ekle').click()
    ed.get_by_label('Başlık').fill('Dosyadan veri sorusu')
    # dosyadan veri ekle (.csv ve .xlsx)
    ed.locator('[data-editor-file]').set_input_files(str(FIX / 'tr_semicolon.csv'))
    ed.locator('[data-editor-info]').wait_for(timeout=20000)
    if 'tr_semicolon' not in ed.locator('[data-editor-info]').inner_text():
        pr.append('veri ekleme bilgisi yok')
    sel = ed.locator('label:has-text("Soru açılınca") select')
    if 'tr_semicolon' not in sel.evaluate('e => e.options[e.selectedIndex].text'):
        pr.append('eklenen veri soruya atanmadı')
    opts = sel.locator('option').all_inner_texts()
    if not any('tr_semicolon' in o for o in opts):
        pr.append('veri açılır listede yok')
    ed.locator('[data-editor-file]').set_input_files(str(FIX / 'basic.xlsx'))
    ed.locator('[data-editor-info]:has-text("basic")').wait_for(timeout=20000)
    # hücre seçici: son çıktıdan hücre → kontrol
    ed.get_by_role('button', name='Son çıktıdan hücre seç').click()
    cell = ed.locator('[data-cell-picker] [data-pick-cell]').first
    cell.wait_for()
    cell.click()
    if ed.locator('[data-editor-check]').count() != 1:
        pr.append('hücre tıklanınca kontrol satırı eklenmedi')
    s.shot('flow-ders-editor-veri.png')
    with p.expect_download() as d:
        ed.get_by_role('button', name=re.compile('Kaydet')).click()
    saved = json.loads(Path(d.value.path()).read_text(encoding='utf-8'))
    if len(saved['items']) != 3:
        pr.append('soru kaydedilmedi')
    else:
        it = saved['items'][2]
        ds = saved['datasets'].get(it.get('dataset', ''))
        if not ds or ds.get('sourceFile') != 'basic.xlsx':
            pr.append(f'dosyadan gelen veri pakette yok: {it.get("dataset")} / {list(saved["datasets"])}')
        elif len(ds['rows']) < 1:
            pr.append('eklenen veri boş')
        chk = it.get('check') or []
        if len(chk) != 1 or chk[0]['analysis'] != 'descriptives' or not isinstance(chk[0]['value'], (int, float)):
            pr.append(f'check kaydedilmedi: {chk}')
    # kaydedilen paket yeniden açılabilmeli (doğrulayıcı)
    out = SHOTS / 'kayit-ders.rders'; out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps(saved, ensure_ascii=False), encoding='utf-8')
    p.reload(); load_file(s, out)
    p.get_by_role('heading', name=re.compile('Örnek Alıştırma')).wait_for()
    if s.errors:
        pr.append(str(s.errors)[:300])
    s.close()
    return pr


@flow
def f_chart_builder(pw):
    """Grafik Oluşturucu: tür galerisi, alanlara değişken taşıma, Tamam -> ilgili graph_* çıktısı (açık + koyu tema)."""
    pr = []
    for dark in (False, True):
        s = Session(pw, dark=dark).goto().sample()
        p = s.page
        s.menu('Grafikler', 'Grafik Oluşturucu…')
        dlg = p.get_by_role('dialog'); dlg.wait_for()
        gal = dlg.get_by_role('radiogroup', name='Grafik türü').get_by_role('radio')
        if gal.count() != 8:
            pr.append(f'tür sayısı {gal.count()}')
        ok = dlg.get_by_role('button', name='Tamam', exact=True)
        if not ok.is_disabled():
            pr.append('boşken Tamam etkin')
        # hata çubuğu: X, Y, Renk
        gal.filter(has_text='Hata çubuğu').click()
        for name, lab in [('bolum', 'X Ekseni (kategori)'), ('final_notu', 'Y Ekseni (değer)'), ('cinsiyet', 'Renk (ayrı seriler)')]:
            dlg.locator(f'[data-var="{name}"]').first.click()
            dlg.get_by_role('button', name=re.compile(f'"{re.escape(lab)}" kutusuna taşı')).click()
        if 'graph_errorbar' not in dlg.locator('pre').inner_text():
            pr.append('kod önizlemesi graph_errorbar değil')
        s.shot(f'flow-grafik-olusturucu{"-koyu" if dark else ""}.png')
        n = s.outputs().count(); ok.click(); s.wait_new_output(n)
        it = s.outputs().last
        if it.locator('figure svg').count() < 1:
            pr.append('hata çubuğu grafiği çizilmedi')
        # tür değiştir: Q-Q (sürükle-bırak yerine çift tık)
        s.menu('Grafikler', 'Grafik Oluşturucu…')
        dlg = p.get_by_role('dialog'); dlg.wait_for()
        dlg.get_by_role('radiogroup', name='Grafik türü').get_by_role('radio').filter(has_text='Q-Q').click()
        dlg.locator('[data-var="final_notu"]').first.dblclick()
        n = s.outputs().count(); dlg.get_by_role('button', name='Tamam', exact=True).click(); s.wait_new_output(n)
        pj = s.project_json()
        kinds = [b['kind'] for b in pj['outputs'][-1]['result']['blocks'] if b['type'] == 'plot']
        if kinds != ['qq']:
            pr.append(f'Q-Q çıktısı {kinds}')
        if [o['analysisId'] for o in pj['outputs'][-2:]] != ['graph_errorbar', 'graph_qq']:
            pr.append('analiz kimlikleri yanlış')
        s.shot(f'flow-grafik-olusturucu-cikti{"-koyu" if dark else ""}.png')
        s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


# ======================= Veri ajanı (v1.2): ağırlık, yapılandırma, bölme, sıralama, toplulaştırma, tablodan veri =======================
def _csv_rows():
    import csv
    with open(APP / 'public' / 'ornek-veri.csv', encoding='utf-8') as f:
        return list(csv.DictReader(f))


def _chk(dlg, group_re, name, on=True):
    """VarChecks grubunda değişken onay kutusu: ad tam eşleşir (son_test ≠ on_test), seçim sırası rakamı olabilir."""
    grp = dlg.get_by_role('group', name=re.compile(group_re))
    lab = grp.locator('label').filter(has_text=re.compile(r'^\s*' + re.escape(name) + r'\s*\d*\s*$')).first
    lab.locator('input').set_checked(on)


def _dlg(s):
    d = s.page.get_by_role('dialog'); d.wait_for(); return d


def _ok(s, d):
    d.get_by_role('button', name='Tamam', exact=True).click(); d.wait_for(state='detached')


def _cell(s, r, c):
    return s.page.locator(f'[role=gridcell][data-r="{r}"][data-c="{c}"]').inner_text()


@flow
def f_veri_tablodan_agirlik_kikare(pw):
    """Tablodan Veri Gir (2x2) -> otomatik ağırlık -> çapraz tablo + ki-kare: SPSS ile aynı N ve istatistik; proje kaydı ağırlığı korur."""
    s = Session(pw).goto(); pr = []; p = s.page
    s.menu('Veri', 'Tablodan veri gir…')
    d = _dlg(s)
    d.get_by_label('Satır değişkeni adı').fill('once'); d.get_by_label('Sütun değişkeni adı').fill('sonra'); d.get_by_label('Frekans değişkeni adı').fill('frekans')
    for i, c in enumerate(['Evet', 'Hayır']):
        d.get_by_label(f'Satır {i + 1} kategorisi').fill(c); d.get_by_label(f'Sütun {i + 1} kategorisi').fill(c)
    for (r, c), v in {('Evet', 'Evet'): 30, ('Evet', 'Hayır'): 11, ('Hayır', 'Evet'): 20, ('Hayır', 'Hayır'): 52}.items():
        d.get_by_label(f'Frekans: {r} {c}').fill(str(v))
    # boş hücre bırakılırsa anlamlı hata
    d.get_by_label('Frekans: Hayır Hayır').fill('')
    d.get_by_role('button', name='Tamam', exact=True).click()
    if 'Boş hücre' not in d.inner_text():
        pr.append('boş hücre uyarısı yok')
    d.get_by_label('Frekans: Hayır Hayır').fill('52')
    d.get_by_role('button', name='Tamam', exact=True).click(); d.wait_for(state='detached')
    p.get_by_test_id('weight-status').wait_for()
    if 'frekans' not in p.get_by_test_id('weight-status').inner_text():
        pr.append('Durum çubuğunda "Ağırlık: frekans" yok')
    g = grid_info(s)
    if g != {'cols': 3, 'rows': 4}:
        pr.append(f'tablo boyutu {g}')
    s.wait_ready()
    dlg = s.open_analysis('crosstabs'); s.assign(dlg, 'crosstabs', {'row': ['once'], 'col': ['sonra']})
    if 'veri_a <- veri[rep(' not in dlg.locator('pre').inner_text():
        pr.append('kod önizlemesinde ağırlık (rep) satırı yok')
    s.ok(dlg); s.wait_new_output(0)
    txt = s.outputs().last.inner_text()
    O = [[30, 11], [20, 52]]; n = 113
    rt = [sum(r) for r in O]; ct = [O[0][j] + O[1][j] for j in range(2)]
    chi = sum((O[i][j] - rt[i] * ct[j] / n) ** 2 / (rt[i] * ct[j] / n) for i in range(2) for j in range(2))
    if '113' not in txt:
        pr.append('toplam N = 113 yok')
    if f'{chi:.3f}' not in txt:
        pr.append(f'ki-kare {chi:.3f} çıktıda yok')
    pj = s.project_json()
    if pj['dataset'].get('weightVar') != 'frekans':
        pr.append('proje dosyasında weightVar yok')
    if 'weight' in json.dumps(pj['outputs'][-1].get('opts', {})).lower():
        pr.append('.weight kullanıcı seçeneği olarak kaydedildi')
    s.shot('flow-veri-tablodan-kikare.png')
    # proje yeniden yüklenince ağırlık korunur
    path = SHOTS / 'agirlik.rders'; path.write_text(json.dumps(pj), encoding='utf-8')
    s2 = Session(pw).goto(); load_file(s2, path)
    s2.page.get_by_test_id('weight-status').wait_for()
    s2.close()
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_veri_agirlik_dialogu_ve_geri_al(pw):
    """Olguları Ağırlıklandır: betimsel N = ağırlık toplamı; Kaldır / Geri al çalışır."""
    s = Session(pw).goto().sample(); pr = []; p = s.page
    rows = _csv_rows()
    N = sum(round(float(r['madde1'])) for r in rows)
    s.menu('Veri', 'Olguları ağırlıklandır…')
    d = _dlg(s)
    d.get_by_label('Frekans (ağırlık) değişkeni').select_option('madde1')
    _ok(s, d)
    if 'madde1' not in p.get_by_test_id('weight-status').inner_text():
        pr.append('ağırlık durumu görünmüyor')
    dlg = s.open_analysis('descriptives'); s.assign(dlg, 'descriptives', {'vars': ['final_notu']}); s.ok(dlg)
    s.wait_new_output(0)
    m = re.search(r'final_notu\s+(\d+)', s.outputs().last.inner_text())
    if not m or int(m.group(1)) != N:
        pr.append(f'ağırlıklı N={m and m.group(1)} beklenen {N}')
    p.get_by_test_id('weight-status').get_by_role('button', name='Kaldır').click()
    if p.get_by_test_id('weight-status').count():
        pr.append('Kaldır sonrası durum çubuğu duruyor')
    p.get_by_role('menuitem', name='Düzenle').click(); p.get_by_role('menuitem', name='Geri al').click()
    p.get_by_test_id('weight-status').wait_for()  # geri al: ağırlık geri geldi
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_veri_yapilandir_iki_yon(pw):
    """Yeniden Yapılandır: geniş -> uzun (300 satır) -> geniş (100 satır) gidiş-dönüş; geri al."""
    s = Session(pw).goto().sample(); pr = []; p = s.page
    rows = _csv_rows(); base_cols = grid_info(s)['cols']
    s.menu('Veri', 'Yeniden yapılandır…')
    d = _dlg(s)
    for v in ['on_test', 'son_test', 'takip']:
        _chk(d, 'Tek sütuna', v)
    d.get_by_label('Kimlik değişkeni adı').fill('kimlik')
    d.get_by_label('İndeks değişkeni adı').fill('zaman'); d.get_by_label('Değer değişkeni adı').fill('puan')
    d.get_by_label('on_test için etiket', exact=True).fill('Ön'); d.get_by_label('son_test için etiket', exact=True).fill('Son'); d.get_by_label('takip için etiket', exact=True).fill('Takip')
    _ok(s, d)
    g = grid_info(s)
    if g != {'cols': 3, 'rows': 300}:
        pr.append(f'uzun biçim boyutu {g}')
    if _cell(s, 0, 2) != f"{float(rows[0]['on_test']):g}" and abs(float(_cell(s, 0, 2)) - float(rows[0]['on_test'])) > 1e-6:
        pr.append('uzun: ilk değer on_test değil')
    if abs(float(_cell(s, 1, 2)) - float(rows[0]['son_test'])) > 1e-6:
        pr.append('uzun: ikinci satır son_test değil')
    # uzun -> geniş
    s.menu('Veri', 'Yeniden yapılandır…')
    d = _dlg(s)
    d.get_by_label('Olguları değişkenlere çevir').check()
    _chk(d, 'kimlik değişkeni', 'kimlik')
    d.get_by_label('İndeks değişkeni (yeni sütunların').select_option('zaman')
    _chk(d, 'Sütunlara yayılacak', 'puan')
    _ok(s, d)
    g = grid_info(s)
    if g != {'cols': 4, 'rows': 100}:
        pr.append(f'geniş biçim boyutu {g}')
    for j, k in enumerate(['on_test', 'son_test', 'takip']):
        if abs(float(_cell(s, 5, 1 + j)) - float(rows[5][k])) > 1e-6:
            pr.append(f'gidiş-dönüş: puan_{j + 1} ≠ {k}')
    for _ in range(2):
        p.get_by_role('menuitem', name='Düzenle').click(); p.get_by_role('menuitem', name='Geri al').click()
    if grid_info(s) != {'cols': base_cols, 'rows': 100}:
        pr.append(f'geri al sonrası {grid_info(s)}')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_veri_bol_betimsel(pw):
    """Dosyayı Böl: her grup için ayrı betimsel, "cinsiyet = X" başlıkları; compare kipi; kaldır."""
    s = Session(pw).goto().sample(); pr = []; p = s.page
    rows = _csv_rows()
    for mode_label, mode in [('Çıktıyı gruplara göre düzenle', 'organize'), ('Grupları karşılaştır', 'compare')]:
        s.menu('Veri', 'Dosyayı böl…')
        d = _dlg(s)
        d.get_by_label(re.compile(mode_label)).check()
        _chk(d, 'Grupları şu değişkenlere', 'cinsiyet')
        if '2 grup' not in d.locator('[role=status]').inner_text():
            pr.append('grup önizlemesi yok')
        _ok(s, d)
        if 'cinsiyet' not in p.get_by_test_id('split-status').inner_text():
            pr.append('Durum çubuğunda "Bölünmüş: cinsiyet" yok')
        n = s.outputs().count()
        dlg = s.open_analysis('descriptives')
        if 'final_notu' not in dlg.locator('pre').inner_text():  # diyalog önceki seçimi hatırlar
            s.assign(dlg, 'descriptives', {'vars': ['final_notu']})
        if '.split = c("cinsiyet")' not in dlg.locator('pre').inner_text():
            pr.append('kod önizlemesinde .split yok')
        s.ok(dlg); s.wait_new_output(n)
        txt = s.outputs().last.inner_text()
        for g in ['Erkek', 'Kadın']:
            if f'cinsiyet = {g}' not in txt:
                pr.append(f'{mode}: başlık "cinsiyet = {g}" yok')
            cnt = sum(1 for r in rows if r['cinsiyet'] == g)
            if not re.search(rf'cinsiyet = {g}[\s\S]*?final_notu\s+{cnt}\b', txt):
                pr.append(f'{mode}: {g} N={cnt} bulunamadı')
        pj = s.project_json()
        if pj['dataset'].get('splitBy') != {'vars': ['cinsiyet'], 'mode': mode}:
            pr.append(f'splitBy kaydı {pj["dataset"].get("splitBy")}')
    s.shot('flow-veri-bol.png')
    p.get_by_test_id('split-status').get_by_role('button', name='Kaldır').click()
    n = s.outputs().count()
    dlg = s.open_analysis('descriptives')
    if 'final_notu' not in dlg.locator('pre').inner_text():
        s.assign(dlg, 'descriptives', {'vars': ['final_notu']})
    s.ok(dlg); s.wait_new_output(n)
    if 'cinsiyet = ' in s.outputs().last.inner_text():
        pr.append('bölme kaldırıldıktan sonra grup başlığı çıktı')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_veri_olgulari_sirala_rank(pw):
    """Olguları Sırala: R<ad> değişkeni; ortalama sıra = R rank(); gruplara göre."""
    s = Session(pw).goto().sample(); pr = []; p = s.page
    rows = _csv_rows(); base_cols = grid_info(s)['cols']
    s.menu('Dönüştür', 'Olguları sırala…')
    d = _dlg(s)
    _chk(d, 'Sıralanacak', 'final_notu')
    _ok(s, d)
    if grid_info(s)['cols'] != base_cols + 1:
        pr.append('sıra değişkeni eklenmedi')
    vals = [float(r['final_notu']) for r in rows]
    exp = (sum(1 for v in vals if v < vals[0]) + (sum(1 for v in vals if v == vals[0]) + 1) / 2)
    got = float(_cell(s, 0, base_cols))
    if abs(got - exp) > 0.06:
        pr.append(f'Rfinal_notu[0]={got} beklenen {exp}')
    # gruplara göre, azalan, sıralı
    s.menu('Dönüştür', 'Olguları sırala…')
    d = _dlg(s)
    _chk(d, 'Sıralanacak', 'on_test'); _chk(d, 'Gruplara göre', 'cinsiyet')
    d.locator('select').nth(1).select_option('desc')
    _ok(s, d)
    grp = [float(r['on_test']) for r in rows if r['cinsiyet'] == rows[0]['cinsiyet']]
    exp2 = sum(1 for v in grp if v > float(rows[0]['on_test'])) + (sum(1 for v in grp if v == float(rows[0]['on_test'])) + 1) / 2
    got2 = float(_cell(s, 0, base_cols + 1))
    if abs(got2 - exp2) > 0.06:
        pr.append(f'Ron_test[0]={got2} beklenen {exp2}')
    p.get_by_role('menuitem', name='Düzenle').click(); p.get_by_role('menuitem', name='Geri al').click()
    if grid_info(s)['cols'] != base_cols + 1:
        pr.append('geri al sonrası sütun sayısı yanlış')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_veri_toplulastir(pw):
    """Toplulaştır: cinsiyete göre ortalama + N, yeni veri kümesi; geri al; 'ekle' kipi."""
    s = Session(pw).goto().sample(); pr = []; p = s.page
    rows = _csv_rows(); base_cols = grid_info(s)['cols']
    s.menu('Veri', 'Toplulaştır…')
    d = _dlg(s)
    _chk(d, 'Kırılma', 'cinsiyet'); _chk(d, 'Özetlenecek', 'final_notu')
    d.get_by_label('Özet işlevi').select_option('mean')
    d.get_by_role('button', name='Özet ekle').click()
    _ok(s, d)
    g = grid_info(s)
    if g != {'cols': 3, 'rows': 2}:
        pr.append(f'toplulaştırılmış boyut {g}')
    for r in range(2):
        grp = _cell(s, r, 0)
        xs = [float(x['final_notu']) for x in rows if x['cinsiyet'] == grp]
        if abs(float(_cell(s, r, 1)) - sum(xs) / len(xs)) > 0.06 or int(float(_cell(s, r, 2))) != len(xs):
            pr.append(f'grup {grp}: ortalama/N yanlış ({_cell(s, r, 1)}, {_cell(s, r, 2)})')
    p.get_by_role('menuitem', name='Düzenle').click(); p.get_by_role('menuitem', name='Geri al').click()
    if grid_info(s) != {'cols': base_cols, 'rows': 100}:
        pr.append('geri al sonrası veri eski haline dönmedi')
    s.menu('Veri', 'Toplulaştır…')
    d = _dlg(s)
    _chk(d, 'Kırılma', 'bolum'); _chk(d, 'Özetlenecek', 'final_notu')
    d.get_by_role('button', name='Özet ekle').click()
    d.get_by_label('Özetleri mevcut veriye değişken olarak ekle').check()
    _ok(s, d)
    if grid_info(s) != {'cols': base_cols + 2, 'rows': 100}:
        pr.append(f'ekle kipi boyutu {grid_info(s)}')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_veri_diger_diyaloglar(pw):
    """Yinelenen olgular, Devrik, Görsel Gruplama, Değişken Özellikleri: temel akış + geri al."""
    s = Session(pw).goto().sample(); pr = []; p = s.page
    rows = _csv_rows(); base_cols = grid_info(s)['cols']
    # Görsel gruplama: eşit genişlik, 3 grup
    s.menu('Dönüştür', 'Görsel gruplama…')
    d = _dlg(s)
    d.get_by_label('Gruplanacak değişken').select_option('final_notu')
    d.get_by_label('Grup sayısı').fill('3'); d.get_by_role('button', name='Kesim noktalarını hesapla').click()
    if not d.get_by_placeholder('örn. 50, 70, 85').input_value().count(',') == 1:
        pr.append('2 kesim noktası hesaplanmadı')
    if d.locator('svg[aria-label^="Histogram"]').count() != 1:
        pr.append('histogram önizlemesi yok')
    _ok(s, d)
    xs = [float(r['final_notu']) for r in rows]; lo, hi = min(xs), max(xs); c1, c2 = lo + (hi - lo) / 3, lo + 2 * (hi - lo) / 3
    exp = 1 if xs[0] <= c1 else 2 if xs[0] <= c2 else 3
    if int(float(_cell(s, 0, base_cols))) != exp:
        pr.append(f'final_notu_grup[0]={_cell(s, 0, base_cols)} beklenen {exp}')
    # Yinelenen olgular
    s.menu('Veri', 'Yinelenen olguları bul…')
    d = _dlg(s); _chk(d, 'Eşleşme', 'cinsiyet'); _chk(d, 'Eşleşme', 'bolum')
    _ok(s, d)
    if grid_info(s)['cols'] != base_cols + 2:
        pr.append('birincil göstergesi eklenmedi')
    # Değişken özellikleri
    s.menu('Veri', 'Değişken özelliklerini tanımla…')
    d = _dlg(s); _chk(d, '^Değişkenler$', 'cinsiyet')
    d.get_by_label('Erkek etiketi').fill('E') if d.get_by_label('Erkek etiketi').count() else None
    d.get_by_label('Değişken etiketi').fill('Cinsiyet (tanımlı)')
    _ok(s, d)
    s.page.get_by_role('tab', name='Değişken Görünümü').click()
    s.page.wait_for_selector('.panel-data table input', timeout=15000)
    if 'Cinsiyet (tanımlı)' not in p.evaluate("() => Array.from(document.querySelectorAll('.panel-data input')).map(i => i.value).join('|')"):
        pr.append('değişken etiketi uygulanmadı')
    s.page.get_by_role('tab', name='Veri Görünümü').click()
    # Devrik (ilk 3 sayısal değişken; 100 gözlem -> 100 sütun)
    s.menu('Veri', 'Devrik…')
    d = _dlg(s); _chk(d, 'Devriği alınacak', 'on_test'); _chk(d, 'Devriği alınacak', 'son_test')
    _ok(s, d)
    g = grid_info(s)
    if g != {'cols': 101, 'rows': 2}:
        pr.append(f'devrik boyutu {g}')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


# ---------------------------------------------------------------- Veri Görünümü: yapıştır, seçim, bul/değiştir, git
PASTE_JS = """([text]) => { const g = document.querySelector('[role=grid]'); const dt = new DataTransfer(); dt.setData('text/plain', text);
  g.dispatchEvent(new ClipboardEvent('paste', {clipboardData: dt, bubbles: true, cancelable: true})); return true; }"""
COPY_JS = """() => { const g = document.querySelector('[role=grid]'); const dt = new DataTransfer();
  g.dispatchEvent(new ClipboardEvent('copy', {clipboardData: dt, bubbles: true, cancelable: true})); return dt.getData('text/plain'); }"""


def cell(s, r, c):
    return s.page.locator(f'[role=gridcell][data-r="{r}"][data-c="{c}"]')


def cell_text(s, r, c):
    return cell(s, r, c).inner_text().strip()


def n_selected(s):
    return s.page.locator('[role=gridcell].bg-sel').count()


@flow
def f_veri_excel_yapistir_secim(pw):
    s = Session(pw).goto(); pr = []
    s.page.get_by_role('button', name='Boş veri ile başla').click(); s.page.wait_for_selector('[role=grid]')
    cell(s, 0, 0).click()
    # Excel: sekmeli, tırnaklı (içinde sekme ve satır sonu), virgül ondalık, \r\n
    s.page.evaluate(PASTE_JS, ['Ayşe\t3,5\t"x\ty"\r\n"Ali\nVeli"\t4\t\r\nİpek\t1.234,5\tz\r\n'])
    time.sleep(0.4)
    if cell_text(s, 0, 0) != 'Ayşe' or cell_text(s, 0, 1) != '3.50' or cell_text(s, 2, 1) != '1234.50':
        pr.append(f'yapıştırılan değerler: {cell_text(s, 0, 0)!r} {cell_text(s, 0, 1)!r} {cell_text(s, 2, 1)!r}')
    if 'Veli' not in cell(s, 1, 0).inner_text():
        pr.append('tırnaklı çok satırlı hücre yok')
    # genişletme: 20 gözlem / 5 değişkenin dışına yapıştırma gözlem ve değişken ekler
    cell(s, 18, 4).click()
    s.page.evaluate(PASTE_JS, ['1\ta\tb\n2\tc\td\n3\te\tf\n4\tg\th\n'])
    time.sleep(0.4)
    g = grid_info(s)
    if g != {'cols': 7, 'rows': 22}:
        pr.append(f'genişleme sonrası boyut {g}')
    # tek geri al adımı
    s.page.locator('[role=grid]').focus(); s.page.keyboard.press('Control+z'); time.sleep(0.3)
    g = grid_info(s)
    if g != {'cols': 5, 'rows': 20}:
        pr.append(f'geri al sonrası boyut {g}')
    # kopyala: dikdörtgen seçim (Shift+tık), TSV
    cell(s, 0, 0).click(); cell(s, 2, 1).click(modifiers=['Shift'])
    if n_selected(s) != 6:
        pr.append(f'Shift+tık seçili hücre {n_selected(s)}')
    tsv = s.page.evaluate(COPY_JS)
    if tsv != 'Ayşe\t3,5\n"Ali\nVeli"\t4\nİpek\t1234,5':
        pr.append(f'kopya TSV: {tsv!r}')
    # Shift+ok genişletir; sürükle seçer
    cell(s, 5, 2).click(); s.page.keyboard.press('Shift+ArrowDown'); s.page.keyboard.press('Shift+ArrowRight')
    if n_selected(s) != 4:
        pr.append(f'Shift+ok seçili {n_selected(s)}')
    s.page.evaluate("() => { document.querySelector('[role=grid]').scrollLeft = 0 }"); time.sleep(0.1)
    a = cell(s, 6, 0).bounding_box(); b = cell(s, 8, 1).bounding_box()
    s.page.mouse.move(a['x'] + 5, a['y'] + 5); s.page.mouse.down(); s.page.mouse.move(b['x'] + 5, b['y'] + 5, steps=6); s.page.mouse.up(); time.sleep(0.3)
    if n_selected(s) != 6:
        pr.append(f'sürükle seçili {n_selected(s)}')
    # sayı yapıştır, Delete temizler, Ctrl+D doldurur
    cell(s, 10, 1).click(); cell(s, 13, 1).click(modifiers=['Shift'])
    s.page.evaluate(PASTE_JS, ['7'])  # tek değer seçili aralığı doldurur
    time.sleep(0.3)
    if [cell_text(s, r, 1) for r in range(10, 14)] != ['7.00'] * 4:
        pr.append(f'tek değerle doldurma {[cell_text(s, r, 1) for r in range(10, 14)]}')
    s.page.keyboard.press('Delete'); time.sleep(0.2)
    if [cell_text(s, r, 1) for r in range(10, 14)] != ['.'] * 4:
        pr.append('Delete aralığı temizlemedi')
    cell(s, 10, 3).click(); s.page.evaluate(PASTE_JS, ['9,25']); time.sleep(0.2)
    cell(s, 10, 3).click(); cell(s, 12, 3).click(modifiers=['Shift']); s.page.keyboard.press('Control+d'); time.sleep(0.2)
    if [cell_text(s, r, 3) for r in range(10, 13)] != ['9.25'] * 3:
        pr.append(f'Ctrl+D {[cell_text(s, r, 3) for r in range(10, 13)]}')
    # F2 ile düzenle, Esc iptal, Enter/Tab gezinme bozulmadı
    cell(s, 15, 1).click(); s.page.keyboard.press('F2'); s.page.keyboard.type('88'); s.page.keyboard.press('Escape'); time.sleep(0.1)
    if cell_text(s, 15, 1) == '88.00':
        pr.append('Esc düzenlemeyi iptal etmedi')
    s.page.keyboard.press('F2'); s.page.keyboard.type('55,5'); s.page.keyboard.press('Tab'); time.sleep(0.1)
    if cell_text(s, 15, 1) != '55.50':
        pr.append(f'Tab ile onay {cell_text(s, 15, 1)!r}')
    s.shot('flow-veri-yapistir.png')
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_veri_bul_degistir_git(pw):
    s = Session(pw).goto().sample(wait=False); pr = []
    s.page.wait_for_selector('[role=grid]')
    ds_bolum = s.page.evaluate("() => Array.from(document.querySelectorAll('[role=gridcell]')).length")
    s.page.locator('[role=grid]').focus(); cell(s, 0, 0).click()
    s.page.keyboard.press('Control+f')
    fb = s.page.get_by_test_id('findbar'); fb.wait_for()
    fb.get_by_test_id('find-input').fill('matematik')
    fb.get_by_test_id('find-next').click(); time.sleep(0.2)
    st = fb.get_by_test_id('find-status').inner_text()
    if not re.match(r'1 / \d+ eşleşme', st):
        pr.append(f'bul durumu {st!r}')
    n = int(re.match(r'1 / (\d+)', st).group(1)) if re.match(r'1 / (\d+)', st) else 0
    fb.get_by_test_id('find-next').click(); time.sleep(0.1)
    if not fb.get_by_test_id('find-status').inner_text().startswith('2 /'):
        pr.append('sonraki eşleşme ilerlemedi')
    fb.get_by_label('Tam eşleşme').check(); fb.get_by_test_id('find-input').fill('mat'); fb.get_by_test_id('find-next').click(); time.sleep(0.1)
    if 'Eşleşme yok' not in fb.get_by_test_id('find-status').inner_text():
        pr.append('tam eşleşme "mat" için eşleşme bulmamalıydı')
    fb.get_by_label('Tam eşleşme').uncheck()
    # Değiştir… (Ctrl+H) tümünü değiştir; tek geri al
    s.page.keyboard.press('Escape')
    s.page.locator('[role=grid]').focus(); s.page.keyboard.press('Control+h')
    fb = s.page.get_by_test_id('findbar'); fb.get_by_test_id('replace-input').wait_for()
    fb.get_by_test_id('find-input').fill('Matematik'); fb.get_by_test_id('replace-input').fill('Mat.')
    fb.get_by_label('Büyük/küçük harf').check()
    fb.get_by_test_id('replace-all').click(); time.sleep(0.5)
    txt = s.page.locator('[role=grid]').inner_text()
    if 'Mat.' not in txt or 'Matematik' in txt:
        pr.append('tümünü değiştir uygulanmadı')
    s.page.keyboard.press('Escape')
    s.page.locator('[role=grid]').focus(); s.page.keyboard.press('Control+z'); time.sleep(0.3)
    if 'Matematik' not in s.page.locator('[role=grid]').inner_text():
        pr.append('değiştirme geri alınamadı')
    # Düzenle > Gözleme git
    s.menu('Düzenle', 'Gözleme git…')
    s.page.get_by_test_id('goto-input').fill('60'); s.page.get_by_test_id('goto-input').press('Enter'); time.sleep(0.4)
    if s.page.locator('[role=gridcell][data-r="59"]').count() == 0:
        pr.append('60. gözleme gidilemedi (satır görünür değil)')
    s.menu('Düzenle', 'Değişkene git…')
    s.page.get_by_test_id('goto-input').fill('final'); s.page.get_by_test_id('goto-input').press('Enter'); time.sleep(0.4)
    act = s.page.locator('[role=gridcell].outline').first
    if act.count() == 0 or act.get_attribute('data-r') != '59':
        pr.append('değişkene git etkin hücreyi bozdu')
    s.menu('Düzenle', 'Gözleme git…')
    s.page.get_by_test_id('goto-input').fill('9999'); s.page.get_by_test_id('goto-input').press('Enter')
    if s.page.get_by_role('alert').count() == 0:
        pr.append('geçersiz gözlem numarası için hata iletisi yok')
    s.page.keyboard.press('Escape')
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_veri_mobil_dokunmatik(pw):
    s = Session(pw, width=390, height=800).goto(); pr = []
    s.page.get_by_role('button', name='Boş veri ile başla').click(); s.page.wait_for_selector('[role=grid]', state='attached')
    ctx2 = s.browser.new_context(viewport={'width': 390, 'height': 800}, has_touch=True, is_mobile=True, locale='tr-TR')
    pg = ctx2.new_page(); pg.goto(URL + '/')
    pg.get_by_role('button', name='Boş veri ile başla').click()
    try:
        pg.get_by_role('tab', name=re.compile('Veri', re.I)).first.click(timeout=3000)
    except Exception:
        pass
    pg.wait_for_selector('[role=grid]', state='visible', timeout=15000)
    c = pg.locator('[role=gridcell][data-r="0"][data-c="0"]'); c.tap(); time.sleep(0.2)
    c.tap(); time.sleep(0.3)   # ikinci dokunuş düzenlemeyi açar
    inp = pg.locator('[role=gridcell][data-r="0"][data-c="0"] input')
    if inp.count() == 0:
        pr.append('dokunmatik: ikinci dokunuş düzenlemeyi açmadı')
    else:
        inp.fill('42,5'); inp.press('Enter'); time.sleep(0.3)
        if pg.locator('[role=gridcell][data-r="0"][data-c="0"]').inner_text().strip() != '42.50':
            pr.append('dokunmatik düzenleme değeri yazmadı')
    pg.screenshot(path=str(SHOTS / 'flow-veri-mobil-390.png'))
    ctx2.close(); s.close()
    return pr


# ---------------------------------------------------------------- Özel Tablolar (iç içe, harfli test) ve tablo düzenleme
@flow
def f_ozel_tablo_ic_ice_harfli_test(pw):
    s = Session(pw).goto().sample(); pr = []
    aid = 'custom_tables'
    dlg = s.open_analysis(aid)
    s.assign(dlg, aid, {'rows': ['bolum', 'cinsiyet'], 'col': ['gecti', 'memnuniyet']})
    s.expand_all(dlg)
    for lbl in ['Sütun oranlarını karşılaştır (z testi, harfli)', 'Ara toplamlar (iç içe düzeylerde)']:
        dlg.get_by_role('checkbox', name=lbl, exact=True).set_checked(True)
    n = s.outputs().count(); s.ok(dlg); s.wait_new_output(n)
    it = s.outputs().last
    txt = it.inner_text()
    heads = it.locator('table.apa-table thead tr').count()
    if heads < 3:
        pr.append(f'üst başlık satırı sayısı {heads} (iki üst satır + etiket satırı bekleniyordu)')
    if 'gecti = ' not in txt or 'Toplam' not in txt:
        pr.append('iç içe sütun başlıkları / toplam yok')
    if not re.search(r'\([A-Z]\)', txt):
        pr.append('sütun harfleri (A) yok')
    if 'Hücredeki harf' not in txt:
        pr.append('harf açıklama dipnotu yok')
    if it.get_by_role('button', name=re.compile('Yer değiştir')).is_enabled():
        pr.append('gruplu tabloda yer değiştirme etkin olmamalı')
    pj = s.project_json()
    t = [b for b in pj['outputs'][-1]['result']['blocks'] if b['type'] == 'table'][0]
    if not t.get('columnGroups2') or sum(g['span'] for g in t['columnGroups2']) != len(t['columns']):
        pr.append('columnGroups2 sözleşmesi bozuk')
    # alt alta (stacking): ikinci çıktı
    dlg = s.open_analysis(aid)   # diyalog önceki seçimleri (satır/sütun, testler) hatırlar
    s.expand_all(dlg)
    dlg.get_by_role('radio', name=re.compile('Alt alta')).check()
    n = s.outputs().count(); s.ok(dlg); s.wait_new_output(n)
    t2 = s.outputs().last.inner_text()
    if 'bolum' not in t2 or 'cinsiyet' not in t2 or 'Matematik' not in t2:
        pr.append('alt alta tabloda bloklar yok')
    s.shot('flow-ozel-tablo.png')
    s.errors and pr.append(str(s.errors)); s.close()
    return pr


@flow
def f_tablo_duzenle_kaydet_ac_word(pw):
    s = Session(pw).goto().sample(); pr = []
    dlg = s.open_analysis('descriptives'); s.assign(dlg, 'descriptives', {'vars': ['final_notu', 'onceki_not']}); n = s.outputs().count(); s.ok(dlg); s.wait_new_output(n)
    fig = s.outputs().last.locator('figure.output-block').filter(has=s.page.locator('table.apa-table')).first
    fig.hover()
    fig.get_by_role('button', name='Düzenle', exact=True).click()
    tb = fig.get_by_role('toolbar')
    tb.wait_for()
    # başlık: çift tık -> yaz -> Enter
    fig.locator('.tbl-cap').dblclick()
    inp = fig.locator('.tbl-cap input'); inp.fill('Betimsel ÇĞ elle'); inp.press('Enter')
    # hücre: ilk veri hücresi
    first_td = fig.locator('table.apa-table tbody tr').first.locator('td').nth(1)
    orig = first_td.inner_text()
    first_td.click(); first_td.dblclick()
    ci = fig.locator('table.apa-table tbody td input'); ci.fill('ELLE-99'); ci.press('Enter')
    if fig.locator('table.apa-table td[data-edited="true"]').count() != 1 or fig.locator('.tbl-mark').count() < 2:
        pr.append('elle düzenlendi işareti görünmüyor')
    # ondalık artır / azalt: ikinci veri sütununu seç
    hdr = fig.locator('table.apa-table thead tr').last.locator('th').nth(2)
    hdr.click(); before = fig.locator('table.apa-table tbody tr').first.locator('td').nth(2).inner_text()
    tb.get_by_role('button', name='Sütun ondalık +').click(); time.sleep(0.2)
    after = fig.locator('table.apa-table tbody tr').first.locator('td').nth(2).inner_text()
    if len(after.split('.')[-1]) != len(before.split('.')[-1]) + 1:
        pr.append(f'ondalık artırma {before!r} -> {after!r}')
    # sütun gizle / göster
    ncols = fig.locator('table.apa-table thead tr').last.locator('th').count()
    tb.get_by_role('button', name='Sütunu gizle').click(); time.sleep(0.2)
    if fig.locator('table.apa-table thead tr').last.locator('th').count() != ncols - 1:
        pr.append('sütun gizlenmedi')
    tb.get_by_role('button', name=re.compile('Gizlenenleri göster')).click(); time.sleep(0.2)
    if fig.locator('table.apa-table thead tr').last.locator('th').count() != ncols:
        pr.append('gizlenen sütun geri gelmedi')
    # dipnot ekle
    fig.get_by_label('Yeni dipnot').fill('z. Elle eklenen dipnot'); fig.get_by_role('button', name='Dipnot ekle').click(); time.sleep(0.2)
    # geri al: dipnot gider, yinele: geri gelir
    tb.get_by_role('button', name='Tablo düzenlemesini geri al').click(); time.sleep(0.2)
    if 'Elle eklenen dipnot' in fig.inner_text():
        pr.append('geri al dipnotu kaldırmadı')
    tb.get_by_role('button', name='Tablo düzenlemesini yinele').click(); time.sleep(0.2)
    if 'Elle eklenen dipnot' not in fig.inner_text():
        pr.append('yinele dipnotu geri getirmedi')
    # yer değiştir (basit tabloysa)
    piv = fig.get_by_role('button', name=re.compile('Yer değiştir'))
    pivoted_ok = piv.is_enabled()
    if pivoted_ok:
        h0 = fig.locator('table.apa-table thead th').all_inner_texts()
        piv.click(); time.sleep(0.3)
        h1 = fig.locator('table.apa-table thead th').all_inner_texts()
        if h0 == h1 or 'final_notu' not in h1:
            pr.append(f'yer değiştirme başlıkları değiştirmedi {h0} -> {h1}')
    else:
        pr.append('betimsel tabloda yer değiştirme etkin olmalıydı')
    tb.get_by_role('button', name='Bitti').click()
    # proje kaydet -> edits
    pj = s.project_json()
    ed = pj['outputs'][-1].get('edits')
    if not ed:
        pr.append('proje dosyasında edits yok')
    else:
        e = list(ed.values())[0]
        if e.get('title') != 'Betimsel ÇĞ elle' or 'ELLE-99' not in json.dumps(e, ensure_ascii=False):
            pr.append(f'edits içeriği: {e}')
        # özgün değer result içinde bozulmadı
        blk = [b for b in pj['outputs'][-1]['result']['blocks'] if b['type'] == 'table'][0]
        if 'ELLE' in json.dumps(blk, ensure_ascii=False):
            pr.append('özgün tablo verisi değişmiş')
    with s.page.expect_download() as d:
        s.menu('Dosya', 'Kaydet (.rders)')
    path = SHOTS / 'duzenli-tablo.rders'; d.value.save_as(path)
    s.close()
    # yeniden aç
    s2 = Session(pw).goto(); load_file(s2, path); s2.outputs().first.wait_for(); time.sleep(0.5)
    txt = s2.outputs().first.inner_text()
    if 'Betimsel ÇĞ elle' not in txt or 'ELLE-99' not in txt or 'Elle eklenen dipnot' not in txt:
        pr.append('yeniden açılan projede düzenlemeler görünmüyor')
    if s2.outputs().first.locator('table.apa-table td[data-edited="true"]').count() != 1:
        pr.append('yeniden açılan projede düzenlendi işareti yok')
    # Word dışa aktar
    with s2.page.expect_download() as d:
        s2.page.get_by_role('button', name='Word (.docx)').click()
    f = SHOTS / 'duzenli.docx'; d.value.save_as(f)
    import docx
    doc = docx.Document(str(f))
    cells = ' '.join(c.text for t in doc.tables for r in t.rows for c in r.cells)
    body = ' '.join(p.text for p in doc.paragraphs)
    if 'ELLE-99' not in cells or 'Elle eklenen dipnot' not in body:
        pr.append('Word çıktısı düzenlenmiş hali kullanmıyor')
    first_row = [c.text for c in doc.tables[0].rows[0].cells]
    if 'final_notu' not in first_row:
        pr.append(f'Word çıktısı ekrandaki (yer değiştirmiş) yönü izlemiyor: {first_row}')
    # Özgün haline döndür
    fig = s2.outputs().first.locator('figure.output-block').filter(has=s2.page.locator('table.apa-table')).first
    fig.hover(); fig.get_by_role('button', name='Düzenle', exact=True).click()
    fig.get_by_role('button', name='Özgün haline döndür').click(); time.sleep(0.3)
    if 'ELLE-99' in s2.outputs().first.inner_text():
        pr.append('Özgün haline döndür çalışmadı')
    s2.shot('flow-tablo-duzenle.png')
    s2.errors and pr.append(str(s2.errors)); s2.close()
    return pr
