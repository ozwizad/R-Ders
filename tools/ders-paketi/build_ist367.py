#!/usr/bin/env python3
"""İST367 Uygulama 1-7 ders paketlerini üretir.
Veri: hocanın .sav dosyaları -> uygulamanın kendi içe aktarıcısı (savtest/dump.ts) -> ist367_data.json.
Kullanım:
  cd /home/claude/rders/app && npx tsx /home/claude/build/savtest/dump.ts      # ist367_data.json'u üretir
  python3 -I /home/claude/build/build_ist367.py [cikti_klasoru]
"""
import json, os, sys, copy

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/rders/app/public/dersler'
RAW = json.load(open(os.path.join(HERE, 'ist367_data.json'), encoding='utf-8'))
COURSE = 'İST367 İstatistiksel Yöntemler II'
os.makedirs(OUT, exist_ok=True)


# ---------- veri yardımcıları ----------
def get(key, name, nominal=(), extra=None):
    """RAW[key]'i kopyala; adı değiştir; verilen değişkenleri nominal yap; ek sütunlar ekle."""
    d = copy.deepcopy(RAW[key])
    d['name'] = name
    for v in d['variables']:
        if v['name'] in nominal: v['measure'] = 'nominal'
    for (vname, label, fn) in (extra or []):
        d['variables'].append({'name': vname, 'type': 'numeric', 'label': label, 'valueLabels': [], 'missing': [],
                               'measure': 'scale', 'decimals': 4, 'width': 8, 'role': 'input'})
        for i, r in enumerate(d['rows']):
            r.append(fn(i, r))
    return d


import math
def extra_u1q2():
    # 17. gözlem = Anacin'in 5. değeri (94.0)
    return [('ln_sicaklik', 'ln(sicaklik)  [Dönüştür → Değişken hesapla: ln(sicaklik)]',
             lambda i, r: round(math.log(r[0]), 4) if r[0] and r[0] > 0 else None),
            ('sicaklik_17siz', 'sicaklik (17. gözlem çıkarıldı)',
             lambda i, r: None if i == 16 else r[0])]


# ---------- içerik yardımcıları ----------
def step(text, analysis=None, label=None, **opts):
    s = {'text': text}
    if analysis:
        s['action'] = {'analysis': analysis, 'opts': opts}
        if label: s['action']['label'] = label
    return s


def item(id, title, text, steps, section=None, h0=None, h1=None, alpha=0.05, dataset=None,
         notes=None, expected=None, answer=None):
    it = {'id': id, 'kind': 'soru', 'title': title, 'text': text.strip(), 'steps': steps}
    if section: it['section'] = section
    if h0: it['hypotheses'] = {'h0': h0, 'h1': h1}
    if alpha is not None: it['alpha'] = alpha
    if dataset: it['dataset'] = dataset
    if notes: it['notes'] = notes
    if expected: it['expected'] = [{'label': a, 'value': b} for a, b in expected]
    if answer: it['answer'] = answer
    return it


INDEX = []


def pack(fname, title, desc, datasets, items):
    p = {'format': 'rders-ders', 'version': 1, 'title': title, 'course': COURSE,
         'author': 'Ders materyalinden derlendi', 'description': desc, 'datasets': datasets, 'items': items}
    with open(os.path.join(OUT, fname), 'w', encoding='utf-8') as f:
        json.dump(p, f, ensure_ascii=False, indent=1)
    INDEX.append({'file': fname, 'title': title, 'course': COURSE, 'description': desc, 'items': len(items)})


# SPSS yolları (parantez içinde, hocanın çözümündeki gibi)
EXP = 'Analiz → Betimsel İstatistikler → Keşfet'
SP_EXP = '(SPSS: Analyze → Descriptive Statistics → Explore → Plots: Normality plots with tests)'
OW = 'Analiz → Ortalamaları Karşılaştır → Tek Yönlü ANOVA'
SP_OW = '(SPSS: Analyze → Compare Means → One-Way ANOVA)'
GLM = 'Analiz → Genel Doğrusal Model → Tek Değişkenli'
SP_GLM = '(SPSS: Analyze → General Linear Model → Univariate)'
VC = 'Analiz → Genel Doğrusal Model → Varyans Bileşenleri'
SP_VC = '(SPSS: Analyze → General Linear Model → Variance Components → Options: ANOVA)'
RM = 'Analiz → Genel Doğrusal Model → Tekrarlı Ölçümler'
SP_RM = '(SPSS: Analyze → General Linear Model → Repeated Measures)'

LILLIE = ('Keşfet çıktısında Kolmogorov-Smirnov (Lilliefors) p değeri .10–.20 aralığına düşerse R-Ders ile SPSS arasında en çok '
          '0.015 fark görebilirsiniz: SPSS tablo enterpolasyonu, R-Ders Dallal-Wilkinson yaklaşımını kullanır. '
          'p < .10 ve p > .20 (SPSS\'te ".200*") bölgelerinde sayılar aynıdır. Kararı veren Shapiro-Wilk (n < 50) bu farktan etkilenmez.')
MEASURE_FIX = 'Değişken Görünümü\'nde "{v}" ölçeği .sav dosyasında "Scale" olarak kayıtlı; {why} Bu pakette "Nominal" yapıldı. Kendi veride de GLM/ANOVA\'ya sokmadan önce faktörlerin ölçeğini kontrol edin.'


def normality_step(dv, factor, what='her grup için', extra=''):
    o = {'dv': dv}
    if factor: o['factor'] = factor
    where = f', Faktör Listesi = {factor[0]}' if factor else ''
    return step(f'Normallik: {EXP}. Bağımlı Liste = {", ".join(dv)}{where}; "Normallik testleri" işaretli. {what.capitalize()} Shapiro-Wilk p değerine '
                f'bakın (n < 50 olduğu için; n ≥ 50 ise Kolmogorov-Smirnov). {SP_EXP}{(" " + extra) if extra else ""}',
                'explore', 'Normallik testleri', normality=True, **o)


def levene_step(dv, factor, extra_opts=None, text_extra=''):
    return step(f'Varyans homojenliği: {OW}. Bağımlı = {dv}, Faktör = {factor}; "Varyansların homojenliği" işaretli. '
                f'Levene p ≥ α ise varyanslar eşit sayılır. {SP_OW} → Options: Homogeneity of variance test{text_extra}',
                'anova_oneway', 'Levene ve ANOVA', dv=[dv], factor=[factor], homogeneity=True, descriptives=True, **(extra_opts or {}))


# =====================================================================
# SORU METİNLERİ (u1 = u2 aynı üç soru)
# =====================================================================
T_Q1 = ('45 öğrenciye okuyarak, yazarak ve dinleyerek olmak üzere 3 ayrı eğitim metodu tatbik edilmiş ve kurs sonunda aşağıdaki notlar elde edilmiştir. '
        'Öğrenme metotları arasında fark olup olmadığını %5 anlamlılık düzeyinde test ediniz.{ek}\n\n'
        'Okuyarak (1):   77 91 81 84 88 69 68 76 87 78 85 82 80 83 90\n'
        'Dinleyerek (2): 72 76 80 82 74 67 87 81 79 79 68 77 83 88 84\n'
        'Yazarak (3):    57 69 66 74 81 92 78 79 80 69 59 60 74 76 84')
T_Q2 = ('Yapılan bir araştırmada piyasada bulunan 5 farklı ateş düşürücü ilacın hastalar üzerindeki etkisi araştırılmak isteniyor. Bu amaçla seçilen 30 hasta 5 farklı gruba '
        'bölünüyor ve her gruba farklı ilaç veriliyor. İlaç alındıktan bir saat sonra sıcaklıklar Fahrenheit olarak ölçülüyor. Sıcaklığı düşürme etkisi bakımından ilaçlar '
        'arasında fark olup olmadığını %5 anlamlılık düzeyinde test ediniz.{ek}\n\n'
        'Placebo (1):  98.3 98.7 98.1 99.9 96.2 98.6\n'
        'Aspirin (2):  96.0 96.6 95.3 98.1 94.6 96.6\n'
        'Anacin (3):   97.2 97.4 96.9 97.8 94.0 97.0\n'
        'Tylenol (4):  95.1 95.7 94.4 97.2 93.7 95.7\n'
        'Bufferin (5): 96.1 96.5 95.4 98.2 94.5 96.5')
T_Q3 = ('DNA\'sı insan DNA\'sına en çok benzeyen hayvanlardan biri fare olduğundan insan DNA\'sında araştırılmak istenen özellikler bu denek hayvanlarında test edilir. '
        'Bu denek hayvanlarının belirli bir olgunluğa, kiloya ulaşması için farelere 6 farklı diyet türü uygulanmıştır. Bu diyet türlerinin farelere aldırdıkları kilo bakımından '
        'aralarında farklılık olup olmadığı %5 anlamlılık düzeyinde araştırılmak istenmektedir. Bunun için 6 grupta toplam 54 denekli örneklem seçilmiştir. '
        'Verilen bilgilere göre uygun hipotezleri kurarak gerekli istatistiksel analizi gerçekleştiriniz ve sonucu yorumlayınız.{ek}\n\n'
        'Diyet1: 5.32 5.64 7.86 6.02 4.69 6.56 6.88 6.91 6.89\n'
        'Diyet2: 7.19 7.61 7.33 10.80 7.67 7.86 5.86 11.29 6.08\n'
        'Diyet3: 6.86 8.31 12.50 8.38 5.13 7.41 5.53 4.18 5.94\n'
        'Diyet4: 8.42 6.86 8.31 6.88 8.38 7.13 7.41 7.82 7.86\n'
        'Diyet5: 6.85 4.68 5.27 5.28 5.85 5.98 6.74 4.66 6.74\n'
        'Diyet6: 6.72 5.79 6.04 8.01 8.29 6.64 7.85 7.32 7.22')

SEC_OW = 'Tek Yönlü ANOVA'
SEC_PH = 'Tek Yönlü ANOVA ve Çoklu Karşılaştırma'
DATA_STEP = 'Veri hazır: her satır bir gözlem; "{y}" bağımlı değişken, "{g}" grup kodu (değer etiketleriyle). Değişken Görünümü\'nde {g} ölçeğinin "Nominal" olduğunu kontrol edin. (SPSS: Variable View → Values sütunu ile etiketleme.)'

DIYET_NOTE = ('Çözüm PDF\'inin 2. uygulama sayfasında Diyet5 satırı "7.85 4.68 5.27 5.28 5.85 5.98 6.74 6.66 6.74" diye basılmış; soru metni ve .sav dosyası ise '
              '"6.85 4.68 5.27 5.28 5.85 5.98 6.74 4.66 6.74" der. SPSS çıktılarındaki sayılar .sav (soru metni) verisiyle tutar; bu pakette de o veri kullanılır.')


# =====================================================================
# UYGULAMA 1 ve 2 — tek yönlü ANOVA (U2: çoklu karşılaştırma eklenmiş)
# =====================================================================
def ow_s1(uno):
    posthoc = uno == 2
    ek = ' Hangi öğrenme metodunun farklılık yarattığını araştırınız.' if posthoc else ''
    steps = [
        step(DATA_STEP.format(y='notlar', g='egitim') + ' egitim: 1 = okuyarak, 2 = dinleyerek, 3 = yazarak.'),
        normality_step(['notlar'], ['egitim']),
        levene_step('notlar', 'egitim'),
        step('ANOVA tablosu (aynı çıktıda): Gruplar arası KT = 503.244 (sd 2), Gruplar içi KT = 2575.067 (sd 42), F = 4.104. p < α ise H0 reddedilir; '
             'F > F(0.05; 2, 42) ≈ 3.23 olması da aynı sonucu verir.'),
    ]
    if posthoc:
        steps += [
            step(f'Çoklu karşılaştırma (varyanslar eşit olduğu için): {OW} → Post Hoc: LSD ve S-N-K. LSD her çifti ayrı sınar; S-N-K ise grupları homojen alt kümelere ayırır; '
                 f'aynı alt kümedeki yöntemler arasında fark yoktur. {SP_OW} → Post Hoc → LSD, S-N-K',
                 'anova_oneway', 'LSD ve S-N-K', dv=['notlar'], factor=['egitim'], homogeneity=False, posthoc=['lsd', 'snk']),
            step('Dik doğrusal bağıntılar: C1 = 2µ1 − µ2 − µ3 (okuyarak, diğer ikisinin ortalamasına karşı) ve C2 = µ2 − µ3. Katsayı toplamları 0, katsayı çarpımları toplamı da 0 olduğu için '
                 f'bağıntılar diktir. {OW} → Kontrastlar (her satır bir kontrast, ";" ile ayırın: 2, -1, -1; 0, 1, -1). {SP_OW} → Contrasts → Coefficients',
                 'anova_oneway', 'Kontrastlar', dv=['notlar'], factor=['egitim'], homogeneity=False, descriptives=False, contrasts='2, -1, -1; 0, 1, -1'),
        ]
    exp = [('S-W p (okuyarak / dinleyerek / yazarak)', '0.559 / 0.777 / 0.824'),
           ('Levene (sd1, sd2)', '1.931 (2, 42), p = 0.158'),
           ('ANOVA', 'F = 4.104 (2, 42), p = 0.024; KT: 503.244 / 2575.067 / 3078.311')]
    if posthoc:
        exp += [('LSD p (okuyarak–dinleyerek / okuyarak–yazarak / dinleyerek–yazarak)', '0.333 / 0.007 / 0.073'),
                ('LSD fark (okuyarak–yazarak)', '8.067, SH 2.859'),
                ('S-N-K alt kümeleri', '{yazarak 73.20, dinleyerek 78.47} (sig .073) ; {dinleyerek 78.47, okuyarak 81.27} (sig .333)'),
                ('Kontrast 1 (eşit varyans)', 'değer 10.87, SH 4.952, t = 2.194, sd 42, p = 0.034'),
                ('Kontrast 2 (eşit varyans)', 'değer 5.27, SH 2.859, t = 1.842, sd 42, p = 0.073'),
                ('Kontrast 1 / 2 (eşit varyans yok)', 'p = 0.026 (sd 31.808) / p = 0.094 (sd 23.660)')]
    ans = ('Üç grupta da normallik sağlanıyor (S-W p > 0.05) ve Levene p = 0.158 olduğu için varyanslar homojen. ANOVA p = 0.024 < 0.05: öğrenme metotlarının not ortalamaları eşit değil.')
    if posthoc:
        ans += (' Çoklu karşılaştırmada yalnızca okuyarak ile yazarak arasındaki fark anlamlı (LSD p = 0.007): okuyarak öğrenenler yazarak öğrenenlerden ortalama 8 puan yüksek. '
                'Dinleyerek öğrenme her iki alt kümede de yer aldığı için ikisinden de ayrılmıyor. Kontrast 1 anlamlı (p = 0.034): okuyarak öğrenme diğer ikisinin ortalamasından farklı; kontrast 2 anlamsız (p = 0.073).')
    return item(f'u{uno}_s1', 'Soru 1 · Öğrenme metotları', T_Q1.format(ek=ek), steps,
                section=SEC_PH if posthoc else SEC_OW,
                h0='µ1 = µ2 = µ3 (not bakımından öğrenme metotları arasında fark yoktur)', h1='En az bir µj diğerlerinden farklıdır',
                dataset='s1', expected=exp, answer=ans,
                notes=['SPSS çözümünde Levene F değeri F(0.05; 2, 42) tablosunda bulunmadığı için 2 ve 40 serbestlik dereceli tablo değeri (3.23) kullanılmış; R-Ders tam p değerini verir.']
                + (['S-N-K tablosunda "Sig." satırı alt kümedeki grupların p değeridir (hepsinin aynı olduğunu sınar), ikili p değil.'] if posthoc else []))


def ow_s2(uno):
    posthoc = uno == 2
    ek = ' Sıcaklığı düşürme etkisi bakımından hangi ilacın farklılık yarattığını araştırınız.' if posthoc else ''
    steps = [
        step(DATA_STEP.format(y='sicaklik', g='ilac') + ' ilac: 1 = placebo, 2 = aspirin, 3 = anacin, 4 = tylenol, 5 = bufferin. '
             'Pakette iki ek sütun var: ln_sicaklik (ln dönüşümü) ve sicaklik_17siz (17. gözlem eksik). Aşağıdaki ara adımlar bunlarla yapılır.'),
        normality_step(['sicaklik'], ['ilac'], extra='Anacin grubunda S-W p = 0.011 < 0.05: normallik sağlanmıyor.'),
        step('1. yol, logaritmik dönüşüm: Dönüştür → Değişken hesapla… Hedef değişken = ln_sicaklik, ifade = ln(sicaklik). (SPSS: Transform → Compute Variable.) '
             'Paketteki veride bu sütun hazır. Dönüştürülmüş değişkenle normalliği yeniden sınayın.',
             'explore', 'ln_sicaklik için normallik', dv=['ln_sicaklik'], factor=['ilac'], normality=True),
        step('Dönüşüm normalliği düzeltmedi (anacin S-W p = 0.010). Bu yüzden 2. yola, aykırı değer incelemesine geçilir: Kutu grafiğinde (Keşfet çıktısı, "Aykırı değerler" açık) '
             'anacin grubunda 17. gözlem (94.0) uç değer olarak görünür.',
             'explore', 'Aykırı değer incelemesi', dv=['sicaklik'], factor=['ilac'], outliers=True, boxplot=True, normality=False),
        step('17. gözlemi çıkarma: Veri Görünümü\'nde 17. satırın sicaklik hücresini boşaltın ya da Veri → Gözlem seç / Filtre… ile o satırı dışlayın. '
             '(SPSS: Data → Select Cases ya da hücreyi silme.) Pakette sicaklik_17siz sütunu bu hâlidir; normalliği onunla yeniden sınayın. Anacin artık n = 5, S-W p = 0.685.',
             'explore', 'Normallik (17. gözlem çıkarılmış)', dv=['sicaklik_17siz'], factor=['ilac'], normality=True),
        levene_step('sicaklik_17siz', 'ilac'),
        step('ANOVA tablosu (aynı çıktıda): gruplar arası KT = 31.550 (sd 4), gruplar içi KT = 30.172 (sd 24), F = 6.274. F > F(0.05; 4, 24) = 2.78 ve p < α olduğundan H0 reddedilir.'),
    ]
    exp = [('S-W p (placebo / aspirin / anacin / tylenol / bufferin)', '0.453 / 0.892 / 0.011 / 0.892 / 0.824'),
           ('ln dönüşümü sonrası S-W p (anacin)', '0.010 (hâlâ normal değil); placebo 0.437'),
           ('17. gözlem çıkarıldıktan sonra S-W p (anacin, n = 5)', '0.685'),
           ('Levene (17. gözlemsiz)', '0.744 (4, 24), p = 0.571'),
           ('ANOVA (17. gözlemsiz)', 'F = 6.274 (4, 24), p = 0.001; KT: 31.550 / 30.172 / 61.722')]
    if posthoc:
        steps.append(step(f'Placebo kontrol grubu olduğu için Dunnett testi: {OW} → Post Hoc → Dunnett (kontrol = ilk grup, yani placebo; iki yönlü). '
                          f'Diğer dört ilaç placebo ile karşılaştırılır. {SP_OW} → Post Hoc → Dunnett, Control Category: First',
                          'anova_oneway', 'Dunnett (kontrol = placebo)', dv=['sicaklik_17siz'], factor=['ilac'], homogeneity=False,
                          posthoc=['dunnett'], dunnett_control='first'))
        exp += [('Dunnett p (aspirin / anacin / tylenol / bufferin – placebo)', '0.012 / 0.374 / 0.000 / 0.012'),
                ('Dunnett fark ve SH', 'aspirin −2.1000 (0.6473); anacin −1.0400 (0.6789); tylenol −3.0000 (0.6473); bufferin −2.1000 (0.6473)')]
    ans = ('Anacin grubu normal değil (p = 0.011); logaritmik dönüşüm düzeltmedi, 17. gözlem (94.0) aykırı değer olduğu için çıkarılınca normallik sağlandı (p = 0.685). '
           'Levene p = 0.571, varyanslar homojen. ANOVA p = 0.001 < 0.05: ilaçların ortalama sıcaklıkları eşit değil.')
    if posthoc:
        ans += ' Dunnett: placebo ile aspirin, tylenol ve bufferin arasında anlamlı fark var (p < 0.05); anacin ile placebo arasında fark yok (p = 0.374). En büyük düşüş tylenol grubunda (−3.0).'
    return item(f'u{uno}_s2', 'Soru 2 · Ateş düşürücü ilaçlar', T_Q2.format(ek=ek), steps,
                section=SEC_PH if posthoc else SEC_OW,
                h0='µ1 = µ2 = µ3 = µ4 = µ5 (sıcaklığı düşürme bakımından ilaçlar arasında fark yoktur)', h1='En az bir µj diğerlerinden farklıdır',
                dataset='s2', expected=exp, answer=ans,
                notes=['Dönüştür → Değişken hesapla ve Veri → Gözlem seç adımları menüyle yapılır, "Diyaloğu aç" düğmesi yoktur; bu yüzden adımlar metin olarak verildi ve sonucu hazır sütunlarla yeniden sınayan Keşfet düğmeleri eklendi.',
                       'Sorunun hocadaki çözümünde 17. gözlem çıkarıldığı için toplam sd 28 (n = 29) görünür; ln_sicaklik sütununda tüm 30 gözlem durur.', LILLIE])


def ow_s3(uno):
    posthoc = uno == 2
    ek = '' if not posthoc else ' Aldırdıkları kilo bakımından hangi diyet türünün farklılık yarattığını araştırınız.'
    steps = [
        step(DATA_STEP.format(y='kilo', g='diyetturu') + ' diyetturu: 1 = Diyet1 … 6 = Diyet6.'),
        normality_step(['kilo'], ['diyetturu']),
        levene_step('kilo', 'diyetturu', text_extra='. Burada Levene p = 0.028 < 0.05: varyanslar homojen DEĞİL.'),
        step('Normallik sağlanıp varyans homojenliği sağlanmadığında klasik F yerine dayanıklı (robust) testler kullanılır: Welch ve Brown-Forsythe. '
             f'{OW} → Seçenekler → Dayanıklı testler. {SP_OW} → Options → Brown-Forsythe, Welch',
             'anova_oneway', 'Welch ve Brown-Forsythe', dv=['kilo'], factor=['diyetturu'], homogeneity=False, descriptives=False, robust=['welch', 'bf']),
    ]
    exp = [('S-W p (Diyet1 … Diyet6)', '0.844 / 0.066 / 0.300 / 0.201 / 0.214 / 0.758'),
           ('Levene', '2.768 (5, 48), p = 0.028'),
           ('Welch', 'F = 6.232 (5, 21.969), p = 0.001'),
           ('Brown-Forsythe', 'F = 2.917 (5, 24.099), p = 0.034')]
    if posthoc:
        steps.append(step(f'Varyanslar eşit olmadığı için eşit olmayan varyanslı post hoc: {OW} → Post Hoc → Tamhane T2. H0: µi = µj (i ≠ j). {SP_OW} → Post Hoc → Tamhane\'s T2',
                          'anova_oneway', 'Tamhane T2', dv=['kilo'], factor=['diyetturu'], homogeneity=False, descriptives=False, posthoc=['tamhane']))
        exp += [('Tamhane p (Diyet4–Diyet5)', '0.001 (fark 1.89014, SH 0.35731, GA 0.6440 – 3.1363)'),
                ('Tamhane p (Diyet1–Diyet4 / Diyet5–Diyet6)', '0.051 / 0.079 (anlamsız)'),
                ('Anlamlı çift sayısı', '1 (yalnızca Diyet4–Diyet5)')]
    ans = ('Her diyette S-W p > 0.05 (normallik tamam), ama Levene p = 0.028: varyanslar homojen değil. Bu yüzden Welch (p = 0.001) ve Brown-Forsythe (p = 0.034) kullanılır; ikisi de H0\'ı reddeder: '
           'diyetlerin ortalama kiloları eşit değil.')
    if posthoc:
        ans += ' Varyanslar eşit olmadığı için Tamhane T2 kullanıldı ve yalnızca Diyet4 ile Diyet5 arasındaki fark anlamlı çıktı (p = 0.001); Diyet4 daha çok kilo aldırıyor. Diyet1–Diyet4 farkı sınırda ama anlamsız (p = 0.051).'
    notes = ['Levene anlamsız olsaydı klasik ANOVA F değeri yorumlanırdı; burada o tablo yerine robust testler okunur.', LILLIE]
    if posthoc: notes.insert(0, DIYET_NOTE)
    return item(f'u{uno}_s3', 'Soru 3 · Fare diyetleri', T_Q3.format(ek=ek), steps,
                section=SEC_PH if posthoc else SEC_OW,
                h0='µ1 = µ2 = … = µ6 (aldırdıkları kilo bakımından diyetler arasında fark yoktur)', h1='En az bir µj diğerlerinden farklıdır',
                dataset='s3', expected=exp, answer=ans, notes=notes)


for uno in (1, 2):
    D = {'s1': get('u1q1', f'Uygulama{uno}_Soru1'),
         's2': get('u1q2', f'Uygulama{uno}_Soru2', extra=extra_u1q2()),
         's3': get('u1q3', f'Uygulama{uno}_Soru3')}
    items = [ow_s1(uno), ow_s2(uno), ow_s3(uno)]
    if uno == 1:
        pack('ist367-uygulama-1.rders', 'İST367 · Uygulama 1 — Tek Yönlü ANOVA',
             'Normallik (Shapiro-Wilk), Levene, tek yönlü ANOVA, dönüşüm ve aykırı değer incelemesi, varyanslar eşit değilken Welch / Brown-Forsythe. 3 soru.', D, items)
    else:
        pack('ist367-uygulama-2.rders', 'İST367 · Uygulama 2 — Çoklu Karşılaştırmalar',
             'Uygulama 1\'in soruları, ek olarak LSD / S-N-K alt kümeleri, dik kontrastlar, Dunnett (placebo kontrol) ve Tamhane T2. 3 soru.', D, items)


# =====================================================================
# UYGULAMA 3 — rasgele etkili tek yönlü model, varyans bileşenleri
# =====================================================================
D = {'s1': get('u3q1', 'Uygulama3_Soru1'), 's2': get('u3q2', 'Uygulama3_Soru2')}
SEC3 = 'Rasgele Etkili Model ve Varyans Bileşenleri'
RAND_NOTE = 'Denemeler (fırınlar / bayiler) tüm fırınlar / bayiler arasından rasgele seçildiği için faktör RASGELE sayılır: ortalamaların eşitliği (µ1 = … = µk) değil, deneme varyansının sıfır olup olmadığı (σ²τ = 0) sınanır. Tek yönlü modelde F testi ve p değeri sabit modelle aynıdır; fark, yorumda ve varyans bileşenlerindedir.'
I3 = []
I3.append(item('u3_s1', 'Soru 1 · Francala ağırlıkları (fırınlar)',
    'Francala ekmeğin belediyece belirlenen ağırlığı 350 gramdır. Ankara\'daki fırınlarda üretilen francalaların ağırlıkları arasındaki değişimin incelenmesi için bir araştırma düzenlenmiştir. '
    'Fırınlardan 5 tanesi rastgele seçilip, her fırından 6\'şar ekmek fırından çıktıktan 6 saat sonra tartılmıştır. Fırınlar arasındaki francala ağırlıklarının değişimi önemli midir? (α = 0.05)\n\n'
    'Fırın 1: 350 350 346 349 344 345\nFırın 2: 357 356 355 350 352 355\nFırın 3: 341 344 344 345 341 340\nFırın 4: 349 350 350 351 351 353\nFırın 5: 358 363 356 360 359 355',
    [step('Veri hazır: agirlik (bağımlı) ve firin (1–5, nominal). Her fırından 6 ekmek, toplam 30 gözlem.'),
     normality_step(['agirlik'], ['firin'], 'her fırın için'),
     levene_step('agirlik', 'firin'),
     step('ANOVA tablosu (aynı çıktıda): fırınlar arası KT = 908.467 (sd 4), KO = 227.117; hata KT = 142.500 (sd 25), KO = 5.700; F = 39.845. F > F(0.05; 4, 25) = 2.76 ve p < α olduğundan σ²τ = 0 hipotezi reddedilir.'),
     step(f'Değişimin ne kadarı fırınlardan, ne kadarı hatadan? {VC}: Bağımlı = agirlik, Rasgele faktör = firin, yöntem = ANOVA. {SP_VC} '
          'Formül: σ²fırın = (KOfırın − KOhata) / n = (227.117 − 5.700) / 6; σ²hata = KOhata.',
          'varcomp', 'Varyans bileşenleri', dv=['agirlik'], random=['firin'], method='anova'),
     step('Yüzdeler: %σ²fırın = 36.903 / (36.903 + 5.700) = 0.87 (bu değer ICC olarak da yorumlanır); %σ²hata = 5.700 / 42.603 = 0.13.')],
    section=SEC3, h0='σ²τ = 0 (fırınlar arası rasgelelikten kaynaklanan değişim önemsizdir)', h1='σ²τ ≠ 0', dataset='s1',
    expected=[('S-W p (fırın 1 … 5)', '0.204 / 0.423 / 0.221 / 0.554 / 0.913'),
              ('K-S (Lilliefors) fırın 2 (SPSS)', 'D = 0.291, p = 0.124 (R-Ders ≈ 0.116)'),
              ('Levene', '1.457 (4, 25), p = 0.245'),
              ('ANOVA', 'F = 39.845 (4, 25), p < 0.001; KT: 908.467 / 142.500 / 1050.967; KO: 227.117 / 5.700'),
              ('Varyans bileşenleri', 'Var(firin) = 36.903; Var(Hata) = 5.700'),
              ('Pay', '%87 fırınlar arası, %13 hata')],
    answer='Her fırında normallik (S-W p > 0.05) ve varyans homojenliği (Levene p = 0.245) sağlanıyor. F = 39.845 (p < 0.001): fırınlar arası rasgelelikten kaynaklanan değişim önemli, yani deneme varyansı sıfırdan farklı. '
           'Toplam değişimin yaklaşık %87\'si fırınlar arası farklılıktan, %13\'ü hatadan geliyor.',
    notes=[RAND_NOTE, 'Varyans bileşeni tahmini "ANOVA (Tip I KT)" yöntemiyle, momentler yöntemiyle yapılır; dengeli veride KO\'lardan elle hesaplananla aynıdır.', LILLIE]))
I3.append(item('u3_s2', 'Soru 2 · Başkent gıda bayileri',
    'Başkent gıda firması bayilerinden rastgele 4 tanesini seçerek aylık sattıkları ürün miktarını belirlemiştir. Bayileri karşılaştırınız. (α = 0.05)\n\n'
    '1. bayi: 1351 1260 1347 1280 1295\n2. bayi: 1177 1102 1194 1240 1200\n3. bayi: 1121 1007 1028 1049 1101\n4. bayi: 1408 1411 1425 1394 1492',
    [step('Veri hazır: miktar (bağımlı) ve bayi (1–4, nominal), toplam 20 gözlem. Bayiler tüm bayiler arasından rasgele seçildiği için faktör rasgeledir.'),
     normality_step(['miktar'], ['bayi'], 'her bayi için'),
     levene_step('miktar', 'bayi'),
     step('ANOVA tablosu (aynı çıktıda): bayiler arası KO = 123714.200 (sd 3), hata KO = 2009.450 (sd 16), F = 61.566. F > F(0.05; 3, 16) = 3.24 ve p < α: deneme varyansı sıfırdan farklı.'),
     step(f'{VC}: Bağımlı = miktar, Rasgele faktör = bayi, yöntem = ANOVA. {SP_VC} σ²bayi = (123714.20 − 2009.45) / 5.',
          'varcomp', 'Varyans bileşenleri', dv=['miktar'], random=['bayi'], method='anova'),
     step('Yüzdeler: %σ²bayi = 24340.95 / (24340.95 + 2009.45) = 0.92; %σ²hata = 0.08.')],
    section=SEC3, h0='σ²τ = 0 (bayiler arası rasgelelikten kaynaklanan değişim önemsizdir)', h1='σ²τ ≠ 0', dataset='s2',
    expected=[('S-W p (bayi 1 … 4)', '0.347 / 0.547 / 0.616 / 0.095'),
              ('K-S (Lilliefors) bayi 4 (SPSS)', 'D = 0.310, p = 0.130 (R-Ders ≈ 0.117)'),
              ('Levene', '0.271 (3, 16), p = 0.846'),
              ('ANOVA', 'F = 61.566 (3, 16), p < 0.001; KT: 371142.600 / 32151.200 / 403293.800'),
              ('Varyans bileşenleri', 'Var(bayi) = 24340.950; Var(Hata) = 2009.450'),
              ('Pay', '%92 bayiler arası, %8 hata')],
    answer='Normallik ve varyans homojenliği sağlanıyor (S-W p > 0.05, Levene p = 0.846). F = 61.566 (p < 0.001): bayiler arası rasgelelikten kaynaklanan değişim önemli. '
           'Satış miktarı değişiminin %92\'si bayiler arası farktan, %8\'i hatadan kaynaklanıyor.',
    notes=[RAND_NOTE, LILLIE]))
pack('ist367-uygulama-3.rders', 'İST367 · Uygulama 3 — Rasgele Etkili Model ve Varyans Bileşenleri',
     'Rasgele seçilmiş denemeler (fırınlar, bayiler): normallik, Levene, F testi (σ²τ = 0) ve varyans bileşenleri / ICC. 2 soru.', D, I3)


# =====================================================================
# UYGULAMA 4 — tekrarlı ölçümler
# =====================================================================
SEC4 = 'Tekrarlı Ölçümlü ANOVA'
SPH = 'Küresellik (Mauchly): H0: kovaryanslar homojendir. p ≥ α ise "Küresellik varsayıldığında" satırı, p < α ise düzeltilmiş (Greenhouse-Geisser ε < 0.75 ise GG / Huynh-Feldt ε ≥ 0.75 ise HF) satırı yorumlanır.'
D = {'s1': get('u4q1', 'Uygulama4_Soru1'), 's2': get('u4q2', 'Uygulama4_Soru2'), 's3': get('u4q3', 'Uygulama4_Soru3')}
I4 = []
I4.append(item('u4_s1', 'Soru 1 · Öğrenme yönteminin kalıcılığı',
    '8 öğrenciye özel bir öğrenme yöntemi uygulanmıştır. Bu öğrenme yönteminden 1 hafta, 15 gün ve 1 ay sonra öğrencilere aynı test uygulanarak testten aldıkları puanlar elde edilmiştir. '
    'Çalışmada amaç bu yöntemin kalıcı olup olmadığının ortaya konmasıdır. Yöntemin zamana göre nasıl değişiklik gösterdiğini araştırınız.\n\n'
    'Öğrenci: 1 2 3 4 5 6 7 8\n1. hafta:   80 82 93 78 81 79 88 96\n15 gün sonra: 78 83 87 77 80 74 90 90\n1 ay sonra: 75 80 84 70 77 70 86 81',
    [step('Veri hazır: geniş biçim, her öğrenci bir satır; ilkhafta, onbesgun, biray üç ölçüm. Bu tasarımda ölçümler "denek içi" faktör olur.'),
     normality_step(['ilkhafta', 'onbesgun', 'biray'], None, 'her ölçüm zamanı için'),
     step(f'Tekrarlı ölçümler ANOVA: {RM}. Denek içi değişkenler = ilkhafta, onbesgun, biray (sırayla); faktör adı = zaman; EM ortalamaları için ana etkileri LSD ile karşılaştır. '
          f'{SP_RM} → Within-Subject Factor Name: zaman, Number of Levels: 3 → Define → Options: Display Means for zaman, Compare main effects (LSD). '
          + SPH + ' Burada Mauchly p = 0.095 > 0.05 → "Küresellik varsayıldığında" satırı.',
          'anova_rm', 'Tekrarlı ölçümler', within=['ilkhafta', 'onbesgun', 'biray'], factor_name='zaman', pairwise='lsd', sphericity=True, descriptives=True),
     step('Çoklu karşılaştırma tablosunda (Bağımlı ikililer, LSD = düzeltmesiz) p < α olan çiftler farklıdır: 1. hafta – 1 ay ve 15 gün – 1 ay anlamlı, 1. hafta – 15 gün anlamsız.')],
    section=SEC4, h0='Zaman noktaları arasında fark yoktur (Στj = 0)', h1='En az bir zaman noktası diğerlerinden farklıdır', dataset='s1',
    expected=[('S-W p (1 hafta / 15 gün / 1 ay)', '0.116 / 0.446 / 0.579'),
              ('Mauchly', 'W = 0.457, χ² = 4.702, sd 2, p = 0.095; GG ε = 0.648, HF ε = 0.733, alt sınır 0.500'),
              ('Zaman etkisi (küresellik varsayıldı)', 'KT 189.000, sd 2, KO 94.500, F = 16.607, p < 0.001; hata KT 79.667 (sd 14, KO 5.690)'),
              ('GG / HF / alt sınır p', '0.002 / 0.001 / 0.005'),
              ('Ortalamalar (SH)', '84.625 (2.420) / 82.375 (2.162) / 77.875 (2.117)'),
              ('Çiftler (LSD p): 1–2 / 1–3 / 2–3', '0.080 / 0.003 / 0.001'),
              ('Çift farkları', '1–2: 2.250 (SH 1.098); 1–3: 6.750 (SH 1.556); 2–3: 4.500 (SH 0.802)')],
    answer='Tüm zaman noktalarında normallik sağlanıyor; Mauchly p = 0.095 → küresellik sağlanıyor. Zaman etkisi anlamlı (F = 16.607, p < 0.001). '
           'Çiftli karşılaştırmada 1 ay sonraki puanlar hem 1. haftadan hem 15 günden anlamlı biçimde düşük (p = 0.003 ve 0.001); 1. hafta ile 15 gün arasında fark yok (p = 0.080). Yöntemin etkisi zamanla azalıyor, yani kalıcı değil.',
    notes=['SPSS\'in ".000" yazdığı zaman p değeri gerçekte 0.0002\'dir (p < 0.001); küresellik düzeltmeli p\'ler: GG 0.002, HF 0.001, alt sınır 0.005.', LILLIE]))
I4.append(item('u4_s2', 'Soru 2 · Zam ve üretim',
    'Bir fabrikada çalışan işçilerin maaşlarına belli zaman aralıklarında 3 kez zam yapılarak bir vardiyada ürettikleri ürün miktarları kayıt altına alınmıştır. Ürün miktarlarının zamana bağlı değişip değişmediğini inceleyiniz.\n\n'
    'İşçi: 1 2 3 4 5 6 7 8 9 10\nZam öncesi: 10 13 15 7 20 20 11 9 14 19\n1. zam: 13 15 16 10 19 21 17 17 10 18\n2. zam: 18 19 16 17 16 22 27 20 17 26\n3. zam: 21 22 15 30 14 24 33 23 5 31',
    [step('Veri hazır: 10 işçi, dört ölçüm (zam_öncesi, zam1, zam2, zam3).'),
     normality_step(['zam_öncesi', 'zam1', 'zam2', 'zam3'], None, 'her zaman noktası için'),
     step(f'{RM}. Denek içi değişkenler = zam_öncesi, zam1, zam2, zam3; faktör adı = zaman; ana etkiler LSD. {SP_RM} (4 düzey). '
          + SPH + ' Burada Mauchly p = 0.002 < 0.05 ve ε(GG) = 0.427 < 0.75 → Greenhouse-Geisser satırı yorumlanır.',
          'anova_rm', 'Tekrarlı ölçümler', within=['zam_öncesi', 'zam1', 'zam2', 'zam3'], factor_name='zaman', pairwise='lsd', sphericity=True, descriptives=True),
     step('Çoklu karşılaştırma: zam öncesi – 1. zam ve 2. zam – 3. zam farklı değil; diğer çiftler anlamlı. İlk zammın üretime etkisi sınırlı, ikinci zamdan sonra artış olmuş, son zam anlamlı ek artış getirmemiş.')],
    section=SEC4, h0='Zaman noktaları arasında fark yoktur', h1='En az bir zaman noktası diğerlerinden farklıdır', dataset='s2',
    expected=[('S-W p (zam öncesi / 1 / 2 / 3)', '0.423 / 0.535 / 0.067 / 0.654'),
              ('Mauchly', 'W = 0.081, χ² = 19.429, sd 5, p = 0.002; GG ε = 0.427, HF ε = 0.467, alt sınır 0.333'),
              ('Zaman etkisi (varsayılan / GG)', 'KT 408.300, F = 5.613; p = 0.004 (sd 3, 27) / p = 0.030 (sd 1.281, 11.533)'),
              ('HF / alt sınır p', '0.026 / 0.042'),
              ('Hata KT ve KO (varsayılan)', '654.700; 24.248'),
              ('Ortalamalar (SH)', '13.800 (1.482) / 15.600 (1.157) / 19.800 (1.263) / 21.800 (2.736)'),
              ('Çiftler (LSD p)', '1–2: 0.137; 1–3: 0.009; 1–4: 0.044; 2–3: 0.009; 2–4: 0.046; 3–4: 0.350')],
    answer='Normallik sağlanıyor ama Mauchly p = 0.002: küresellik yok, bu yüzden serbestlik dereceleri düzeltilir (ε < 0.75 → Greenhouse-Geisser). Düzeltilmiş p = 0.030 < 0.05: ortalama üretim zamana göre değişiyor. '
           'Zam öncesi ile 1. zam, ayrıca 2. zam ile 3. zam arasında fark yok; ikinci zamdan itibaren üretim anlamlı biçimde artıyor, üçüncü zam ek anlamlı artış getirmiyor.',
    notes=['Burada p = 0.004 (küresellik varsayılırsa) ile p = 0.030 (GG) farkı, küresellik düzeltmesinin neden gerektiğini gösterir; yanlış satırı okumak kararı değiştirmese de p değerini yanıltır.']))
I4.append(item('u4_s3', 'Soru 3 · Diyet programı (kadın / erkek)',
    'Bir zayıflama merkezine başvuran kişilerden 5 erkek ve 5 kadın seçilerek bu kişilere uygulanan diyet programının kilo vermede etkili olup olmadığı araştırılıyor. '
    'Kişilerin 2. hafta, 4. hafta ve 6. hafta sonundaki kiloları değerlendiriliyor. Diyetin etkisi olup olmadığını araştırınız.\n\n'
    'Erkek (E): 2. hf: 93 102 98 105 109; 4. hf: 91 103 97 104 106; 6. hf: 90 102 95 99 107\nKadın (K): 2. hf: 91 108 99 111 88; 4. hf: 93 107 100 109 89; 6. hf: 89 104 94 105 86',
    [step('Veri hazır: cinsiyet (1 = E, 2 = K; denekler arası faktör) ve üç hafta ölçümü (ikinci, dorduncu, altinci; denek içi).'),
     normality_step(['ikinci', 'dorduncu', 'altinci'], ['cinsiyet'], 'her hafta ve cinsiyet için'),
     step(f'İki faktörlü (1 denek içi + 1 denekler arası) tekrarlı ölçümler: {RM}. Denek içi = ikinci, dorduncu, altinci; Denekler arası faktör = cinsiyet; faktör adı = hafta; ana etkiler LSD. '
          f'{SP_RM} → Within-Subject Factor Name: hafta, Levels: 3 → Define → Between-Subjects: cinsiyet → Options: Compare main effects (LSD). {SPH} Burada Mauchly p = 0.764 → küresellik sağlanıyor.',
          'anova_rm', 'Tekrarlı ölçümler (cinsiyet)', within=['ikinci', 'dorduncu', 'altinci'], between=['cinsiyet'], factor_name='hafta', pairwise='lsd', sphericity=True, descriptives=True),
     step('Üç hipotez okunur: (1) hafta ana etkisi, (2) hafta × cinsiyet etkileşimi, (3) denekler arası tablodan cinsiyet ana etkisi. Haftalar için LSD karşılaştırmasında 6. hafta diğerlerinden farklıdır.')],
    section=SEC4, h0='Haftalar arasında fark yoktur; cinsiyetler arasında fark yoktur; hafta × cinsiyet etkileşimi yoktur', h1='Her bir etki için en az bir düzey farklıdır', dataset='s3',
    expected=[('S-W p (2./4./6. hafta; E / K)', 'ikinci E 0.984, K 0.522; dördüncü E 0.418, K 0.589; altıncı E 0.998, K 0.349'),
              ('Mauchly', 'W = 0.926, χ² = 0.539, sd 2, p = 0.764; GG ε = 0.931, HF ε = 1.000'),
              ('hafta (küresellik varsayıldı)', 'KT 63.267, F = 19.874 (2, 16), p < 0.001'),
              ('hafta × cinsiyet', 'KT 7.267, F = 2.283 (2, 16), p = 0.134'),
              ('Denek içi hata (varsayılan)', 'KT 25.467, sd 16, KO 1.592'),
              ('cinsiyet (denekler arası)', 'KT 26.133, F = 0.144 (1, 8), p = 0.714; hata KO 181.667'),
              ('Haftalar (LSD p): 1–2 / 1–3 / 2–3', '0.342 / 0.001 / 0.001'),
              ('Ortalamalar (SH)', '100.400 (2.651) / 99.900 (2.372) / 97.100 (2.415)')],
    answer='Normallik ve küresellik sağlanıyor (Mauchly p = 0.764). Hafta etkisi anlamlı (F = 19.874, p < 0.001); hafta × cinsiyet etkileşimi (p = 0.134) ve cinsiyet ana etkisi (p = 0.714) anlamsız. '
           '6. haftadaki kilolar 2. ve 4. haftadakilerden anlamlı düşük (p = 0.001); 2. ve 4. hafta arasında fark yok (p = 0.342): diyet 6. haftada etkisini gösteriyor, bu etki kadın ve erkekte benzer.',
    notes=['Hafta ortalamaları tablosundaki ortalamalar cinsiyet gruplarının ortalamasının ortalamasıdır (gruplar eşit büyüklükte: 5 + 5).']))
pack('ist367-uygulama-4.rders', 'İST367 · Uygulama 4 — Tekrarlı Ölçümlü ANOVA',
     'Tek faktörlü tekrarlı ölçümler (3 ve 4 zaman noktası), Mauchly küresellik testi, Greenhouse-Geisser düzeltmesi ve LSD karşılaştırmaları; denekler arası faktörlü model. 3 soru.', D, I4)


# =====================================================================
# UYGULAMA 5 — bloklu düzen (sabit / rasgele / karma), eksik gözlemli blok
# =====================================================================
SEC5 = 'Bloklu Düzen: Sabit, Rasgele ve Karma Model'
SEC5B = 'Eksik Gözlemli Bloklu Düzen'
T_U5Q1 = ('Kayın, Çam, Göknar, Kavak, Ladin, Karagöz türlerinde kaplama üreten bir fabrikada A, B, C, D gibi dört tür tutkal kullanılmaktadır. Tutkalların dayanıklılığını ölçmek için yapıştırma sonucunda '
          'suda bırakılan parçalar belli bir çekme kuvveti ile ayrılmaya çalışılmakta, ayrılma anında sarf edilen kuvvet kg/cm² olarak bir aletle okunabilmektedir. Elde edilen sonuçlar aşağıdaki tabloda verilmektedir. '
          'Tutkallar arasında dayanıklılık yönünden fark var mıdır? Farklılık varsa farklı olan tutkal türünü belirleyiniz.\n\n'
          'Kaplama   A    B    C    D\nKayın    0.5  0.7  0.9  0.8\nÇam      0.3  0.8  1.1  0.8\nGöknar   0.4  0.9  0.8  0.9\nKavak    0.6  0.8  1.2  1.2\nLadin    0.3  0.7  0.9  0.9\nKaragöz  0.4  0.6  0.7  0.3\n\n')
D = {'k1': get('u5q1', 'Uygulama5_Soru1'), 'k2': get('u5q2', 'Uygulama5_Soru2', nominal=('tarla',))}
U5_STEPS_COMMON = [
    step('Veri hazır: tutkal (1–4 = A, B, C, D; deneme), kaplama (1–6; blok) ve kuvvet. 4 × 6 = 24 gözlem; her hücrede tek gözlem olduğu için TUTKAL × KAPLAMA etkileşimi modele konmaz (SPSS: Model → Custom → yalnızca ana etkiler).'),
    normality_step(['kuvvet'], ['tutkal'], 'her tutkal için'),
    levene_step('kuvvet', 'tutkal'),
]
I5 = []
I5.append(item('u5_s1a', 'Soru 1 (a) · Tutkal ve kaplama, ikisi de sabit',
    T_U5Q1 + 'a) Her ikisinin de sabit seçimli olduğu durumda gerekli çözümlemeyi yapınız.',
    U5_STEPS_COMMON + [
        step(f'Sabit modelde iki faktörlü ANOVA: {GLM}. Bağımlı = kuvvet, Sabit faktörler = tutkal, kaplama; Model → Özel: yalnızca ana etkiler (etkileşimler kapalı); Post Hoc: S-N-K. '
             f'{SP_GLM} → Model: Custom (tutkal, kaplama) → Post Hoc → SNK',
             'glm_univariate', 'Sabit model + S-N-K', dv=['kuvvet'], factors=['tutkal', 'kaplama'], interactions=False, ss_type='3', posthoc=['snk'], homogeneity=False),
        step('Tutkallar (denemeler) arası fark: F > F(0.05; 3, 15) = 3.29 ve p < α. S-N-K alt kümelerine göre A tutkalı diğerlerinden ayrılır (en düşük dayanıklılık); B, C, D aynı alt kümede.'),
        step('Kaplamalar (bloklar) arası fark: F = 3.951 > F(0.05; 5, 15) = 2.90, p = 0.017. S-N-K: Karagöz en düşük, Kavak en yüksek; ikisi farklı alt kümelerde, diğer türler arasında fark yok.')],
    section=SEC5, h0='Tutkallar arasında fark yoktur (Στj = 0); kaplamalar arasında fark yoktur (Σβi = 0)', h1='Tutkallar için / kaplamalar için en az bir düzey farklıdır', dataset='k1',
    expected=[('S-W p (A / B / C / D)', '0.421 / 0.820 / 0.737 / 0.291'),
              ('Levene', '0.883 (3, 20), p = 0.467'),
              ('Düzeltilmiş model', 'KT 1.297 (sd 8), F = 7.770, p < 0.001; R² = 0.806 (düz. 0.702)'),
              ('tutkal', 'KT 0.885 (sd 3), KO 0.295, F = 14.134, p < 0.001'),
              ('kaplama', 'KT 0.412 (sd 5), KO 0.082, F = 3.951, p = 0.017'),
              ('Hata', 'KT 0.313, sd 15, KO 0.021'),
              ('S-N-K tutkal', '{A 0.417} (sig 1.000) ; {B 0.750, D 0.817, C 0.933} (sig 0.104)'),
              ('S-N-K kaplama', '{Karagöz 0.500, Ladin 0.700, Kayın 0.725, Çam 0.750, Göknar 0.750} ; {Ladin … Göknar, Kavak 0.950}; sig 0.156')],
    answer='Her tutkalda normallik (S-W p > 0.05) ve eşit varyans (Levene p = 0.467) sağlanıyor. Tutkallar arasında dayanıklılık yönünden anlamlı fark var (F = 14.134, p < 0.001); S-N-K\'ya göre A tutkalı diğerlerinden daha az dayanıklı, B-C-D birbirinden ayırt edilemiyor. '
           'Kaplamalar arasında da fark var (F = 3.951, p = 0.017): Karagöz en düşük, Kavak en yüksek dayanıklılıkta.',
    notes=['Post hoc isteği tüm sabit faktörlere uygulanır (SPSS\'te yalnızca seçtiğiniz faktörlere). Kaplama için de S-N-K çıktısı görürsünüz; tutkal tablosunu okuyun.',
           'Kaplama alt kümeleri üst üste biner (Ladin, Kayın, Çam, Göknar iki kümede de yer alır); bu yüzden "aynı alt kümede = fark yok" kuralıyla tek tek okunur.',
           'Veri hazırlama: kaplama türleri .sav dosyasında "Kayin / cam / Goknar …" diye etiketlenmiştir (Türkçe karakter yok).', 'Bu sorudaki K-S p değerleri .10\'un altında (D grubu 0.072) ya da ".200*" olduğundan SPSS ile aynıdır.']))
I5.append(item('u5_s1b', 'Soru 1 (b) · Tutkal ve kaplama, ikisi de rasgele',
    T_U5Q1 + 'b) Her ikisinin de rasgele seçimli olduğu durumda gerekli çözümlemeyi yapınız.',
    [step('Aynı veri (kuvvet; tutkal ve kaplama). Normallik ve Levene (a) şıkkındaki gibidir; tekrar çalıştırmak istenirse (a) sorusundaki ilk iki düğmeyi kullanın.'),
     step(f'İki rasgele faktörlü model: {GLM}. Bağımlı = kuvvet, Rasgele faktörler = tutkal, kaplama (Sabit faktör boş); Model → Özel: yalnızca ana etkiler. '
          f'{SP_GLM} → Random Factor(s): tutkal, kaplama → Model: Custom. Her faktör için F testinin paydası hata KO\'dur; sabit terim (Intercept) için payda MS(tutkal) + MS(kaplama) − MS(hata) birleşimidir (Satterthwaite, sd = 4.183).',
          'glm_univariate', 'Rasgele model', dv=['kuvvet'], random=['tutkal', 'kaplama'], interactions=False, ss_type='3', homogeneity=False),
     step(f'Varyans bileşenleri: {VC}. Rasgele faktörler = tutkal, kaplama; yöntem = ANOVA. {SP_VC}',
          'varcomp', 'Varyans bileşenleri', dv=['kuvvet'], random=['tutkal', 'kaplama'], method='anova', interactions=False),
     step('Yüzdeler: toplam = 0.046 + 0.015 + 0.021 = 0.082; %σ²tutkal = 0.56, %σ²kaplama = 0.19, %σ²hata = 0.25.')],
    section=SEC5, h0='σ²τ = 0 (tutkallar arası rasgelelikten kaynaklanan değişim önemsizdir); σ²β = 0 (kaplamalar arası)', h1='σ²τ > 0; σ²β > 0', dataset='k1',
    expected=[('Sabit terim (Intercept)', 'KT 12.760, sd 1; hata MS(tutkal)+MS(kaplama)−MS(hata) = 0.356, sd 4.183; F = 35.802, p = 0.003'),
              ('tutkal', 'KT 0.885, sd 3, KO 0.295; hata KO 0.021 (sd 15); F = 14.134, p < 0.001'),
              ('kaplama', 'KT 0.412, sd 5, KO 0.082; hata KO 0.021 (sd 15); F = 3.951, p = 0.017'),
              ('Varyans bileşenleri', 'Var(tutkal) = 0.046; Var(kaplama) = 0.015; Var(Hata) = 0.021'),
              ('Pay', '%56 tutkal, %19 kaplama, %25 hata')],
    answer='İki faktör de rasgele olduğundan ortalama farkı değil, varyans bileşenleri sınanır. Tutkallar arası (p < 0.001) ve kaplamalar arası (p = 0.017) rasgelelikten kaynaklanan değişim önemlidir. '
           'Toplam değişimin %56\'sı tutkallardan, %19\'u kaplamalardan, %25\'i hatadan gelir.',
    notes=['Rasgele-rasgele ve sabit-sabit modellerde ana etkilerin F ve p değerleri aynıdır (payda hata KO); fark yorumda ve Intercept satırındadır.',
           'Çıktıdaki "Beklenen KO" tablosu her bileşenin KO içinde hangi varyans terimlerini taşıdığını gösterir.']))
I5.append(item('u5_s1c', 'Soru 1 (c) · Tutkal sabit, kaplama rasgele (karma model)',
    T_U5Q1 + 'c) Denemeler (tutkal türleri) sabit seçimli, bloklar (kaplama türleri) ise rasgele seçimli olduğu durumda gerekli çözümlemeyi yapınız.',
    [step('Aynı veri. Normallik ve Levene (a) şıkkındaki gibidir.'),
     step(f'Karma model: {GLM}. Bağımlı = kuvvet, Sabit faktör = tutkal, Rasgele faktör = kaplama; Model → Özel: yalnızca ana etkiler; Post Hoc: tutkal için S-N-K. '
          f'{SP_GLM} → Fixed Factor(s): tutkal, Random Factor(s): kaplama. Sabit terim için payda MS(kaplama); tutkal ve kaplama için payda MS(hata).',
          'glm_univariate', 'Karma model + S-N-K', dv=['kuvvet'], factors=['tutkal'], random=['kaplama'], interactions=False, ss_type='3', posthoc=['snk'], homogeneity=False),
     step('Tutkallar arasında fark var (p < 0.001); (a) şıkkındaki gibi S-N-K ile A tutkalı ayrılır. Kaplama için H0: σ²β = 0 reddedilir (p = 0.017).'),
     step(f'Varyans bileşenleri: {VC}. Rasgele faktör = kaplama, Sabit faktör = tutkal. {SP_VC} Tutkal sabit olduğundan toplam varyans bulunamaz; yüzde verilmez, yalnızca bileşen miktarları yorumlanır.',
          'varcomp', 'Varyans bileşenleri', dv=['kuvvet'], random=['kaplama'], fixed=['tutkal'], method='anova', interactions=False)],
    section=SEC5, h0='Tutkallar arasında fark yoktur; σ²β = 0 (kaplamalar arası rasgelelikten kaynaklanan değişim önemsizdir)', h1='Tutkallar arasında fark vardır; σ²β > 0', dataset='k1',
    expected=[('Sabit terim (Intercept)', 'KT 12.760; hata MS(kaplama) = 0.082, sd 5; F = 154.828, p < 0.001'),
              ('kaplama', 'KO 0.082; hata KO 0.021 (sd 15); F = 3.951, p = 0.017'),
              ('tutkal', 'KO 0.295; hata KO 0.021 (sd 15); F = 14.134, p < 0.001'),
              ('Varyans bileşenleri', 'Var(kaplama) = 0.015; Var(Hata) = 0.021')],
    answer='Tutkallar sabit olduğundan ortalamaları karşılaştırılır: fark anlamlı (F = 14.134, p < 0.001) ve S-N-K A tutkalını ayırır. Kaplamalar rasgele olduğundan σ²β sınanır: p = 0.017, kaplamalar arası değişim önemli, miktarı 0.015 (hata 0.021). '
           'Tutkal sabit olduğu için toplam varyans ve yüzde payları hesaplanmaz.',
    notes=['Karma modelde F payda kuralı: sabit faktör, rasgele faktörle etkileşimi modelde yoksa hata KO\'su ile sınanır; modele TUTKAL × KAPLAMA girseydi tutkal bu etkileşim KO\'su ile sınanırdı (burada hücre başına tek gözlem olduğundan etkileşim hatadır).']))
I5.append(item('u5_s2', 'Soru 2 · Eksik gözlemli bloklar (buğday ve tarla)',
    'Beş ayrı tarlada 4 buğday çeşidinin verimleri incelenmiştir. Elde edilen sonuçlar aşağıda verilmektedir. Dördüncü tarlada denenen C türü buğdayın, ikinci tarlada denenen A türü buğdayın sonuçları elde edilmemiştir. '
    'Buğday çeşitleri arasında fark var mıdır? Farklılık varsa farklı olan buğday çeşidini belirleyiniz.\n\n'
    'Tarla   A     B     C     D\n1      32.3  33.3  30.8  29.3\n2       *    33.0  34.0  26.0\n3      34.0  36.0  35.0  29.0\n4      35.0  36.8   *    28.0\n5      36.5  34.5  35.8  28.8',
    [step('Veri hazır: bugday (1–4 = A, B, C, D; deneme), tarla (1–5; blok), verim. Eksik iki hücre boş bırakılmıştır (N = 18). Ölçek düzeltmesi: tarla .sav dosyasında "Scale" kayıtlı, blok kodu olduğu için bu pakette "Nominal" yapıldı; '
          'ölçeği Scale bırakırsanız tarla faktör olarak seçilemez, seçilse bile kod sayı gibi işlenir.'),
     normality_step(['verim'], ['bugday'], 'her buğday için', extra='A ve C grupları n = 4; Lilliefors p yalnızca n ≥ 5 için hesaplanır, bu yüzden SPSS\'te olduğu gibi boş görünür.'),
     levene_step('verim', 'bugday'),
     step(f'Eksik gözlemde Tip III KT ve dengesiz hücreler: {GLM}. Bağımlı = verim, Sabit faktörler = bugday, tarla; Model → Özel: yalnızca ana etkiler; Post Hoc: bugday için LSD ve S-N-K. '
          f'{SP_GLM} → Post Hoc → LSD, SNK',
          'glm_univariate', 'GLM + LSD + S-N-K', dv=['verim'], factors=['bugday', 'tarla'], interactions=False, ss_type='3', posthoc=['lsd', 'snk'], homogeneity=False),
     step('Okuma: buğdaylar arası fark anlamlı (F = 22.566, p < 0.001); tarlalar arası fark anlamsız (F = 2.705, p = 0.092). LSD ve S-N-K\'ya göre yalnızca D buğdayı diğerlerinden ayrılır ve en düşük verimlidir; A, B, C arasında fark yoktur.')],
    section=SEC5B, h0='Verim bakımından buğdaylar arasında fark yoktur; tarlalar arasında fark yoktur', h1='Buğdaylar için / tarlalar için en az bir düzey farklıdır', dataset='k2',
    expected=[('S-W p (A / B / C / D)', '0.997 / 0.522 / 0.425 / 0.155'),
              ('Levene', '0.310 (3, 14), p = 0.818'),
              ('Düzeltilmiş model', 'KT 160.498 (sd 7), F = 11.408, p < 0.001; R² = 0.889 (düz. 0.811)'),
              ('bugday', 'KT 136.056 (sd 3), KO 45.352, F = 22.566, p < 0.001'),
              ('tarla', 'KT 21.748 (sd 4), KO 5.437, F = 2.705, p = 0.092'),
              ('Hata', 'KT 20.098, sd 10, KO 2.010'),
              ('LSD (A–D / B–D / C–D)', 'fark 6.230 / 6.500 / 5.680, hepsi p < 0.001; A–B p = 0.782, A–C p = 0.595, B–C p = 0.409'),
              ('S-N-K bugday', '{D 28.220} (sig 1.000) ; {C 33.900, A 34.450, B 34.720} (sig 0.675); harmonik n = 4.444')],
    answer='Dört buğdayda da normallik ve eşit varyans sağlanıyor (Levene p = 0.818). Buğday çeşitleri arasında verim yönünden anlamlı fark var (F = 22.566, p < 0.001); tarlalar arasında yok (p = 0.092). '
           'LSD ve S-N-K ikisi de D çeşidini diğerlerinden ayırıyor (en düşük verim, ortalama 28.2); A, B, C birbirinden ayırt edilemiyor.',
    notes=[MEASURE_FIX.format(v='tarla', why='blok numarası olduğundan sayısal bir ölçüm değil, bir gruptur.'),
           'İki hücre eksik olduğundan grup büyüklükleri eşit değil (A ve C: 4, B ve D: 5); S-N-K harmonik ortalama n = 4.444 ile çalışır ve I. tür hata garantisi yoktur (SPSS dipnotu da bunu söyler).',
           'Post hoc isteği iki faktöre de uygulanır; yalnızca bugday tablosunu okuyun.']))
pack('ist367-uygulama-5.rders', 'İST367 · Uygulama 5 — Bloklu Düzenler: Sabit, Rasgele, Karma',
     'Tam bloklu düzende sabit-sabit, rasgele-rasgele ve karma model; EMS ve Satterthwaite paydaları, varyans bileşenleri; eksik gözlemli bloklu düzen. 4 soru (1a, 1b, 1c, 2).', D, I5)


# =====================================================================
# UYGULAMA 6 — dengeli tamamlanmamış blok (BIBD)
# =====================================================================
SEC6 = 'Dengeli Tamamlanmamış Blok Düzeni'
D = {'k1': get('u6q1', 'Uygulama6_Soru1', nominal=('tarla', 'bugday')), 'k2': get('u6q2', 'Uygulama6_Soru2')}
BIBD = 'b = 4 (blok), t = 4 (deneme), k = 3 (bloktaki deneme sayısı), r = 3 (denemenin tekrarı), N = rt = kb = 12, λ = 2 (bir deneme çiftinin birlikte görüldüğü blok sayısı).'
I6 = []
I6.append(item('u6_s1', 'Soru 1 · Dört tarlada buğday (BIBD)',
    '4 ayrı tarlada 4 buğday çeşidinin verimleri inceleniyor. Ancak her tarlada 3 deneme yapılabiliyor. Böyle bir durumda buğdaylar arası farklılık olup olmadığını araştırınız.\n\n'
    'Tarla   A     B     C     D\n1       -    33.3  30.8  29.3\n2      36.0   -    34.0  26.0\n3      34.0  36.0   -    29.0\n4      35.0  36.8  32.3   -',
    [step(f'Veri hazır: tarla (blok 1–4), bugday (1–4 = A, B, C, D) ve verim; 12 gözlem. {BIBD} '
          'Ölçek düzeltmesi: tarla ve bugday .sav dosyasında "Scale" kayıtlı, ama ikisi de gruplama değişkenidir; bu pakette "Nominal" yapıldı (Değişken Görünümü → Ölçek).'),
     normality_step(['verim'], ['bugday'], 'her buğday için', extra='Her grupta n = 3; Lilliefors p yalnızca n ≥ 5 için hesaplandığından K-S p sütunu boş kalır, S-W okunur.'),
     levene_step('verim', 'bugday'),
     step(f'Tamamlanmamış blok için GLM: {GLM}. Bağımlı = verim, Sabit faktörler = tarla, bugday; Model → Özel: yalnızca ana etkiler; Seçenekler → EM ortalamalarını göster: bugday; Ana etkileri karşılaştır: LSD. '
          f'{SP_GLM} → Options → Display Means for: tarla, bugday → Compare main effects: LSD. Tip III KT kullanılır: bloklar ve denemeler dik değildir, bu yüzden KT_blok + KT_deneme + KT_hata = KT_toplam yalnızca "düzeltilmiş" KT\'lerle geçerli değildir.',
          'glm_univariate', 'GLM + EM ortalamaları + LSD', dv=['verim'], factors=['tarla', 'bugday'], interactions=False, ss_type='3', emmeans=True, emmeans_compare='lsd', homogeneity=False),
     step('Standart hata düzeltmesi: tamamlanmamış blokta LSD\'nin SH\'sinde düzeltme faktörü E = t(k − 1) / [k(t − 1)] = 4·2 / (3·3) = 8/9 kullanılır; SH = √(2·KOhata / (r·E)) = √(2·3.476 / (3·8/9)) ≈ 1.615. '
          'Bu yüzden Post Hoc menüsündeki LSD değil, Seçenekler (EM ortalamaları) menüsündeki LSD kullanılır. R-Ders\'te bu, "Ana etkileri karşılaştır = LSD" seçeneğidir (EM ortalamaları üzerinden); "Post hoc → LSD" gözlenen ortalamaları kullanır, düzeltmeyi içermez.')],
    section=SEC6, h0='Verim bakımından buğdaylar (denemeler) arasında fark yoktur; tarlalar (bloklar) arasında fark yoktur', h1='Buğdaylar için / tarlalar için en az bir düzey farklıdır', dataset='k1',
    expected=[('S-W p (A / B / C / D)', '1.000 / 0.420 / 0.931 / 0.157'),
              ('Levene', '0.693 (3, 8), p = 0.582'),
              ('Düzeltilmiş model', 'KT 104.150 (sd 6), F = 4.994, p = 0.049; R² = 0.857 (düz. 0.685)'),
              ('tarla', 'KT 3.134 (sd 3), KO 1.045, F = 0.301, p = 0.824'),
              ('bugday', 'KT 83.047 (sd 3), KO 27.682, F = 7.964, p = 0.024'),
              ('Hata', 'KT 17.379, sd 5, KO 3.476'),
              ('EM ortalamaları (SH 1.126)', 'A 34.696; B 35.433; C 32.433; D 28.271'),
              ('LSD p, SH 1.615 (EM ort. farkı)', 'A–D 6.425 p = 0.011; B–D 7.162 p = 0.007; C–D 4.162 p = 0.050; A–B 0.667; A–C 0.220; B–C 0.122')],
    answer='Tarlalar arasında verim farkı yok (p = 0.824); buğdaylar arasında var (F = 7.964, p = 0.024). EM ortalamalarıyla LSD: D çeşidi A (p = 0.011), B (p = 0.007) ve C\'den (p = 0.050) farklı ve en düşük verimli; A, B, C birbirinden ayrılmıyor. '
           'En iyi çeşit olarak aralarında fark olmayan A, B veya C seçilebilir.',
    notes=[MEASURE_FIX.format(v='tarla ve bugday', why='ikisi de gruplama değişkenidir; Scale kalırsa GLM\'de faktör olarak seçilemez ve sayı gibi işlenir.'),
           'Çözümde Levene istatistiği metinde 0,683 yazılmış, SPSS tablosunda 0.693 (p = 0.582) görünür; doğrusu tablodaki 0.693\'tür. Karar değişmez.',
           'Gözlenen ortalamalar (A: 35.00, B: 35.37, C: 32.37, D: 28.10) bloklar yüzünden eksik karşılaştırma yapar; bu yüzden düzeltilmiş (EM) ortalamalar kullanılır.',
           'C–D farkı p = 0.050 ile sınırdadır; üç ondalıkla yazılan p yuvarlanmıştır, kararı hocanın yorumu gibi (D diğerlerinden farklı) verin ama sınırda olduğunu belirtin.']))
I6.append(item('u6_s2', 'Soru 2 · Dört psikolojik test, dört gün (BIBD)',
    'Kişiler üzerinde 4 farklı psikolojik test uygulanarak test puanları elde edilmiştir. Ancak sadece pazartesi, salı, çarşamba ve perşembe günü uygulama yapılmış ve bir günde sadece 3 test yapılabilmiştir. Testler arasındaki farklılığı araştırınız.\n\n'
    'Gün   A    B    C    D\n1     80   85    -   75\n2      -   86   80   71\n3     65    -   70   68\n4     90   88   78    -',
    [step(f'Veri hazır: Gün (blok 1–4), Test (1–4 = A, B, C, D), Puan; 12 gözlem. {BIBD} Gün ve Test .sav dosyasında zaten Nominal.'),
     normality_step(['Puan'], ['Test'], 'her test için', extra='n = 3 olduğundan K-S p boş kalır.'),
     levene_step('Puan', 'Test'),
     step(f'{GLM}. Bağımlı = Puan, Sabit faktörler = Test, Gün; Model → Özel: yalnızca ana etkiler. {SP_GLM}. İki ana etki de anlamsız olduğu için post hoc / ikili karşılaştırma gerekmez.',
          'glm_univariate', 'GLM (BIBD)', dv=['Puan'], factors=['Test', 'Gün'], interactions=False, ss_type='3', homogeneity=False)],
    section=SEC6, h0='Puan bakımından testler arasında fark yoktur; günler arasında fark yoktur', h1='Testler için / günler için en az bir düzey farklıdır', dataset='k2',
    expected=[('S-W p (A / B / C / D)', '0.780 / 0.637 / 0.363 / 0.843'),
              ('Levene', '2.905 (3, 8), p = 0.101'),
              ('Düzeltilmiş model', 'KT 645.000 (sd 6), KO 107.500, F = 4.842, p = 0.052'),
              ('Test', 'KT 148.333 (sd 3), KO 49.444, F = 2.227, p = 0.203'),
              ('Gün', 'KT 291.000 (sd 3), KO 97.000, F = 4.369, p = 0.073'),
              ('Hata', 'KT 111.000, sd 5, KO 22.200')],
    answer='Normallik ve eşit varyans sağlanıyor (Levene p = 0.101). Test etkisi (p = 0.203) ve gün etkisi (p = 0.073) anlamsız: testlerin puan ortalamaları arasında, günlerin ortalamaları arasında %5 düzeyinde fark yoktur.',
    notes=['Hocanın çözüm tablosunda iki satırın adı yer değiştirmiş: "Test" için 291.000 (F 4.369, p .073) ve "Günler" için 148.333 (F 2.227, p .203) yazılmış. .sav verisiyle yeniden çalıştırınca doğru eşleşme Test = 148.333, Gün = 291.000 çıkıyor (yukarıdaki Kontrol listesi). '
           'Yorum değişmez: ikisi de anlamsız.',
           'Tip III KT\'lerde bloklar ve denemeler dik olmadığı için KT_Test + KT_Gün + KT_Hata, düzeltilmiş toplama eşit değildir (hocanın dipnotu da bunu söyler).']))
pack('ist367-uygulama-6.rders', 'İST367 · Uygulama 6 — Dengeli Tamamlanmamış Bloklar',
     'BIBD: tamamlanmamış blokta Tip III KT, EM ortalamaları ve düzeltilmiş LSD, ölçek (nominal) hatasına dikkat. 2 soru.', D, I6)


# =====================================================================
# UYGULAMA 7 — Latin kare ve Yunan-Latin kare benzeri düzenler
# =====================================================================
SEC7 = 'Latin Kare Düzeni'
D = {'k1': get('u7q1', 'Uygulama7_Soru1'), 'k2': get('u7q2', 'Uygulama7_Soru2')}
I7 = []
I7.append(item('u7_s1', 'Soru 1 · Öğrenme yöntemleri (Latin kare), yöntemler sabit',
    'Bir eğitimci A, B, C, D ve E öğrenme yöntemlerini beş farklı yaş grubunda, beş farklı aile yapısına sahip öğrencilerde denemektedir. Öğrenme yöntemleri sonunda sınav yapılmış ve 30 üzerinden alınan puanlar verilmiştir. '
    'Öğrenme yöntemleri arasında fark var mıdır?\n\n'
    'Aile \\ Yaş    I      II     III    IV     V\n1           E=17   D=26   A=25   C=15   B=18\n2           B=19   E=20   D=26   A=24   C=14\n3           C=15   B=18   E=21   D=28   A=26\n4           A=28   C=16   B=19   E=25   D=30\n5           D=30   A=28   C=18   B=20   E=20',
    [step('Veri hazır: aile (satır, 1–5), yas (sütun, 1–5), yontem (deneme; 1–5 = A … E) ve puan; N = t² = 25. Latin karede her yöntem her satırda ve her sütunda bir kez görünür; üç faktörün de etkileşimsiz ana etkileri modele konur.'),
     normality_step(['puan'], ['yontem'], 'her yöntem için'),
     levene_step('puan', 'yontem'),
     step(f'Latin kare modeli: {GLM}. Bağımlı = puan, Sabit faktörler = aile, yas, yontem; Model → Özel: yalnızca ana etkiler; Post Hoc: S-N-K. {SP_GLM} → Post Hoc: aile, yontem → SNK',
          'glm_univariate', 'Latin kare + S-N-K', dv=['puan'], factors=['aile', 'yas', 'yontem'], interactions=False, ss_type='3', posthoc=['snk'], homogeneity=False),
     step('Okuma: aile yapıları arasında fark var (p = 0.010), yaş grupları arasında yok (p = 0.903), yöntemler arasında var (p < 0.001). S-N-K (yöntem): {C} < {B, E} < {A, D}; en düşük ortalama C, en yüksek A ve D. '
          'S-N-K (aile): {1, 2, 3} ve {3, 4, 5}; 3–4–5 numaralı ailelerin puanı daha yüksek.')],
    section=SEC7, h0='Yöntemler arasında fark yoktur (aile yapıları ve yaş grupları için de ayrı ayrı)', h1='En az bir düzey farklıdır', dataset='k1',
    expected=[('S-W p (A / B / C / D / E)', '0.377 / 0.314 / 0.492 / 0.119 / 0.601'),
              ('Levene', '0.989 (4, 20), p = 0.436'),
              ('Düzeltilmiş model', 'KT 581.680 (sd 12), KO 48.473, F = 22.651, p < 0.001; R² = 0.958 (düz. 0.915)'),
              ('aile', 'KT 46.160 (sd 4), KO 11.540, F = 5.393, p = 0.010'),
              ('yas', 'KT 2.160 (sd 4), KO 0.540, F = 0.252, p = 0.903'),
              ('yontem', 'KT 533.360 (sd 4), KO 133.340, F = 62.308, p < 0.001'),
              ('Hata', 'KT 25.680, sd 12, KO 2.140'),
              ('S-N-K yontem', '{C 15.60} (sig 1.000) ; {B 18.80, E 20.60} ; {A 26.20, D 28.00}; sig 0.076 / 0.076'),
              ('S-N-K aile', '{1 20.20, 2 20.60, 3 21.60} (sig 0.320) ; {3 21.60, 5 23.20, 4 23.60} (sig 0.119)')],
    answer='Yöntemler arasında puan farkı çok anlamlı (F = 62.308, p < 0.001): C en düşük, A ve D en yüksek; B-E ve A-D aynı alt kümelerde. Aile yapıları da fark yaratıyor (p = 0.010; 3-4-5. aileler daha yüksek), yaş grupları ise anlamlı değil (p = 0.903).',
    notes=['Latin karede yalnızca ana etkiler vardır (hata sd 12 = 25 − 1 − 3·4); etkileşimler (interactions) kapalı bırakılmalıdır; açılırsa etkileşim terimleri hata serbestlik derecesini tüketir.',
           'Post hoc isteği üç faktöre de uygulanır; yas için de bir tablo çıkar, yorumlamanız gerekmez.']))
I7.append(item('u7_s1b', 'Soru 1 (devamı) · Öğrenme yöntemleri rasgele olsaydı',
    'Soru 1\'in devamı: öğrenme yöntemleri tüm olası yöntemler arasından rasgele seçilmiş olsaydı gerekli çözümlemeyi yapınız.\n\n'
    '(Veri Soru 1 ile aynıdır: aile, yas, yontem, puan.)',
    [step('Aynı veri; normallik ve Levene Soru 1\'deki gibidir.'),
     step(f'Karma Latin kare: {GLM}. Bağımlı = puan, Sabit faktörler = aile, yas; Rasgele faktör = yontem; Model → Özel: yalnızca ana etkiler. {SP_GLM} → Random Factor(s): yontem. '
          'Sabit terim için payda MS(yontem) = 133.340 (sd 4); diğer etkiler MS(hata) ile sınanır.',
          'glm_univariate', 'Yöntem rasgele', dv=['puan'], factors=['aile', 'yas'], random=['yontem'], interactions=False, ss_type='3', homogeneity=False),
     step(f'Yöntemler rasgele olduğundan σ²τ = 0 sınanır ve varyans bileşeni hesaplanır: {VC}. Bağımlı = puan, Rasgele = yontem, Sabit = aile, yas. {SP_VC}',
          'varcomp', 'Varyans bileşenleri', dv=['puan'], random=['yontem'], fixed=['aile', 'yas'], method='anova', interactions=False)],
    section=SEC7, h0='σ²τ = 0 (yöntemler arası rasgelelikten kaynaklanan değişim önemsizdir)', h1='σ²τ > 0', dataset='k1',
    expected=[('Sabit terim (Intercept)', 'KT 11924.640; hata MS(yontem) = 133.340, sd 4; F = 89.430, p = 0.001'),
              ('aile', 'F = 5.393, p = 0.010 (hata KO 2.140, sd 12)'),
              ('yas', 'F = 0.252, p = 0.903'),
              ('yontem', 'F = 62.308, p < 0.001'),
              ('Varyans bileşenleri', 'Var(yontem) = 26.240; Var(Hata) = 2.140')],
    answer='Aile (p = 0.010) ve yaş (p = 0.903) sonuçları sabit modeldekiyle aynı. Yöntemler arası rasgelelikten kaynaklanan değişim anlamlı (p < 0.001), miktarı 26.240; hata varyansı 2.140. '
           'Aile farkını yaratan düzeyleri bulmak için Soru 1\'deki S-N-K geçerlidir.',
    notes=['Rasgele faktör olduğunda yöntemlerin ortalamalarını ikili karşılaştırmak anlamsızdır; sonuç kitle düzeyinde yöntem varyansıdır.']))
I7.append(item('u7_s2', 'Soru 2 · Deterjan markaları (eksik gözlemli Latin kare)',
    'Bir deterjan üreticisi bileşimlerinde çok az değişiklik olan beş farklı deterjanı farklı isimler ile piyasaya sürüyor. Bu ürünleri beş farklı şehirde ve beş farklı ambalaj şekli ile pazarlıyor. '
    'Deterjanların bir yıl içindeki satış miktarları ton olarak verildiğine göre satış bakımından deterjan markaları arasında fark var mıdır?\n\n'
    'Şehir \\ Ambalaj   I      II     III    IV     V\n1               -     A=45   B=60   D=76   E=61\n2             E=60    D=75   C=76   A=39   B=59\n3             B=60    E=62   A=40   C=75   D=76\n4             D=74    C=78   E=61    -     A=41\n5             A=36    B=58   D=75   E=63   C=75',
    [step('Veri hazır: sehir (satır), ambalaj (sütun), deterjan (1–5 = A … E) ve veri (satış, ton); iki hücre boş (N = 23). Üç faktör de .sav dosyasında Nominal.'),
     normality_step(['veri'], ['deterjan'], 'her deterjan için', extra='B ve C gruplarında n = 4, K-S p boş kalır; S-W okunur.'),
     levene_step('veri', 'deterjan'),
     step(f'Eksik gözlemli Latin kare: {GLM}. Bağımlı = veri, Sabit faktörler = sehir, ambalaj, deterjan; Model → Özel: yalnızca ana etkiler; Post Hoc: deterjan için S-N-K ve Tukey. '
          f'{SP_GLM} → Post Hoc → SNK, Tukey',
          'glm_univariate', 'Latin kare (eksik gözlem) + S-N-K + Tukey', dv=['veri'], factors=['sehir', 'ambalaj', 'deterjan'], interactions=False, ss_type='3', posthoc=['snk', 'tukey'], homogeneity=False),
     step('Okuma: şehirler (p = 0.444) ve ambalajlar (p = 0.446) arasında fark yok; deterjanlar arasında çok güçlü fark var (F = 323.789, p < 0.001). S-N-K: {A} < {B, E} < {D, C}; Tukey: yalnızca B–E ve C–D farksızdır.')],
    section=SEC7, h0='Deterjan markaları arasında satış bakımından fark yoktur (şehirler ve ambalajlar için de ayrı ayrı)', h1='En az bir düzey farklıdır', dataset='k2',
    expected=[('S-W p (A / B / C / D / E)', '0.914 / 0.272 / 0.161 / 0.314 / 0.814'),
              ('Levene', '1.679 (4, 18), p = 0.199'),
              ('Düzeltilmiş model', 'KT 4092.499 (sd 12), KO 341.042, F = 111.974, p < 0.001; R² = 0.993 (düz. 0.984)'),
              ('sehir', 'KT 12.374 (sd 4), KO 3.094, F = 1.016, p = 0.444'),
              ('ambalaj', 'KT 12.327 (sd 4), KO 3.082, F = 1.012, p = 0.446'),
              ('deterjan', 'KT 3944.680 (sd 4), KO 986.170, F = 323.789, p < 0.001'),
              ('Hata', 'KT 30.457, sd 10, KO 3.046'),
              ('S-N-K deterjan', '{A 40.20} ; {B 59.25, E 61.40} (sig 0.093) ; {D 75.20, C 76.00} (sig 0.505); harmonik n = 4.545'),
              ('Tukey p', 'B–E 0.406; C–D 0.956; diğer tüm çiftler p < 0.001'),
              ('Tukey fark (SH)', 'A–B −19.05 (1.171); A–C −35.80 (1.171); A–D −35.00 (1.104); A–E −21.20 (1.104); B–C −16.75 (1.234); C–E 14.60 (1.171); D–E 13.80 (1.104)')],
    answer='Şehirler ve ambalajlar arasında satış farkı yok (p = 0.444 ve 0.446); deterjan markaları arasında çok büyük fark var (F = 323.789, p < 0.001). B ile E ve C ile D aynı alt kümede, yani birbirinden ayırt edilemiyor; '
           'diğer tüm çiftler farklı. En çok satan markalar C ve D, en az satan A.',
    notes=['İki hücre eksik olduğu için grup büyüklükleri eşit değil (B ve C: 4, diğerleri 5); S-N-K harmonik n = 4.545 kullanır ve I. tür hata garantisi yoktur, Tukey ise Tukey-Kramer ile düzeltilir.',
           'Eksik gözlem Latin kare dengesini bozar; Tip III KT\'ler yine de her faktörü diğerleri düzeltildikten sonra sınar.',
           'Post hoc isteği üç faktöre de uygulanır; yalnızca deterjan tablolarını okuyun.', 'Bu sorudaki K-S p değerleri ".200*" ya da boş olduğundan SPSS ile fark çıkmaz.']))
pack('ist367-uygulama-7.rders', 'İST367 · Uygulama 7 — Latin Kare Düzenleri',
     'Latin kare: üç faktörlü ana etki modeli, S-N-K ve Tukey karşılaştırmaları, yöntemler rasgele olduğunda varyans bileşeni; eksik gözlemli Latin kare. 3 soru.', D, I7)


# =====================================================================
# index.json: İST377 girdilerini koru, İST367'yi ekle (yeniden çalıştırmada eskileri at)
# =====================================================================
ipath = os.path.join(OUT, 'index.json')
old = json.load(open(ipath, encoding='utf-8')) if os.path.exists(ipath) else []
keep = [e for e in old if not e['file'].startswith('ist367-')]
with open(ipath, 'w', encoding='utf-8') as f:
    json.dump(keep + INDEX, f, ensure_ascii=False, indent=1)
for e in INDEX: print(e['file'], e['items'])
