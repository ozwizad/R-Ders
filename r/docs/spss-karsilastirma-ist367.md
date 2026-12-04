# İST367 (Hacettepe) Uygulama 1–7: R-Ders ↔ SPSS karşılaştırması

Test: `cd r && LC_ALL=C.UTF-8 Rscript tests/test_ist367.R` (148 kontrol). Veri: dersin .sav dosyaları; beklenen sayılar hocanın SPSS çıktılarından,
SPSS'in gösterdiği ondalıkta. Uygulama 1 Soru 3 .sav'ında kilo değerleri 2 ondalıktan fazla basamak taşır (soru metni yuvarlanmış halidir; SPSS sayıları .sav'dan).

## Yeni / genişletilen özellikler
- Tek yönlü ANOVA: S-N-K (homojen alt kümeler), Tukey homojen alt kümeleri, kontrast katsayıları (Contrast Coefficients + Contrast Tests), Dunnett kontrol grubu seçimi, Tamhane T2.
- Genel Doğrusal Model > Tek Değişkenli: rasgele faktör yuvası, EMS tablosu, Hipotez/Hata satırlı testler (Satterthwaite), LSD ve S-N-K post hoc, "Ana etkileri karşılaştır" (LSD/Bonferroni/Šidák; L·β kontrastları).
- Yeni analiz Varyans Bileşenleri (`varcomp`, ANOVA/Tip I): beklenen kareler ortalaması doğrusal sistemi (dengesiz veri dahil).
- Keşfet: K-S (Lilliefors) istatistiği artık n = 3–4 için de verilir (SPSS gibi; p yalnız n ≥ 5).

## Eşleşme durumu
| Uygulama | R-Ders ile yapılır mı | SPSS eşleşmesi |
|---|---|---|
| U1 (tek yönlü ANOVA, Explore, Levene, Welch/BF) | Evet | Tam (3 ondalık) |
| U2 (LSD, SNK, kontrast, Dunnett, Tamhane) | Evet | Tam |
| U3 (rasgele tek yönlü, varyans bileşenleri) | Evet | Tam (36.903 / 5.700; 24340.950 / 2009.450) |
| U4 (tekrarlı ölçüm, karma tasarım) | Evet | Tam (Mauchly, GG/HF/alt sınır, EMM, ikili karş.) |
| U5 (RBD: sabit/rasgele/karma; eksik gözlem; SNK; VC) | Evet | Tam |
| U6 (BIBD; EMM tabanlı LSD) | Evet | Tam (SH 1.615, EMM 34.696 ...) |
| U7 (Latin kare; rasgele yöntem; VC; Tukey/SNK) | Evet | Tam |

## Sapmalar ve nedenleri
1. **Lilliefors K-S p (.10–.20 bandı).** SPSS tablo enterpolasyonu kullanır; R-Ders Dallal-Wilkinson yaklaşımını. p < .10'da 3 ondalıkta aynı (.077, .072, .019, .005);
   .10–.20'de en çok ~.015 sapar (R-Ders .116 / .117 / SPSS .124 / .130). 400 000 örnekli benzetimle kesin p: .118 ve .125 — R-Ders kesine daha yakındır, ayar yapılmadı.
   SPSS ".200*" (alt sınır) verdiği ve gerçek p .20'ye çok yakın olan bir durumda (U1S2 placebo, D = .267) R-Ders .196 gösterir. Testlerde bu bantta ±.015 / ≥ .19 toleransı kullanıldı.
2. **U6 Soru 2 satır etiketleri.** Hocanın tablosunda "Test" 291.000 ve "Günler" 148.333 yazıyor. .sav verisiyle düzeltilmiş (Tip III) KT: Test = 148.333 (F 2.227, p .203), Gün = 291.000 (F 4.369, p .073);
   iki yöntemle (`anova(lm())`) doğrulandı. Sayılar aynı, etiketler yer değiştirmiş (tablo elle düzenlenmiş görünüyor). R-Ders doğru etiketi verir.
3. **U2 Soru 3 yazılı veri.** Çözüm PDF'indeki Diyet5 satırı (7.85 … 6.66) soru metninden farklı basılmış; SPSS sayıları .sav (soru metni) verisiyle tutar.
4. **Tukey Minitab çıktısı (U5).** Minitab güven aralığı alt sınırı .0928, R-Ders .0930 (Minitab'ın qtukey'i 4 anlamlı basamak); fark ve p'ler aynı.
5. Dunnett p değerleri artık Gauss-Legendre ile (ortak Z ve s üzerinden iki küçük boyutlu integral; mvtnorm yok) ~1e-9 doğrulukta (bağımsız integral ve `mvtnorm::pmvt` ile doğrulandı). Not: çok değişkenli t için tek boyutlu integral yetmez; ortak ki-kare ölçeği ayrı bir boyuttur, bu yüzden z ve s birlikte alınır.

## Yöntem notları
- S-N-K: ortalamalar sıralanır; r ortalamayı kapsayan aralık için q = aralık / sqrt(MSE / n_h), p = ptukey(q, r, sd_hata). Anlamlı olmayan bir aralığın içindeki aralıklar da anlamlı sayılır (Newman-Keuls). Alt küme Sig. = aralığın kendi r'sindeki p; hiçbir alt kümeye girmeyen ortalama tek başına bir alt küme (Sig. 1.000). Dengesiz veride harmonik ortalama n.
- Varyans bileşenleri: terim sırası sabit ana etkiler, rasgele ana etkiler, etkileşimler (Tip I). Sabit terim rasgele terimden sonra girerse karesel terimi SPSS gibi yok sayılır. Negatif tahminler olduğu gibi gösterilir; yüzde paylarda 0 sayılır. Sabit faktör varken toplam varyans tanımsız olduğundan yüzde verilmez (hocanın U5-c yorumu).
- Rasgele faktörlü GLM yalnızca Tip III KT ile çalışır (diğer türler seçilirse uyarıyla Tip III). Payda: E(KO) eşleşmesini sağlayan en küçük KO birleşimi; birleşik ise Satterthwaite sd.
