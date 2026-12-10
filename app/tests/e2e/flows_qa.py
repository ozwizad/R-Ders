"""QA 2026-12-10: bağımsız denetimde bulunan hataların gerileme (regresyon) akışları."""
import re, time
from lib import *
from flows import flow


@flow
def f_qa_mobil_alt_menu_ekrana_sigar(pw):
    """390 px: Analiz > Regresyon alt menüsü ekran dışına (x < 0) taşmamalı ve öğe tıklanabilmeli."""
    s = Session(pw, width=390, height=844).goto().sample(); pr = []
    p = s.page
    p.get_by_role('menuitem', name='Analiz', exact=True).first.click()
    p.get_by_role('menuitem', name='Regresyon').first.hover()
    it = p.get_by_role('menuitem', name='Doğrusal Regresyon…').first
    it.wait_for()
    time.sleep(0.3)
    b = it.bounding_box()
    if not b or b['x'] < 0 or b['x'] + b['width'] > 390:
        pr.append(f'alt menü öğesi ekran dışında: {b}')
    else:
        it.click()
        d = p.get_by_role('dialog'); d.wait_for()
        bb = d.bounding_box()
        if bb['x'] < 0 or bb['x'] + bb['width'] > 391 or bb['y'] + bb['height'] > 845:
            pr.append(f'diyalog ekrana sığmıyor {bb}')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr


@flow
def f_qa_bozuk_ve_ikili_dosyalar(pw):
    """İkili/bozuk dosyalar hata iletisi verir; hiçbiri boş veri olarak ya da konsol hatasıyla açılmaz."""
    import tempfile, os
    s = Session(pw).goto(); pr = []
    d = tempfile.mkdtemp()
    cases = {
        'ikili.csv': bytes([0x67, 0x61, 0x72, 0x62] + [0] * 300),
        'bozuk.xlsx': b'PK\x03\x04' + os.urandom(200),
        'bozuk.sav': b'$FL2' + os.urandom(300),
    }
    for name, data in cases.items():
        path = os.path.join(d, name); open(path, 'wb').write(data)
        s.page.set_input_files('#rders-file-input', path); time.sleep(1.0)
        t = ' '.join(s.page.locator('.fixed').all_inner_texts())
        if 'açılamadı' not in t:
            pr.append(f'{name}: hata iletisi yok ({t[:100]!r})')
    s.errors and pr.append(str(s.errors)[:300]); s.close()
    return pr
