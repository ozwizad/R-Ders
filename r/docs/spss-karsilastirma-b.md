# SPSS karşılaştırması: B mühendisi analizleri

Kapsam: `linreg`, `logreg`, `reliability`, `factor`, `chisq_gof`, `binomial`, `runs`, `ks_one`, `np_two_independent`, `np_k_independent`, `np_two_related`, `np_k_related`, `graph_*`.
Hepsi `rders_<id>(data, opts)` imzalıdır, sözleşme v0.2 blokları döndürür, çalışma zamanında hiçbir paket kullanmaz. Doğrulama `tests/test_b.R` içindedir (lm, glm, anova/add1/drop1, wilcox.test, kruskal.test, friedman.test, binom.test, ks.test, mcnemar.test, factanal, prcomp, stats::varimax/promax, psych/car/lmtest yalnızca testte).

Genel kural: SPSS'in çıktı sırası korunur; tablo başlıkları Türkçeleştirilir; SPSS'te sütun olarak değişken gelen tablolar (Test İstatistikleri gibi) burada **satır başına bir değişken** olarak verilir (sözleşmede sütun tipi satır bazında değiştirilemediği için).
Eksik değer: liste bazında silme (SPSS varsayılanı); çıkarılan sayı `warnings` içinde `NA_REMOVED`.

## linreg (Doğrusal Regresyon)
| SPSS tablosu | Durum |
|---|---|
| Descriptive Statistics, Correlations (Pearson, Sig. 1-tailed, N) | `descriptives` seçeneğiyle |
| Variables Entered/Removed (Method: Enter / Stepwise / Forward / Backward ölçüt metniyle) | var |
| Model Summary: R, R², Adj. R², SE, **R² Change, F Change, df1, df2, Sig. F Change, Durbin-Watson** (model başına satır) | var |
| ANOVA (her model için Regresyon/Artık/Toplam) | var |
| Coefficients: B, SE, Beta, t, Sig., %GA, zero-order/partial/part (`part_partial`), Tolerance, VIF (`assumptions`) | var |
| Excluded Variables: Beta In, t, Sig., Partial Corr., Tolerance (+ VIF, Min. Tolerance) | Enter dışındaki yöntemlerde (ve backward'da çıkarılanlar) |
| Collinearity Diagnostics: Eigenvalue, Condition Index, Variance Proportions | `assumptions` açıkken, model başına |
| Casewise Diagnostics (|ZRESID| > 3) | `casewise` ile; uç gözlem yoksa not |
| Residuals Statistics (Pred., Std. Pred., SE pred., Adjusted pred., Resid., Std. Resid., Stud. Resid., Deleted Resid., Stud. Deleted Resid., Mahal., Cook, Centered Leverage) | var |
| Grafikler: histogram (std. artık, normal eğri), normal P-P, ZRESID–ZPRED; ek olarak Q-Q | var |
| Kaydet: PRE_1, RES_1, ZRE_1 (=artık/σ̂, SPSS tanımı), COO_1 | özgün satırlara hizalı, dışlananlar `null` |

Bilinen farklar:
- Seçim ölçütleri sabit: PIN = .05, POUT = .10 (katalogda seçenek yok). Giriş/çıkarma F-olasılığı (= tek terimli t testinin p'si) ile yapılır; giriş için SPSS'teki gibi tolerans > .0001 koşulu vardır.
- Kategorik yordayıcılar kukla sütunlara açılır (referans = ilk düzey, SPSS'te kullanıcı elle yapar). Stepwise/Forward/Backward'da her kukla sütun **ayrı aday** sayılır (SPSS ile aynı, R'ın `add1/drop1` terim bütünlüğünden farklı); `code` alanındaki R kodu terim bazlıdır ve bu notu içerir.
- Backward'da son kalan tek değişken çıkarılmaz (SPSS çıkarabilir).
- Çıkarma adımlarında F Change, çıkarılan değişkenin büyük modeldeki kısmi F'sidir (df2 büyük modelden); R² Change negatiftir. Bu SPSS'in yazımından doğrulanmamış bir yorumdur.
- Tolerance/VIF SPSS'te yalnızca "Collinearity diagnostics" seçilince çıkar; burada `assumptions` seçeneğine bağlanmıştır. Durbin-Watson için p değeri verilmez (SPSS de vermez).
- P-P grafiğinde gözlenen olasılık Blom ((i−3/8)/(n+1/4)); histogram kutuları 0.5 genişliğinde.

## logreg (İkili Lojistik Regresyon)
Üretilen: Case Processing Summary, Dependent Variable Encoding, Categorical Variables Codings, **Blok 0** (Classification Table, Variables in the Equation [Sabit], Variables not in the Equation [skor, kategorik için toplu satır + kuklalar + Overall Statistics]), **Blok 1** (Omnibus Tests Step/Block/Model, Model Summary −2LL/Cox-Snell/Nagelkerke, Hosmer-Lemeshow testi + olasılık tablosu, Classification Table, Variables in the Equation B/S.E./Wald/df/Sig./Exp(B)/%95 GA). Forward/Backward LR için adım başına aynı tablolar + Model if Term Removed + Variables not in the Equation. `PRE_1`, `PGR_1` kaydı (PGR_1 = 0/1).

Bilinen farklar:
- Kategorik ortak değişkenlerde SPSS varsayılanı olan **son düzey referans** (Indicator) kullanılır; parametre adları `g(1)`, `g(2)` (linreg'deki "ilk düzey referans"tan farklıdır, bilerek).
- Yineleme dipnotu "N numaralı yinelemede sonlandırıldı": SPSS ölçütü (parametre değişimi < .001) izlenir, ancak tahminler tam yakınsamaya (1e-10) götürülür; yineleme numarası SPSS ile bir fark gösterebilir.
- Hosmer-Lemeshow gruplaması SPSS'in belgelenmiş mantığına göre (sıralı olasılıklar, ~eşit gruplar, eşit olasılıklar aynı grupta) yazıldı; eşit olasılıkların bol olduğu verilerde grup sınırları SPSS'ten sapabilir. Eşit grup/benzersiz olasılıkta bağımsız hesapla doğrulandı.
- Sınıflama: tahmin olasılığı **> kesim** ise 1 (eşitlikte 0). Tam eşit olasılıkta (ör. %50/%50 Blok 0) SPSS'ten farklı olabilir.
- Forward LR girişi skor testiyle (SPSS gibi), çıkarma LR ile; PIN .05 / POUT .10 sabit. Çıkarma adımında "Adım" ki-karesi ve sd negatif gösterilir (SPSS gibi). Conditional ve Wald yöntemleri yok. Etkileşim terimi yok.
- Ayrışma (separation): yakınsama yoksa, olasılıklar 0/1'e dayanırsa ya da SE > 1000 ise `SEPARATION` uyarısı verilir; SPSS'in iletisi yerine genel Türkçe uyarı.
- Exp(B) GA Wald tabanlıdır (z = 1.959964), SPSS ile aynı.

## reliability (Güvenilirlik)
Alfa modeli: Case Processing Summary, Reliability Statistics (α, standardize α, madde sayısı), Item Statistics, Inter-Item Correlation Matrix, Item-Total Statistics (ölçek ort./varyansı madde silinirse, düzeltilmiş madde-toplam r, SMC, α madde silinirse), Scale Statistics.
İki yarı: Reliability Statistics (Bölüm 1/2 α ve madde sayısı, formlar arası r, Spearman-Brown eşit/eşit olmayan, Guttman), Scale Statistics (Bölüm 1, Bölüm 2, her ikisi). Bölüm 1 = ilk ⌈k/2⌉ madde (SPSS gibi).

Bilinen farklar:
- SMC sütunu SPSS'te yalnızca "Inter-item" seçilince görünür; burada Item-Total tablosunda her zaman vardır.
- Eşit olmayan uzunlukta Spearman-Brown: SPSS'in formülü kaynaklardan doğrulanamadı. Burada standardize paralel madde modelinden (r = n₁n₂u/√[n₁(1+(n₁−1)u)·n₂(1+(n₂−1)u)]) madde başına güvenirlik u çözülür, toplam n·u/(1+(n−1)u) alınır. n₁ = n₂ olduğunda 2r/(1+r) ile birebir aynıdır (SPSS çiftli sayıda maddede iki katsayıyı aynı verir); 3+2 gibi bölmelerde SPSS'ten küçük sapma olabilir.
- Hotelling T², Tukey toplamsallık, ANOVA tablosu, ICC yok. Madde 1 ya da 2 ise "α silinirse" boştur.
- Alfa negatifse `NEGATIVE_ALPHA` uyarısı (SPSS da uyarır).

## factor (Faktör Analizi)
Üretilen: KMO ve Bartlett (kısmi korelasyonlu KMO), Communalities (Initial/Extraction), Total Variance Explained (Initial / Extraction / Rotation; oblik döndürmede yalnızca Toplam), Scree (kind `scree`), Component/Factor Matrix, Rotated Component Matrix + Component Transformation Matrix (varimax), Pattern + Structure + Component Correlation Matrix (promax), ML için Goodness-of-fit Test. Küçük yükleri gizleme ve yüke göre sıralama (SPSS "sorted by size": baskın faktöre göre gruplar).

Bilinen farklar:
- Varimax `stats::varimax` (Kaiser normalleştirmeli, eps 1e-5, en çok 1000 yineleme); SPSS'in 25 yineleme sınırı ve "Rotation converged in N iterations" dipnotu yok.
- Promax `stats::promax(m = 4)` (varimax → güç dönüşümü). **Doğrudan Oblimin yok**: katalogdaki seçenek Promax'a yönlendirilir ve `OBLIMIN_APPROX` uyarısı verilir.
- Oblik döndürmede "Rotation Sums of Squared Loadings" toplamı örüntü × yapı sütun toplamı (= diag(Φ L'L)) olarak hesaplanır; SPSS'in tam tanımı doğrulanamadı.
- PAF: SMC başlangıcı, yakınsama .001, en çok 25 yineleme (SPSS varsayılanı); yakınsamazsa uyarı. ML: `factanal` (tekillik alt sınırı .005); Heywood durumunda SPSS'ten farklı davranabilir. ML için "Initial" ortak varyans SMC'dir.
- Eksenlerin işareti sütun toplamı pozitif olacak biçimde sabitlenir (SPSS işaret kuralı belgelenmemiştir).
- Anti-image, yeniden üretilen korelasyonlar, faktör skorları, çok sayıda betimsel seçenek yok. Betimsel tablo yalnızca `descriptives` seçeneğiyle (katalogda yok).

## chisq_gof, binomial, runs, ks_one
| Analiz | Tablolar | Notlar / farklar |
|---|---|---|
| chisq_gof | Frekanslar (Observed N, Expected N, Residual), Test Statistics (χ², df, Asymp. Sig., "0 hücre < 5" dipnotu) | Değişken başına frekans tablosu, tek birleşik test tablosu (satır = değişken) |
| binomial | Category, N, Observed Prop., Test Prop., Exact Sig. | Grup 1 = ilk görülen değer (SPSS gibi); p = .5'te çift yönlü, p ≠ .5'te tek yönlü kesin p + "alternatif hipotez" dipnotu. **Her N için kesin** p verilir; SPSS bazı sürümlerde N > 25'te Z yaklaşımı (Asymp. Sig.) verir. |
| runs | Test Value, Cases < / ≥, Total, Number of Runs, Z, Asymp. Sig. | Süreklilik düzeltmeli Z (±0.5 sıfıra doğru); medyan/ortalama/mod (birden çok mod: en küçüğü + uyarı) |
| ks_one | N, parametreler, Most Extreme Differences (Abs/Pos/Neg), Test Statistic, Asymp. Sig. | Normal/düzgün/Poisson/üstel; Poisson'da F₀ yalnızca gözlenen değerlerde değerlendirilir. Lilliefors p'si Dallal-Wilkinson (1986) yaklaşımıdır (SPSS Explore tablo interpolasyonu kullanır; fark küçük). `lilliefors = false` ya da normal dışı dağılımlarda klasik Kolmogorov asimptotik p. |

## np_two_independent
Ranks (N, Mean Rank, Sum of Ranks), Test Statistics: Mann-Whitney U (küçük U), Wilcoxon W (küçük grubun sıra toplamı), Z (eşit değer düzeltmeli, süreklilik düzeltmesiz; U küçük olduğundan Z ≤ 0), Asymp. Sig., Exact Sig. [2×(1 yönlü)] (N ≤ 40 ya da `exact` açıkken; eşit değerler için düzeltilmemiş), etki büyüklüğü r = |Z|/√N. Kolmogorov-Smirnov Z (Absolute/Positive/Negative, Z = D√(n₁n₂/N), Asymp. Sig.), Wald-Wolfowitz (seri sayısı, Z, Exact/Asymp. 1 yönlü; gruplar arası eşit değer varsa en az/en çok olası seri sayısı DP ile), Moses (gözlenen ve %5 kırpılmış kontrol grubu açıklığı, tam hipergeometrik 1 yönlü p; kaba kuvvetle doğrulandı).
Farklar: Moses'te eşit değerler için ortalama sıralar kullanılır (kesirli açıklık tam sayıya aşağı yuvarlanarak p'ye girer); kontrol grubu = ilk düzey. Monte Carlo p yok.

## np_k_independent
Ranks, Kruskal-Wallis H (eşit değer düzeltmeli), df, Asymp. Sig.; Medyan testi (> / ≤ medyan frekansları, χ², beklenen < 5 dipnotu); Jonckheere-Terpstra (Number of Levels, N, Observed/Mean/SD J-T, Std. J-T, Asymp. Sig.; eşit değer düzeltmeli varyans); Dunn ikili karşılaştırmaları (Test Statistic, Std. Error, Std. Test Statistic, Sig., Bonferroni Adj. Sig.).
Farklar: JT için kesin p yok; grup sırası düzey sırasıdır. Dunn standart hatası SPSS'in ikili karşılaştırma tablosundaki gibi tüm örneklem sıraları ve eşit değer düzeltmesiyle hesaplanır.

## np_two_related
Wilcoxon: Ranks (Negative/Positive/Ties/Total, a/b/c dipnotları), Z (negatif/pozitif sıralardan küçük olana dayanır, dipnot), Asymp. Sig., r = |Z|/√(2n) (N = toplam gözlem sayısı, Pallant). İşaret testi: Frequencies + n ≤ 25'te kesin binom, daha büyükte süreklilik düzeltmeli Z. McNemar: çapraz tablo + ≤ 25 uyumsuz çiftte kesin binom, > 25'te süreklilik düzeltmeli χ². **Marjinal homojenlik**: SPSS'in sıralı MH istatistiği yerine **Stuart-Maxwell χ²** (df = k−1) verilir; k = 2'de McNemar'ın düzeltmesiz χ²'sine eşittir. Uygun olmayan çiftler (ör. sayısal çiftte McNemar) uyarıyla atlanır.

## np_k_related
Ranks (sıra ortalamaları), Friedman (N, χ² eşit değer düzeltmeli, df, Asymp. Sig.), Kendall W (= χ²/(n(k−1))), Cochran Q (Frequencies + Q, df, Asymp. Sig.; ikili veride Friedman χ²'sine eşit olduğu testte doğrulandı). Post hoc yok.

## graph_* (yalnızca plot blokları + kısa not)
- histogram: Sturges + `pretty` kutuları ya da sabit sütun sayısı; normal eğri frekans ölçeğinde (n × kutu genişliği × φ); panel = düzey başına bir grafik (ortak kutu sınırları). SPSS Chart Builder kutu sınırlarıyla birebir aynı olmayabilir.
- bar: frekans ya da ortalama/medyan/toplam, kümeli seriler, ortalama için t tabanlı %95 GA hata çubukları (diğer istatistiklerde atlanır + uyarı).
- box: SPSS çeyrekleri (tip 6, ağırlıklı ortalama), bıyıklar 1.5×IQR içindeki en uç gözlem, aykırı değerler satır numarasıyla, 3×IQR ötesi `extreme: true` (SPSS yıldız).
- scatter: gruba göre seriler; uyum çizgisi tüm gözlemlere (gruba göre ayrı değil), doğrusal etiket "y = 1.77x + 0.39, R² = .24", loess `stats::loess` (varsayılan span .75); ≤ 2000 nokta eşit aralıklı seyreltme.
- line, pie: kategori başına istatistik / sayım.

## Üretilen `code` alanı
Her analiz için kendi başına çalışan, yorumlu düz R karşılığı üretilir (`lm`, `add1/drop1`, `glm`, `wilcox.test`, `kruskal.test`, `friedman.test`, `factanal` …); testte her biri gerçekten çalıştırılır. Base R'da karşılığı olmayan işlemler (Moses, Jonckheere-Terpstra, Lilliefors p) kodda formül olarak ya da açıklamalı yaklaşıklıkla verilir.
