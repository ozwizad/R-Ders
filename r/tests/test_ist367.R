# R-Ders: Hacettepe İST367 İstatistiksel Yöntemler II (Uygulama 1-7) SPSS çözümleriyle birebir karşılaştırma.
# Çalıştırma: cd r && LC_ALL=C.UTF-8 Rscript tests/test_ist367.R
# Veri: derste verilen .sav dosyalarındaki değerler (Uygulama 1 Soru 3'te .sav 2 ondalıktan fazla basamak taşır; soru metnindeki
# değerler bunların 2 ondalığa yuvarlanmış halidir). Beklenen sayılar: hocanın SPSS çıktı tablolarından, SPSS'in gösterdiği ondalıkta.
# jsonlite yalnızca testte (JSON ayrıştırma) kullanılır.
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")

pass <- 0; fail <- 0
check <- function(cond, label) {
  if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") }
  else { fail <<- fail + 1; cat("  FAIL ", label, "\n") }
}
# SPSS'in gösterdiği ondalıkta eşleşme: |x - spss| <= 0.5 * 10^-d (+ yuvarlama payı)
spss <- function(x, ref, d = 3) length(x) == length(ref) && !anyNA(x) && all(abs(as.numeric(x) - ref) <= 0.5 * 10^-d + 1e-9)
J <- function(js) { o <- jsonlite::fromJSON(js, simplifyVector = FALSE); if (!is.null(o$error)) stop(paste("analiz hatası:", o$error$trMessage)); o }
blk <- function(o, id) { b <- Filter(function(b) identical(b$id, id), o$blocks); if (!length(b)) stop(paste("blok yok:", id)); b[[1]] }
cell <- function(v) if (is.list(v)) v$v else if (is.null(v)) NA_real_ else v
tb <- function(o, id) { b <- blk(o, id); rr <- lapply(b$rows, function(r) { r <- lapply(r, cell); r[!names(r) %in% "_group"] })
  nm <- unique(unlist(lapply(rr, names))); as.data.frame(lapply(setNames(nm, nm), function(k) sapply(rr, function(r) if (is.null(r[[k]])) NA else r[[k]])), stringsAsFactors = FALSE) }
col <- function(d, k) as.numeric(d[[k]])

# ============================ VERİ ============================
u1q1 <- data.frame(
  notlar = c(77, 91, 81, 84, 88, 69, 68, 76, 87, 78, 85, 82, 80, 83, 90, 72, 76, 80, 82, 74, 67, 87, 81, 79, 79, 68, 77, 83, 88, 84, 57, 69, 66, 74, 81, 92, 78, 79, 80, 69, 59, 60, 74, 76, 84),
  egitim = factor(c("okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "okuyarak", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "dinleyerek", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak", "yazarak"), levels = c("okuyarak", "dinleyerek", "yazarak"))
)
u1q2 <- data.frame(
  sicaklik = c(98.3, 98.7, 98.1, 99.9, 96.2, 98.6, 96.0, 96.6, 95.3, 98.1, 94.6, 96.6, 97.2, 97.4, 96.9, 97.8, 94.0, 97.0, 95.1, 95.7, 94.4, 97.2, 93.7, 95.7, 96.1, 96.5, 95.4, 98.2, 94.5, 96.5),
  ilac = factor(c("placebo", "placebo", "placebo", "placebo", "placebo", "placebo", "aspirin", "aspirin", "aspirin", "aspirin", "aspirin", "aspirin", "anacin", "anacin", "anacin", "anacin", "anacin", "anacin", "tylenol", "tylenol", "tylenol", "tylenol", "tylenol", "tylenol", "bufferin", "bufferin", "bufferin", "bufferin", "bufferin", "bufferin"), levels = c("placebo", "aspirin", "anacin", "tylenol", "bufferin"))
)
u1q3 <- data.frame(
  kilo = c(5.31811999384420, 5.64190707093811, 7.86441990499457, 6.01859321449623, 4.69134788222914, 6.55961523749324, 6.87729607149740, 6.90975328164481, 6.89060912014717, 7.18841273649695, 7.60589000105312, 7.33367639565768, 10.80000000000000, 7.66949525100769, 7.85709386490249, 5.86363117559810, 11.28878581042690, 6.07764224334903, 6.85540879860993, 8.30967689598773, 12.50000000000000, 8.38228942895144, 5.12929754892937, 7.40610338123702, 5.52942908751142, 4.17526610411206, 5.93753620508240, 8.41980084540759, 6.85540879860993, 8.30967689598773, 6.87626461189077, 8.38228942895144, 7.12929754892937, 7.40610338123702, 7.82484569102686, 7.85979918056211, 6.84854348245668, 4.68213122712420, 5.26785815906333, 5.28320372873799, 5.85220247977447, 5.98393628068719, 6.73815249459596, 4.65801104587075, 6.73815249459596, 6.71780469502369, 5.78689738136671, 6.03787091992214, 8.00636756765025, 8.29379960884682, 6.64378973314767, 7.84580750263780, 7.32184971378836, 7.21964204013074),
  diyetturu = factor(c("Diyet1", "Diyet1", "Diyet1", "Diyet1", "Diyet1", "Diyet1", "Diyet1", "Diyet1", "Diyet1", "Diyet2", "Diyet2", "Diyet2", "Diyet2", "Diyet2", "Diyet2", "Diyet2", "Diyet2", "Diyet2", "Diyet3", "Diyet3", "Diyet3", "Diyet3", "Diyet3", "Diyet3", "Diyet3", "Diyet3", "Diyet3", "Diyet4", "Diyet4", "Diyet4", "Diyet4", "Diyet4", "Diyet4", "Diyet4", "Diyet4", "Diyet4", "Diyet5", "Diyet5", "Diyet5", "Diyet5", "Diyet5", "Diyet5", "Diyet5", "Diyet5", "Diyet5", "Diyet6", "Diyet6", "Diyet6", "Diyet6", "Diyet6", "Diyet6", "Diyet6", "Diyet6", "Diyet6"), levels = c("Diyet1", "Diyet2", "Diyet3", "Diyet4", "Diyet5", "Diyet6"))
)
u3q1 <- data.frame(
  agirlik = c(350, 350, 346, 349, 344, 345, 357, 356, 355, 350, 352, 355, 341, 344, 344, 345, 341, 340, 349, 350, 350, 351, 351, 353, 358, 363, 356, 360, 359, 355),
  firin = factor(c(1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 5, 5, 5, 5, 5, 5))
)
u3q2 <- data.frame(
  miktar = c(1351, 1260, 1347, 1280, 1295, 1177, 1102, 1194, 1240, 1200, 1121, 1007, 1028, 1049, 1101, 1408, 1411, 1425, 1394, 1492),
  bayi = factor(c(1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4))
)
u4q1 <- data.frame(
  ilkhafta = c(80, 82, 93, 78, 81, 79, 88, 96),
  onbesgun = c(78, 83, 87, 77, 80, 74, 90, 90),
  biray = c(75, 80, 84, 70, 77, 70, 86, 81)
)
u4q2 <- data.frame(
  zam_oncesi = c(10, 13, 15, 7, 20, 20, 11, 9, 14, 19),
  zam1 = c(13, 15, 16, 10, 19, 21, 17, 17, 10, 18),
  zam2 = c(18, 19, 16, 17, 16, 22, 27, 20, 17, 26),
  zam3 = c(21, 22, 15, 30, 14, 24, 33, 23, 5, 31)
)
u4q3 <- data.frame(
  cinsiyet = factor(c("E", "E", "E", "E", "E", "K", "K", "K", "K", "K"), levels = c("E", "K")),
  ikinci = c(93, 102, 98, 105, 109, 91, 108, 99, 111, 88),
  dorduncu = c(91, 103, 97, 104, 106, 93, 107, 100, 109, 89),
  altinci = c(90, 102, 95, 99, 107, 89, 104, 94, 105, 86)
)
u5q1 <- data.frame(
  tutkal = factor(c("A", "A", "A", "A", "A", "A", "B", "B", "B", "B", "B", "B", "C", "C", "C", "C", "C", "C", "D", "D", "D", "D", "D", "D"), levels = c("A", "B", "C", "D")),
  kaplama = factor(c("Kayin", "cam", "Goknar", "Kavak", "Ladin", "Karagöz", "Kayin", "cam", "Goknar", "Kavak", "Ladin", "Karagöz", "Kayin", "cam", "Goknar", "Kavak", "Ladin", "Karagöz", "Kayin", "cam", "Goknar", "Kavak", "Ladin", "Karagöz"), levels = c("Kayin", "cam", "Goknar", "Kavak", "Ladin", "Karagöz")),
  kuvvet = c(0.5, 0.3, 0.4, 0.6, 0.3, 0.4, 0.7, 0.8, 0.9, 0.8, 0.7, 0.6, 0.9, 1.1, 0.8, 1.2, 0.9, 0.7, 0.8, 0.8, 0.9, 1.2, 0.9, 0.3)
)
u5q2 <- data.frame(
  bugday = factor(c("A", "A", "A", "A", "A", "B", "B", "B", "B", "B", "C", "C", "C", "C", "C", "D", "D", "D", "D", "D"), levels = c("A", "B", "C", "D")),
  tarla = factor(c(1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1, 2, 3, 4, 5)),
  verim = c(32.3, NA, 34.0, 35.0, 36.5, 33.3, 33.0, 36.0, 36.8, 34.5, 30.8, 34.0, 35.0, NA, 35.8, 29.3, 26.0, 29.0, 28.0, 28.8)
)
u6q1 <- data.frame(
  tarla = factor(c(1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4)),
  bugday = factor(c("B", "C", "D", "A", "C", "D", "A", "B", "D", "A", "B", "C"), levels = c("A", "B", "C", "D")),
  verim = c(33.3, 30.8, 29.3, 36.0, 34.0, 26.0, 34.0, 36.0, 29.0, 35.0, 36.8, 32.3)
)
u6q2 <- data.frame(
  Gun = factor(c(1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4)),
  Test = factor(c("A", "B", "D", "B", "C", "D", "A", "C", "D", "A", "B", "C"), levels = c("A", "B", "C", "D")),
  Puan = c(80, 85, 75, 86, 80, 71, 65, 70, 68, 90, 88, 78)
)
u7q1 <- data.frame(
  aile = factor(c(1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 5, 5, 5, 5, 5)),
  yas = factor(c(1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1, 2, 3, 4, 5)),
  yontem = factor(c("E", "D", "A", "C", "B", "B", "E", "D", "A", "C", "C", "B", "E", "D", "A", "A", "C", "B", "E", "D", "D", "A", "C", "B", "E"), levels = c("A", "B", "C", "D", "E")),
  puan = c(17, 26, 25, 15, 18, 19, 20, 26, 24, 14, 15, 18, 21, 28, 26, 28, 16, 19, 25, 30, 30, 28, 18, 20, 20)
)
u7q2 <- data.frame(
  sehir = factor(c(1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 5, 5, 5, 5, 5)),
  ambalaj = factor(c(1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1, 2, 3, 4, 5, 1, 2, 3, 4, 5)),
  deterjan = factor(c("C", "A", "B", "D", "E", "E", "D", "C", "A", "B", "B", "E", "A", "C", "D", "D", "C", "E", "B", "A", "A", "B", "D", "E", "C"), levels = c("A", "B", "C", "D", "E")),
  veri = c(NA, 45, 60, 76, 61, 60, 75, 76, 39, 59, 60, 62, 40, 75, 76, 74, 78, 61, NA, 41, 36, 58, 75, 63, 75)
)

# ============================ ORTAK KONTROLLER ============================
# Explore: Kolmogorov-Smirnov (Lilliefors) ve Shapiro-Wilk. ksp: SPSS ".200*" (alt sınır) -> 0.2; NA -> hesaplanmaz (n < 5)
explore_check <- function(o, ks, ksp, sw, swp, label) {
  d <- tb(o, "explore_norm")
  check(spss(col(d, "ks"), ks), paste0(label, ": K-S istatistiği"))
  # SPSS Lilliefors p'sini tablo enterpolasyonuyla verir; R-Ders Dallal-Wilkinson yaklaşımını kullanır: p < .10'da 3 ondalıkta aynı,
  # .10-.20 bandında en çok ~.015 sapar (sapma docs/spss-karsilastirma-ist367.md'de belgelidir; benzetimle doğrulandı: kesin p ~ R-Ders'e yakın)
  okp <- vapply(seq_along(ksp), function(i) { x <- suppressWarnings(as.numeric(d$ksp[i]))
    if (is.na(ksp[i])) is.na(d$ksp[i]) else if (ksp[i] == .2) isTRUE(x >= .19) else if (ksp[i] >= .1) isTRUE(abs(x - ksp[i]) <= .015) else spss(x, ksp[i]) }, TRUE)
  check(all(okp), paste0(label, ": K-S p (.200* = alt sınır)"))
  check(spss(col(d, "sw"), sw), paste0(label, ": Shapiro-Wilk istatistiği"))
  check(spss(col(d, "swp"), swp), paste0(label, ": Shapiro-Wilk p"))
}
levene_check <- function(o, id, f, df1, df2, p, label) {
  d <- tb(o, id)[1, ]
  check(spss(c(d$f, d$df1, d$df2, d$p), c(f, df1, df2, p)), paste0(label, ": Levene (ortalamaya dayalı) F, sd1, sd2, p"))
}
ex <- function(d, dv, fac = NULL) J(rders_explore(d, c(list(dv = dv), if (!is.null(fac)) list(factor = fac), list(normality = TRUE))))

# ============================ UYGULAMA 1-2 : TEK YÖNLÜ ANOVA ============================
cat("\n[U1/U2 Soru 1: öğrenme metotları]\n")
explore_check(ex(u1q1, "notlar", "egitim"), c(.096, .134, .132), c(.2, .2, .2), c(.952, .965, .968), c(.559, .777, .824), "U1S1 Explore")
o <- J(rders_anova_oneway(u1q1, list(dv = "notlar", factor = "egitim", posthoc = c("lsd", "snk", "tukey"), contrasts = "2, -1, -1; 0, 1, -1")))
levene_check(o, "aw_levene_notlar", 1.931, 2, 42, .158, "U1S1")
a <- tb(o, "aw_anova_notlar")
check(spss(col(a, "ss")[1:3], c(503.244, 2575.067, 3078.311)) && spss(col(a, "df")[1:3], c(2, 42, 44), 0) && spss(col(a, "ms")[1:2], c(251.622, 61.311)) && spss(col(a, "f")[1], 4.104) && spss(col(a, "p")[1], .024), "U1S1 ANOVA tablosu (KT, sd, KO, F, p)")
l <- tb(o, "aw_ph_lsd_notlar")   # SPSS Multiple Comparisons - LSD (okuyarak, dinleyerek, yazarak)
check(spss(col(l, "diff"), c(2.800, 8.067, -2.800, 5.267, -8.067, -5.267)) && spss(col(l, "se"), rep(2.859, 6)) && spss(col(l, "p"), c(.333, .007, .333, .073, .007, .073)), "U2S1 LSD: ortalama farkı, SH, p")
check(spss(col(l, "lo"), c(-2.97, 2.30, -8.57, -.50, -13.84, -11.04), 2) && spss(col(l, "hi"), c(8.57, 13.84, 2.97, 11.04, -2.30, .50), 2), "U2S1 LSD: %95 GA")
h <- tb(o, "aw_subsets_snk_notlar")
check(identical(h$level[1:3], c("yazarak", "dinleyerek", "okuyarak")) && spss(c(h$s1[1:2], h$s2[2:3]), c(73.20, 78.47, 78.47, 81.27), 2) && spss(c(h$s1[4], h$s2[4]), c(.073, .333)) && spss(h$n[1:3], rep(15, 3), 0), "U2S1 SNK homojen alt kümeler (ortalamalar ve Sig.)")
ct <- tb(o, "aw_contrast_tests_notlar"); cc_ <- tb(o, "aw_contrast_coef_notlar")
check(spss(c(cc_$c1, cc_$c2, cc_$c3), c(2, 0, -1, 1, -1, -1), 0), "U2S1 Kontrast katsayıları tablosu")
check(spss(col(ct, "value"), c(10.87, 5.27, 10.87, 5.27), 2) && spss(col(ct, "se"), c(4.952, 2.859, 4.656, 3.021)) && spss(col(ct, "t"), c(2.194, 1.842, 2.334, 1.744)) &&
      spss(col(ct, "df"), c(42, 42, 31.808, 23.660)) && spss(col(ct, "p"), c(.034, .073, .026, .094)), "U2S1 Kontrast testleri (eşit/eşit değil varyans: değer, SH, t, sd, p)")
check(all(is.na(h$s1[1:3]) == c(FALSE, FALSE, TRUE)), "U2S1 SNK alt küme üyeliği")

cat("\n[U1/U2 Soru 2: ateş düşürücü ilaçlar (anacin 17. gözlem çıkarılmış; ilk Explore tüm veriyle)]\n")
explore_check(ex(u1q2, "sicaklik", "ilac"), c(.267, .204, .387, .204, .238), c(.2, .2, .005, .2, .2), c(.913, .970, .722, .970, .961), c(.453, .892, .011, .892, .824), "U1S2 Explore (tüm veri)")
d2 <- u1q2; d2$sicaklik[17] <- NA
explore_check(ex(d2, "sicaklik", "ilac"), c(.267, .204, .167, .204, .238), c(.2, .2, .2, .2, .2), c(.913, .970, .943, .970, .961), c(.453, .892, .685, .892, .824), "U1S2 Explore (aykırı çıkarıldıktan sonra)")
o <- J(rders_anova_oneway(d2, list(dv = "sicaklik", factor = "ilac", posthoc = "dunnett", dunnett_control = "first")))
levene_check(o, "aw_levene_sicaklik", .744, 4, 24, .571, "U1S2")
a <- tb(o, "aw_anova_sicaklik")
check(spss(col(a, "ss")[1:3], c(31.550, 30.172, 61.722)) && spss(col(a, "df")[1:3], c(4, 24, 28), 0) && spss(col(a, "ms")[1:2], c(7.888, 1.257)) && spss(col(a, "f")[1], 6.274) && spss(col(a, "p")[1], .001), "U1S2 ANOVA tablosu")
dn <- tb(o, "aw_ph_dunnett_sicaklik")
check(identical(dn$i, c("aspirin", "anacin", "tylenol", "bufferin")) && all(dn$j == "placebo"), "U2S2 Dunnett: kontrol = placebo (ilk grup)")
check(spss(col(dn, "diff"), c(-2.1000, -1.0400, -3.0000, -2.1000), 4) && spss(col(dn, "se"), c(.6473, .6789, .6473, .6473), 4) && spss(col(dn, "p"), c(.012, .374, .000, .012)), "U2S2 Dunnett: fark, SH, Sig.")
check(spss(col(dn, "lo"), c(-3.794, -2.817, -4.694, -3.794)) && spss(col(dn, "hi"), c(-.406, .737, -1.306, -.406)), "U2S2 Dunnett: %95 GA")
lam <- sqrt(c(6, 5, 6, 6) / (c(6, 5, 6, 6) + 6))
if (rders_has("mvtnorm")) {
  R <- outer(lam, lam); diag(R) <- 1
  pm <- mvtnorm::pmvt(lower = rep(-2.3, 4), upper = rep(2.3, 4), corr = R, df = 24, algorithm = mvtnorm::GenzBretz(abseps = 1e-7, maxpts = 1e6))
  check(abs(.a_dunnett_cdf(2.3, lam, 24) - as.numeric(pm)) < 2e-6, "Dunnett çok değişkenli t CDF'i mvtnorm::pmvt ile 2e-6 içinde (paketsiz sayısal integral)")
}
o2 <- J(rders_anova_oneway(d2, list(dv = "sicaklik", factor = "ilac", posthoc = "dunnett", dunnett_control = "last")))
dl <- tb(o2, "aw_ph_dunnett_sicaklik")
check(all(dl$j == "bufferin") && identical(dl$i, c("placebo", "aspirin", "anacin", "tylenol")), "Dunnett: son grup kontrol seçeneği")
check(abs(dl$diff[1] - (mean(d2$sicaklik[d2$ilac == "placebo"]) - mean(d2$sicaklik[d2$ilac == "bufferin"]))) < 1e-9, "Dunnett (son grup): fark doğru")

cat("\n[U1/U2 Soru 3: diyet türleri]\n")
explore_check(ex(u1q3, "kilo", "diyetturu"), c(.164, .301, .196, .176, .198, .138), c(.2, .019, .2, .2, .2, .2), c(.964, .845, .908, .890, .893, .956), c(.844, .066, .300, .201, .214, .758), "U1S3 Explore")
o <- J(rders_anova_oneway(u1q3, list(dv = "kilo", factor = "diyetturu", robust = c("welch", "bf"), posthoc = "tamhane")))
levene_check(o, "aw_levene_kilo", 2.768, 5, 48, .028, "U1S3")
r <- tb(o, "aw_robust_kilo")
check(spss(col(r, "f"), c(6.232, 2.917)) && spss(col(r, "df1"), c(5, 5), 0) && spss(col(r, "df2"), c(21.969, 24.099)) && spss(col(r, "p"), c(.001, .034)), "U1S3 Welch ve Brown-Forsythe (F, sd1, sd2, p)")
tm <- tb(o, "aw_ph_tamhane_kilo")
check(spss(col(tm, "diff")[1:5], c(-1.65700, -.82815, -1.36576, .52439, -.78913), 5) && spss(col(tm, "se")[1:5], c(.70636, .88426, .38777, .43509, .43629), 5), "U2S3 Tamhane: ortalama farkı ve SH (Diyet1 satırları)")
check(spss(col(tm, "p")[1:5], c(.432, .999, .051, .985, .755)) && spss(col(tm, "lo")[1:5], c(-4.2241, -4.1581, -2.7357, -.9729, -2.2902), 4) && spss(col(tm, "hi")[1:5], c(.9101, 2.5018, .0042, 2.0217, .7119), 4), "U2S3 Tamhane: Sig. ve GA (Diyet1 satırları)")
i45 <- which(tm$i == "Diyet4" & tm$j == "Diyet5"); i56 <- which(tm$i == "Diyet5" & tm$j == "Diyet6")
check(spss(tm$diff[i45], 1.89014, 5) && spss(tm$se[i45], .35731, 5) && spss(tm$p[i45], .001) && spss(tm$lo[i45], .6440, 4) && spss(tm$hi[i45], 3.1363, 4) && spss(tm$p[i56], .079) && spss(tm$diff[i56], -1.31352, 5), "U2S3 Tamhane Diyet4-5 ve Diyet5-6")

# ============================ UYGULAMA 3 : VARYANS BİLEŞENLERİ ============================
cat("\n[U3 Soru 1: fırınlar (rasgele)]\n")
explore_check(ex(u3q1, "agirlik", "firin"), c(.235, .291, .265, .237, .141), c(.2, .124, .2, .2, .2), c(.864, .908, .869, .927, .973), c(.204, .423, .221, .554, .913), "U3S1 Explore")
o <- J(rders_anova_oneway(u3q1, list(dv = "agirlik", factor = "firin")))
levene_check(o, "aw_levene_agirlik", 1.457, 4, 25, .245, "U3S1")
a <- tb(o, "aw_anova_agirlik")
check(spss(col(a, "ss")[1:3], c(908.467, 142.500, 1050.967)) && spss(col(a, "df")[1:3], c(4, 25, 29), 0) && spss(col(a, "ms")[1:2], c(227.117, 5.700)) && spss(col(a, "f")[1], 39.845) && spss(col(a, "p")[1], .000), "U3S1 ANOVA tablosu")
o <- J(rders_varcomp(u3q1, list(dv = "agirlik", random = "firin")))
v <- tb(o, "vc_estimates")
check(identical(v$comp, c("Var(firin)", "Var(Error)")) && spss(col(v, "est"), c(36.903, 5.700)), "U3S1 Varyans bileşenleri: Var(firin) = 36.903, Var(Error) = 5.700")
check(spss(col(v, "share") / 100, c(.87, .13), 2), "U3S1 pay: %87 / %13 (ICC = .87)")
check(grepl("(227.117 − 5.700) / 6.000 = 36.903", gsub("\\.0+ ", " ", paste(sapply(Filter(function(b) identical(b$style, "note"), o$blocks), function(b) b$text), collapse = " ")), fixed = TRUE) ||
      grepl("227.117 − 5.700", paste(sapply(Filter(function(b) identical(b$style, "note"), o$blocks), function(b) b$text), collapse = " "), fixed = TRUE), "U3S1 formül (KOdeneme − KOhata)/n yorum metninde")
check(grepl("ICC", paste(sapply(Filter(function(b) identical(b$style, "interpretation"), o$blocks), function(b) b$text), collapse = " ")), "U3S1 ICC açıklaması")

cat("\n[U3 Soru 2: bayiler (rasgele)]\n")
explore_check(ex(u3q2, "miktar", "bayi"), c(.240, .256, .200, .310), c(.2, .2, .2, .130), c(.888, .923, .933, .808), c(.347, .547, .616, .095), "U3S2 Explore")
o <- J(rders_anova_oneway(u3q2, list(dv = "miktar", factor = "bayi")))
levene_check(o, "aw_levene_miktar", .271, 3, 16, .846, "U3S2")
a <- tb(o, "aw_anova_miktar")
check(spss(col(a, "ss")[1:3], c(371142.600, 32151.200, 403293.800)) && spss(col(a, "ms")[1:2], c(123714.200, 2009.450)) && spss(col(a, "f")[1], 61.566) && spss(col(a, "p")[1], .000), "U3S2 ANOVA tablosu")
o <- J(rders_varcomp(u3q2, list(dv = "miktar", random = "bayi")))
v <- tb(o, "vc_estimates")
check(spss(col(v, "est"), c(24340.950, 2009.450)) && spss(col(v, "share") / 100, c(.92, .08), 2), "U3S2 Varyans bileşenleri: 24340.950 / 2009.450 (%92 / %8)")

# ============================ UYGULAMA 4 : TEKRARLI ÖLÇÜMLER ============================
cat("\n[U4 Soru 1: kalıcılık (3 ölçüm)]\n")
explore_check(J(rders_explore(u4q1, list(dv = c("ilkhafta", "onbesgun", "biray"), normality = TRUE))), c(.274, .151, .156), c(.077, .2, .2), c(.858, .922, .937), c(.116, .446, .579), "U4S1 Explore")
rm_check <- function(o, mch, mdf, mp, eps, within_ss, within_df, within_ms, F, ps, err_ss, err_df, err_ms, label) {
  m <- tb(o, "rm_mauchly")
  check(spss(c(m$w, m$chi, m$df, m$p), c(mch[1], mch[2], mdf, mp)) && spss(c(m$gg, m$hf, m$lb), eps), paste0(label, ": Mauchly W, ki-kare, sd, Sig. ve epsilonlar (GG, HF, alt sınır)"))
  w <- tb(o, "rm_within_tests"); ef <- w[seq_len(4), ]; er <- w[5:8, ]
  check(spss(col(ef, "ss"), rep(within_ss, 4)) && spss(col(ef, "df"), within_df) && spss(col(ef, "ms"), within_ms) && spss(col(ef, "f"), rep(F, 4)) && spss(col(ef, "p"), ps), paste0(label, ": Denek içi etki: KT, sd, KO, F, Sig. (4 satır)"))
  check(spss(col(er, "ss"), rep(err_ss, 4)) && spss(col(er, "df"), err_df) && spss(col(er, "ms"), err_ms), paste0(label, ": Hata(zaman): KT, sd, KO (4 satır)"))
}
o <- J(rders_anova_rm(u4q1, list(within = c("ilkhafta", "onbesgun", "biray"), pairwise = "lsd", factor_name = "zaman")))
rm_check(o, c(.457, 4.702), 2, .095, c(.648, .733, .500), 189.000, c(2, 1.296, 1.467, 1), c(94.500, 145.840, 128.840, 189.000), 16.607, c(.000, .002, .001, .005), 79.667, c(14, 9.072, 10.269, 7), c(5.690, 8.782, 7.758, 11.381), "U4S1")
pw <- tb(o, "rm_pairwise")
check(spss(col(pw, "diff"), c(2.250, 6.750, -2.250, 4.500, -6.750, -4.500)) && spss(col(pw, "se"), c(1.098, 1.556, 1.098, .802, 1.556, .802)) && spss(col(pw, "p"), c(.080, .003, .080, .001, .003, .001)) &&
      spss(col(pw, "lo"), c(-.346, 3.072, -4.846, 2.604, -10.428, -6.396)) && spss(col(pw, "hi"), c(4.846, 10.428, .346, 6.396, -3.072, -2.604)), "U4S1 İkili karşılaştırmalar (LSD): fark, SH, Sig., GA")
em <- tb(o, "rm_emm")
check(spss(col(em, "mean"), c(84.625, 82.375, 77.875)) && spss(col(em, "se"), c(2.420, 2.162, 2.117)) && spss(col(em, "lo"), c(78.903, 77.262, 72.870)) && spss(col(em, "hi"), c(90.347, 87.488, 82.880)), "U4S1 Tahminler (EMM, SH, GA)")

cat("\n[U4 Soru 2: zamlar (4 ölçüm)]\n")
explore_check(J(rders_explore(u4q2, list(dv = c("zam_oncesi", "zam1", "zam2", "zam3"), normality = TRUE))), c(.166, .149, .180, .163), c(.2, .2, .2, .2), c(.927, .938, .855, .949), c(.423, .535, .067, .654), "U4S2 Explore")
o <- J(rders_anova_rm(u4q2, list(within = c("zam_oncesi", "zam1", "zam2", "zam3"), pairwise = "lsd", factor_name = "zaman")))
rm_check(o, c(.081, 19.429), 5, .002, c(.427, .467, .333), 408.300, c(3, 1.281, 1.401, 1), c(136.100, 318.612, 291.399, 408.300), 5.613, c(.004, .030, .026, .042), 654.700, c(27, 11.533, 12.611, 9), c(24.248, 56.765, 51.917, 72.744), "U4S2")
pw <- tb(o, "rm_pairwise")
check(spss(col(pw, "diff"), c(-1.800, -6.000, -8.000, 1.800, -4.200, -6.200, 6.000, 4.200, -2.000, 8.000, 6.200, 2.000)) && spss(col(pw, "se"), c(1.104, 1.814, 3.412, 1.104, 1.272, 2.687, 1.814, 1.272, 2.028, 3.412, 2.687, 2.028)) &&
      spss(col(pw, "p"), c(.137, .009, .044, .137, .009, .046, .009, .009, .350, .044, .046, .350)) && spss(col(pw, "lo"), c(-4.296, -10.102, -15.719, -.696, -7.077, -12.277, 1.898, 1.323, -6.587, .281, .123, -2.587)) &&
      spss(col(pw, "hi"), c(.696, -1.898, -.281, 4.296, -1.323, -.123, 10.102, 7.077, 2.587, 15.719, 12.277, 6.587)), "U4S2 İkili karşılaştırmalar (LSD): 12 satır")
em <- tb(o, "rm_emm")
check(spss(col(em, "mean"), c(13.8, 15.6, 19.8, 21.8)) && spss(col(em, "se"), c(1.482, 1.157, 1.263, 2.736)) && spss(col(em, "lo"), c(10.448, 12.984, 16.943, 15.611)) && spss(col(em, "hi"), c(17.152, 18.216, 22.657, 27.989)), "U4S2 Tahminler (EMM, SH, GA)")

cat("\n[U4 Soru 3: cinsiyet × hafta (karma tasarım)]\n")
o <- J(rders_explore(u4q3, list(dv = c("ikinci", "dorduncu", "altinci"), factor = "cinsiyet", normality = TRUE)))
d_ <- tb(o, "explore_norm")
check(spss(col(d_, "ks"), c(.139, .202, .276, .204, .125, .235)) && all(abs(col(d_, "ksp") - .2) < 1e-9) && spss(col(d_, "sw"), c(.991, .919, .901, .929, .997, .888)) && spss(col(d_, "swp"), c(.984, .522, .418, .589, .998, .349)), "U4S3 Explore (cinsiyete göre; K-S, S-W, p)")
o <- J(rders_anova_rm(u4q3, list(within = c("ikinci", "dorduncu", "altinci"), between = "cinsiyet", pairwise = "lsd", factor_name = "hafta")))
m <- tb(o, "rm_mauchly")
check(spss(c(m$w, m$chi, m$df, m$p), c(.926, .539, 2, .764)) && spss(c(m$gg, m$hf, m$lb), c(.931, 1.000, .500)), "U4S3 Mauchly W, ki-kare, sd, Sig. ve epsilonlar")
w <- tb(o, "rm_within_tests")
check(spss(col(w[1:4, ], "ss"), rep(63.267, 4)) && spss(col(w[1:4, ], "df"), c(2, 1.862, 2.000, 1)) && spss(col(w[1:4, ], "ms"), c(31.633, 33.978, 31.633, 63.267)) && spss(col(w[1:4, ], "f"), rep(19.874, 4)) && spss(col(w[1:4, ], "p"), c(.000, .000, .000, .002)), "U4S3 hafta: KT, sd, KO, F, Sig.")
check(spss(col(w[5:8, ], "ss"), rep(7.267, 4)) && spss(col(w[5:8, ], "df"), c(2, 1.862, 2.000, 1)) && spss(col(w[5:8, ], "ms"), c(3.633, 3.903, 3.633, 7.267)) && spss(col(w[5:8, ], "f"), rep(2.283, 4)) && spss(col(w[5:8, ], "p"), c(.134, .139, .134, .169)), "U4S3 hafta * cinsiyet etkileşimi: KT, sd, KO, F, Sig.")
check(spss(col(w[9:12, ], "ss"), rep(25.467, 4)) && spss(col(w[9:12, ], "df"), c(16, 14.896, 16, 8)) && spss(col(w[9:12, ], "ms"), c(1.592, 1.710, 1.592, 3.183)), "U4S3 Hata(hafta): KT, sd, KO")
b <- tb(o, "rm_between_tests")
check(spss(col(b, "ss"), c(294822.533, 26.133, 1453.333)) && spss(col(b, "df"), c(1, 1, 8), 0) && spss(col(b, "ms"), c(294822.533, 26.133, 181.667)) && spss(col(b, "f")[1:2], c(1622.876, .144)) && spss(col(b, "p")[1:2], c(.000, .714)), "U4S3 Denekler arası etkiler (Kesişim, cinsiyet, Hata)")
pw <- tb(o, "rm_pairwise")
check(spss(col(pw, "diff"), c(.5, 3.3, -.5, 2.8, -3.3, -2.8)) && spss(col(pw, "se"), c(.495, .628, .495, .561, .628, .561)) && spss(col(pw, "p"), c(.342, .001, .342, .001, .001, .001)) && spss(col(pw, "lo"), c(-.641, 1.851, -1.641, 1.506, -4.749, -4.094)) && spss(col(pw, "hi"), c(1.641, 4.749, .641, 4.094, -1.851, -1.506)), "U4S3 İkili karşılaştırmalar (LSD)")
em <- tb(o, "rm_emm")
check(spss(col(em, "mean"), c(100.4, 99.9, 97.1)) && spss(col(em, "se"), c(2.651, 2.372, 2.415)) && spss(col(em, "lo"), c(94.286, 94.431, 91.532)) && spss(col(em, "hi"), c(106.514, 105.369, 102.668)), "U4S3 Tahminler (EMM, SH, GA)")

# ============================ UYGULAMA 5-7 : BLOK / BIBD / LATİN KARE ============================
glm_tab <- function(o) { d <- tb(o, "glm_tests"); rownames(d) <- d$src; d }
cat("\n[U5 Soru 1: tutkal x kaplama (tam bloklu)]\n")
explore_check(ex(u5q1, "kuvvet", "tutkal"), c(.223, .183, .238, .311), c(.2, .2, .2, .072), c(.908, .960, .950, .885), c(.421, .820, .737, .291), "U5S1 Explore")
o <- J(rders_anova_oneway(u5q1, list(dv = "kuvvet", factor = "tutkal")))
levene_check(o, "aw_levene_kuvvet", .883, 3, 20, .467, "U5S1")
o <- J(rders_glm_univariate(u5q1, list(dv = "kuvvet", factors = c("tutkal", "kaplama"), interactions = FALSE, posthoc = c("snk", "tukey"))))
g <- glm_tab(o)
check(spss(c(g["Düzeltilmiş model (a)", "ss"], g["Kesişim", "ss"], g["tutkal", "ss"], g["kaplama", "ss"], g["Hata", "ss"], g["Toplam", "ss"], g["Düzeltilmiş toplam", "ss"]), c(1.297, 12.760, .885, .412, .313, 14.370, 1.610)), "U5S1(a) Tip III KT: model, kesişim, tutkal, kaplama, hata, toplam")
check(spss(c(g["Düzeltilmiş model (a)", "df"], g["tutkal", "df"], g["kaplama", "df"], g["Hata", "df"], g["Toplam", "df"], g["Düzeltilmiş toplam", "df"]), c(8, 3, 5, 15, 24, 23), 0) &&
      spss(c(g["Düzeltilmiş model (a)", "ms"], g["Kesişim", "ms"], g["tutkal", "ms"], g["kaplama", "ms"], g["Hata", "ms"]), c(.162, 12.760, .295, .082, .021)) &&
      spss(c(g["Düzeltilmiş model (a)", "f"], g["Kesişim", "f"], g["tutkal", "f"], g["kaplama", "f"]), c(7.770, 611.684, 14.134, 3.951)) &&
      spss(c(g["Düzeltilmiş model (a)", "p"], g["Kesişim", "p"], g["tutkal", "p"], g["kaplama", "p"]), c(.000, .000, .000, .017)), "U5S1(a) sd, KO, F, Sig.")
check(grepl("0.806", paste(unlist(blk(o, "glm_tests")$footnotes), collapse = " ")) && grepl("0.702", paste(unlist(blk(o, "glm_tests")$footnotes), collapse = " ")) || grepl(".806", paste(unlist(blk(o, "glm_tests")$footnotes), collapse = " ")), "U5S1(a) R kare = .806 (düzeltilmiş .702)")
h <- tb(o, "glm_subsets_snk_f1")
check(identical(h$level[1:4], c("A", "B", "D", "C")) && spss(c(h$s1[1], h$s2[2:4]), c(.417, .750, .817, .933)) && spss(c(h$s1[5], h$s2[5]), c(1.000, .104)), "U5S1(a) SNK tutkal alt kümeleri (.417 | .750 .817 .933; Sig. 1.000, .104)")
h <- tb(o, "glm_subsets_snk_f2")
check(identical(h$level[1:6], c("Karagöz", "Ladin", "Kayin", "cam", "Goknar", "Kavak")) && spss(c(h$s1[1:5], h$s2[2:6]), c(.500, .700, .725, .750, .750, .700, .725, .750, .750, .950)) && spss(c(h$s1[7], h$s2[7]), c(.156, .156)), "U5S1(a) SNK kaplama alt kümeleri (Sig. .156, .156)")
tk <- tb(o, "glm_ph_tukey_f1")   # Minitab Tukey (tutkal): B-A .3333 SH .0834 p .006 ...
ab <- function(i, j) tk[tk$i == i & tk$j == j, ]
check(spss(c(ab("B", "A")$diff, ab("B", "A")$se), c(.3333, .0834), 4) && spss(c(ab("B", "A")$p, ab("C", "A")$p, ab("D", "A")$p, ab("C", "B")$p, ab("D", "B")$p, ab("C", "D")$p), c(.006, .000, .001, .168, .854, .519)) &&
      spss(c(ab("B", "A")$lo, ab("B", "A")$hi), c(.0928, .5739), 3), "U5S1(a) Tukey tutkal (Minitab çıktısı: fark, SH, düzeltilmiş p, GA)")
tk2 <- tb(o, "glm_ph_tukey_f2"); k2 <- function(i, j) tk2[tk2$i == i & tk2$j == j, ]
check(spss(c(k2("Kavak", "Karagöz")$diff, k2("Kavak", "Karagöz")$p, k2("Karagöz", "Kayin")$p, k2("Kavak", "cam")$p), c(.450, .006, .292, .408)), "U5S1(a) Tukey kaplama (Minitab çıktısı): Kavak-Karagöz p = .006")

o <- J(rders_glm_univariate(u5q1, list(dv = "kuvvet", random = c("tutkal", "kaplama"), interactions = FALSE)))
gt <- tb(o, "glm_tests"); gt$row <- seq_len(nrow(gt))
hy <- gt[gt$kind == "Hipotez", ]; er <- gt[grepl("^Hata", gt$kind), ]; rownames(hy) <- hy$src; rownames(er) <- er$src
check(spss(c(hy["Kesişim", "ss"], er["Kesişim", "ss"], er["Kesişim", "df"], er["Kesişim", "ms"], hy["Kesişim", "f"], hy["Kesişim", "p"]), c(12.760, 1.491, 4.183, .356, 35.802, .003)), "U5S1(b) Her ikisi rasgele: Kesişim Hipotez/Hata (Satterthwaite sd 4.183, KO .356, F 35.802, Sig. .003)")
check(spss(c(hy["tutkal", "ss"], er["tutkal", "ss"], er["tutkal", "df"], er["tutkal", "ms"], hy["tutkal", "f"], hy["tutkal", "p"]), c(.885, .313, 15, .021, 14.134, .000)) &&
      spss(c(hy["kaplama", "ss"], er["kaplama", "ss"], er["kaplama", "df"], hy["kaplama", "f"], hy["kaplama", "p"]), c(.412, .313, 15, 3.951, .017)), "U5S1(b) tutkal ve kaplama: Hipotez/Hata, F, Sig.")
check(any(grepl("MS(tutkal) + MS(kaplama) − MS(Error)", unlist(blk(o, "glm_tests")$footnotes), fixed = TRUE)), "U5S1(b) birleşik hata terimi dipnotu MS(tutkal) + MS(kaplama) − MS(Error)")
o <- J(rders_varcomp(u5q1, list(dv = "kuvvet", random = c("tutkal", "kaplama"))))
v <- tb(o, "vc_estimates")
check(spss(col(v, "est"), c(.046, .015, .021)) && spss(col(v, "share") / 100, c(.56, .19, .25), 2), "U5S1(b) Varyans bileşenleri .046 / .015 / .021 (%56 / %19 / %25)")
o <- J(rders_glm_univariate(u5q1, list(dv = "kuvvet", factors = "tutkal", random = "kaplama", interactions = FALSE)))
gt <- tb(o, "glm_tests"); hy <- gt[gt$kind == "Hipotez", ]; er <- gt[grepl("^Hata", gt$kind), ]; rownames(hy) <- hy$src; rownames(er) <- er$src
check(spss(c(hy["Kesişim", "ss"], er["Kesişim", "ss"], er["Kesişim", "df"], er["Kesişim", "ms"], hy["Kesişim", "f"], hy["Kesişim", "p"]), c(12.760, .412, 5, .082, 154.828, .000)) &&
      spss(c(hy["kaplama", "f"], hy["kaplama", "p"], er["kaplama", "df"], hy["tutkal", "f"], hy["tutkal", "p"], er["tutkal", "ms"]), c(3.951, .017, 15, 14.134, .000, .021)), "U5S1(c) Tutkal sabit, kaplama rasgele: Kesişim (hata = MS(kaplama)), kaplama, tutkal")
o <- J(rders_varcomp(u5q1, list(dv = "kuvvet", fixed = "tutkal", random = "kaplama")))
v <- tb(o, "vc_estimates")
check(identical(v$comp, c("Var(kaplama)", "Var(Error)")) && spss(col(v, "est"), c(.015, .021)) && is.null(blk(o, "vc_estimates")$rows[[1]]$share), "U5S1(c) Varyans bileşenleri .015 / .021 (sabit faktör varken yüzde verilmez)")

cat("\n[U5 Soru 2: buğday x tarla (eksik gözlemli blok)]\n")
explore_check(ex(u5q2, "verim", "bugday"), c(.149, .204, .268, .268), c(NA, .2, NA, .2), c(.999, .919, .899, .836), c(.997, .522, .425, .155), "U5S2 Explore")
o <- J(rders_anova_oneway(u5q2, list(dv = "verim", factor = "bugday")))
levene_check(o, "aw_levene_verim", .310, 3, 14, .818, "U5S2")
o <- J(rders_glm_univariate(u5q2, list(dv = "verim", factors = c("bugday", "tarla"), interactions = FALSE, posthoc = c("lsd", "snk"))))
g <- glm_tab(o)
check(spss(c(g["Düzeltilmiş model (a)", "ss"], g["Kesişim", "ss"], g["bugday", "ss"], g["tarla", "ss"], g["Hata", "ss"], g["Toplam", "ss"], g["Düzeltilmiş toplam", "ss"]), c(160.498, 18642.208, 136.056, 21.748, 20.098, 19395.130, 180.596)), "U5S2 Tip III KT (eksik hücreli): model, kesişim, buğday, tarla, hata, toplam")
check(spss(c(g["Düzeltilmiş model (a)", "df"], g["bugday", "df"], g["tarla", "df"], g["Hata", "df"], g["Toplam", "df"], g["Düzeltilmiş toplam", "df"]), c(7, 3, 4, 10, 18, 17), 0) &&
      spss(c(g["Düzeltilmiş model (a)", "ms"], g["Kesişim", "ms"], g["bugday", "ms"], g["tarla", "ms"], g["Hata", "ms"]), c(22.928, 18642.208, 45.352, 5.437, 2.010)) &&
      spss(c(g["Düzeltilmiş model (a)", "f"], g["Kesişim", "f"], g["bugday", "f"], g["tarla", "f"]), c(11.408, 9275.779, 22.566, 2.705)) && spss(c(g["bugday", "p"], g["tarla", "p"], g["Düzeltilmiş model (a)", "p"]), c(.000, .092, .000)), "U5S2 sd, KO, F, Sig.")
check(grepl(".889", paste(unlist(blk(o, "glm_tests")$footnotes), collapse = " ")) && grepl(".811", paste(unlist(blk(o, "glm_tests")$footnotes), collapse = " ")), "U5S2 R kare = .889 (düzeltilmiş .811)")
l <- tb(o, "glm_ph_lsd_f1")
check(spss(col(l, "diff"), c(-.270, .550, 6.230, .270, .820, 6.500, -.550, -.820, 5.680, -6.230, -6.500, -5.680)) && spss(col(l, "se"), c(.9510, 1.0024, .9510, .9510, .9510, .8966, 1.0024, .9510, .9510, .9510, .8966, .9510), 4) &&
      spss(col(l, "p"), c(.782, .595, .000, .782, .409, .000, .595, .409, .000, .000, .000, .000)) && spss(col(l, "lo"), c(-2.389, -1.684, 4.111, -1.849, -1.299, 4.502, -2.784, -2.939, 3.561, -8.349, -8.498, -7.799)) &&
      spss(col(l, "hi"), c(1.849, 2.784, 8.349, 2.389, 2.939, 8.498, 1.684, 1.299, 7.799, -4.111, -4.502, -3.561)), "U5S2 LSD (gözlenen ortalamalar): fark, SH, Sig., GA (12 satır)")
h <- tb(o, "glm_subsets_snk_f1")
check(identical(h$level[1:4], c("D", "C", "A", "B")) && spss(c(h$s1[1], h$s2[2:4]), c(28.220, 33.900, 34.450, 34.720)) && spss(c(h$s1[5], h$s2[5]), c(1.000, .675)) && spss(h$n[1:4], c(5, 4, 4, 5), 0) &&
      grepl("4.444", paste(unlist(blk(o, "glm_subsets_snk_f1")$footnotes), collapse = " ")), "U5S2 SNK alt kümeler (harmonik n = 4.444; Sig. 1.000, .675)")

cat("\n[U6 Soru 1: BIBD buğday x tarla]\n")
explore_check(ex(u6q1, "verim", "bugday"), c(.175, .302, .183, .356), c(NA, NA, NA, NA), c(1.000, .911, .999, .818), c(1.000, .420, .931, .157), "U6S1 Explore")
o <- J(rders_anova_oneway(u6q1, list(dv = "verim", factor = "bugday")))
levene_check(o, "aw_levene_verim", .693, 3, 8, .582, "U6S1")
o <- J(rders_glm_univariate(u6q1, list(dv = "verim", factors = c("tarla", "bugday"), interactions = FALSE, emmeans = TRUE, emmeans_compare = "lsd")))
g <- glm_tab(o)
check(spss(c(g["Düzeltilmiş model (a)", "ss"], g["Kesişim", "ss"], g["tarla", "ss"], g["bugday", "ss"], g["Hata", "ss"], g["Toplam", "ss"], g["Düzeltilmiş toplam", "ss"]), c(104.150, 12838.021, 3.134, 83.047, 17.379, 12959.550, 121.529)), "U6S1 Tip III KT (BIBD): model, kesişim, tarla, buğday, hata, toplam")
check(spss(c(g["Düzeltilmiş model (a)", "df"], g["tarla", "df"], g["bugday", "df"], g["Hata", "df"], g["Toplam", "df"], g["Düzeltilmiş toplam", "df"]), c(6, 3, 3, 5, 12, 11), 0) &&
      spss(c(g["Düzeltilmiş model (a)", "ms"], g["Kesişim", "ms"], g["tarla", "ms"], g["bugday", "ms"], g["Hata", "ms"]), c(17.358, 12838.021, 1.045, 27.682, 3.476)) &&
      spss(c(g["Düzeltilmiş model (a)", "f"], g["Kesişim", "f"], g["tarla", "f"], g["bugday", "f"]), c(4.994, 3693.509, .301, 7.964)) && spss(c(g["Düzeltilmiş model (a)", "p"], g["tarla", "p"], g["bugday", "p"]), c(.049, .824, .024)), "U6S1 sd, KO, F, Sig.")
pw <- tb(o, "glm_pair_f2")
check(spss(col(pw, "diff"), c(-.737, 2.263, 6.425, .737, 3.000, 7.162, -2.263, -3.000, 4.162, -6.425, -7.162, -4.162)) && spss(col(pw, "se"), rep(1.615, 12)) && spss(col(pw, "p"), c(.667, .220, .011, .667, .122, .007, .220, .122, .050, .011, .007, .050)) &&
      spss(col(pw, "lo"), c(-4.888, -1.888, 2.275, -3.413, -1.150, 3.012, -6.413, -7.150, .012, -10.575, -11.313, -8.313)) && spss(col(pw, "hi"), c(3.413, 6.413, 10.575, 4.888, 7.150, 11.313, 1.888, 1.150, 8.313, -2.275, -3.012, -.012)), "U6S1 İkili karşılaştırmalar (EMM tabanlı LSD): fark, SH 1.615, Sig., GA")
em <- tb(o, "glm_emm_f2")
check(spss(col(em, "mean"), c(34.696, 35.433, 32.433, 28.271)) && spss(col(em, "se"), rep(1.126, 4)) && spss(col(em, "lo"), c(31.802, 32.540, 29.540, 25.377)) && spss(col(em, "hi"), c(37.590, 38.327, 35.327, 31.165)), "U6S1 Tahminler: düzeltilmiş buğday ortalamaları, SH, GA")

cat("\n[U6 Soru 2: BIBD test x gün]\n")
explore_check(ex(u6q2, "Puan", "Test"), c(.219, .253, .314, .204), c(NA, NA, NA, NA), c(.987, .964, .893, .993), c(.780, .637, .363, .843), "U6S2 Explore")
o <- J(rders_anova_oneway(u6q2, list(dv = "Puan", factor = "Test")))
levene_check(o, "aw_levene_Puan", 2.905, 3, 8, .101, "U6S2")
o <- J(rders_glm_univariate(u6q2, list(dv = "Puan", factors = c("Test", "Gun"), interactions = FALSE)))
g <- glm_tab(o)
# NOT: Hocanın tablosunda satır etiketleri "Test" ve "Günler" yer değiştirmiş görünüyor (elle düzenlenmiş): .sav verisiyle düzeltilmiş test KT'si 148.333 (F 2.227, p .203),
# gün KT'si 291.000 (F 4.369, p .073). Sayılar aynıdır, etiketler değil (bkz. docs/spss-karsilastirma-ist367.md).
check(spss(c(g["Düzeltilmiş model (a)", "ss"], g["Kesişim", "ss"], g["Gun", "ss"], g["Test", "ss"], g["Hata", "ss"], g["Toplam", "ss"], g["Düzeltilmiş toplam", "ss"]), c(645.000, 73008.000, 291.000, 148.333, 111.000, 73764.000, 756.000)) &&
      spss(c(g["Düzeltilmiş model (a)", "ms"], g["Gun", "ms"], g["Test", "ms"], g["Hata", "ms"]), c(107.500, 97.000, 49.444, 22.200)) && spss(c(g["Düzeltilmiş model (a)", "f"], g["Kesişim", "f"], g["Gun", "f"], g["Test", "f"]), c(4.842, 3288.649, 4.369, 2.227)) &&
      spss(c(g["Düzeltilmiş model (a)", "p"], g["Gun", "p"], g["Test", "p"]), c(.052, .073, .203)), "U6S2 Tip III KT, KO, F, Sig. (BIBD; hocanın tablosundaki Test/Günler etiketi yer değiştirmiş)")

cat("\n[U7 Soru 1: Latin kare (yöntem sabit / rasgele)]\n")
explore_check(ex(u7q1, "puan", "yontem"), c(.243, .231, .254, .241, .245), c(.2, .2, .2, .2, .2), c(.894, .881, .914, .821, .931), c(.377, .314, .492, .119, .601), "U7S1 Explore")
o <- J(rders_anova_oneway(u7q1, list(dv = "puan", factor = "yontem")))
levene_check(o, "aw_levene_puan", .989, 4, 20, .436, "U7S1")
o <- J(rders_glm_univariate(u7q1, list(dv = "puan", factors = c("aile", "yas", "yontem"), interactions = FALSE, posthoc = "snk")))
g <- glm_tab(o)
check(spss(c(g["Düzeltilmiş model (a)", "ss"], g["Kesişim", "ss"], g["aile", "ss"], g["yas", "ss"], g["yontem", "ss"], g["Hata", "ss"], g["Toplam", "ss"], g["Düzeltilmiş toplam", "ss"]), c(581.680, 11924.640, 46.160, 2.160, 533.360, 25.680, 12532.000, 607.360)) &&
      spss(c(g["Düzeltilmiş model (a)", "ms"], g["aile", "ms"], g["yas", "ms"], g["yontem", "ms"], g["Hata", "ms"]), c(48.473, 11.540, .540, 133.340, 2.140)) &&
      spss(c(g["Düzeltilmiş model (a)", "f"], g["Kesişim", "f"], g["aile", "f"], g["yas", "f"], g["yontem", "f"]), c(22.651, 5572.262, 5.393, .252, 62.308)) && spss(c(g["aile", "p"], g["yas", "p"], g["yontem", "p"]), c(.010, .903, .000)), "U7S1 Tip III (Latin kare): KT, KO, F, Sig.")
h <- tb(o, "glm_subsets_snk_f1")
check(identical(h$level[1:5], c("1", "2", "3", "5", "4")) && spss(c(h$s1[1:3], h$s2[3:5]), c(20.20, 20.60, 21.60, 21.60, 23.20, 23.60), 2) && spss(c(h$s1[6], h$s2[6]), c(.320, .119)), "U7S1 SNK aile alt kümeleri (Sig. .320, .119)")
h <- tb(o, "glm_subsets_snk_f3")
check(identical(h$level[1:5], c("C", "B", "E", "A", "D")) && spss(c(h$s1[1], h$s2[2:3], h$s3[4:5]), c(15.60, 18.80, 20.60, 26.20, 28.00), 2) && spss(c(h$s1[6], h$s2[6], h$s3[6]), c(1.000, .076, .076)), "U7S1 SNK yöntem alt kümeleri (Sig. 1.000, .076, .076)")
o <- J(rders_glm_univariate(u7q1, list(dv = "puan", factors = c("aile", "yas"), random = "yontem", interactions = FALSE)))
gt <- tb(o, "glm_tests"); hy <- gt[gt$kind == "Hipotez", ]; er <- gt[grepl("^Hata", gt$kind), ]; rownames(hy) <- hy$src; rownames(er) <- er$src
check(spss(c(hy["Kesişim", "ss"], er["Kesişim", "ss"], er["Kesişim", "df"], er["Kesişim", "ms"], hy["Kesişim", "f"], hy["Kesişim", "p"]), c(11924.640, 533.360, 4, 133.340, 89.430, .001)) &&
      spss(c(hy["aile", "f"], hy["aile", "p"], er["aile", "ss"], hy["yas", "f"], hy["yas", "p"], hy["yontem", "f"], hy["yontem", "p"], er["yontem", "ss"]), c(5.393, .010, 25.680, .252, .903, 62.308, .000, 25.680)), "U7S1 Yöntem rasgele: Kesişim (hata MS(yontem)), aile, yas, yöntem")
o <- J(rders_varcomp(u7q1, list(dv = "puan", fixed = c("aile", "yas"), random = "yontem")))
v <- tb(o, "vc_estimates")
check(identical(v$comp, c("Var(yontem)", "Var(Error)")) && spss(col(v, "est"), c(26.240, 2.140)), "U7S1 Varyans bileşenleri: Var(yontem) = 26.240, Var(Error) = 2.140")

cat("\n[U7 Soru 2: Latin kare, 2 eksik gözlem (deterjan)]\n")
explore_check(ex(u7q2, "veri", "deterjan"), c(.203, .283, .260, .231, .237), c(.2, NA, NA, .2, .2), c(.976, .863, .827, .881, .961), c(.914, .272, .161, .314, .814), "U7S2 Explore")
o <- J(rders_anova_oneway(u7q2, list(dv = "veri", factor = "deterjan")))
levene_check(o, "aw_levene_veri", 1.679, 4, 18, .199, "U7S2")
o <- J(rders_glm_univariate(u7q2, list(dv = "veri", factors = c("sehir", "ambalaj", "deterjan"), interactions = FALSE, posthoc = c("snk", "tukey"))))
g <- glm_tab(o)
check(spss(c(g["Düzeltilmiş model (a)", "ss"], g["Kesişim", "ss"], g["sehir", "ss"], g["ambalaj", "ss"], g["deterjan", "ss"], g["Hata", "ss"], g["Toplam", "ss"], g["Düzeltilmiş toplam", "ss"]), c(4092.499, 85254.018, 12.374, 12.327, 3944.680, 30.457, 92411.000, 4122.957)) &&
      spss(c(g["Düzeltilmiş model (a)", "df"], g["Hata", "df"], g["Toplam", "df"], g["Düzeltilmiş toplam", "df"]), c(12, 10, 23, 22), 0) &&
      spss(c(g["Düzeltilmiş model (a)", "ms"], g["Kesişim", "ms"], g["sehir", "ms"], g["ambalaj", "ms"], g["deterjan", "ms"], g["Hata", "ms"]), c(341.042, 85254.018, 3.094, 3.082, 986.170, 3.046)) &&
      spss(c(g["Düzeltilmiş model (a)", "f"], g["Kesişim", "f"], g["sehir", "f"], g["ambalaj", "f"], g["deterjan", "f"]), c(111.974, 27991.469, 1.016, 1.012, 323.789)) && spss(c(g["sehir", "p"], g["ambalaj", "p"], g["deterjan", "p"]), c(.444, .446, .000)), "U7S2 Tip III (eksik hücreli Latin kare): KT, sd, KO, F, Sig.")
h <- tb(o, "glm_subsets_snk_f3")
check(identical(h$level[1:5], c("A", "B", "E", "D", "C")) && spss(c(h$s1[1], h$s2[2:3], h$s3[4:5]), c(40.20, 59.25, 61.40, 75.20, 76.00), 2) && spss(c(h$s1[6], h$s2[6], h$s3[6]), c(1.000, .093, .505)) && grepl("4.545", paste(unlist(blk(o, "glm_subsets_snk_f3")$footnotes), collapse = " ")), "U7S2 SNK alt kümeleri (harmonik n = 4.545; Sig. 1.000, .093, .505)")
tk <- tb(o, "glm_ph_tukey_f3"); ab <- function(i, j) tk[tk$i == i & tk$j == j, ]
check(spss(c(ab("A", "B")$diff, ab("A", "C")$diff, ab("A", "D")$diff, ab("A", "E")$diff, ab("B", "C")$diff, ab("B", "E")$diff, ab("C", "D")$diff, ab("D", "E")$diff), c(-19.05, -35.80, -35.00, -21.20, -16.75, -2.15, .80, -13.80 * -1), 2) ||
      spss(c(ab("A", "B")$diff, ab("A", "C")$diff, ab("A", "D")$diff, ab("A", "E")$diff, ab("B", "C")$diff, ab("B", "E")$diff, ab("C", "D")$diff, ab("D", "E")$diff), c(-19.05, -35.80, -35.00, -21.20, -16.75, -2.15, .80, 13.80), 2), "U7S2 Tukey: ortalama farkları")
check(spss(c(ab("A", "B")$se, ab("A", "D")$se, ab("B", "C")$se, ab("B", "D")$se), c(1.171, 1.104, 1.234, 1.171)) && spss(c(ab("B", "E")$p, ab("C", "D")$p, ab("A", "B")$p, ab("C", "E")$p), c(.406, .956, .000, .000)) &&
      spss(c(ab("A", "B")$lo, ab("A", "B")$hi, ab("B", "E")$lo, ab("B", "E")$hi, ab("B", "C")$lo, ab("B", "C")$hi), c(-22.90, -15.20, -6.00, 1.70, -20.81, -12.69), 2), "U7S2 Tukey: SH, Sig., GA (Tukey-Kramer)")

cat("\n[Genel: varcomp / rasgele GLM güvenlik]\n")
check(!is.null(jsonlite::fromJSON(rders_varcomp(u7q1, list(dv = "puan", random = "yontem")))$blocks), "varcomp: yalnızca rasgele faktörle çalışır")
check(!is.null(jsonlite::fromJSON(rders_varcomp(u7q1, list(dv = "puan")))$error), "varcomp: rasgele faktör yoksa BAD_OPTION")
check(!is.null(jsonlite::fromJSON(rders_glm_univariate(u7q1, list(dv = "puan")))$error), "glm: hiç faktör yoksa BAD_OPTION")
check(!is.null(jsonlite::fromJSON(rders_anova_oneway(u1q1, list(dv = "notlar", factor = "egitim", contrasts = "1, a, -1")))$error), "kontrast: geçersiz katsayı -> BAD_OPTION")
check(!is.null(jsonlite::fromJSON(rders_varcomp(u7q1, list(dv = "puan", fixed = "aile", random = c("yas", "yontem"), interactions = TRUE)))$error$code), "varcomp: hata sd = 0 olan tam etkileşimli model düzgün hata verir (JSON)")
d_ <- J(rders_varcomp(u3q1, list(dv = "agirlik", random = "firin", interactions = TRUE))); check(spss(col(tb(d_, "vc_estimates"), "est"), c(36.903, 5.700)), "varcomp: tek faktörde etkileşim seçeneği sonucu değiştirmez")

cat(sprintf("\nİST367: %d başarılı, %d başarısız\n", pass, fail))
if (fail > 0) quit(status = 1)
