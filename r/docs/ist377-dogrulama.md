# İST377 doğrulama notları (Parametrik Olmayan İstatistiksel Yöntemler)

Test dosyası: `r/tests/test_ist377.R` (`cd r && LC_ALL=C.UTF-8 Rscript tests/test_ist377.R`). Hocanın R kodundaki
(Uygulama 1-3) her soru aynı veriyle çalıştırılır. Base R işlevleri (`wilcox.test`, `mood.test`, `ks.test`, `kruskal.test`,
`friedman.test`, `cor.test`, `mcnemar.test`, `binom.test`) 1e-8 toleransla karşılaştırılır; `tseries::runs.test` ve
`goftest::cvm.test` kuruluysa doğrudan karşılaştırılır. K20 gereği R-Ders hiçbir pakete bağlı değildir.

## Paketli işlevler: nasıl doğrulandı
| Hocanın işlevi | R-Ders karşılığı | Doğrulama |
|---|---|---|
| `DescTools::SignTest` | `np_one_sample` (işaret), `np_two_related` (işaret) | p = `binom.test(S, n, .5, alternative)`; ortanca GA = `MedianCI` iki terimli sıra istatistiği mantığı (kaynak okundu: `k <- qbinom(...)`, `sort(x)[c(k, n-k+1)]`, ulaşılan düzey `1 - 2 pbinom(k-1)`); testte GA'nın tanımdan bağımsız bir döngüyle yeniden hesabı. **SignTest işlevinin kendi kaynağı ağdan alınamadı**; farklar sıfır olduğunda GA'nın hangi örneklemden hesaplandığı doğrulanamadı (R-Ders sıfır farkları atar; hocanın sorularında sıfır fark yok). |
| `DescTools::SiegelTukeyTest` | `np_two_independent` → `siegel` | Siegel-Tukey sıra şeması (1; 2,3; 4,5; ...) iki bağımsız uygulamayla N = 1..60 için aynı; eşit değerlerde ortalama sıra; sonra `wilcox.test` (x = Gruplar'daki 1. değer). Kaynak alınamadı: "greater" = 1. grubun ST sıraları büyük = 1. grup **daha az** yayılımlı varsayımı `wilcox.test` yönünden türetildi. |
| `PMCMRplus::kwAllPairsNemenyiTest(method="Chisq")` | `np_k_independent` → `nemenyi` | Kaynak okundu: `dif^2 / (N(N+1)/12 (1/ni+1/nj)) / C`, `p = 1 - pchisq(., k-1)`. Test: sıra toplamları + `kruskal.test` ile C'nin ayrı hesabı. |
| `PMCMRplus::frdAllPairsNemenyiTest` | `np_k_related` → `nemenyi` | Kaynak okundu: `q = |ΔR̄|/√(k(k+1)/(6n))`, `p = 1 - ptukey(q·√2, k, Inf)`. Test: sıra toplamları / √(nk(k+1)/12) ile `ptukey`. |
| `agricolae::durbin.test` | `np_k_related` → `durbin` | Kaynağın tarifi alındı (T = (t-1)·S1/(A-C), p = ki-kare, gl2 = bk-t-b+1, ikili t testi). Test: Conover (1999) formülünün farklı cebirsel biçimiyle T ve F; H0 altında benzetim kalibrasyonu. |
| `ppcor::pcor.test(method="kendall")` | `partial_cor` → `method = kendall` | **Kaynak alınamadı** (ağ). τ matrisinin tersinden kısmi τ, `Z = τ / √(2(2(n-g)+5) / (9(n-g)(n-g-1)))`, `p = 2 pnorm(-|Z|)` bellekteki ppcor formülüdür. Test: bir kontrol için `(τxy − τxz τyz)/√((1−τxz²)(1−τyz²))`, iki kontrol için özyinelemeli kısmi formül. |
| `goftest::cvm.test` | `ks_one` → `cvm` | Paket kuruluysa W² ve p 1e-7 içinde aynı (n = 5, 10, 30, 100 ve asimptotik). Bağımsız: Monte Carlo (n = 5, 10) ve asimptotik kritik değerler P(W²>0.461) = .050, P(W²>0.743) = .010. |

## SPSS notları (3 ondalık)
Tek örneklem Wilcoxon asimp. p = .093; seriler p = .098 (ortalama kesimi, süreklilik düzeltmeli); eşli Wilcoxon .005,
işaret .002; MW asimp. .018, kesin .017 ("2·(1 yönlü)"), sıra ort. 3.4 / 8.17; medyan testi .001, ikili .006 ve .023
(her çift kendi ortancasıyla, `> ortanca`, düzeltmesiz ki-kare, Bonferroni); KW .008, ikili (2-3) .008; Friedman .002,
ikili B-D .002. Hepsi tutuyor.

## SPSS ile R'ın (hocanın kodunun) farklı sayı verdiği yerler — uydurma ayar yapılmadı
1. **Wilcoxon (tek örneklem, eşli)**: SPSS asimptotik Z, bağ düzeltmeli, süreklilik düzeltmesiz (notlarda p = .093). R `wilcox.test`
   n < 50 ve bağ/sıfır yoksa **kesin** p verir (aynı veri: .109), bağ varsa süreklilik düzeltmeli normal yaklaşım. R-Ders ikisini de gösterir
   ("Asimp. Sig. (SPSS)" ve "p (R wilcox.test)").
2. **Seriler testi**: SPSS süreklilik düzeltmeli (notlardaki 30 değer için p = .098); `tseries::runs.test` düzeltmesiz (aynı veri p = .066).
   R-Ders varsayılanı SPSS'tir; `Süreklilik düzeltmesi` seçeneği kapatılınca `tseries` ile birebir (Soru 9, 10). Soru 9'daki R verisi
   31 değerlidir (notlardaki 30 değerli veriden farklı: son değerler `65,69,72,141,146`).
3. **Ki-kare uyum (Soru 11)**: `chisq.test(gözlenen, p=)` sd = k−1 = 5 alır; λ veriden tahmin edildiği için doğru sd = 4.
   R-Ders varsayılanı (sd = k−1−0) hocanın sonucudur; `Veriden tahmin edilen parametre sayısı = 1` ile sd = 4.
4. **Kendall korelasyonu (Soru 8)**: τ-b aynı; `cor.test(method="kendall")` bağ yoksa **kesin** p, R-Ders korelasyon menüsü (SPSS gibi)
   asimptotik normal p verir (menü bu görevde değiştirilmedi).
5. **McNemar (Soru 9)**: hocanın `mcnemar.test(correct = FALSE)`: χ² = (b−c)²/(b+c). R-Ders ana tablosu SPSS gibi ≤25 uyumsuz çiftte kesin binom p verir;
   `R çıktısını da göster` seçeneği düzeltmesiz/düzeltmeli ki-kareyi verir.
6. **Mann-Whitney ve eşli Wilcoxon (Soru 5-13)**: R varsayılanı: kesin (n < 50, bağ yok) ya da süreklilik düzeltmeli normal yaklaşım;
   SPSS: bağ düzeltmeli Z (düzeltmesiz) ve kesin p `2·(1 yönlü)`. `R çıktısını da göster` (rstyle) R'ın W/V ve p değerlerini verir.
7. **Tek yönlü (alternative)**: iki örneklemde "1. > 2." = x grubu (Gruplar'daki ilk değer / 1. ölçüm) büyük; KS'de "greater" = F1(x) > F2(x) (R tanımı).
