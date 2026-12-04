# SPSS karşılaştırması (A mühendisliği analizleri)

Her satır: R-Ders analizi → birebir üretilen SPSS tabloları → bilinen farklar. Tüm sayılar `tests/test_a.R` içinde
R referans fonksiyonlarıyla (t.test, aov, TukeyHSD, chisq.test, fisher.test, cor.test, mauchly.test, manova, car, emmeans,
multcomp, rstatix, effectsize) doğrulanmıştır; SPSS ekran çıktısıyla doğrudan karşılaştırma yapılmamıştır (SPSS bu ortamda yok),
yalnızca SPSS belgelerindeki formüller ve bilinen örnekler (ör. mpg çarpıklık .672/SH .414) esas alınmıştır.

Sözleşme notu: v0.2'ye şu **isteğe bağlı** eklemeler yapıldı (UI yok sayarsa sütun `digits` değeriyle gösterilir):
`_digits` (satır düzeyinde ondalık sayısı, ör. N satırları için 0), tablo hücresinde `{v, flag}` (sözleşmede var),
çapraz tablo gövdesi önceden biçimlenmiş **metin** hücreleridir (sayı, beklenen, %, artık aynı sütunda karışık biçimli).

## frequencies — Frekanslar
| SPSS tablosu | Durum |
|---|---|
| Statistics | Yeniden düzenlendi: **satır = değişken, sütun = istatistik** (sözleşme sütun başına tür/digits ister). N geçerli/eksik, ortalama, SH, medyan, mod, SS, varyans, çarpıklık+SH, basıklık+SH, ranj, min, maks, toplam, çeyrekler, istenen yüzdelikler |
| Frequency Table | Geçerli / Eksik (Sistem) / Toplam; Frekans, Yüzde, Geçerli yüzde, Kümülatif yüzde |
| Grafik | Çubuk, pasta, histogram (normal eğrili) |

Farklar: yüzdelikler SPSS "HAVERAGE" = `quantile(type = 6)`. Birden çok mod varsa en küçüğü (dipnot). Kategorik değişkende yalnızca N ve mod.
Tablo 200 satırdan uzunsa kesilir (uyarı). Histogram sütun sayısı Sturges+`pretty` (SPSS'in otomatik sütunlarından farklı olabilir).

## descriptives — Betimsel
Descriptive Statistics (N, ranj, min, maks, toplam, ortalama+SH, SS, varyans, çarpıklık+SH, basıklık+SH, medyan) + "Geçerli N (liste bazında)".
`save_z` → `saved` (Z+ad). Farklar: yok (G1/G2 ve SH formülleri SPSS ile aynı). Eksikler değişken bazında dışlanır, uyarı verilir.

## explore — Keşfet
Case Processing Summary, Descriptives (ortalama, SH, %GA, %5 budanmış ort., medyan, varyans, SS, min, maks, ranj, IQR, çarpıklık/basıklık+SH),
Percentiles (ağırlıklı ort. + Tukey menteşeleri), Tests of Normality (K-S Lilliefors + Shapiro-Wilk), Extreme Values (5 en yüksek/en düşük, **veri satır no**),
histogram, normal Q-Q, kutu grafiği (Tukey menteşeleri, 1.5×IQR bıyık, aykırı satır no).
Farklar / sınırlamalar:
- **Lilliefors p** SPSS'in Lilliefors tablosu enterpolasyonu yerine Dallal-Wilkinson (1986) yaklaşımıyla hesaplanır (Monte Carlo ile doğrulandı); küçük farklar olabilir. p ≥ .20 → `.200*` ("gerçek anlamlılığın alt sınırı") SPSS gibi gösterilir.
- **%5 budanmış ortalama**: her uçtan n·0.05 gözlem atılır, kesirli kısım ağırlıkla (SPSS algoritma açıklaması). n·0.05 tam sayıysa `mean(x, trim = .05)` ile aynıdır; kesirliyse SPSS ile birebir olduğu belgeye dayalıdır, doğrulanamadı.
- IQR için type 6 yüzdelikler kullanılır. M-estimators (Huber vb.), ayrıntısız Q-Q (detrended) yok.
- Eksik veri: liste bazında (SPSS varsayılanı), uyarı verilir.

## crosstabs — Çapraz tablolar
Case Processing Summary; Crosstabulation (sayı, beklenen, satır/sütun/toplam %, std. artık, düzeltilmiş artık, Toplam satır/sütunları); Chi-Square Tests
(Pearson, süreklilik düzeltmesi [2×2], olabilirlik oranı, Fisher, doğrusal ilişki, McNemar, N); Symmetric Measures (phi, Cramér V, kontenjans, tau-b, tau-c, gamma, kappa);
Directional Measures (lambda simetrik + iki yönlü); Risk Estimate (OR + iki kohort RR, %95 GA). Katman → `_group` ile her katman düzeyi + "Toplam".
Farklar / sınırlamalar:
- Dipnot: "a. x hücrenin (%y) beklenen sayısı 5'ten küçük. En küçük beklenen sayı z." (SPSS çevirisi).
- **Fisher r×c**: SPSS yalnızca Exact modülüyle verir; biz `fisher.test` (Freeman-Halton) ile veriyoruz (büyük tablolarda hesaplanamazsa boş).
- **Lambda Yaklaşık T**: boş-olmayan ASE ile (SPSS'in boş hipotez ASE'si farklı olabilir); lambda simetrik ASE sayısal delta yöntemiyle (analitik formülle uyumu testlerde doğrulandı).
- Gamma/tau-b/tau-c: ASE (boş olmayan) ve T (boş hipotez ASE) formülleri SAS/SPSS belgelerinden; gamma ve tau-b ASE'si delta yöntemiyle çapraz doğrulandı. Kappa ASE vcd::Kappa ile aynı.
- Goodman-Kruskal tau, belirsizlik katsayısı, Somers d, Eta, Cochran-Mantel-Haenszel yok. McNemar yalnızca 2×2 (SPSS kesin binom p).
- Doğrusal ilişki testinde değişken sayısalsa değerleri, değilse düzey sırası skor kabul edilir.

## means — Ortalamalar
Case Processing Summary, Report (seçili istatistikler; 2 katmanda iç içe alt toplamlar), ANOVA Table + Measures of Association (eta, eta²; yalnızca 1. katman).
Fark: ANOVA'da "doğrusallık" bölünmesi (Linearity) yok.

## ttest_one / ttest_ind / ttest_paired
SPSS 27 tabloları: One-Sample Statistics/Test/Effect Sizes; Group Statistics, Independent Samples Test (Levene F/p, t, sd, **tek ve iki yönlü p**, fark, SH, GA, `columnGroups`), Independent Samples Effect Sizes;
Paired Samples Statistics/Correlations/Test/Effect Sizes. Levene ortalamaya dayalı. Cohen d standartlaştırıcısı SPSS 27 gibi (havuzlanmış SS; eşleştirilmişte farkların SS), Hedges düzeltmesi SS/J, GA merkezi olmayan t ile (effectsize ile ≤ 5e-4).
Farklar: **Glass delta yok**. Tek yönlü p = iki yönlü p/2 (SPSS gibi, yön denetlenmez). Eşleştirilmiş korelasyon tablosunda tek/iki yönlü p ikisi de var.

## anova_oneway — Tek yönlü ANOVA
Descriptives (GA, min, maks), Test of Homogeneity of Variances (4 Levene satırı), ANOVA, Robust Tests (Welch, Brown-Forsythe), ANOVA Effect Sizes,
Multiple Comparisons (Tukey, Bonferroni, Scheffé, LSD, Šidák, Games-Howell, Dunnett), Homogeneous Subsets (Tukey), ortalamalar grafiği.
Farklar / sınırlamalar:
- "Medyana dayalı, düzeltilmiş sd" satırı: Satterthwaite tipi df₂ = (Σu)²/Σ(u²/(n−1)) (Brown-Forsythe 1974 mantığı); SPSS ile birebir doğrulanamadı.
- Etki büyüklükleri: η² GA (merkezi olmayan F) tam; ε², ω² (sabit), ω² (rastgele; n = N/k varsayımıyla) için **GA verilmez**. SPSS standartlaştırıcı sütununu göstermez/verilmez.
- **Dunnett**: kontrol = ilk düzey, iki yönlü; çok değişkenli t olasılığı sayısal integralle (≈1e-4 mutlak hata; multcomp ile ≤ 5e-4 uyumlu). Tek yönlü Dunnett yok.
- Homojen alt kümeler yalnızca Tukey HSD için; alt kümeler harmonik ortalama n ile (SPSS gibi).

## glm_univariate — Tek değişkenli GLM
Between-Subjects Factors, Descriptive Statistics (iç içe alt toplamlar), Levene (4 satır, hücre bazlı), Tests of Between-Subjects Effects (Düzeltilmiş model, Kesişim, terimler, Hata, Toplam, Düzeltilmiş toplam; kısmi η²; R²/düz. R² dipnotu),
Estimated Marginal Means (SE, GA; ortak değişken ortalamada), Multiple Comparisons (gözlenen ortalamalar, tam model hata KO), profil grafiği (EM ortalamaları).
Tip III (sum-to-zero), II, I; Tip III/II car::Anova, Tip I anova() ile eşitliği doğrulandı; EM ortalamaları emmeans ile aynı.
Farklar / sınırlamalar: Tip I terim sırası: ortak değişkenler, faktörler, etkileşimler. Kesişim satırı Tip I'de N·ȳ². Gözlenen güç, parametre tahminleri, özel kontrastlar, EM ortalamaları için ikili karşılaştırma (COMPARE) yok.
Post hoc yalnızca ≥ 3 düzeyli faktörler için (SPSS gibi). Boş hücrelerde df'ler rank farkıyla; SPSS'in "tahmin edilemez" uyarıları yok.

## anova_rm — Tekrarlı ölçümler
Within-Subjects Factors, (Between-Subjects Factors), Descriptive Statistics, Multivariate Tests (Pillai, Wilks, Hotelling, Roy; stats::manova ile doğrulandı), Mauchly (W, ki-kare, df, p, GG/HF/alt sınır ε),
Tests of Within-Subjects Effects (Küresellik varsayıldı / GG / HF / Alt sınır, kısmi η²), Tests of Between-Subjects Effects, Estimated Marginal Means, Pairwise Comparisons (LSD/Bonferroni/Šidák, düzeltilmiş GA), profil grafiği.
Farklar / sınırlamalar:
- Mauchly p **SPSS gibi yalın ki-kare** yaklaşımı (R'nin `mauchly.test`'i ikinci derece terim ekler; fark < 5e-4).
- Huynh-Feldt ε: Lecoutre düzeltmeli (SPSS gibi; tek grupta klasik HF ile aynı), 1'de kırpılır.
- **Yok:** Tests of Within-Subjects Contrasts (polinom kontrastlar), birden çok denek içi faktör, ortak değişken, denekler arası faktör için EM/ikili karşılaştırma, gözlenen güç. Tek bir denek içi faktör ve en çok bir denekler arası faktör.
- Eksik veri: liste bazında.

## correlation — İki değişkenli korelasyon
Pearson/Spearman/Kendall tau-b matrisleri: her değişken için r, p, N satırı (`_group`), `{v, flag}` ile * / ** işaretleri ve dipnotlar, ortalama/SS tablosu, saçılım+uyum çizgisi.
Farklar: Spearman/Kendall **ayrı tablolar** (SPSS tek "Nonparametric Correlations" tablosunda). Spearman p SPSS gibi t yaklaşımı; Kendall p normal yaklaşımı (bağ düzeltmeli). Kendall tau-a/c yok. Tek yönlü p = p/2.
Çapraz çarpım sapmaları/kovaryans (SPSS "Cross-product deviations") yok. Sıralı faktör kodları sayıya çevrilir.

## partial_cor — Kısmi korelasyon
Zero-order (isteğe bağlı) blok ve kısmi korelasyon matrisi (r, p, sd = N − 2 − k); liste bazında eksik dışlama. Farklar: SPSS'in "-none-" bloğundaki df = N − 2 satırı eklenmiştir; işaret/yıldız yok (SPSS de koymaz).
