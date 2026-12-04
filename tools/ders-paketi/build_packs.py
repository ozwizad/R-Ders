#!/usr/bin/env python3
"""İST377 Uygulama 1-3 ders paketlerini hocanın materyalinden üretir.
Kullanım: python3 -I build_packs.py <materyal_klasoru> <cikti_klasoru>"""
import json, re, sys, csv, io, os

SRC, OUT = sys.argv[1], sys.argv[2]
X = os.path.join(SRC, 'x')
os.makedirs(OUT, exist_ok=True)

# ---------- yardımcılar ----------
def var(name, label='', measure='scale', labels=None, decimals=None, values=None):
    is_num = all(v is None or isinstance(v, (int, float)) for v in (values or []))
    dec = decimals
    if dec is None:
        dec = 0
        for v in values or []:
            if isinstance(v, float) and v != int(v):
                dec = max(dec, len(repr(v).split('.')[1]))
    return {
        'name': name, 'type': 'numeric' if is_num else 'string', 'label': label,
        'valueLabels': [{'value': k, 'label': v} for k, v in (labels or {}).items()],
        'missing': [], 'measure': measure, 'decimals': min(dec, 4), 'width': 8, 'role': 'input',
    }

def ds(name, cols, source=None):
    """cols: [(name, label, measure, values, labels)]"""
    n = max(len(c[3]) for c in cols)
    variables = [var(c[0], c[1], c[2], c[4] if len(c) > 4 else None, values=c[3]) for c in cols]
    rows = [[(c[3][i] if i < len(c[3]) else None) for c in cols] for i in range(n)]
    d = {'name': name, 'variables': variables, 'rows': rows}
    if source: d['sourceFile'] = source
    return d

def num(s):
    s = s.strip()
    if s == '' or s.upper() == 'NA': return None
    f = float(s)
    return int(f) if f == int(f) and '.' not in s else f

def read_txt(path, sep=','):
    raw = open(path, 'rb').read()
    try: txt = raw.decode('utf-8')
    except UnicodeDecodeError: txt = raw.decode('cp1254')
    lines = [l.rstrip() for l in txt.replace('\r', '').split('\n') if l.strip()]
    head = [h.strip() for h in lines[0].split(sep)]
    data = [[num(v) for v in (l.split(sep) + [''] * len(head))[:len(head)]] for l in lines[1:]]
    return head, [[r[i] for r in data] for i in range(len(head))]

def long_two(a, b, la, lb, value_label='Değer'):
    a = [v for v in a if v is not None]; b = [v for v in b if v is not None]
    return [('deger', value_label, 'scale', a + b), ('grup', 'Grup', 'nominal', [1] * len(a) + [2] * len(b), {1: la, 2: lb})]

def code_sections(path, pattern):
    raw = open(path, 'rb').read()
    try: txt = raw.decode('utf-8')
    except UnicodeDecodeError: txt = raw.decode('cp1254')
    txt = txt.replace('\r', '')
    parts = re.split(pattern, txt)
    out = {}
    # parts: [pre, key1, body1, key2, body2...]
    for i in range(1, len(parts), 2):
        out[parts[i]] = parts[i + 1].strip('\n')
    return out

def rc(code, title='Hocanın R kodu'):
    return [{'title': title, 'code': code.strip()}] if code and code.strip() else []

def step(text, analysis=None, label=None, **opts):
    s = {'text': text}
    if analysis:
        s['action'] = {'analysis': analysis, 'opts': opts}
        if label: s['action']['label'] = label
    return s

def item(id, title, text, steps, section=None, kind='soru', h0=None, h1=None, alpha=None, dataset=None,
         code=None, notes=None, expected=None, answer=None):
    it = {'id': id, 'kind': kind, 'title': title, 'text': text.strip(), 'steps': steps}
    if section: it['section'] = section
    if h0: it['hypotheses'] = {'h0': h0, 'h1': h1}
    if alpha is not None: it['alpha'] = alpha
    if dataset: it['dataset'] = dataset
    if code: it['rCode'] = code
    if notes: it['notes'] = notes
    if expected: it['expected'] = [{'label': a, 'value': b} for a, b in expected]
    if answer: it['answer'] = answer
    return it

NONPAR = 'Analiz → Parametrik Olmayan Testler → '
ALT = {'two': 'two', 'greater': 'greater', 'less': 'less'}

def pack(fname, title, desc, datasets, items):
    p = {'format': 'rders-ders', 'version': 1, 'title': title,
         'course': 'İST377 Parametrik Olmayan İstatistiksel Yöntemler', 'author': 'Ders materyalinden derlendi',
         'description': desc, 'datasets': datasets, 'items': items}
    with open(os.path.join(OUT, fname), 'w', encoding='utf-8') as f:
        json.dump(p, f, ensure_ascii=False, indent=1)
    return {'file': fname, 'title': title, 'course': p['course'], 'description': desc, 'items': len(items)}

index = []

# =====================================================================
# UYGULAMA 1 — tek örneklem
# =====================================================================
u1code = code_sections(os.path.join(X, 'R Uygulama 1', 'Uygulama Soruları 1- R Kodlar-2025.R'), r'#SORU (\d+)#')
D, I = {}, []
sec1, sec2, sec3 = 'Tek Örneklem Konum (İşaret / Wilcoxon)', 'Rasgelelik (Seriler) Testi', 'Uyum İyiliği'

def onesample(n, title, text, data, varname, varlabel, mu, alt, test, alpha, h0, h1, extra_notes=None, exact=False):
    key = f'u1_s{n}'
    D[key] = ds(f'Uygulama1_Soru{n}', [(varname, varlabel, 'scale', data)])
    tests = ['sign'] if test == 'sign' else ['wilcoxon']
    tname = 'İşaret testi' if test == 'sign' else 'Wilcoxon işaretli sıralar'
    steps = [
        step('Veri yüklendi: tek değişken, her satır bir gözlem. Önce Değişken Görünümü\'nde ölçünün "Ölçek" olduğunu kontrol edin.'),
        step(f'{NONPAR}Tek Örneklem Konum Testleri. "{varlabel or varname}" değişkenini Test listesine taşıyın; '
             f'Test değeri = {mu}, Alternatif = {dict(two="iki yönlü (≠)", greater="büyük (>)", less="küçük (<)")[alt]}, '
             f'güven düzeyi = {1 - alpha:.2f}, test = {tname}.',
             'np_one_sample', 'Diyaloğu aç', vars=[varname], tests=tests, mu=mu, alternative=alt, conf=round(1 - alpha, 4), exact=exact),
        step('Test İstatistikleri tablosunda p değerini α ile karşılaştırın: p < α ise H0 reddedilir.'),
    ]
    I.append(item(f'u1_s{n}', f'Soru {n} · {tname}', text, steps, section=sec1, h0=h0, h1=h1, alpha=alpha,
                  dataset=key, code=rc(u1code.get(str(n), '')), notes=extra_notes))

onesample(1, '', 'Bir tedavi yönteminin hastaları iyileştirme sürelerine ilişkin ortancanın 30 günden fazla olduğu iddia edilmektedir. Bu amaçla seçilen 8 hastanın iyileşme süreleri aşağıdaki gibidir. %95 güven düzeyinde iddianın doğruluğunu işaret testi ile test ediniz.\n\nGün: 32 65 27 34 66 40 36 52',
          [32, 65, 27, 34, 66, 40, 36, 52], 'gun', 'İyileşme süresi (gün)', 30, 'greater', 'sign', 0.05, 'θ = 30', 'θ > 30')
onesample(2, '', 'Çürüme derecesi ve konumları aynı olan dişlere yapılan dolguların dayanma süresine ilişkin medyanın 100 aydan küçük olduğu öne sürülmektedir. Rasgele seçilen bu özellikteki 9 hastadaki dolguların dayanma süreleri aşağıdadır. %99 güven düzeyinde iddianın doğruluğunu işaret testi ile test ediniz.\n\nXi: 110 85 43 60 47 30 150 80 48',
          [110, 85, 43, 60, 47, 30, 150, 80, 48], 'sure', 'Dayanma süresi (ay)', 100, 'less', 'sign', 0.01, 'θ = 100', 'θ < 100')
onesample(3, '', 'H0: θ = 3.5 hipotezini H1: θ ≠ 3.5 hipotezine karşı test etmek için ilgili kitleden 10 büyüklüğünde örneklem seçilerek aşağıdaki değerler ölçülmüştür. Alternatif hipotezi α = 0.05 yanılma düzeyinde işaret testi ile test ediniz.\n\nXi: 1.80 3.30 5.65 2.25 2.50 3.10 2.75 3.25 2.70 3.00',
          [1.80, 3.30, 5.65, 2.25, 2.50, 3.10, 2.75, 3.25, 2.70, 3.00], 'x', 'Ölçüm', 3.5, 'two', 'sign', 0.05, 'θ = 3.5', 'θ ≠ 3.5')
onesample(4, '', 'Bir kütüphaneye 26 günde gelen kişi sayısı kaydedilmiştir. Ortalama 20 kişiden az geldiği iddiasını α = 0.05 yanılma düzeyinde işaret testi ile test ediniz.\n\nXi: 10 9 12 18 21 9 11 12 14 25 12 7 13 15 22 8 9 12 23 26 15 10 8 9 13 10',
          [10, 9, 12, 18, 21, 9, 11, 12, 14, 25, 12, 7, 13, 15, 22, 8, 9, 12, 23, 26, 15, 10, 8, 9, 13, 10], 'kisi', 'Günlük kişi sayısı', 20, 'less', 'sign', 0.05, 'θ = 20', 'θ < 20',
          ['Soruda "ortalama" deniyor ama işaret testi ortancayı (medyanı) test eder; hipotezi θ (ortanca) ile yazın.'])
onesample(5, '', 'Bir kitapçı 10 gün süresince sattığı kitapların sayısını aşağıdaki gibi kaydetmiştir. Bir önceki kitap satış sayısının ortancasının 17 olduğu bilindiğine göre mevcut satışın ortancasının 17\'den az olup olmadığını Wilcoxon işaret sıra sayıları testi ile α = 0.05 yanılma düzeyinde test ediniz.\n\nXi: 21 18 11 14 10 5 20 9 10 12',
          [21, 18, 11, 14, 10, 5, 20, 9, 10, 12], 'satis', 'Günlük satış', 17, 'less', 'wilcoxon', 0.05, 'θ = 17', 'θ < 17', exact=True)
onesample(6, '', 'Bir sektörde aylık gelire ilişkin medyanın 1200 TL\'den büyük olduğu iddia edilmektedir. Rasgele seçilen 12 gözlem üzerinden elde edilen aylık gelire ilişkin veri aşağıdadır. α = 0.05 yanılma düzeyinde Wilcoxon işaret sıra sayıları testi ile iddiayı test ediniz.\n\nXi: 1210 1196 1195 1220 1260 1245 1211 1244 1201 1279 1295 1310',
          [1210, 1196, 1195, 1220, 1260, 1245, 1211, 1244, 1201, 1279, 1295, 1310], 'gelir', 'Aylık gelir (TL)', 1200, 'greater', 'wilcoxon', 0.05, 'θ = 1200', 'θ > 1200', exact=True)
onesample(7, '', 'H0: θ = 107 hipotezini H1: θ ≠ 107 hipotezine karşı test etmek için ilgili kitleden 13 büyüklüğünde örneklem seçilerek aşağıdaki değerler ölçülmüştür. Alternatif hipotezi α = 0.05 yanılma düzeyinde Wilcoxon işaret sıra sayıları testi ile test ediniz.\n\nXi: 99 100 90 94 135 108 111 119 104 127 109 117 126',
          [99, 100, 90, 94, 135, 108, 111, 119, 104, 127, 109, 117, 126], 'x', 'Ölçüm', 107, 'two', 'wilcoxon', 0.05, 'θ = 107', 'θ ≠ 107', exact=True)
onesample(8, '', 'Otizmli 28 çocuk 3 saat boyunca izlenmiş ve her çocuğun tekrarlayan davranışta geçirdiği süre miktarı dakika cinsinden kaydedilmiştir. Bu sürenin 30\'dan büyük olduğu iddiasını %95 güven düzeyinde Wilcoxon işaret sıra sayıları testi ile araştırınız.\n\nXi: 25 29 15 31 27 24 27 29 30 32 20 15 32 30 17 36 20 32 26 33 32 32 30 35 23 28 29 14',
          [25, 29, 15, 31, 27, 24, 27, 29, 30, 32, 20, 15, 32, 30, 17, 36, 20, 32, 26, 33, 32, 32, 30, 35, 23, 28, 29, 14], 'sure', 'Süre (dk)', 30, 'greater', 'wilcoxon', 0.05, 'θ = 30', 'θ > 30',
          ['Veride 30\'a eşit ve kendi aralarında bağlı değerler var; kesin (exact) p hesaplanamaz, normal yaklaşım kullanılır (hocanın kodunda exact=FALSE).'])

# Soru 9 — runs (docx verisi)
s9 = [105, 108, 116, 119, 80, 92, 96, 142, 145, 96, 98, 115, 122, 136, 127, 65, 69, 72, 141, 146, 133, 98, 96, 122, 129, 160, 162, 154, 91, 88]
D['u1_s9'] = ds('Uygulama1_Soru9', [('x', 'Gözlem', 'scale', s9)])
I.append(item('u1_s9', 'Soru 9 · Seriler (rasgelelik) testi',
    'n = 30 birimlik bir örneklem verisinin ortalamadan sapmalarının rasgele olup olmadığını α = 0.05 yanılma düzeyinde araştırınız.\n\nXi: ' + ' '.join(map(str, s9)),
    [step('Veri sırası önemlidir: satırlar ölçüm sırasıyla girildi, sıralamayın.'),
     step(f'{NONPAR}Seriler (Runs) Testi. "x" değişkenini taşıyın, kesim noktası = Ortalama.', 'runs', 'Diyaloğu aç', vars=['x'], cut='mean'),
     step('Test tablosunda seri sayısı, Z ve p değerine bakın.')],
    section=sec2, h0='Ortalamadan sapmalar rasgeledir.', h1='Ortalamadan sapmalar rasgele değildir.', alpha=0.05, dataset='u1_s9',
    code=rc(u1code.get('9', '')),
    notes=['Dikkat: hocanın R kodundaki veri, soru metnindeki veriden farklı (kodda son değerler "…129 160 65 69 72 141 146" olarak kopyalanmış; soruda "…129 160 162 154 91 88"). Bu paket soru metnindeki veriyi kullanır; sonuç SPSS notlarındaki Örnek 2 ile aynıdır.', 'SPSS seriler testinde süreklilik düzeltmesi yapar (p = 0.098); tseries::runs.test yapmaz (p = 0.066). Diyalogdaki "Süreklilik düzeltmesi" seçeneğiyle ikisini de görebilirsiniz.'],
    expected=[('SPSS notları (Örnek 2) p', '0.098')]))

s10 = [12, 13, 12, 11, 5, 2, -1, 2, -1, 3, 2, -6, -7, -7, -12, -9, 6, 7, 10, 6, 1, 1, 3, 7, -2, -6, 6, 5, 2, 1]
D['u1_s10'] = ds('Uygulama1_Soru10', [('fark', 'Normalden fark (°C)', 'scale', s10)])
I.append(item('u1_s10', 'Soru 10 · Seriler testi (kesim 0)',
    '2015 yılı Ekim ayına ilişkin Ankara\'nın günlük sıcaklık değerleri ölçülmüş ve normal sıcaklık değerlerinden farkları bulunmuştur. Normal sıcaklık değerlerine göre negatif ve pozitif olarak belirlenen fark değerlerinin rasgele olup olmadığını %5 yanılma düzeyinde test ediniz.\n\nSıcaklık: ' + ' '.join(map(str, s10)),
    [step(f'{NONPAR}Seriler (Runs) Testi. "fark" değişkenini taşıyın; kesim noktası = Özel değer, değer = 0 (pozitif / negatif ayrımı).', 'runs', 'Diyaloğu aç', vars=['fark'], cut='custom', cut_value=0),
     step('Aynı testi süreklilik düzeltmesi KAPALI çalıştırın: hocanın R kodundaki tseries::runs.test bu şekilde hesaplar.', 'runs', 'Düzeltmesiz çalıştır', vars=['fark'], cut='custom', cut_value=0, continuity=False)],
    section=sec2, h0='Pozitif ve negatif farklar rasgele dağılmıştır.', h1='Rasgele dağılmamıştır.', alpha=0.05, dataset='u1_s10',
    code=rc(u1code.get('10', '')),
    notes=['Dikkat — sonuç yönteme göre değişiyor: SPSS (süreklilik düzeltmeli) p = 0.068 → H0 reddedilemez; hocanın R kodu (tseries, düzeltmesiz) p = 0.040 → H0 reddedilir. Hangi yöntemin istendiğini hocaya sorun; iki sonucu da raporlamak en güvenlisi.'],
    expected=[('SPSS (düzeltmeli) p', '0.068'), ('R tseries::runs.test p', '0.040')]))

# Soru 11 — Poisson uyum
f11 = [44, 64, 48, 23, 12, 5, 2, 1, 1]
D['u1_s11'] = ds('Uygulama1_Soru11', [('leke', 'Leke sayısı', 'scale', list(range(9))),
                                       ('leke_grup', 'Leke sayısı (5+ birleşik)', 'ordinal', [min(v, 5) for v in range(9)], {0: '0', 1: '1', 2: '2', 3: '3', 4: '4', 5: '5 ve üzeri'}),
                                       ('frekans', 'Hasta sayısı (fi)', 'scale', f11)])
D['u1_s11']['weightVar'] = 'frekans'
I.append(item('u1_s11', 'Soru 11 · Ki-kare uyum iyiliği (Poisson)',
    '200 kişilik bir hasta grubunun akciğerlerindeki leke sayıları aşağıda verilmiştir. Bu sayıların Poisson dağılımına uyup uymadığını 0.05 anlamlılık düzeyinde ki-kare testi ile test ediniz.\n\nLeke sayısı: 0 1 2 3 4 5 6 7 8\nfi: 44 64 48 23 12 5 2 1 1',
    [step('Veri, sorudaki frekans tablosu olarak girildi (9 satır). Veri → Olguları Ağırlıklandır ile "frekans" ağırlık yapıldı (pakette hazır; durum çubuğunda "Ağırlık: frekans" görünür). Böylece her satır fi kadar hasta sayılır, toplam N = 200. "leke_grup" değişkeninde 5 ve üzeri tek kategoride birleştirildi (beklenen frekans < 5 olmasın diye).'),
     step('λ tahmini: Analiz → Betimsel İstatistikler → Betimseller ile "leke" ortalaması = 1.645. Beklenen oranlar Poisson(1.645) olasılıklarıdır: 0.193, 0.318, 0.261, 0.143, 0.059 ve kalan 0.026.',
          'descriptives', 'Ortalamayı bul', vars=['leke']),
     step(f'{NONPAR}Ki-Kare Uyum İyiliği. "leke_grup"u taşıyın, beklenen oranlar = 0.193, 0.318, 0.261, 0.143, 0.059, 0.026; veriden tahmin edilen parametre sayısı = 1 (λ).',
          'chisq_gof', 'Diyaloğu aç', vars=['leke_grup'], expected='0.193, 0.318, 0.261, 0.143, 0.059, 0.026', est_params=1)],
    section=sec3, h0='Leke sayıları Poisson dağılımına uyar.', h1='Uymaz.', alpha=0.05, dataset='u1_s11',
    code=rc(u1code.get('11', '')),
    notes=['Serbestlik derecesi: kategori sayısı − 1 − tahmin edilen parametre = 6 − 1 − 1 = 4. Hocanın R kodundaki chisq.test(…, p = p) λ\'nın veriden tahmin edildiğini bilmez ve sd = 5 kullanır (p = 0.419). Doğru sd = 4 ile p yeniden hesaplanmalıdır; χ² istatistiği her iki durumda 4.97\'dir.'],
    expected=[('χ² (her iki yöntem)', '4.973'), ('Doğru sd = 4, p', '0.290'), ('Hocanın kodu: sd = 5, p', '0.419')]))

s12 = [10.2, 10.4, 11.3, 11.5, 12.6, 13, 13.3, 13.6, 14.6, 14.8]
D['u1_s12'] = ds('Uygulama1_Soru12', [('sure', 'Muayene süresi (dk)', 'scale', s12)])
I.append(item('u1_s12', 'Soru 12 · Kolmogorov-Smirnov ve Cramér-von Mises',
    'Bir araç muayene istasyonunda, muayene zamanının 10 ve 15 dk limitleri ile düzgün (uniform) dağılıma uyduğu düşünülmektedir. İstasyondan alınan 10 genişliğinde örneklemin uniform dağılımlı bir kitleden çekilip çekilmediğini %5 yanılma düzeyinde Kolmogorov-Smirnov ve Cramér-von Mises testleri ile araştırınız.\n\nx: ' + ' '.join(map(str, s12)),
    [step(f'{NONPAR}Tek Örneklem Kolmogorov-Smirnov. "sure"yi taşıyın; dağılım = Düzgün, parametreler = 10, 15 (veriden tahmin edilmez, soruda verilmiş); Cramér-von Mises testini de işaretleyin.',
          'ks_one', 'Diyaloğu aç', vars=['sure'], dist='uniform', params='10, 15', cvm=True, lilliefors=False)],
    section=sec3, h0='Veriler U(10, 15) dağılımına uyar.', h1='Uymaz.', alpha=0.05, dataset='u1_s12',
    code=rc(u1code.get('12', ''))))

# SPSS notları — çözümlü örnekler (tek örneklem)
e1 = [10, 65, 27, 34, 66, 40, 36, 200]
D['u1_ornek1'] = ds('SPSS_Ornek1', [('gun', 'İyileşme süresi (gün)', 'scale', e1)])
I.insert(0, item('u1_ornek1', 'Örnek 1 · Normallik + tek örneklem Wilcoxon (SPSS notu)',
    'Bir tedavi yönteminin hastaları iyileştirme sürelerine ilişkin ortancanın 30 gün olduğu iddia edilmektedir. Bu amaçla seçilen 8 hastanın iyileşme süreleri aşağıdaki gibidir. %95 güven düzeyinde iddianın doğruluğunu test ediniz.\n\nGün: 10 65 27 34 66 40 36 200',
    [step('Adım 1 — Normallik: Analiz → Betimsel İstatistikler → Keşfet. "gun"u Bağımlı listesine taşıyın, Normallik testleri açık. (SPSS: Analyze → Descriptive Statistics → Explore → Plots → Normality plots with tests.)',
          'explore', 'Diyaloğu aç', dv=['gun'], normality=True, boxplot=True),
     step('n = 8 < 50 olduğu için Shapiro-Wilk sonucuna bakılır. p < 0.05 → normallik sağlanmıyor → parametrik olmayan test.'),
     step(f'Adım 2 — {NONPAR}Tek Örneklem Konum Testleri: test değeri 30, iki yönlü, Wilcoxon. (SPSS: Analyze → Nonparametric Tests → One Sample → Settings → "Compare median to hypothesized (Wilcoxon signed-rank test)".)',
          'np_one_sample', 'Diyaloğu aç', vars=['gun'], tests=['wilcoxon'], mu=30, alternative='two', conf=0.95, exact=False)],
    section=sec1, kind='ornek', h0='θ = 30', h1='θ ≠ 30', alpha=0.05, dataset='u1_ornek1',
    expected=[('Lilliefors (K-S) p', '0.009'), ('Shapiro-Wilk p', '0.003'), ('Wilcoxon (asimptotik) p', '0.093')],
    answer='Shapiro-Wilk p = 0.003 < 0.05 → veriler normal dağılmıyor. Wilcoxon işaretli sıra sayıları testi p = 0.093 > 0.05 → H0 reddedilemez; ortancanın 30 olduğu %95 güvenle söylenebilir.'))
I.insert(1 + 7 + 1, item('u1_ornek2', 'Örnek 2 · Rasgelelik testi (SPSS notu)',
    'n = 30 birimlik bir örneklem verisinin ortalamadan sapmalarının rasgele olup olmadığını α = 0.05 yanılma düzeyinde araştırınız. (Veri, Uygulama 1 Soru 9 ile aynıdır.)',
    [step(f'{NONPAR}Seriler (Runs) Testi, kesim noktası = Ortalama. (SPSS: Analyze → Nonparametric Tests → One Sample → Settings → Runs test → Options: Sample mean.)',
          'runs', 'Diyaloğu aç', vars=['x'], cut='mean')],
    section=sec2, kind='ornek', h0='Ortalamadan sapmalar rasgeledir.', h1='Rasgele değildir.', alpha=0.05, dataset='u1_s9',
    expected=[('Seriler testi p (SPSS)', '0.098')],
    answer='p = 0.098 > 0.05 → H0 reddedilemez; ortalamadan sapmaların rasgele olduğu %95 güvenle söylenebilir.'))

index.append(pack('ist377-uygulama-1.rders', 'İST377 · Uygulama 1 — Tek Örneklem Testleri',
    'İşaret ve Wilcoxon testleri, seriler (rasgelelik) testi, ki-kare / Kolmogorov-Smirnov / Cramér-von Mises uyum testleri. 12 soru + 2 çözümlü SPSS örneği.', D, I))

# =====================================================================
# UYGULAMA 2 — iki örneklem
# =====================================================================
U2 = os.path.join(X, 'Uygulama 2 R kodu')
u2code = code_sections(os.path.join(U2, 'Uygulama Soruları 2- R Kodlar-.txt'), r'###SORU-([0-9]+(?: ve SORU [0-9]+)?)###')
D, I = {}, []
sA, sB, sC, sD = 'Bağımlı İki Örneklem (İşaret / Wilcoxon / McNemar)', 'Bağımsız İki Örneklem (Mann-Whitney)', 'Yayılım (Siegel-Tukey / Mood)', 'İki Örneklem Kolmogorov-Smirnov'
ALTTR = {'two': 'iki yönlü', 'greater': '1. > 2.', 'less': '1. < 2.'}
HYP_P = {'two': ('İki ölçüm arasında fark yoktur (θd = 0).', 'Fark vardır (θd ≠ 0).'),
         'greater': ('θd = 0', 'θd > 0 (1. ölçüm 2.\'den büyük)'),
         'less': ('θd = 0', 'θd < 0 (1. ölçüm 2.\'den küçük)')}
HYP_I = {'two': ('İki grubun konumları aynıdır.', 'Konumları farklıdır.'),
         'greater': ('İki grubun konumları aynıdır.', '1. grubun değerleri daha büyüktür.'),
         'less': ('İki grubun konumları aynıdır.', '1. grubun değerleri daha küçüktür.')}
MISSING_NOTE = 'Bu sorunun metni ders dosyalarında yoktu (yalnızca R kodu ve veri vardı); görev tanımı hocanın R kodundan çıkarıldı. Soru metni eklenince paket güncellenebilir.'

def paired(n, test, alt, conf, fname, sep=',', cols=None, extra=None):
    head, c = read_txt(os.path.join(U2, fname), sep)
    names = ['x', 'y']
    labels = cols or head
    key = f'u2_s{n}'
    D[key] = ds(f'Uygulama2_Soru{n}', [('x', labels[0], 'scale', c[0]), ('y', labels[1], 'scale', c[1])])
    tname = 'İşaret testi' if test == 'sign' else 'Wilcoxon işaretli sıralar'
    alpha = round(1 - conf, 2)
    I.append(item(key, f'Soru {n} · {tname} (bağımlı)',
        f'Aynı birimler üzerinde iki ölçüm: "{labels[0]}" (1. ölçüm) ve "{labels[1]}" (2. ölçüm). '
        f'İki ölçüm arasındaki farkı {tname.lower()} ile, alternatif hipotez {ALTTR[alt]} olacak şekilde %{int(round(conf*100))} güven düzeyinde test ediniz.',
        [step(f'{NONPAR}İki İlişkili Örneklem. Çift olarak önce "{labels[0]}", sonra "{labels[1]}"i taşıyın; test = {tname}, alternatif = {ALTTR[alt]}; "R çıktısını da göster" açık (hocanın R kodundaki sonuç ayrı tabloda).',
              'np_two_related', 'Diyaloğu aç', pairs=['x', 'y'], tests=[test], alternative=alt, exact=(test == 'wilcoxon'), rstyle=True),
         step('Farklar 1. ölçüm − 2. ölçüm olarak hesaplanır; sıfır farklar teste girmez.')],
        section=sA, h0=HYP_P[alt][0], h1=HYP_P[alt][1], alpha=alpha, dataset=key,
        code=rc(u2code.get(str(n), '')), notes=[MISSING_NOTE] + (extra or [])))

paired(1, 'sign', 'greater', 0.95, 'soru1.txt', ';')
paired(2, 'sign', 'less', 0.95, 'soru2.txt')
paired(3, 'sign', 'two', 0.90, 'soru3.txt')
paired(4, 'sign', 'two', 0.95, 'soru4.txt', cols=['Tedaviden önce', 'Tedaviden sonra'])
paired(5, 'wilcoxon', 'greater', 0.95, 'soru5.txt')
paired(6, 'wilcoxon', 'less', 0.95, 'soru6.txt')
paired(7, 'wilcoxon', 'two', 0.95, 'soru7.txt')
paired(8, 'wilcoxon', 'greater', 0.95, 'soru8.txt', cols=['2. tür', '3. tür'])

# Soru 9 McNemar: matrix(c(78,14,9,12),nrow=2) → [1,1]=78 [2,1]=14 [1,2]=9 [2,2]=12
lab = {1: 'Başarılı', 2: 'Başarısız'}
D['u2_s9'] = ds('Uygulama2_Soru9', [('tirmanis1', '1. tırmanış', 'nominal', [1, 2, 1, 2], lab), ('tirmanis2', '2. tırmanış', 'nominal', [1, 1, 2, 2], lab),
                                    ('frekans', 'Kişi sayısı', 'scale', [78, 14, 9, 12])])
D['u2_s9']['weightVar'] = 'frekans'
I.append(item('u2_s9', 'Soru 9 · McNemar testi',
    'Aynı kişilerin iki tırmanış denemesindeki başarı durumu aşağıdaki 2×2 tabloda verilmiştir. İki deneme arasında başarı oranının değişip değişmediğini McNemar testi ile %5 yanılma düzeyinde test ediniz.\n\n'
    '                     2. tırmanış\n1. tırmanış      Başarılı  Başarısız\n  Başarılı            78         9\n  Başarısız          14        12',
    [step('Tablo 4 satır olarak girildi (her hücre bir satır + "frekans"). Veri → Olguları Ağırlıklandır ile "frekans" ağırlık yapıldı (pakette hazır), toplam N = 113. Kendi tablonuzu girmek için: Veri → Tablodan Veri Gir.'),
     step('Önce tabloyu görün: Analiz → Betimsel İstatistikler → Çapraz Tablolar (satır: 1. tırmanış, sütun: 2. tırmanış).', 'crosstabs', 'Tabloyu göster', row=['tirmanis1'], col=['tirmanis2']),
     step(f'{NONPAR}İki İlişkili Örneklem. Çift: 1. tırmanış, 2. tırmanış; test = McNemar.', 'np_two_related', 'Diyaloğu aç', pairs=['tirmanis1', 'tirmanis2'], tests=['mcnemar'], rstyle=True)],
    section=sA, h0='İki denemede başarı oranı aynıdır.', h1='Farklıdır.', alpha=0.05, dataset='u2_s9',
    code=rc(u2code.get('9', '')),
    notes=[MISSING_NOTE, 'Hocanın kodu süreklilik düzeltmesiz χ² = (14 − 9)² / (14 + 9) = 1.087 kullanır (p = 0.297). SPSS McNemar\'da küçük uyumsuz hücre sayısında kesin binom p değeri verir; iki sonucu karşılaştırın.'],
    expected=[('Hocanın kodu χ² (düzeltmesiz)', '1.087'), ('p', '0.297')]))

def indep(n, tests, alt, fname, title, labs=('A', 'B'), levels=None, section=sB, extra=None, conf=0.95):
    head, c = read_txt(os.path.join(U2, fname))
    key = f'u2_s{n}'
    D[key] = ds(f'Uygulama2_Soru{n}', long_two(c[0], c[1], head[0], head[1]))
    tn = {'mw': 'Mann-Whitney U', 'siegel': 'Siegel-Tukey', 'mood': 'Mood', 'ks': 'Kolmogorov-Smirnov'}[tests[0]]
    lv = f'{head[1]}, {head[0]}' if levels == '2, 1' else f'{head[0]}, {head[1]}'
    first = lv.split(', ')[0]
    opts = dict(dv=['deger'], group=['grup'], levels=lv, tests=tests, alternative=alt, rstyle=True)
    if tests[0] == 'mw': opts['exact'] = True
    I.append(item(key, f'Soru {n} · {title}',
        f'İki bağımsız örneklem: "{head[0]}" ve "{head[1]}". {tn} testi ile, alternatif hipotez {ALTTR[alt].replace("1.", first).replace("2.", head[1] if first == head[0] else head[0])} olacak şekilde %{int(round(conf*100))} güven düzeyinde test ediniz.',
        [step('Veri SPSS biçimine çevrildi: tüm değerler tek sütunda ("deger"), hangi örneklemden geldiği "grup" sütununda (1, 2).'),
         step(f'{NONPAR}İki Bağımsız Örneklem. Test değişkeni = deger, gruplama = grup, gruplar = {lv} (ilk yazılan grup "1." kabul edilir); "R çıktısını da göster" açık; test = {tn}, alternatif = {ALTTR[alt]}.',
              'np_two_independent', 'Diyaloğu aç', **opts)],
        section=section, h0=HYP_I[alt][0] if section != sC else 'İki grubun yayılımları aynıdır.',
        h1=HYP_I[alt][1] if section != sC else {'two': 'Yayılımları farklıdır.', 'greater': f'{first} grubunun yayılımı daha büyüktür.', 'less': f'{first} grubunun yayılımı daha küçüktür.'}[alt],
        alpha=round(1 - conf, 2), dataset=key, code=rc(u2code.get(str(n), '') or u2code.get(f'{n} ve SORU {n+1}', '')), notes=[MISSING_NOTE] + (extra or [])))

indep(10, ['mw'], 'less', 'soru10.txt', 'Mann-Whitney U (sol kuyruk)')
indep(11, ['mw'], 'greater', 'soru11.txt', 'Mann-Whitney U (sağ kuyruk)')
indep(12, ['mw'], 'two', 'soru12.txt', 'Mann-Whitney U (iki yönlü)')
indep(13, ['mw'], 'two', 'soru13.txt', 'Mann-Whitney U (iki yönlü)')
indep(14, ['siegel'], 'greater', 'soru14.txt', 'Siegel-Tukey', section=sC)
indep(15, ['siegel'], 'greater', 'soru15.txt', 'Siegel-Tukey (Y grubu önce)', levels='2, 1', section=sC,
      extra=['Hocanın notu: "R\'da her iki grup için sıra sayısı en küçük olan grup sonucunu veriyor" — bu yüzden kodda Y önce yazılmış. R-Ders\'te aynı etki için Gruplar kutusuna önce Y yazıldı ("Y, X"). Soru 16 aynı veride iki yönlü testtir: alternatifi "iki yönlü" yapıp tekrar çalıştırın.'])
indep(18, ['mood'], 'less', 'soru18.txt', 'Mood (sol kuyruk)', section=sC)
indep(19, ['mood'], 'greater', 'soru19.txt', 'Mood (sağ kuyruk)', section=sC)
indep(20, ['mood'], 'two', 'soru20.txt', 'Mood (iki yönlü)', section=sC)
indep(22, ['ks'], 'two', 'soru22.txt', 'İki örneklem Kolmogorov-Smirnov', section=sD)

# SPSS notları örnekleri
once = [82, 81, 80, 68, 70, 71, 68, 67, 66, 61]; sonra = [65, 50, 62, 50, 65, 66, 62, 60, 59, 50]
D['u2_ornek1'] = ds('SPSS_Ornek_Bagimli', [('once', 'Önce', 'scale', once), ('sonra', 'Sonra', 'scale', sonra),
                                           ('fark', 'Fark (önce − sonra)', 'scale', [a - b for a, b in zip(once, sonra)])])
I.insert(0, item('u2_ornek1', 'Örnek 1 · Zayıflama rejimi (bağımlı, SPSS notu)',
    'Rasgele seçilen 10 kadının ağırlıkları (X) ölçülmüş, daha sonra bu 10 kadına bir zayıflama rejimi 4 ay boyunca uygulanmıştır. Zayıflama rejiminden sonra ölçülen ağırlıklarla (Y) birlikte veri kümesi aşağıda verilmiştir. %95 güven düzeyinde rejimin etkili olup olmadığını Wilcoxon işaretli sıra sayıları testi ile test ediniz.\n\nÖnce: ' + ' '.join(map(str, once)) + '\nSonra: ' + ' '.join(map(str, sonra)),
    [step('Adım 1 — Fark değişkeni: Dönüştür → Değişken Hesapla ile fark = once − sonra (pakette hazır geldi: "fark").'),
     step('Adım 2 — Farkların normalliği: Analiz → Betimsel İstatistikler → Keşfet, "fark" Bağımlı listesine.', 'explore', 'Diyaloğu aç', dv=['fark'], normality=True),
     step(f'Adım 3 — {NONPAR}İki İlişkili Örneklem: çift (önce, sonra), Wilcoxon + İşaret testi. (SPSS: Analyze → Nonparametric Tests → Legacy Dialogs → 2 Related Samples.)',
          'np_two_related', 'Diyaloğu aç', pairs=['once', 'sonra'], tests=['wilcoxon', 'sign'], alternative='two')],
    section=sA, kind='ornek', h0='Öncesi ve sonrası arasında fark yoktur.', h1='Fark vardır.', alpha=0.05, dataset='u2_ornek1',
    expected=[('Shapiro-Wilk (fark) p', '0.041'), ('Wilcoxon p', '0.005'), ('İşaret testi p', '0.002')],
    answer='Farklar normal dağılmıyor (S-W p = 0.041). Wilcoxon p = 0.005 ve işaret testi p = 0.002 < 0.05 → H0 reddedilir; öncesi ve sonrası arasında fark vardır, rejim etkilidir.'))
A = [20, 10, 18, 25, 32]; B = [90, 28, 29, 36, 40, 42]
D['u2_ornek2'] = ds('SPSS_Ornek_MannWhitney', long_two(A, B, '1. yöntem', '2. yöntem', 'Puan'))
I.insert(9 + 1, item('u2_ornek2', 'Örnek 2 · Yabancı dil yöntemleri (Mann-Whitney, SPSS notu)',
    'Rasgele seçilen 11 öğrenciden 5 tanesine birinci yöntem ile, 6 tanesine ikinci yöntem ile yabancı dil eğitimi verilmiştir. Bu öğrencilerin genel bir testten aldıkları puanlar aşağıdadır. Birinci ve ikinci yöntem arasında başarı bakımından fark olup olmadığını Mann-Whitney testi ile %95 güven düzeyinde test ediniz.\n\nAi: 20 10 18 25 32\nBi: 90 28 29 36 40 42',
    [step('Adım 1 — Her grubun normalliği: Analiz → Betimsel İstatistikler → Keşfet, Bağımlı = deger, Faktör = grup.', 'explore', 'Diyaloğu aç', dv=['deger'], factor=['grup'], normality=True),
     step(f'Adım 2 — {NONPAR}İki Bağımsız Örneklem: deger / grup (1. yöntem, 2. yöntem), Mann-Whitney U, kesin p açık. (SPSS: Legacy Dialogs → 2 Independent Samples → Exact.)',
          'np_two_independent', 'Diyaloğu aç', dv=['deger'], group=['grup'], levels='1. yöntem, 2. yöntem', tests=['mw'], alternative='two', exact=True)],
    section=sB, kind='ornek', h0='İki yöntem arasında başarı bakımından fark yoktur.', h1='Fark vardır.', alpha=0.05, dataset='u2_ornek2',
    expected=[('Shapiro-Wilk 1. yöntem p', '0.988'), ('Shapiro-Wilk 2. yöntem p', '0.009'), ('Sıra ortalamaları', '3.40 / 8.17'),
              ('Asimptotik p', '0.018'), ('Kesin p', '0.017')],
    answer='n = 11 < 25 olduğu için kesin p yorumlanır: p = 0.017 < 0.05 → H0 reddedilir. Sıra ortalamaları (8.17 > 3.40) ikinci yöntemin daha başarılı olduğunu gösterir.'))

index.append(pack('ist377-uygulama-2.rders', 'İST377 · Uygulama 2 — İki Örneklem Testleri',
    'Bağımlı örneklemler (işaret, Wilcoxon, McNemar), bağımsız örneklemler (Mann-Whitney), yayılım testleri (Siegel-Tukey, Mood) ve iki örneklem Kolmogorov-Smirnov. 19 soru + 2 çözümlü SPSS örneği.', D, I))

# =====================================================================
# UYGULAMA 3 — k örneklem + ilişki
# =====================================================================
U3 = os.path.join(X, 'Uygulama 3 R Kodu')
u3raw = code_sections(os.path.join(U3, 'Uygulama 3 - R kodları-güncel.txt'), r'#+SORU-(\d+)#+')
D, I = {}, []
k1, k2, k3, k4 = 'k Bağımsız Örneklem (Kruskal-Wallis)', 'k Bağımlı Örneklem (Friedman / Durbin / Cochran)', 'İlişki Katsayıları', ''
lab3 = {1: 'A', 2: 'B', 3: 'C'}

D['u3_s1'] = ds('Uygulama3_Soru1', [('sure', 'İyileşme süresi (gün)', 'scale', [12, 10, 7, 6, 24, 18, 16, 15, 23, 30, 31, 32]),
                                    ('ilac', 'İlaç', 'nominal', [1] * 4 + [2] * 4 + [3] * 4, lab3)])
KW_STEPS = lambda dv, g: [
    step('Grafikle başlayın: Grafikler → Kutu Grafiği (gruplara göre).', 'graph_box', 'Grafiği aç', vars=[dv], group=[g]),
    step(f'{NONPAR}K Bağımsız Örneklem. Test değişkeni = {dv}, gruplama = {g}; Kruskal-Wallis H; İkili karşılaştırmalar açık, yöntem = Nemenyi (hocanın R kodu ile aynı). SPSS\'teki Dunn-Bonferroni sonucunu görmek için yöntemi değiştirip tekrar çalıştırın.',
         'np_k_independent', 'Diyaloğu aç', dv=[dv], group=[g], tests=['kw'], posthoc=True, posthoc_method='nemenyi'),
    step('Önce Kruskal-Wallis p değerine bakın; yalnızca H0 reddedilirse ikili karşılaştırmaları yorumlayın.')]
I.append(item('u3_s1', 'Soru 1 · Kruskal-Wallis', 'Rasgele seçilen 12 hasta yine rasgele 4\'erli 3 gruba ayrılmıştır. Birinci gruptaki hastalar A, ikinci gruptaki hastalar B ve üçüncü gruptaki hastalar C ilacı ile tedavi edilmişlerdir. Tedaviden sonra kaç günde iyileştikleri aşağıda verilmiştir. %95 güven düzeyinde ilaç türlerinin etkilerinin aynı olmadıkları Kruskal-Wallis testi ile söylenebilir mi?\n\nA: 12 10 7 6\nB: 24 18 16 15\nC: 23 30 31 32',
    KW_STEPS('sure', 'ilac'), section=k1, h0='Üç ilacın etkisi aynıdır.', h1='En az bir ilacın etkisi farklıdır.', alpha=0.05, dataset='u3_s1', code=rc(u3raw.get('1', ''))))

a2 = [40.2, 39.4, 48.3, 36.6, 35.8, 40.1, 39.5]; b2 = [38.3, 36.7, 39.8, 30.7, 35.7, 38.2]; c2 = [39.9, 41.3, 40.6, 46.4, 46.9, 48.4, 45.3]
D['u3_s2'] = ds('Uygulama3_Soru2', [('agirlik', 'Yumurta ağırlığı', 'scale', a2 + b2 + c2), ('yem', 'Yem', 'nominal', [1] * 7 + [2] * 6 + [3] * 7, lab3)])
I.append(item('u3_s2', 'Soru 2 · Kruskal-Wallis', 'Aynı cins yumurta tavuğuna 3 farklı yem verilerek yumurta ağırlık artışının incelendiği bir araştırmada, 3 gruptan rasgele seçilen 20 yumurtanın ağırlıkları aşağıdaki gibi bulunmuştur. Gruplar arası fark olup olmadığını Kruskal-Wallis testi ile bulunuz.\n\nA: 40.2 39.4 48.3 36.6 35.8 40.1 39.5\nB: 38.3 36.7 39.8 30.7 35.7 38.2\nC: 39.9 41.3 40.6 46.4 46.9 48.4 45.3',
    KW_STEPS('agirlik', 'yem'), section=k1, h0='Üç yem grubu arasında fark yoktur.', h1='Fark vardır.', alpha=0.05, dataset='u3_s2', code=rc(u3raw.get('2', ''))))

FR_STEP = lambda vars_, ph=True: step(
    f'{NONPAR}K İlişkili Örneklem. Test değişkenleri = {", ".join(vars_)} (her sütun bir tedavi, her satır bir blok); Friedman; ikili karşılaştırmalar açık, yöntem = Nemenyi.',
    'np_k_related', 'Diyaloğu aç', vars=vars_, tests=['friedman'], posthoc=ph, posthoc_method='nemenyi')
WIDE_NOTE = 'Hocanın R kodunda veri "uzun" biçimde (sure ~ tur | yas). SPSS ve R-Ders\'te Friedman için veri "geniş" biçimde girilir: her satır bir blok (yaş grubu), her sütun bir tedavi. Paket veriyi geniş biçimde verir; sonuç aynıdır.'
A3 = [20, 18, 24, 24, 20, 27]; B3 = [14, 12, 18, 20, 21, 24]; C3 = [19, 20, 30, 30, 32, 30]; D3 = [30, 32, 28, 34, 37, 42]
D['u3_s3'] = ds('Uygulama3_Soru3', [('yas', 'Yaş grubu', 'ordinal', [1, 2, 3, 4, 5, 6], {1: '0-9', 2: '10-19', 3: '20-29', 4: '30-39', 5: '40-49', 6: '50+'}),
                                    ('A', 'A ilacı', 'scale', A3), ('B', 'B ilacı', 'scale', B3), ('C', 'C ilacı', 'scale', C3), ('D', 'D ilacı', 'scale', D3)])
I.append(item('u3_s3', 'Soru 3 · Friedman', 'Belli bir hastalığa yakalanmış olan hastalar önce yaş gruplarına ayrılmışlardır: 1. grup 0-9, 2. grup 10-19, 3. grup 20-29, 4. grup 30-39, 5. grup 40-49, 6. grup 50+. Sonrasında bu 6 yaş grubunun her birinden rasgele 4\'er hasta olmak üzere toplam 24 hasta seçilmiştir. Her yaş grubundan örnekleme seçilen hastalar yine rasgele birer tane olmak üzere a, b, c ve d gruplarına konularak a grubundakiler A, b grubundakiler B, c grubundakiler C ve d grubundakiler D ilaçları ile tedavi edilmişlerdir. Hastaların iyileşme süreleri; yaş grupları ve ilaç türlerine göre aşağıdadır. α = 0.01 yanılma düzeyinde ilaç düzeylerinin etkilerinin aynı olmadıkları Friedman testi ile söylenebilir mi?\n\nYaş: 1 2 3 4 5 6\nA: 20 18 24 24 20 27\nB: 14 12 18 20 21 24\nC: 19 20 30 30 32 30\nD: 30 32 28 34 37 42',
    [FR_STEP(['A', 'B', 'C', 'D'])], section=k2, h0='Dört ilacın etkisi aynıdır.', h1='En az birinin etkisi farklıdır.', alpha=0.01, dataset='u3_s3',
    code=rc(u3raw.get('3', '')), notes=[WIDE_NOTE]))

D['u3_s4'] = ds('Uygulama3_Soru4', [('parsel', 'Blok', 'nominal', [1, 2, 3, 4, 5]), ('potasyum', 'Potasyumlu', 'scale', [83, 90, 101, 100, 71]),
                                    ('fosfat', 'Fosfatlı', 'scale', [91, 81, 89, 89, 84]), ('nitrat', 'Nitratlı', 'scale', [96, 83, 95, 94, 80])])
I.append(item('u3_s4', 'Soru 4 · Friedman', 'Buğday verimini arttırmak amacıyla yapılan araştırmada 3 tip gübre kullanılmıştır. Homojen 15 parselin ilk beşine potasyumlu, ikinci beşine fosfatlı ve son beşine nitratlı gübre verilmiştir. Mevsim sonunda elde edilen ürün kg cinsinden aşağıda verilmiştir. %95 güven düzeyinde gübre tipleri arasında verimlilik açısından farklılık olup olmadığını Friedman testi ile araştırınız.\n\nPotasyumlu: 83 90 101 100 71\nFosfatlı: 91 81 89 89 84\nNitratlı: 96 83 95 94 80',
    [FR_STEP(['potasyum', 'fosfat', 'nitrat'], ph=False)], section=k2, h0='Gübre tipleri arasında verim farkı yoktur.', h1='Fark vardır.', alpha=0.05, dataset='u3_s4',
    code=rc(u3raw.get('4', '')), notes=[WIDE_NOTE, 'Hocanın kodunda blok değişkeni 1-5 sırasıyla eşleştirilmiştir (her gübrenin i. parseli aynı blok).']))

# Soru 5 Durbin — soru5.txt: begeni, tur, kisiler (tab)
head, c = read_txt(os.path.join(U3, 'soru5.txt'), '\t')
hd = {h: c[i] for i, h in enumerate(head)}
wide = {t: [None] * 8 for t in range(1, 9)}
for b, t, k in zip(hd['begeni'], hd['tur'], hd['kisiler']): wide[t][k - 1] = b
cols5 = [('kisi', 'Kişi (blok)', 'nominal', list(range(1, 9)))] + [(f'g{t}', f'Gofret {t}', 'scale', wide[t]) for t in range(1, 9)]
D['u3_s5'] = ds('Uygulama3_Soru5', cols5)
I.append(item('u3_s5', 'Soru 5 · Durbin (dengeli tamamlanmamış blok)', 'Gofret üreten bir firma 8 farklı türde gofret üretmektedir. Firma yetkilisi gelecek üretim sezonuna stoklu girebilmek amacıyla 8 rasgele seçilmiş bireye dörder farklı gofret tattırarak beğeni durumlarını 1, 2, 3 ve 4 sembolleri ile göstermelerini istiyor. Aşağıda verilen sonuçlara göre gofret türleri arasında beğenilme yönünden farklılık olup olmadığını %5 yanılma düzeyinde araştırınız.\n\n(Satırlar kişiler, sütunlar gofret türleri; "-" = o kişi o gofreti tatmadı. Tablo veri görünümünde.)',
    [step('Veri görünümünde boş hücreler "tatmadı" demektir; her kişi tam 4 gofret tattı, her gofret 4 kişi tarafından tadıldı (dengeli tamamlanmamış blok).'),
     step(f'{NONPAR}K İlişkili Örneklem. Test değişkenleri = g1 … g8; test = Durbin.', 'np_k_related', 'Diyaloğu aç',
          vars=[f'g{t}' for t in range(1, 9)], tests=['durbin'])],
    section=k2, h0='Gofret türlerinin beğenilme düzeyi aynıdır.', h1='En az birinin beğenilme düzeyi farklıdır.', alpha=0.05, dataset='u3_s5',
    code=rc(u3raw.get('5', '')), notes=['Friedman testi eksik hücre olan satırları atar; burada her satırda eksik var, bu yüzden Durbin testi kullanılır. SPSS\'te Durbin testi menüde yoktur; R-Ders bunu ekler.']))

head, c = read_txt(os.path.join(U3, 'soru6.txt'))
hd = {h: c[i] for i, h in enumerate(head)}
jw = {u: [None] * 15 for u in (1, 2, 3)}
for a, u, kk in zip(hd['aday'], hd['uye'], hd['karar']): jw[u][a - 1] = kk
labk = {0: 'Oynayamaz', 1: 'Oynayabilir'}
D['u3_s6'] = ds('Uygulama3_Soru6', [('aday', 'Aday', 'nominal', list(range(1, 16)))] + [(f'juri{u}', f'Jüri {u}', 'nominal', jw[u], labk) for u in (1, 2, 3)])
I.append(item('u3_s6', 'Soru 6 · Cochran Q', 'Üç spor adamı, milli takıma seçilmesi düşünülen sporculara "milli takımda oynayabilir = 1" ve "milli takımda oynayamaz = 0" şeklinde görüş bildiriyor. 3 spor adamının kararları arasında fark olup olmadığını %5 yanılma düzeyinde test ediniz.\n\nAday: 1-15\nJüri1: 1 0 1 1 0 1 1 0 0 1 0 0 0 0 1\nJüri2: 1 1 1 1 0 0 1 0 0 1 0 1 1 0 1\nJüri3: 1 1 0 1 0 1 1 0 0 0 0 0 1 0 1',
    [step(f'{NONPAR}K İlişkili Örneklem. Test değişkenleri = juri1, juri2, juri3; test = Cochran Q.', 'np_k_related', 'Diyaloğu aç', vars=['juri1', 'juri2', 'juri3'], tests=['cochran'])],
    section=k2, h0='Üç jürinin "oynayabilir" deme oranı aynıdır.', h1='Farklıdır.', alpha=0.05, dataset='u3_s6', code=rc(u3raw.get('6', '')), notes=[WIDE_NOTE.replace('sure ~ tur | yas', 'karar ~ uye | aday').replace('Friedman', 'Cochran Q').replace('yaş grubu', 'aday').replace('tedavi', 'jüri')]))

once7 = [105, 100, 125, 110, 105, 110, 110, 115, 95, 100, 105, 105, 100, 100, 105, 100]
sonra7 = [80, 85, 95, 90, 90, 100, 110, 95, 100, 95, 95, 100, 105, 100, 95, 90]
D['u3_s7'] = ds('Uygulama3_Soru7', [('once', 'Ameliyat öncesi', 'scale', once7), ('sonra', 'Ameliyat sonrası', 'scale', sonra7)])
I.append(item('u3_s7', 'Soru 7 · Spearman rho', '16 hastanın ameliyattan önceki ve sonraki kan basınçları ölçülmüş ve aşağıdaki değerler bulunmuştur. Her iki durum arasındaki Spearman rho ilişki katsayısını bulunuz ve %5 yanılma düzeyinde katsayının önem kontrolünü yapınız.\n\nA.Ö: ' + ' '.join(map(str, once7)) + '\nA.S: ' + ' '.join(map(str, sonra7)),
    [step('Analiz → Korelasyon → İki Değişkenli Korelasyon. once ve sonra; katsayı = Spearman.', 'correlation', 'Diyaloğu aç', vars=['once', 'sonra'], methods=['spearman'], tails='two'),
     step('Elle kontrol (hocanın kodundaki gibi): rs = 1 − 6Σd² / (n(n² − 1)). Veride bağlar olduğu için bu formül, sıralar arası Pearson korelasyonundan (cor.test sonucu) biraz farklı çıkar.')],
    section=k3, h0='ρs = 0', h1='ρs ≠ 0', alpha=0.05, dataset='u3_s7', code=rc(u3raw.get('7', '')),
    expected=[('Spearman rho', '−0.017'), ('p (2 yönlü)', '0.950')]))

D['u3_s8'] = ds('Uygulama3_Soru8', [('x', 'Komisyon x', 'ordinal', [7, 6, 5, 3, 4, 2, 1]), ('y', 'Komisyon y', 'ordinal', [1, 2, 3, 4, 5, 6, 7]), ('z', 'Komisyon z', 'ordinal', [6, 7, 5, 3, 4, 1, 2])])
I.append(item('u3_s8', 'Soru 8 · Kendall tau ve kısmi Kendall', 'Yedi öğrencinin kompozisyon sınavını x, y ve z ile ifade edilen 3 komisyon ayrı ayrı değerlendirerek aşağıdaki sıralamayı yapmıştır. Buna göre ilişki katsayılarını bularak yorumlayınız.\n\nx: 7 6 5 3 4 2 1\ny: 1 2 3 4 5 6 7\nz: 6 7 5 3 4 1 2',
    [step('Analiz → Korelasyon → İki Değişkenli Korelasyon: x, y, z; katsayı = Kendall tau-b.', 'correlation', 'Diyaloğu aç', vars=['x', 'y', 'z'], methods=['kendall'], tails='two'),
     step('Analiz → Korelasyon → Kısmi Korelasyon: değişkenler x, z; kontrol = y; yöntem = Kendall.', 'partial_cor', 'Diyaloğu aç', vars=['x', 'z'], controls=['y'], method='kendall'),
     step('Aynısını y, z için x kontrol edilerek tekrarlayın (hocanın kodundaki ikinci pcor.test).', 'partial_cor', 'İkinci kısmi korelasyon', vars=['y', 'z'], controls=['x'], method='kendall')],
    section=k3, alpha=0.05, dataset='u3_s8', code=rc(u3raw.get('8', '')),
    notes=['τ katsayıları hocanın kodu ile aynıdır. p değerleri farklı görünebilir: R\'ın cor.test\'i bağ olmayan küçük örneklemde KESİN p verir (ör. y–x için p = 0.0028), SPSS ve R-Ders normal yaklaşımla p verir (0.0043). Karar her ikisinde de aynıdır.',
           'Kısmi Kendall tablosunda N satırı gözlem sayısıdır (7); p, ppcor::pcor.test ile aynı normal yaklaşımla hesaplanır.'],
    expected=[('τ(y, x)', '−0.905'), ('τ(y, z)', '−0.714'), ('τ(x, z)', '0.810'), ('Kısmi τ(x, z | y)', '0.548'), ('Kısmi τ(y, z | x)', '0.073')]))

# SPSS notları örnekleri (k örneklem)
a0 = [40.2, 39.4, 48.3, 36.6, 35.8, 40.1, 10.2]
D['u3_ornek1'] = ds('SPSS_Ornek_KW', [('agirlik', 'Yumurta ağırlığı', 'scale', a0 + b2 + c2), ('yem', 'Yem', 'nominal', [1] * 7 + [2] * 6 + [3] * 7, lab3)])
I.insert(0, item('u3_ornek1', 'Örnek 1 · Yem grupları (Medyan + Kruskal-Wallis, SPSS notu)',
    'Aynı cins yumurta tavuğuna 3 farklı yem verilerek yumurta ağırlık artışının incelendiği bir araştırmada, 3 gruptan rasgele seçilen 20 yumurtanın ağırlıkları aşağıdaki gibi bulunmuştur. Gruplar arası fark olup olmadığını Kruskal-Wallis testi ile bulunuz.\n\nA: 40.2 39.4 48.3 36.6 35.8 40.1 10.2\nB: 38.3 36.7 39.8 30.7 35.7 38.2\nC: 39.9 41.3 40.6 46.4 46.9 48.4 45.3',
    [step('Adım 1 — Grup bazında normallik: Keşfet, Bağımlı = agirlik, Faktör = yem.', 'explore', 'Diyaloğu aç', dv=['agirlik'], factor=['yem'], normality=True),
     step(f'Adım 2 — {NONPAR}K Bağımsız Örneklem: Medyan testi + Kruskal-Wallis, ikili karşılaştırmalar (Dunn-Bonferroni = SPSS). (SPSS: Analyze → Nonparametric Tests → Independent Samples → Settings → Median test + Kruskal-Wallis, Multiple comparisons: All pairwise.)',
          'np_k_independent', 'Diyaloğu aç', dv=['agirlik'], group=['yem'], tests=['median', 'kw'], posthoc=True, posthoc_method='dunn')],
    section=k1, kind='ornek', h0='Üç yem arasında fark yoktur.', h1='Fark vardır.', alpha=0.05, dataset='u3_ornek1',
    expected=[('S-W p (A / B / C)', '0.015 / 0.261 / 0.261'), ('Medyan testi p', '0.001'), ('Medyan ikili: B–C / A–C (düz. p)', '0.006 / 0.023'),
              ('Kruskal-Wallis p', '0.008'), ('KW ikili: B–C (düz. p)', '0.008')],
    notes=['Bu örnekteki veri Soru 2\'den farklıdır: A grubunun son değeri 39.5 yerine 10.2.'],
    answer='A grubu normal dağılmıyor (S-W p = 0.015). Kruskal-Wallis p = 0.008 < 0.05 → H0 reddedilir. İkili karşılaştırmada yalnızca B–C farkı anlamlı (düzeltilmiş p = 0.008).'))
D['u3_ornek2'] = D['u3_s3']
I.insert(4, item('u3_ornek2', 'Örnek 2 · İlaçlar ve yaş grupları (Friedman, SPSS notu)',
    'Soru 3 ile aynı veri. SPSS notundaki çözüm: önce her ilacın normalliği, sonra Friedman ve ikili karşılaştırmalar.',
    [step('Adım 1 — Normallik: Keşfet, Bağımlı = A, B, C, D.', 'explore', 'Diyaloğu aç', dv=['A', 'B', 'C', 'D'], normality=True),
     step(f'Adım 2 — {NONPAR}K İlişkili Örneklem: A, B, C, D; Friedman; ikili karşılaştırmalar, yöntem = SPSS (Dunn-Bonferroni). (SPSS: Analyze → Nonparametric Tests → Related Samples → Friedman, Multiple comparisons: All pairwise.)',
          'np_k_related', 'Diyaloğu aç', vars=['A', 'B', 'C', 'D'], tests=['friedman'], posthoc=True, posthoc_method='dunn')],
    section=k2, kind='ornek', h0='Dört ilaç arasında fark yoktur.', h1='Fark vardır.', alpha=0.05, dataset='u3_s3',
    expected=[('S-W p (C ilacı)', '0.023'), ('Friedman p', '0.002'), ('İkili: B–D (düz. p)', '0.002')],
    notes=['SPSS notundaki Yorum 17\'de yazım hatası var: "B ve D ilacı karşılaştırması için p = 0.002 … Bu durumda B ve C ilacı arasında fark olduğu…" — doğrusu B ve D.'],
    answer='Friedman p = 0.002 < 0.05 → H0 reddedilir. İkili karşılaştırmada B ve D ilaçları arasında fark anlamlıdır (düzeltilmiş p = 0.002).'))

index.append(pack('ist377-uygulama-3.rders', 'İST377 · Uygulama 3 — k Örneklem ve İlişki',
    'Kruskal-Wallis, Friedman, Durbin, Cochran Q, Spearman ve Kendall (kısmi dahil). 8 soru + 2 çözümlü SPSS örneği.', D, I))

with open(os.path.join(OUT, 'index.json'), 'w', encoding='utf-8') as f:
    json.dump(index, f, ensure_ascii=False, indent=1)
for e in index: print(e['file'], e['items'])
