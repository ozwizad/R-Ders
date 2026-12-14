# R-Ders A mühendisliği testleri: frekans, betimsel, keşfet, çapraz tablo, ortalamalar, t testleri,
# ANOVA, GLM, tekrarlı ölçümler, korelasyon. Çalıştırma: cd r && LC_ALL=C.UTF-8 Rscript tests/test_a.R
# Doğrulama için car/effectsize/emmeans/multcomp/rstatix/vcd/psych/jsonlite YALNIZCA testlerde (varsa) kullanılır.
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")
suppressWarnings(RNGkind(sample.kind = "Rounding"))

pass <- 0; fail <- 0
check <- function(cond, label) {
  if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") }
  else { fail <<- fail + 1; cat("  FAIL ", label, "\n") }
}
near <- function(a, b, tol = 1e-8) length(a) == length(b) && !anyNA(a) && !anyNA(b) && all(abs(a - b) < tol)
parse_ok <- function(js) tryCatch(jsonlite::fromJSON(js, simplifyVector = FALSE), error = function(e) NULL)
run <- function(fn, data, opts) { js <- fn(data, opts); o <- parse_ok(js); if (is.null(o)) stop("JSON geçersiz"); o }
blk <- function(o, id) { b <- Filter(function(b) identical(b$id, id), o$blocks); if (!length(b)) stop(paste("blok yok:", id)); b[[1]] }
has_blk <- function(o, id) length(Filter(function(b) identical(b$id, id), o$blocks)) > 0
cv <- function(x) if (is.list(x)) x$v else x                       # { v, flag } hücresi
num <- function(rows, key) vapply(rows, function(r) { v <- cv(r[[key]]); if (is.null(v)) NA_real_ else as.numeric(v) }, 0)
rowby <- function(o, id, key, val) { rs <- Filter(function(r) identical(r[[key]], val), blk(o, id)$rows); if (!length(rs)) stop(paste("satır yok:", val)); rs[[1]] }
txt <- function(o, style) paste(vapply(Filter(function(b) identical(b$type, "text") && identical(b$style, style), o$blocks), function(b) b$text, ""), collapse = " ")
err <- function(js) parse_ok(js)$error
smp <- rders_read(file.path(root, "inst/sample/ornek-veri.csv"))
all_outputs <- list()      # genel kontroller için (apa + yorum + kod)
keep <- function(name, o, data) all_outputs[[name]] <<- list(o = o, data = data)

# =============================================================================
cat("\n[betimsel / frekans]\n")
o <- run(rders_descriptives, mtcars, list(vars = c("mpg", "hp"), stats = c("n", "mean", "se_mean", "sd", "var", "range", "min", "max", "sum", "median", "skew", "kurt"), save_z = TRUE)); keep("descriptives", o, mtcars)
r1 <- blk(o, "descriptives")$rows[[1]]
check(near(c(r1$n, r1$mean, r1$sd, r1$min, r1$max, r1$sum, r1$median, r1$var, r1$range), c(32, mean(mtcars$mpg), sd(mtcars$mpg), min(mtcars$mpg), max(mtcars$mpg), sum(mtcars$mpg), median(mtcars$mpg), var(mtcars$mpg), diff(range(mtcars$mpg)))), "betimsel: n, ort, SS, min, maks, toplam, medyan, varyans, ranj")
check(near(r1$se_mean, sd(mtcars$mpg) / sqrt(32)), "betimsel: ortalamanın SH")
check(near(c(r1$skew, r1$se_skew, r1$kurt, r1$se_kurt), c(0.672, 0.414, -0.022, 0.809), 1e-3), "SPSS bilinen mpg çarpıklık .672 (SH .414), basıklık -.022 (SH .809)")
check(near(r1$se_kurt, 2 * r1$se_skew * sqrt((32^2 - 1) / ((32 - 3) * (32 + 5)))), "basıklık SH formülü")
d2 <- mtcars; d2$mpg[1:3] <- NA
o2 <- run(rders_descriptives, d2, list(vars = c("mpg", "hp"), stats = c("n", "mean")))
rl <- blk(o2, "descriptives")$rows; check(rl[[3]]$n == 29, "Geçerli N (liste bazında) satırı")
check(any(vapply(o2$warnings, function(w) w$code == "NA_REMOVED", TRUE)), "eksik değer uyarısı (NA_REMOVED)")
check(!is.null(o$saved) && o$saved$columns[[1]]$name == "Zmpg" && near(mean(unlist(o$saved$columns[[1]]$values)), 0, 1e-12) && near(sd(unlist(o$saved$columns[[1]]$values)), 1, 1e-12), "save_z: Zmpg ortalama 0, SS 1")
check(is.null(rders_descriptives(mtcars, list(vars = "mpg"))) == FALSE && is.null(parse_ok(rders_descriptives(mtcars, list(vars = "mpg")))$saved), "save_z kapalıyken saved yok")
check(err(rders_descriptives(data.frame(g = factor(c("a", "b"))), list(vars = "g")))$code == "NON_NUMERIC", "betimsel: faktör -> NON_NUMERIC")
check(err(rders_descriptives(mtcars, list(vars = "yok")))$code == "UNKNOWN", "betimsel: olmayan değişken")
check(err(rders_descriptives(mtcars, list()))$code == "BAD_OPTION", "betimsel: değişken seçilmedi -> BAD_OPTION")
check(err(rders_descriptives(mtcars, list(vars = "mpg", stats = "foo")))$code == "BAD_OPTION", "betimsel: geçersiz istatistik -> BAD_OPTION")

dd <- smp; dd$final_notu[c(2, 5)] <- NA
o <- run(rders_frequencies, dd, list(vars = c("cinsiyet", "final_notu", "bolum"), stats = c("n", "mean", "se_mean", "median", "mode", "sd", "var", "range", "min", "max", "sum", "quartiles", "skew", "kurt"), percentiles = "10, 90", chart = "bar")); keep("frequencies", o, dd)
ft <- blk(o, "freq_cinsiyet")$rows; tb <- table(dd$cinsiyet)
check(near(num(ft, "n")[1:2], as.numeric(tb)) && near(num(ft, "vpct")[1:2], 100 * as.numeric(tb) / sum(tb)), "frekans: sayılar ve geçerli yüzde")
check(near(tail(num(Filter(function(r) !identical(r$level, "Toplam"), ft), "cum"), 1), 100), "frekans: kümülatif % = 100")
fn <- blk(o, "freq_final_notu")$rows
check(any(vapply(fn, function(r) identical(r$level, "Sistem") && r$n == 2, TRUE)), "frekans: eksik (Sistem) satırı n = 2")
fv <- Filter(function(r) !identical(r$level, "Toplam") && !identical(r$level, "Sistem") && is.numeric(r$n), fn)
check(near(sum(num(fv, "pct")), 98) && near(num(fv, "vpct")[1], 100 * as.numeric(table(dd$final_notu))[1] / 98), "frekans: yüzde (eksikler dahil) ve geçerli yüzde (eksikler hariç)")
# SPSS FREQUENCIES düzeni: satır = istatistik, sütun = değişken (v1 = cinsiyet, v2 = final_notu, v3 = bolum)
fs <- blk(o, "freq_stats"); st <- fs$rows; x <- dd$final_notu
sv <- function(lab, grp = NULL, col = "v2") { r <- Filter(function(r) identical(r$stat, lab) && (is.null(grp) || identical(r[["_group"]], grp)), st); if (!length(r)) stop(paste("istatistik satırı yok:", lab)); cv(r[[1]][[col]]) }
sg <- function(grp, col = "v2") { r <- Filter(function(r) identical(r[["_group"]], grp), st); if (!length(r)) stop(paste("satır grubu yok:", grp)); cv(r[[1]][[col]]) }
check(identical(vapply(fs$columns, function(c) c$label, ""), c("", "cinsiyet", "final_notu", "bolum")) && is.null(fs$columnGroups), "frekans istatistikleri: sütunlar = değişkenler (SPSS düzeni)")
check(identical(vapply(st[1:2], function(r) r$stat, ""), c("Geçerli", "Eksik")) && all(vapply(st[1:2], function(r) identical(r[["_group"]], "N"), TRUE)), "frekans istatistikleri: 'N' grubu altında Geçerli / Eksik")
check(identical(unname(vapply(st[3:6], function(r) r[["_group"]], "")), c("Ortalama", "Ortalamanın std. hatası", "Medyan", "Mod")), "frekans istatistikleri: SPSS satır sırası")
check(near(c(sv("Geçerli"), sv("Eksik"), sg("Ortalama"), sg("Medyan"), sg("Std. sapma"), sg("Varyans"), sg("Minimum"), sg("Maksimum"), sg("Toplam"), sg("Ranj"), sg("Ortalamanın std. hatası")),
           c(98, 2, mean(x, na.rm = TRUE), median(x, na.rm = TRUE), sd(x, na.rm = TRUE), var(x, na.rm = TRUE), min(x, na.rm = TRUE), max(x, na.rm = TRUE), sum(x, na.rm = TRUE), diff(range(x, na.rm = TRUE)), sd(x, na.rm = TRUE) / sqrt(98))), "frekans istatistikleri")
pr <- Filter(function(r) identical(r[["_group"]], "Yüzdelikler"), st)
check(identical(vapply(pr, function(r) r$stat, ""), c("10", "25", "50", "75", "90")) && near(vapply(pr, function(r) r$v2, 0), as.numeric(quantile(x, c(.1, .25, .5, .75, .9), type = 6, na.rm = TRUE))), "yüzdelikler: 'Yüzdelikler' grubu, SPSS tanımı (type 6)")
check(near(sg("Çarpıklık"), rders_skew(x[!is.na(x)])) && near(sg("Çarpıklığın std. hatası"), .a_se_skew(98)), "frekans: çarpıklık ve std. hatası")
check(sg("Mod", "v1") == names(which.max(table(dd$cinsiyet))), "kategorik mod")
check(is.null(sg("Ortalama", "v1")) && is.null(sg("Std. sapma", "v3")) && is.null(sg("Yüzdelikler", "v1")), "kategorik değişkende sayısal istatistik hücreleri boş")
check(sv("Geçerli", col = "v1") == 100 && sv("Eksik", col = "v1") == 0 && identical(st[[1]][["_type"]], "integer"), "N satırları tam sayı tipinde, her değişken için geçerli/eksik")
check(has_blk(o, "bar_cinsiyet"), "çubuk grafik bloğu")
o <- run(rders_frequencies, mtcars, list(vars = "cyl", chart = "histogram", stats = "mode")); check(has_blk(o, "hist_cyl") && o$blocks[[2]]$rows[[1]]$v1 == "8" && o$blocks[[2]]$rows[[1]]$stat == "", "mod ve histogram bloğu")
check(err(rders_frequencies(mtcars, list(vars = "mpg", percentiles = "150")))$code == "BAD_OPTION", "frekans: geçersiz yüzdelik -> BAD_OPTION")

# =============================================================================
cat("\n[explore]\n")
set.seed(11); ex <- data.frame(y = c(rnorm(30, 50, 8), rnorm(30, 55, 8)), g = factor(rep(c("A", "B"), each = 30))); ex$y[7] <- 120   # uç değer
ex$z <- rnorm(60)
o <- run(rders_explore, ex, list(dv = c("y", "z"), factor = "g", percentiles = TRUE, outliers = TRUE, normality = TRUE, boxplot = TRUE, histogram = TRUE, conf = 95)); keep("explore", o, ex)
ed <- blk(o, "explore_desc")$rows; yA <- ex$y[ex$g == "A"]
ra <- Filter(function(r) identical(r[["_group"]], "y — g = A"), ed)
check(near(cv(ra[[1]]$value), mean(yA)) && near(ra[[1]]$se, sd(yA) / sqrt(30)), "explore: ortalama ve SH")
ci <- t.test(yA)$conf.int; check(near(c(ra[[2]]$value, ra[[3]]$value), as.numeric(ci)), "explore: %95 GA = t.test")
w30 <- c(0, .5, rep(1, 26), .5, 0); check(near(ra[[4]]$value, sum(w30 * sort(yA)) / sum(w30)) && near(ra[[5]]$value, median(yA)), "explore: %5 budanmış ortalama (n = 30: 1,5 gözlem kesirli ağırlık) ve medyan")
check(near(ra[[11]]$value, as.numeric(diff(quantile(yA, c(.25, .75), type = 6)))), "explore: IQR type 6")
check(near(c(ra[[12]]$value, ra[[12]]$se, ra[[13]]$value), c(rders_skew(yA), .a_se_skew(30), rders_kurt(yA))), "explore: çarpıklık/SH/basıklık")
nm <- blk(o, "explore_norm")$rows; rA <- nm[[1]]; sw <- shapiro.test(yA)
check(near(c(rA$sw, rA$swp), c(unname(sw$statistic), sw$p.value)), "explore: Shapiro-Wilk = shapiro.test")
zz <- sort(yA); pz <- pnorm((zz - mean(zz)) / sd(zz)); Dm <- max(c(seq_along(zz) / 30 - pz, pz - (seq_along(zz) - 1) / 30))
check(near(rA$ks, Dm) && rA$ksdf == 30, "explore: Lilliefors D elle hesapla ile aynı")
# Lilliefors p değeri: Monte Carlo ile (n = 25) doğrula
set.seed(5); sims <- replicate(4000, { s <- sort(rnorm(25)); p <- pnorm((s - mean(s)) / sd(s)); max(c(seq_len(25) / 25 - p, p - (seq_len(25) - 1) / 25)) })
dq <- quantile(sims, c(.90, .95)); mc <- c(.10, .05)
lp <- vapply(dq, function(Dq) { s <- NULL; n <- 25; Kd <- Dq; exp(-7.01256 * Kd^2 * (n + 2.78019) + 2.99587 * Kd * sqrt(n + 2.78019) - 0.122119 + 0.974598 / sqrt(n) + 1.67997 / n) }, 0)
check(all(abs(lp - mc) < .02), sprintf("Lilliefors p yaklaşımı Monte Carlo ile uyumlu (%.3f, %.3f ~ .10, .05)", lp[1], lp[2]))
xs <- c(2, 4, 4, 5, 7, 9, 12, 20); check(is.finite(.a_lilliefors(xs)$p) && .a_lilliefors(xs)$p > 0, "Lilliefors küçük örneklem")
check(has_blk(o, "explore_pct") && near(blk(o, "explore_pct")$rows[[1]]$p25, as.numeric(quantile(yA, .25, type = 6))) && near(blk(o, "explore_pct")$rows[[2]]$p25, fivenum(yA)[2]), "explore: yüzdelikler (ağırlıklı ort.) ve Tukey menteşeleri")
ev <- Filter(function(r) identical(r[["_group"]], "y — g = A"), blk(o, "explore_extreme")$rows)
check(ev[[1]]$case == which(ex$y == 120) && ev[[1]]$value == 120 && length(ev) == 10, "explore: uç değerler; en yüksek gözlem numarası 7")
check(near(ev[[6]]$value, min(yA)) && ev[[6]]$case == which(ex$y == min(yA)), "explore: en düşük değer ve gözlem no")
bx <- blk(o, "box_y")$data$groups[[1]]
check(length(bx$outliers) >= 1 && bx$outliers[[1]]$row == 7 && near(bx$q1, fivenum(yA)[2]), "explore: kutu grafiği aykırı değer satır no 7")
check(has_blk(o, "qq_y_A") && has_blk(o, "hist_y_B"), "explore: qq ve histogram blokları")
check(any(vapply(o$blocks, function(b) b$type == "assumptions", TRUE)), "explore: varsayım bloğu")
o <- run(rders_explore, smp, list(dv = "final_notu", normality = FALSE, boxplot = FALSE, outliers = FALSE)); check(!has_blk(o, "explore_norm") && !has_blk(o, "explore_extreme"), "explore: seçenekler kapatılınca bloklar yok")
for (nm_ in c("mpg", "hp", "wt", "qsec")) { hh <- hist(mtcars[[nm_]], plot = FALSE); mine <- .a_hist(mtcars[[nm_]]); if (!(near(hh$breaks, mine$breaks) && all(hh$counts == mine$counts))) { check(FALSE, paste("histogram aralıkları/sayıları hist() ile aynı:", nm_)) ; break } else if (nm_ == "qsec") check(TRUE, "histogram aralıkları ve sayıları = hist(plot = FALSE) (4 değişken)") }
check(near(.a_trim5(c(1:19, 100)), mean(c(1:19, 100), trim = .05)), "trim5: n = 20 (tam sayı) mean(trim = .05) ile aynı")
check(near(.a_trim5(c(1:40)), mean(1:40, trim = .05)), "trim5: n = 40 tam sayı")

# =============================================================================
cat("\n[crosstabs]\n")
tab <- matrix(c(12, 5, 3, 7, 15, 8), 2, byrow = TRUE, dimnames = list(g = c("a", "b"), k = c("x", "y", "z")))
long <- as.data.frame(as.table(tab)); ctd <- long[rep(seq_len(nrow(long)), long$Freq), c("g", "k")]; ctd$g <- as.character(ctd$g); ctd$k <- as.character(ctd$k)
o <- run(rders_crosstabs, ctd, list(row = "g", col = "k", cells = c("observed", "expected", "row_pct", "col_pct", "total_pct", "std_resid", "adj_resid"), measures = c("phi_v", "cc", "lambda", "gamma", "tau", "risk")))
keep("crosstabs", o, ctd)
direct <- run(rders_crosstabs, ctd, list(row = "g", col = "k", measures = c("somers", "gk_tau")))
rows <- blk(direct, "xt_coefficients")$rows
# DescTools::SomersDelta ve GoodmanKruskalTau, direction = "row" / "column".
ref <- matrix(c(0.265760197775031, 0.137260765550239, 0.358333333333333, 0.0780799340749897), 2)
check(near(vapply(rows, function(x) x$row, 0), ref[, 1]), "yönlü katsayılar: satır bağımlı")
check(near(vapply(rows, function(x) x$col, 0), ref[, 2]), "yönlü katsayılar: sütun bağımlı")
check(near(.a_xt_direction(t(tab), TRUE, TRUE), ref[, 2:1]), "tablo devrilince yönler değişir")
check(near(.a_xt_direction(tab[2:1, ], TRUE, FALSE), -ref[1, ]), "sıra ters çevrilince Somers d işaret değiştirir")
check(near(.a_xt_direction(diag(3), TRUE, TRUE), rep(1, 4)), "tam ilişki")
check(near(.a_xt_direction(outer(1:2, 1:3), TRUE, TRUE), rep(0, 4)), "bağımsızlık")
check(is.null(.a_xt_direction(matrix(c(1, 2, 0, 0), 2), TRUE, TRUE)), "tek dolu sütunda yönlü katsayı yok")
local({
  env <- new.env(parent = as.environment("package:stats"))
  env$data <- ctd
  invisible(capture.output(suppressWarnings(eval(parse(text = direct$code), env))))
  check(near(env$yonlu(env$tab, TRUE, TRUE), ref), "yönlü katsayılar: bağımsız üretilen R kodu")
})
if (rders_has("DescTools")) {
  for (counts in list(tab, t(tab), matrix(c(0, 3, 5, 7, 0, 9, 10, 2, 1), 3))) {
    reference <- sapply(c("row", "column"), function(direction) {
      c(DescTools::SomersDelta(counts, direction = direction),
        DescTools::GoodmanKruskalTau(counts, direction = direction))
    })
    check(near(.a_xt_direction(counts, TRUE, TRUE), reference), "Somers d ve Goodman-Kruskal tau = DescTools")
  }
}
ch <- blk(o, "xt_chisq")$rows; pr <- ch[[1]]; ct <- chisq.test(tab, correct = FALSE)
check(near(c(pr$value, pr$df, pr$p_asym), c(unname(ct$statistic), 2, ct$p.value)), "çapraz: Pearson ki-kare = chisq.test")
E <- ct$expected; lrv <- 2 * sum(tab * log(tab / E)); check(near(ch[[2]]$value, lrv) && near(ch[[2]]$p_asym, pchisq(lrv, 2, lower.tail = FALSE)), "çapraz: olabilirlik oranı")
check(near(ch[[3]]$p_ex2, fisher.test(tab)$p.value), "çapraz: Fisher-Freeman-Halton = fisher.test (r x c)")
rr <- cor(match(ctd$g, c("a", "b")), match(ctd$k, c("x", "y", "z"))); lbl <- (nrow(ctd) - 1) * rr^2
check(near(ch[[4]]$value, lbl), "çapraz: doğrusal ilişki (N-1)r²")
check(ch[[5]]$value == nrow(ctd), "çapraz: geçerli N")
ft <- blk(o, "xt_chisq")$footnotes[[1]]; check(grepl("^a\\. 1 hücrenin \\(%16\\.7\\)", ft) || grepl("hücrenin", ft), paste("beklenen<5 dipnotu:", ft))
check(sum(E < 5) == 1, "beklenen<5 sayısı (bilinen)")
xt <- blk(o, "xt_table")$rows
check(xt[[1]]$rowlab == "a" && xt[[1]]$stat == "Sayı" && xt[[1]]$c1 == "12" && xt[[2]]$c1 == sprintf("%.1f", E[1, 1]) && xt[[3]]$c1 == sprintf("%.1f%%", 100 * 12 / 20), "çapraz: hücre biçimleri (sayı, beklenen, satır %)")
check(xt[[7]]$c1 == sprintf("%.1f", ct$stdres[1, 1]) && xt[[6]]$c1 == sprintf("%.1f", ct$residuals[1, 1]), "çapraz: std. artık ve düzeltilmiş artık")
sm <- blk(o, "xt_symmetric")$rows; V <- sqrt(ct$statistic / (sum(tab) * 1))
check(near(sm[[2]]$value, unname(V)) && near(sm[[3]]$value, unname(sqrt(ct$statistic / (ct$statistic + sum(tab))))), "çapraz: Cramér V ve kontenjans")
if (rders_has("vcd")) { as_ <- vcd::assocstats(tab); check(near(sm[[2]]$value, as_$cramer) && near(sm[[3]]$value, as_$contingency), "vcd::assocstats ile Cramér V ve C aynı") }
# ordinal ölçüler: elle çift sayımı
conc <- 0; disc <- 0; tx <- 0; ty <- 0
for (i in 1:2) for (j in 1:3) for (k in 1:2) for (l in 1:3) { if (i < k && j < l) conc <- conc + tab[i, j] * tab[k, l]; if (i < k && j > l) disc <- disc + tab[i, j] * tab[k, l] }
gam <- (conc - disc) / (conc + disc); gr <- sm[[6]]
check(near(gr$value, gam), "çapraz: gamma elle çift sayımıyla aynı")
tb_ <- cor(as.numeric(factor(ctd$g)), as.numeric(factor(ctd$k)), method = "kendall")
check(near(sm[[4]]$value, tb_), "çapraz: Kendall tau-b = cor(method = kendall)")
nn <- sum(tab); m <- 2; check(near(sm[[5]]$value, 2 * m * (conc - disc) / (nn^2 * (m - 1))), "çapraz: Kendall tau-c elle (2m(P−Q)/(n²(m−1)))")
# ASE: gamma ve tau-b için analitik formül = sayısal delta yöntemi
gfun <- function(p) { AD <- .a_xt_AD(p); P <- sum(p * AD$A); Q <- sum(p * AD$D); (P - Q) / (P + Q) }
tbfun <- function(p) { AD <- .a_xt_AD(p); P <- sum(p * AD$A); Q <- sum(p * AD$D); (P - Q) / sqrt((1 - sum(rowSums(p)^2)) * (1 - sum(colSums(p)^2))) }
od <- .a_xt_ordinal(tab)
check(near(od$gamma[["ase"]], .a_delta_ase(gfun, tab), 1e-4), "gamma ASE analitik = delta yöntemi")
check(near(od$tau_b[["ase"]], .a_delta_ase(tbfun, tab), 1e-4), "tau-b ASE analitik = delta yöntemi")
tc_ <- od$tau_c; check(tc_[["ase"]] > 0 && is.finite(tc_[["t"]]), "tau-c ASE ve T sonlu")
dr <- blk(o, "xt_directional")$rows
lam_x <- (sum(apply(tab, 1, max)) - max(colSums(tab))) / (sum(tab) - max(colSums(tab)))
check(near(dr[[3]]$value, lam_x), "lambda (sütun bağımlı) elle")
check(near(.a_lambda_dep(tab)[["ase"]], .a_delta_ase(function(p) { (sum(apply(p, 1, max)) - max(colSums(p))) / (1 - max(colSums(p))) }, tab), 1e-4), "lambda ASE analitik = delta yöntemi")
lam_s <- (sum(apply(tab, 1, max)) + sum(apply(tab, 2, max)) - max(colSums(tab)) - max(rowSums(tab))) / (2 * sum(tab) - max(colSums(tab)) - max(rowSums(tab)))
check(near(dr[[1]]$value, lam_s), "lambda simetrik elle")
# 2x2: Yates, Fisher, OR, McNemar, kappa
t22 <- matrix(c(20, 10, 6, 14), 2, byrow = TRUE, dimnames = list(a = c("e", "h"), b = c("e", "h")))
l22 <- as.data.frame(as.table(t22)); d22 <- l22[rep(seq_len(4), l22$Freq), c("a", "b")]; d22$a <- as.character(d22$a); d22$b <- as.character(d22$b)
o <- run(rders_crosstabs, d22, list(row = "a", col = "b", measures = c("phi_v", "kappa", "mcnemar", "risk", "gamma", "tau"))); keep("crosstabs22", o, d22)
ch <- blk(o, "xt_chisq")$rows
check(near(ch[[2]]$value, unname(chisq.test(t22, correct = TRUE)$statistic)) && near(ch[[2]]$p_asym, chisq.test(t22, correct = TRUE)$p.value), "2x2: süreklilik düzeltmesi = chisq.test(correct = TRUE)")
fe <- fisher.test(t22); check(near(ch[[4]]$p_ex2, fe$p.value), "2x2: Fisher iki yönlü")
p1 <- min(phyper(20, 30, 20, 26), phyper(19, 30, 20, 26, lower.tail = FALSE)); check(near(ch[[4]]$p_ex1, p1), "2x2: Fisher tek yönlü (hipergeometrik)")
check(near(fisher.test(t22, alternative = "greater")$p.value, ch[[4]]$p_ex1), "2x2: Fisher tek yönlü = fisher.test(alternative = greater)")
mc <- Filter(function(r) grepl("McNemar", r$test), ch)[[1]]; check(near(mc$p_ex2, binom.test(10, 16, .5)$p.value), "McNemar kesin p = binom.test")
rk <- blk(o, "xt_risk")$rows; orv <- 20 * 14 / (10 * 6); se <- sqrt(1 / 20 + 1 / 10 + 1 / 6 + 1 / 14)
check(near(c(rk[[1]]$value, rk[[1]]$lo, rk[[1]]$hi), c(orv, exp(log(orv) - 1.959964 * se), exp(log(orv) + 1.959964 * se)), 1e-5), "risk: odds oranı ve %95 GA")
check(near(rk[[2]]$value, (20 / 30) / (6 / 20)), "risk: kohort RR")
sy <- blk(o, "xt_symmetric")$rows; kp <- Filter(function(r) identical(r$measure, "Kappa"), sy)[[1]]
po <- (20 + 14) / 50; pe <- (30 * 26 + 20 * 24) / 2500; kk <- (po - pe) / (1 - pe)
check(near(kp$value, kk), "kappa elle")
if (rders_has("psych")) check(near(kp$value, psych::cohen.kappa(t22)$kappa, 1e-6), "psych::cohen.kappa ile kappa aynı")
if (rders_has("vcd")) { vk <- vcd::Kappa(t22); check(near(kp$value, vk$Unweighted[["value"]], 1e-6) && near(kp$ase, vk$Unweighted[["ASE"]], 1e-4), "vcd::Kappa ile kappa ve ASE aynı") }
phi <- Filter(function(r) identical(r$measure, "Phi"), sy)[[1]]; check(near(phi$value, (20 * 14 - 10 * 6) / sqrt(30 * 20 * 26 * 24)), "2x2 phi işaretli, elle")
# katman
dl <- smp; dl$hi <- ifelse(dl$final_notu > 60, "yuksek", "dusuk"); dl$sh <- ifelse(dl$onceki_not > 60, "yuksek", "dusuk")
o <- run(rders_crosstabs, dl, list(row = "hi", col = "sh", layer = "cinsiyet", measures = "phi_v")); keep("crosstabs_layer", o, dl)
grp <- unique(vapply(blk(o, "xt_table")$rows, function(r) r[["_group"]], ""))
check(setequal(grp, c("cinsiyet = Erkek", "cinsiyet = Kadın", "Toplam")), "katman: _group değerleri (düzeyler + Toplam)")
cs <- blk(o, "xt_chisq")$rows; kad <- dl[!is.na(dl$cinsiyet) & dl$cinsiyet == "Kadın" & !is.na(dl$hi) & !is.na(dl$sh), ]
pk <- Filter(function(r) r[["_group"]] == "cinsiyet = Kadın" && r$test == "Pearson ki-kare", cs)[[1]]
check(near(pk$value, unname(chisq.test(table(kad$hi, kad$sh), correct = FALSE)$statistic)), "katman: Kadın alt tablosu Pearson")
check(err(rders_crosstabs(dl, list(row = "hi", col = "hi")))$code == "BAD_OPTION", "çapraz: aynı değişken -> BAD_OPTION")
check(err(rders_crosstabs(data.frame(a = rep("x", 5), b = letters[1:5]), list(row = "a", col = "b")))$code == "TOO_FEW_OBS", "çapraz: tek düzeyli satır -> TOO_FEW_OBS")
o <- run(rders_crosstabs, dl, list(row = "hi", col = "sh", chart = TRUE)); check(any(vapply(o$blocks, function(b) identical(b$kind, "bar"), TRUE)), "çapraz: kümelenmiş çubuk grafik")

# =============================================================================
cat("\n[means / t testleri]\n")
o <- run(rders_means, smp, list(dv = "final_notu", group = "cinsiyet", stats = c("mean", "n", "sd", "se_mean", "median", "min", "max", "var"), eta = TRUE)); keep("means", o, smp)
mr <- blk(o, "means_final_notu")$rows; ag <- tapply(smp$final_notu, smp$cinsiyet, mean, na.rm = TRUE)
check(near(c(mr[[1]]$mean, mr[[2]]$mean), as.numeric(ag)) && near(mr[[3]]$mean, mean(smp$final_notu[!is.na(smp$cinsiyet)], na.rm = TRUE)), "means: grup ve toplam ortalamaları")
fit <- aov(final_notu ~ factor(cinsiyet), smp); sa <- summary(fit)[[1]]; an <- blk(o, "means_anova_final_notu")$rows
check(near(c(an[[1]]$ss, an[[1]]$f, an[[1]]$p), c(sa[["Sum Sq"]][1], sa[["F value"]][1], sa[["Pr(>F)"]][1])), "means: ANOVA tablosu = aov")
check(near(blk(o, "means_eta_final_notu")$rows[[1]]$eta2, sa[["Sum Sq"]][1] / sum(sa[["Sum Sq"]])), "means: eta kare")
o <- run(rders_means, smp, list(dv = "final_notu", group = c("cinsiyet", "bolum"))); keep("means2", o, smp)
check(length(blk(o, "means_final_notu")$rows) >= 8, "means: iki katmanlı rapor")

# tek örneklem
x <- smp$final_notu[!is.na(smp$final_notu)]
o <- run(rders_ttest_one, smp, list(vars = "final_notu", mu = 55, conf = 95, effect = TRUE)); keep("ttest_one", o, smp)
tt <- t.test(x, mu = 55); r <- blk(o, "t1_test")$rows[[1]]
spans <- function(groups) vapply(groups, function(g) g$span, 0)
check(near(spans(blk(o, "t1_test")$columnGroups2), c(1, 7)), "tek örneklem: test değeri güven aralığını da kapsar")
check(near(c(r$t, r$df, r$p2, r$p1, r$diff, r$lo, r$hi), c(unname(tt$statistic), unname(tt$parameter), tt$p.value, tt$p.value / 2, mean(x) - 55, tt$conf.int[1] - 55, tt$conf.int[2] - 55)), "tek örneklem: t, sd, p, GA = t.test")
ef <- blk(o, "t1_effect")$rows; dv_ <- (mean(x) - 55) / sd(x)
check(near(ef[[1]]$est, dv_) && near(ef[[2]]$est, dv_ * (1 - 3 / (4 * (length(x) - 1) - 1))), "tek örneklem: Cohen d ve Hedges g")
if (rders_has("effectsize")) { ce <- effectsize::cohens_d(x, mu = 55, ci = .95); check(near(c(ef[[1]]$est, ef[[1]]$lo, ef[[1]]$hi), c(ce$Cohens_d, ce$CI_low, ce$CI_high), 2e-4), "tek örneklem: d ve GA = effectsize::cohens_d") }
check(near(blk(o, "t1_stats")$rows[[1]]$se, sd(x) / sqrt(length(x))), "tek örneklem: SE")
o <- run(rders_ttest_one, mtcars, list(vars = c("mpg", "wt"), mu = 0, conf = 99)); check(length(blk(o, "t1_test")$rows) == 2 && near(blk(o, "t1_test")$rows[[2]]$lo, t.test(mtcars$wt, conf.level = .99)$conf.int[1]), "tek örneklem: iki değişken, %99 GA")
check(err(rders_ttest_one(data.frame(a = 1), list(vars = "a")))$code == "TOO_FEW_OBS", "tek örneklem: TOO_FEW_OBS")
check(err(rders_ttest_one(smp, list(vars = "cinsiyet")))$code == "NON_NUMERIC", "tek örneklem: NON_NUMERIC")

# bağımsız
o <- run(rders_ttest_ind, smp, list(dv = "final_notu", group = "cinsiyet")); keep("ttest_ind", o, smp)
g1 <- smp$final_notu[smp$cinsiyet == "Erkek" & !is.na(smp$cinsiyet)]; g2 <- smp$final_notu[smp$cinsiyet == "Kadın" & !is.na(smp$cinsiyet)]; g1 <- g1[!is.na(g1)]; g2 <- g2[!is.na(g2)]
te <- t.test(g1, g2, var.equal = TRUE); tw <- t.test(g1, g2); rs <- blk(o, "t2_test")$rows
check(near(c(rs[[1]]$t, rs[[1]]$df, rs[[1]]$p2, rs[[1]]$diff, rs[[1]]$lo, rs[[1]]$hi), c(unname(te$statistic), unname(te$parameter), te$p.value, unname(te$estimate[1] - te$estimate[2]), te$conf.int[1], te$conf.int[2])), "bağımsız: eşit varyans satırı = t.test(var.equal = TRUE)")
check(near(c(rs[[2]]$t, rs[[2]]$df, rs[[2]]$p2, rs[[2]]$lo, rs[[2]]$hi), c(unname(tw$statistic), unname(tw$parameter), tw$p.value, tw$conf.int[1], tw$conf.int[2])), "bağımsız: Welch satırı = t.test()")
check(near(rs[[1]]$p1, te$p.value / 2) && near(rs[[1]]$se, unname(te$stderr)), "bağımsız: tek yönlü p ve fark SH")
yy <- c(g1, g2); gg <- factor(rep(c("E", "K"), c(length(g1), length(g2))))
check(near(rs[[1]]$lf, anova(lm(abs(yy - ave(yy, gg)) ~ gg))[["F value"]][1]), "bağımsız: Levene F (ortalamaya dayalı, mutlak sapma ANOVA)")
if (rders_has("car")) { lt <- car::leveneTest(yy, gg, center = mean); check(near(c(rs[[1]]$lf, rs[[1]]$lp), c(lt[["F value"]][1], lt[["Pr(>F)"]][1])), "bağımsız: Levene = car::leveneTest(center = mean)") }
check(is.null(rs[[2]]$lf), "bağımsız: Welch satırında Levene boş")
tb <- blk(o, "t2_test")
check(near(spans(tb$columnGroups2), c(1, 2, 8)) && near(spans(tb$columnGroups), c(1, 2, 6, 2)) &&
      grepl("t Testi", tb$columnGroups2[[3]]$label) && grepl("Güven Aralığı", tb$columnGroups[[4]]$label),
      "bağımsız: Levene ve t testi başlıkları, t testinin altında güven aralığı")
check(near(blk(o, "t2_group")$rows[[1]]$mean, mean(g1)) && blk(o, "t2_group")$rows[[2]]$n == length(g2), "bağımsız: Grup İstatistikleri")
ef <- blk(o, "t2_effect")$rows; sp <- sqrt(((length(g1) - 1) * var(g1) + (length(g2) - 1) * var(g2)) / (length(g1) + length(g2) - 2)); d_ <- (mean(g1) - mean(g2)) / sp
check(near(ef[[1]]$est, d_) && near(ef[[1]]$std, sp), "bağımsız: Cohen d ve standartlaştırıcı (havuzlanmış SS)")
check(near(ef[[3]]$est, (mean(g1) - mean(g2)) / sd(g2)) && near(ef[[3]]$std, sd(g2)), "Glass delta: referans ikinci grup")
local({
  sample <- data.frame(y = c(1, 2, 5, 8, 8, 8), group = rep(c("A", "B"), each = 3))
  test <- function(levels) run(rders_ttest_ind, sample, list(dv = "y", group = "group", levels = levels))
  ci90 <- run(rders_ttest_ind, sample, list(dv = "y", group = "group", conf = 90))
  check(blk(ci90, "t2_effect")$columnGroups[[3]]$label == "%90 Güven Aralığı", "etki büyüklüğü GA etiketi seçimi izler")
  constant <- blk(test("A, B"), "t2_effect")$rows[[3]]
  check(constant$std == 0 && is.null(constant$est), "Glass delta: sıfır varyansta tahmin boş")
  reversed <- test("B, A")
  expected <- (8 - mean(c(1, 2, 5))) / sd(c(1, 2, 5))
  check(near(blk(reversed, "t2_effect")$rows[[3]]$est, expected), "Glass delta: seçilen sıra")
  check(near(eval(parse(text = reversed$code), list(data = sample)), expected), "Glass delta: üretilen kod")
})
if (rders_has("effectsize")) { ce <- effectsize::cohens_d(g1, g2, pooled_sd = TRUE); he <- effectsize::hedges_g(g1, g2, pooled_sd = TRUE)
  check(near(c(ef[[1]]$lo, ef[[1]]$hi), c(ce$CI_low, ce$CI_high), 5e-4), "bağımsız: d GA = effectsize::cohens_d (merkezi olmayan t)")
  check(near(ef[[2]]$est, he$Hedges_g, 2e-3), "bağımsız: Hedges g = effectsize::hedges_g") }
# varyanslar eşit olmayan veri: Welch yorumu
set.seed(21); uneq <- data.frame(y = c(rnorm(40, 10, 1), rnorm(15, 12, 6)), g = rep(c("a", "b"), c(40, 15)))
o <- run(rders_ttest_ind, uneq, list(dv = "y", group = "g")); rs <- blk(o, "t2_test")$rows; check(rs[[1]]$lp < .05 && grepl("Welch", txt(o, "interpretation")), "bağımsız: Levene anlamlıyken Welch yorumlanır")
tw <- t.test(uneq$y[1:40], uneq$y[41:55]); check(near(rs[[2]]$t, unname(tw$statistic)) && near(rs[[2]]$df, unname(tw$parameter)), "bağımsız: eşit olmayan varyans Welch df")
o <- run(rders_ttest_ind, mtcars, list(dv = "mpg", group = "cyl", levels = "4, 8")); check(blk(o, "t2_group")$rows[[2]]$group == "8" && blk(o, "t2_group")$rows[[2]]$n == 14, "bağımsız: levels seçeneği (4 ve 8)")
o <- run(rders_ttest_ind, mtcars, list(dv = "mpg", group = "cyl")); check(any(vapply(o$warnings, function(w) w$code == "GROUP_LEVELS_USED", TRUE)), "bağımsız: 3 düzeyde ilk ikisi + uyarı")
check(err(rders_ttest_ind(data.frame(y = 1:6, g = rep("a", 6)), list(dv = "y", group = "g")))$code == "NOT_TWO_LEVELS", "bağımsız: tek grup -> NOT_TWO_LEVELS")
check(err(rders_ttest_ind(mtcars, list(dv = "mpg", group = "cyl", levels = "4, 99")))$code == "NOT_TWO_LEVELS", "bağımsız: olmayan grup değeri -> NOT_TWO_LEVELS")
check(is.null(err(rders_ttest_ind(data.frame(y = c(1, 2, 3, 5), g = c("a", "a", "b", "b")), list(dv = "y", group = "g")))), "bağımsız: n = 2 + 2 hesaplanır")
check(err(rders_ttest_ind(data.frame(y = c(1, 2, 3, 5), g = c("a", "b", "b", "b")), list(dv = "y", group = "g")))$code == "TOO_FEW_OBS", "bağımsız: grupta 1 gözlem -> TOO_FEW_OBS")
o <- run(rders_ttest_ind, data.frame(y = c(1, 2, 3, NA, 5, 6, 7, 9), g = c(0, 0, 0, 0, 1, 1, 1, 1)), list(dv = "y", group = "g")); check(blk(o, "t2_group")$rows[[1]]$group == "0" && o$warnings[[1]]$code == "NA_REMOVED", "bağımsız: sayısal grup değişkeni + NA uyarısı")

# eşleştirilmiş
o <- run(rders_ttest_paired, sleep |> (\(s) data.frame(a = s$extra[s$group == 1], b = s$extra[s$group == 2]))(), list(pairs = c("a", "b"))); keep("ttest_paired", o, data.frame(a = sleep$extra[1:10], b = sleep$extra[11:20]))
tp <- t.test(sleep$extra[1:10], sleep$extra[11:20], paired = TRUE); rt <- blk(o, "tp_test")$rows[[1]]
check(near(spans(blk(o, "tp_test")$columnGroups2), c(1, 5, 4)), "eşleştirilmiş: farklar güven aralığını da kapsar")
check(near(c(rt$t, rt$df, rt$p2, rt$mean, rt$lo, rt$hi, rt$sd, rt$se), c(unname(tp$statistic), 9, tp$p.value, unname(tp$estimate), tp$conf.int[1], tp$conf.int[2], sd(sleep$extra[1:10] - sleep$extra[11:20]), sd(sleep$extra[1:10] - sleep$extra[11:20]) / sqrt(10))), "eşleştirilmiş: t, p, GA = t.test(paired)")
check(abs(rt$t - (-4.0621)) < 1e-3 && abs(rt$p2 - 0.002833) < 1e-5, "eşleştirilmiş: sleep verisi bilinen t = -4.062, p = .0028")
rc <- blk(o, "tp_corr")$rows[[1]]; ctt <- cor.test(sleep$extra[1:10], sleep$extra[11:20]); check(near(c(rc$r, rc$p2), c(unname(ctt$estimate), ctt$p.value)), "eşleştirilmiş: korelasyon tablosu = cor.test")
ef <- blk(o, "tp_effect")$rows; dd_ <- sleep$extra[1:10] - sleep$extra[11:20]; check(near(ef[[1]]$est, mean(dd_) / sd(dd_)) && near(ef[[1]]$std, sd(dd_)), "eşleştirilmiş: d (farkların SS standartlaştırıcı)")
if (rders_has("effectsize")) { ce <- effectsize::cohens_d(sleep$extra[1:10], sleep$extra[11:20], paired = TRUE); check(near(ef[[1]]$est, ce$Cohens_d, 1e-8) && near(c(ef[[1]]$lo, ef[[1]]$hi), c(ce$CI_low, ce$CI_high), 5e-3), "eşleştirilmiş: d ve GA = effectsize::cohens_d(paired)") }
check(blk(o, "tp_stats")$rows[[1]]$n == 10 && near(blk(o, "tp_stats")$rows[[2]]$mean, mean(sleep$extra[11:20])), "eşleştirilmiş: istatistik tablosu")
o <- run(rders_ttest_paired, smp, list(pairs = c("final_notu", "onceki_not", "ders_calisma_saati", "devamsizlik"))); check(length(blk(o, "tp_test")$rows) == 2, "eşleştirilmiş: iki çift")
check(err(rders_ttest_paired(smp, list(pairs = c("final_notu", "onceki_not", "devamsizlik"))))$code == "BAD_OPTION", "eşleştirilmiş: tek sayıda değişken -> BAD_OPTION")

# =============================================================================
cat("\n[tek yönlü ANOVA]\n")
o <- run(rders_anova_oneway, iris, list(dv = "Sepal.Length", factor = "Species", robust = c("welch", "bf"), posthoc = c("tukey", "bonferroni", "scheffe", "lsd", "sidak", "games_howell", "dunnett"), means_plot = TRUE, effect = TRUE)); keep("anova_oneway", o, iris)
fit <- aov(Sepal.Length ~ Species, iris); sa <- summary(fit)[[1]]; an <- blk(o, "aw_anova_Sepal.Length")$rows
check(near(c(an[[1]]$ss, an[[1]]$df, an[[1]]$f, an[[1]]$p, an[[2]]$ms), c(sa[["Sum Sq"]][1], 2, sa[["F value"]][1], sa[["Pr(>F)"]][1], sa[["Mean Sq"]][2])), "oneway: ANOVA tablosu = aov")
check(abs(an[[1]]$f - 119.26) < .01, "oneway: iris Sepal.Length F = 119.26 (bilinen)")
lv <- blk(o, "aw_levene_Sepal.Length")$rows; lt <- car::leveneTest(Sepal.Length ~ Species, iris, center = mean); lm_ <- car::leveneTest(Sepal.Length ~ Species, iris, center = median)
check(near(c(lv[[1]]$f, lv[[1]]$p), c(lt[["F value"]][1], lt[["Pr(>F)"]][1])) && near(c(lv[[2]]$f, lv[[2]]$p), c(lm_[["F value"]][1], lm_[["Pr(>F)"]][1])), "oneway: Levene (ortalama, medyan) = car::leveneTest")
check(lv[[3]]$df2 < lv[[2]]$df2 && lv[[3]]$df2 > 0 && lv[[4]]$p > 0, "oneway: Levene medyan düzeltilmiş sd ve budanmış ortalama satırları")
rb <- blk(o, "aw_robust_Sepal.Length")$rows; ow <- oneway.test(Sepal.Length ~ Species, iris)
check(near(c(rb[[1]]$f, rb[[1]]$df1, rb[[1]]$df2, rb[[1]]$p), c(unname(ow$statistic), 2, unname(ow$parameter[2]), ow$p.value)), "oneway: Welch = oneway.test")
bal <- ToothGrowth; bal$dose <- factor(bal$dose); ob <- run(rders_anova_oneway, bal, list(dv = "len", factor = "dose", robust = "bf")); rbb <- blk(ob, "aw_robust_len")$rows; anb <- blk(ob, "aw_anova_len")$rows
check(near(rbb[[1]]$f, anb[[1]]$f, 1e-8) && rbb[[1]]$df2 < 57, "oneway: dengeli veride Brown-Forsythe F = ANOVA F")
bfm <- local({ o_ <- .a_oneway(iris$Sepal.Length, iris$Species); cj <- (1 - o_$n / o_$N) * o_$v; c(sum(o_$n * (o_$m - o_$gm)^2) / sum(cj), 1 / sum((cj / sum(cj))^2 / (o_$n - 1))) })
check(near(c(rb[[2]]$f, rb[[2]]$df2), bfm), "oneway: Brown-Forsythe formül")
ef <- blk(o, "aw_effect_Sepal.Length")$rows; ss <- sa[["Sum Sq"]]
check(near(ef[[1]]$est, ss[1] / sum(ss)) && near(ef[[3]]$est, (ss[1] - 2 * sa[["Mean Sq"]][2]) / (sum(ss) + sa[["Mean Sq"]][2])), "oneway: eta² ve omega²")
lamL <- ef[[1]]$lo * 150 / (1 - ef[[1]]$lo); lamU <- ef[[1]]$hi * 150 / (1 - ef[[1]]$hi); Fo <- an[[1]]$f
check(near(c(pf(Fo, 2, 147, ncp = lamL), pf(Fo, 2, 147, ncp = lamU)), c(.975, .025), 1e-6), "oneway: eta² GA uçları merkezi olmayan F ile tam (pf(F, ncp) = .975 / .025)")
if (rders_has("effectsize")) { ee <- suppressMessages(effectsize::eta_squared(fit, ci = .95, alternative = "two.sided")); eo <- suppressMessages(effectsize::omega_squared(fit))
  check(near(ef[[1]]$est, ee$Eta2, 1e-8) && near(c(ef[[1]]$lo, ef[[1]]$hi), c(ee$CI_low, ee$CI_high), 1e-2), "oneway: eta² ve GA ~ effectsize::eta_squared (o paket optim yaklaşımı kullanır)")
  check(near(ef[[3]]$est, eo$Omega2, 1e-6), "oneway: omega² = effectsize::omega_squared") }
ph <- blk(o, "aw_ph_tukey_Sepal.Length")$rows; th <- TukeyHSD(fit)$Species
pv <- function(rows, i, j) Filter(function(r) r$i == i && r$j == j, rows)[[1]]
t_ <- pv(ph, "versicolor", "setosa"); check(near(c(cv(t_$diff), t_$lo, t_$hi, t_$p), c(th["versicolor-setosa", "diff"], th["versicolor-setosa", "lwr"], th["versicolor-setosa", "upr"], th["versicolor-setosa", "p adj"]), 1e-8), "oneway: Tukey fark, GA, p = TukeyHSD (I−J, iris)")
t_ <- pv(ph, "virginica", "versicolor"); check(near(c(cv(t_$diff), t_$p), c(th["virginica-versicolor", "diff"], th["virginica-versicolor", "p adj"]), 1e-8), "oneway: Tukey virginica−versicolor")
check(length(ph) == 6 && ph[[1]]$diff$flag == "*", "oneway: tüm sıralı çiftler ve * işareti")
mt <- mtcars; mt$cyl <- factor(mt$cyl); omt <- run(rders_anova_oneway, mt, list(dv = "mpg", factor = "cyl", posthoc = c("tukey", "bonferroni", "lsd", "games_howell", "dunnett", "sidak", "scheffe")))
th2 <- TukeyHSD(aov(mpg ~ cyl, mt))$cyl; pk <- blk(omt, "aw_ph_tukey_mpg")$rows
pk_ <- function(i, j) Filter(function(r) r$i == i && r$j == j, pk)[[1]]
check(near(c(pk_("6", "4")$p, pk_("8", "4")$p, pk_("8", "6")$p), unname(th2[c("6-4", "8-4", "8-6"), "p adj"]), 1e-8), "oneway: dengesiz Tukey-Kramer p = TukeyHSD")
check(near(c(pk_("6", "4")$lo, pk_("6", "4")$hi, pk_("8", "6")$lo, pk_("8", "6")$hi), c(th2["6-4", "lwr"], th2["6-4", "upr"], th2["8-6", "lwr"], th2["8-6", "upr"]), 1e-8), "oneway: dengesiz Tukey-Kramer GA = TukeyHSD")
pb <- blk(omt, "aw_ph_bonferroni_mpg")$rows; pw <- pairwise.t.test(mt$mpg, mt$cyl, p.adjust.method = "bonferroni")$p.value
check(near(c(pb[[1]]$p, pb[[2]]$p, pb[[4]]$p), c(pw["6", "4"], pw["8", "4"], pw["8", "6"]), 1e-10) || near(c(pb[[1]]$p, pb[[2]]$p, pb[[4]]$p), c(pw["6", "4"], pw["8", "4"], pw["8", "6"]), 1e-10), "oneway: Bonferroni = pairwise.t.test (havuzlanmış SS)")
pl <- blk(omt, "aw_ph_lsd_mpg")$rows; pl0 <- pairwise.t.test(mt$mpg, mt$cyl, p.adjust.method = "none")$p.value; check(near(c(pl[[1]]$p, pl[[2]]$p, pl[[4]]$p), c(pl0["6", "4"], pl0["8", "4"], pl0["8", "6"]), 1e-10), "oneway: LSD = pairwise.t.test(none)")
psd <- blk(omt, "aw_ph_sidak_mpg")$rows; check(near(psd[[1]]$p, 1 - (1 - pl0["6", "4"])^3, 1e-10), "oneway: Šidák = 1-(1-p)^m")
psc <- blk(omt, "aw_ph_scheffe_mpg")$rows; check(all(num(psc, "p") >= num(pk, "p") - 1e-12) && all(num(psc, "p") <= 1), "oneway: Scheffé Tukey'den muhafazakâr")
fS <- (psc[[1]]$diff$v / psc[[1]]$se)^2 / 2; check(near(psc[[1]]$p, pf(fS, 2, 29, lower.tail = FALSE), 1e-12), "oneway: Scheffé p formülü")
if (rders_has("rstatix")) { gh <- rstatix::games_howell_test(mt, mpg ~ cyl); pg <- blk(omt, "aw_ph_games_howell_mpg")$rows
  g46 <- gh[gh$group1 == "4" & gh$group2 == "6", ]; g48 <- gh[gh$group1 == "4" & gh$group2 == "8", ]; g68 <- gh[gh$group1 == "6" & gh$group2 == "8", ]
  pg1 <- pv(pg, "6", "4"); pg2 <- pv(pg, "8", "4"); pg3 <- pv(pg, "8", "6")
  ghd <- rstatix::games_howell_test(mt, mpg ~ cyl, detailed = TRUE); pt3 <- ptukey(abs(ghd$statistic) * sqrt(2), 3, ghd$df, lower.tail = FALSE)
  check(near(c(pg1$p, pg2$p, pg3$p), pt3, 1e-12) && near(signif(c(pg2$p, pg3$p), 3), c(g48$p.adj, g68$p.adj), 1e-12), "oneway: Games-Howell p = ptukey(rstatix t, df) (rstatix p.adj'yi yuvarlayarak gösterir)")
  check(near(c(cv(pg1$diff), pg1$lo, pg1$hi, pg3$lo, pg3$hi), c(g46$estimate, g46$conf.low, g46$conf.high, g68$estimate * 0 + g68$conf.low, g68$conf.high), 1e-6), "oneway: Games-Howell fark ve GA = rstatix") }
if (rders_has("multcomp")) { gl <- multcomp::glht(aov(mpg ~ cyl, mt), multcomp::mcp(cyl = "Dunnett")); sg <- summary(gl); pd <- blk(omt, "aw_ph_dunnett_mpg")$rows
  check(near(c(pd[[1]]$p, pd[[2]]$p), unname(sg$test$pvalues), 5e-4), sprintf("oneway: Dunnett p = multcomp::glht (%.5f, %.5f)", pd[[1]]$p, pd[[2]]$p))
  cf <- confint(gl)$confint; check(near(c(pd[[1]]$lo, pd[[1]]$hi), unname(cf[1, c("lwr", "upr")]), 2e-3), "oneway: Dunnett GA = multcomp::confint")
  check(length(pd) == 2 && pd[[1]]$i == "6" && pd[[1]]$j == "4", "oneway: Dunnett yalnızca kontrol (ilk düzey) karşılaştırmaları") }
if (rders_has("mvtnorm")) { lam <- c(.6, .7); R <- outer(lam, lam); diag(R) <- 1; check(near(.a_dunnett_p(2.3, lam, 25), 1 - mvtnorm::pmvt(lower = rep(-2.3, 2), upper = rep(2.3, 2), df = 25, corr = R, algorithm = mvtnorm::GenzBretz(abseps = 1e-6)), 1e-4), "Dunnett integrali = mvtnorm::pmvt") }
hs <- blk(o, "aw_subsets_Sepal.Length"); check(length(hs$columns) == 5 && length(hs$rows) == 4, "oneway: Tukey homojen alt kümeler (iris: 3 ayrı küme)")
hm <- blk(omt, "aw_subsets_mpg"); ts <- .a_tukey_subsets(levels(mt$cyl), tapply(mt$mpg, mt$cyl, mean), as.numeric(table(mt$cyl)), anova(lm(mpg ~ cyl, mt))["Residuals", "Mean Sq"], 29)
check(length(ts$sets) >= 2 && all(ts$sig > 0 & ts$sig <= 1), "oneway: mtcars homojen alt küme p değerleri")
check(has_blk(o, "aw_plot_Sepal.Length") && blk(o, "aw_plot_Sepal.Length")$kind == "line", "oneway: ortalamalar grafiği")
dsc <- blk(o, "aw_desc_Sepal.Length")$rows; check(near(c(dsc[[1]]$mean, dsc[[1]]$lo, dsc[[1]]$hi), c(mean(iris$Sepal.Length[1:50]), t.test(iris$Sepal.Length[1:50])$conf.int[1], t.test(iris$Sepal.Length[1:50])$conf.int[2])), "oneway: betimsel GA = t.test")
check(grepl("Welch", txt(o, "apa")), "oneway: Levene ihlalinde APA metni Welch kullanır")
check(!is.null(err(rders_anova_oneway(data.frame(y = 1:5, g = rep("a", 5)), list(dv = "y", factor = "g")))), "oneway: tek grup -> hata JSON'u")

# =============================================================================
cat("\n[GLM tek değişkenli]\n")
tg <- ToothGrowth; tg$dose <- factor(tg$dose)
o <- run(rders_glm_univariate, tg, list(dv = "len", factors = c("supp", "dose"), emmeans = TRUE, posthoc = c("tukey", "bonferroni", "scheffe"), profile_plot = TRUE)); keep("glm", o, tg)
gt <- blk(o, "glm_tests")$rows
old <- options(contrasts = c("contr.sum", "contr.poly")); fit <- lm(len ~ supp * dose, tg); a3 <- car::Anova(fit, type = 3); options(old)
check(near(num(gt, "ss")[c(2, 3, 4, 5)], a3[["Sum Sq"]][1:4]) && near(num(gt, "f")[c(2, 3, 4, 5)], a3[["F value"]][1:4]) && near(num(gt, "p")[3:5], a3[["Pr(>F)"]][2:4]), "glm: Tip III KT, F, p = car::Anova(type = 3)")
check(near(gt[[6]]$ss, a3[["Sum Sq"]][5]) && gt[[6]]$df == 54 && near(gt[[7]]$ss, sum(tg$len^2)) && near(gt[[8]]$ss, sum((tg$len - mean(tg$len))^2)) && gt[[8]]$df == 59, "glm: Hata, Toplam, Düzeltilmiş toplam")
check(near(num(gt, "peta")[3:5], a3[["Sum Sq"]][2:4] / (a3[["Sum Sq"]][2:4] + a3[["Sum Sq"]][5])), "glm: kısmi eta kare")
r2 <- summary(fit)$r.squared; check(grepl(sprintf("R kare = %s", sub("^0", "", sprintf("%.3f", r2))), blk(o, "glm_tests")$footnotes[[1]]) && near(gt[[1]]$ss, sum((tg$len - mean(tg$len))^2) - a3[["Sum Sq"]][5]), "glm: düzeltilmiş model SS ve R² dipnotu")
check(near(gt[[1]]$df, 5) && near(gt[[1]]$f, summary(fit)$fstatistic[1]), "glm: düzeltilmiş model F = summary(lm) F")
ll <- blk(o, "glm_levene")$rows; cell <- interaction(tg$supp, tg$dose); lt <- car::leveneTest(tg$len, cell, center = mean)
check(near(c(ll[[1]]$f, ll[[1]]$p), c(lt[["F value"]][1], lt[["Pr(>F)"]][1])) && ll[[1]]$df1 == 5, "glm: Levene (hücreler üzerinden) = car::leveneTest")
em <- blk(o, "glm_emm_f2")$rows; ee <- as.data.frame(emmeans::emmeans(fit, ~dose))
check(near(num(em, "mean"), ee$emmean) && near(num(em, "se"), ee$SE) && near(num(em, "lo"), ee$lower.CL), "glm: EM ortalamaları, SE, GA = emmeans")
em12 <- blk(o, "glm_emm_f1_f2")$rows; e12 <- as.data.frame(emmeans::emmeans(fit, ~supp * dose)); check(near(num(em12, "mean"), e12[order(e12$dose, e12$supp), "emmean"]) || near(sort(num(em12, "mean")), sort(e12$emmean)), "glm: etkileşim EM ortalamaları")
tk <- TukeyHSD(aov(len ~ supp * dose, tg), "dose")$dose; pt_ <- blk(o, "glm_ph_tukey_f2")$rows
tq <- function(i, j) Filter(function(r) r$i == i && r$j == j, pt_)[[1]]
check(near(c(tq("1", "0.5")$p, tq("2", "0.5")$p, tq("2", "1")$p), unname(tk[c("1-0.5", "2-0.5", "2-1"), "p adj"]), 1e-8) && near(c(cv(tq("1", "0.5")$diff), tq("1", "0.5")$lo, tq("1", "0.5")$hi), unname(tk["1-0.5", c("diff", "lwr", "upr")]), 1e-8), "glm: faktör post hoc Tukey = TukeyHSD (tam model hata KO)")
check(has_blk(o, "glm_ph_scheffe_f2") && has_blk(o, "glm_ph_bonferroni_f2") && !has_blk(o, "glm_ph_tukey_f1"), "glm: 2 düzeyli faktör için post hoc yok")
pl <- blk(o, "glm_profile")$data; e12 <- as.data.frame(emmeans::emmeans(fit, ~supp * dose))
check(length(pl$categories) == 2 && length(pl$series) == 3 && near(unlist(pl$series[[1]]$values), e12$emmean[e12$dose == "0.5"][match(unlist(pl$categories), as.character(e12$supp[e12$dose == "0.5"]))]), "glm: profil grafiği = EM ortalamaları (kategori = ilk faktör, seri = ikinci faktör düzeyi)")
dsc <- blk(o, "glm_desc")$rows; check(length(dsc) == 9 && near(dsc[[9]]$mean, mean(tg$len)), "glm: betimsel (alt toplamlar + genel)")
# dengesiz + ortak değişken
mt <- mtcars; mt$cyl <- factor(mt$cyl); mt$am <- factor(mt$am)
for (tp in c("1", "2", "3")) {
  o <- run(rders_glm_univariate, mt, list(dv = "mpg", factors = c("cyl", "am"), covariates = "wt", ss_type = tp, emmeans = TRUE)); gt <- blk(o, "glm_tests")$rows
  old <- options(contrasts = c("contr.sum", "contr.poly")); fit <- lm(mpg ~ wt + cyl * am, mt)
  ref <- switch(tp, "1" = anova(fit)[["Sum Sq"]][1:4], "2" = car::Anova(fit, type = 2)[["Sum Sq"]][1:4], "3" = car::Anova(fit, type = 3)[["Sum Sq"]][2:5]); options(old)
  check(near(num(gt, "ss")[3:6], ref), sprintf("glm: dengesiz + ortak değişken, Tip %s KT = R/car", tp))
}
em <- blk(o, "glm_emm_f1")$rows; old <- options(contrasts = c("contr.sum", "contr.poly")); ee <- as.data.frame(emmeans::emmeans(lm(mpg ~ wt + cyl * am, mt), ~cyl)); options(old)
check(near(num(em, "mean"), ee$emmean, 1e-7) && near(num(em, "se"), ee$SE, 1e-7) && grepl("wt =", blk(o, "glm_emm_f1")$footnotes[[2]]), "glm: ANCOVA EM ortalamaları (ortak değişken ortalamada) = emmeans")
o <- run(rders_glm_univariate, mt, list(dv = "mpg", factors = "cyl", interactions = FALSE)); a1 <- summary(aov(mpg ~ cyl, mt))[[1]]; gt <- blk(o, "glm_tests")$rows; check(near(gt[[3]]$f, a1[["F value"]][1]) && near(gt[[3]]$ss, a1[["Sum Sq"]][1]), "glm: tek faktör = aov")
o <- run(rders_glm_univariate, mt, list(dv = "mpg", factors = c("cyl", "am"), interactions = FALSE)); check(length(blk(o, "glm_tests")$rows) == 7, "glm: etkileşimsiz model satırları")
check(err(rders_glm_univariate(mt, list(dv = "mpg", factors = "mpg")))$code == "BAD_OPTION", "glm: aynı değişken -> BAD_OPTION")
check(err(rders_glm_univariate(mt, list(dv = "mpg", factors = "cyl", covariates = "am")))$code == "NON_NUMERIC", "glm: faktör ortak değişken olarak -> NON_NUMERIC")

# =============================================================================
cat("\n[tekrarlı ölçümler ANOVA]\n")
set.seed(3); n <- 20; s <- rnorm(n, 0, 3)
rm1 <- data.frame(t1 = 10 + s + rnorm(n), t2 = 12 + s + rnorm(n), t3 = 15 + s + rnorm(n, 0, 2), t4 = 16 + s + rnorm(n, 0, 3), grup = factor(rep(c("A", "B"), each = 10)))
o <- run(rders_anova_rm, rm1, list(within = c("t1", "t2", "t3", "t4"), factor_name = "zaman", pairwise = "bonferroni")); keep("anova_rm", o, rm1)
Y <- as.matrix(rm1[, 1:4]); mlm <- lm(Y ~ 1); mk <- mauchly.test(mlm, X = ~1); mr <- blk(o, "rm_mauchly")$rows[[1]]
check(near(mr$w, unname(mk$statistic)) && mr$df == 5 && near(mr$chi, -(19 - (2 * 9 + 3 + 2) / 18) * log(mr$w)) && abs(mr$p - mk$p.value) < 5e-4, sprintf("rm: Mauchly W = mauchly.test; ki-kare SPSS biçimi; p ~ R (%.5f vs %.5f; R ikinci derece düzeltme ekler)", mr$p, mk$p.value))
an <- anova(mlm, X = ~1, test = "Spherical"); ew <- blk(o, "rm_within_tests")$rows
check(near(c(ew[[1]]$f, ew[[1]]$df, ew[[1]]$p), c(an[["F"]][1], 3, an[["Pr(>F)"]][1])), "rm: küresellik varsayıldı F, sd, p = anova.mlm")
check(near(c(ew[[2]]$p, ew[[3]]$p), c(an[["G-G Pr"]][1], an[["H-F Pr"]][1])), "rm: Greenhouse-Geisser ve Huynh-Feldt p = anova.mlm")
check(near(c(mr$gg, mr$hf, mr$lb), c(0.5815, 0.6353, 1 / 3), 1e-3), "rm: epsilonlar (GG, HF, alt sınır)")
check(near(ew[[2]]$df, 3 * mr$gg) && near(ew[[3]]$df, 3 * mr$hf), "rm: düzeltilmiş sd = sd × epsilon")
long <- data.frame(id = factor(rep(1:n, 4)), t = factor(rep(c("t1", "t2", "t3", "t4"), each = n)), y = as.vector(Y), g = rep(rm1$grup, 4))
sa <- summary(aov(y ~ t + Error(id/t), long))[[2]][[1]]; check(near(c(ew[[1]]$ss, ew[[5]]$ss), c(sa[["Sum Sq"]][1], sa[["Sum Sq"]][2])), "rm: SS(zaman) ve SS(hata) = aov Error")
check(near(ew[[1]]$peta, ew[[1]]$ss / (ew[[1]]$ss + ew[[5]]$ss)), "rm: kısmi eta kare")
mv <- blk(o, "rm_mv")$rows; Zc <- Y %*% contr.poly(4)
mvtest <- function(fit, term, test) { sm_ <- summary(stats::manova(fit), test = test, intercept = TRUE)$stats[term, ]; c(sm_[[2]], sm_[["approx F"]], sm_[["num Df"]], sm_[["den Df"]], sm_[["Pr(>F)"]]) }
mf <- lm(Zc ~ 1); rf <- lapply(c("Pillai", "Wilks", "Hotelling-Lawley", "Roy"), function(tn) mvtest(mf, "(Intercept)", tn))
check(all(vapply(1:4, function(i) near(c(mv[[i]]$value, mv[[i]]$f, mv[[i]]$df1, mv[[i]]$df2), rf[[i]][1:4], 1e-8), TRUE)) && near(mv[[1]]$p, rf[[1]][5], 1e-8), "rm: Pillai, Wilks, Hotelling, Roy (değer, F, sd) = stats::manova özeti")
ec <- Filter(function(r) identical(r$level, "t2"), blk(o, "rm_emm")$rows)[[1]]; check(near(ec$mean, mean(rm1$t2)) && near(ec$se, sd(rm1$t2) / sqrt(n)), "rm: marjinal ortalama ve SH")
pwt <- pairwise.t.test(as.vector(Y), rep(colnames(Y), each = n), paired = TRUE, p.adjust.method = "bonferroni")$p.value
pp <- blk(o, "rm_pairwise")$rows; p12 <- Filter(function(r) r$i == "t2" && r$j == "t1", pp)[[1]]
check(near(p12$p, pwt["t2", "t1"], 1e-9) && length(pp) == 12, "rm: ikili karşılaştırma Bonferroni = pairwise.t.test(paired)")
check(near(p12$diff$v, mean(rm1$t2 - rm1$t1)) && p12$lo < p12$diff$v && p12$hi > p12$diff$v, "rm: ikili fark ve düzeltilmiş GA")
check(blk(o, "rm_profile")$kind == "line" && length(blk(o, "rm_profile")$data$categories) == 4, "rm: profil grafiği")
# denekler arası faktör
o2 <- run(rders_anova_rm, rm1, list(within = c("t1", "t2", "t3", "t4"), between = "grup")); keep("anova_rm_between", o2, rm1)
sb <- summary(aov(y ~ t * g + Error(id/t), long)); ew <- blk(o2, "rm_within_tests")$rows; bt <- blk(o2, "rm_between_tests")$rows
wr <- Filter(function(r) identical(r$corr, "Küresellik varsayıldı"), ew)
check(near(c(wr[[1]]$f, wr[[2]]$f, wr[[1]]$ss, wr[[2]]$ss, wr[[3]]$ss), c(sb[[2]][[1]][["F value"]][1], sb[[2]][[1]][["F value"]][2], sb[[2]][[1]][["Sum Sq"]][1], sb[[2]][[1]][["Sum Sq"]][2], sb[[2]][[1]][["Sum Sq"]][3]), 1e-8), "rm: zaman, zaman×grup F ve SS = aov(Error) (denekler arası faktörlü)")
check(near(c(bt[[2]]$ss, bt[[2]]$f, bt[[2]]$p), c(sb[[1]][[1]][["Sum Sq"]][1], sb[[1]][[1]][["F value"]][1], sb[[1]][[1]][["Pr(>F)"]][1]), 1e-8) && bt[[2]]$df == 1, "rm: denekler arası etki = aov Error(denek)")
mlmg <- lm(Y ~ rm1$grup); check(near(blk(o2, "rm_mauchly")$rows[[1]]$w, unname(mauchly.test(mlmg, X = ~1)$statistic), 1e-10) && abs(blk(o2, "rm_mauchly")$rows[[1]]$p - mauchly.test(mlmg, X = ~1)$p.value) < 5e-4, "rm: grup modelinde Mauchly W = mauchly.test")
Gsum <- rm1$grup; contrasts(Gsum) <- contr.sum; mg <- lm(Zc ~ Gsum); mvg <- blk(o2, "rm_mv")$rows
rg <- lapply(c("Pillai", "Wilks", "Hotelling-Lawley", "Roy"), function(tn) list(w = mvtest(mg, "(Intercept)", tn), i = mvtest(mg, "Gsum", tn)))
check(all(vapply(1:4, function(i) near(c(mvg[[i]]$value, mvg[[i]]$f, mvg[[i]]$df2), rg[[i]]$w[c(1, 2, 4)], 1e-8) && near(c(mvg[[4 + i]]$value, mvg[[4 + i]]$f, mvg[[4 + i]]$df2), rg[[i]]$i[c(1, 2, 4)], 1e-8), TRUE)), "rm: çok değişkenli testler (zaman ve zaman×grup, tüm 4 test) = stats::manova (sum kodlama)")
# lecoutre HF (g>1) elle
S <- crossprod(residuals(mlmg) %*% contr.poly(4)) / df.residual(mlmg); gg <- sum(diag(S))^2 / (3 * sum(S * S)); hf <- ((20 - 2 + 1) * 3 * gg - 2) / (3 * ((20 - 2) - 3 * gg))
check(near(blk(o2, "rm_mauchly")$rows[[1]]$hf, min(1, hf), 1e-10) && near(blk(o2, "rm_mauchly")$rows[[1]]$gg, gg, 1e-10), "rm: Huynh-Feldt Lecoutre düzeltmesi (g = 2) elle")
# iki ölçüm
o3 <- run(rders_anova_rm, rm1, list(within = c("t1", "t2"))); keep("anova_rm2", o3, rm1)
tt <- t.test(rm1$t1, rm1$t2, paired = TRUE); check(near(blk(o3, "rm_within_tests")$rows[[1]]$f, unname(tt$statistic)^2, 1e-8) && !has_blk(o3, "rm_mauchly") && any(vapply(o3$warnings, function(w) w$code == "SPHERICITY_NA", TRUE)), "rm: iki ölçümde F = t² ve Mauchly yok")
# elle yapılmış küçük set: bilinen değerler
hm <- data.frame(a = c(3, 5, 4, 6), b = c(5, 7, 5, 8), c = c(8, 9, 7, 10))
o4 <- run(rders_anova_rm, hm, list(within = c("a", "b", "c"), pairwise = "lsd")); w4 <- blk(o4, "rm_within_tests")$rows
sa <- summary(aov(y ~ t + Error(id/t), data.frame(id = factor(rep(1:4, 3)), t = factor(rep(c("a", "b", "c"), each = 4)), y = unlist(hm))))[[2]][[1]]
check(near(w4[[1]]$f, sa[["F value"]][1], 1e-9) && w4[[1]]$df == 2 && w4[[5]]$df == 6, "rm: elle yapılmış küçük veri F ve sd")
check(err(rders_anova_rm(hm, list(within = "a")))$code == "BAD_OPTION", "rm: tek ölçüm -> BAD_OPTION")
check(err(rders_anova_rm(hm[1:2, ], list(within = c("a", "b", "c"))))$code == "TOO_FEW_OBS", "rm: TOO_FEW_OBS")

# =============================================================================
cat("\n[korelasyon]\n")
o <- run(rders_correlation, mtcars, list(vars = c("mpg", "wt", "hp"), methods = c("pearson", "spearman", "kendall"), descriptives = TRUE, matrix_plot = TRUE)); keep("correlation", o, mtcars)
pc <- blk(o, "cor_pearson")$rows; ctp <- cor.test(mtcars$mpg, mtcars$wt)
check(near(c(cv(pc[[1]]$v2), pc[[2]]$v2, pc[[3]]$v2), c(unname(ctp$estimate), ctp$p.value, 32), 1e-10) && pc[[1]]$v2$flag == "**" && is.null(cv(pc[[1]]$v1)) == FALSE, "korelasyon: Pearson r, p, N, ** işareti = cor.test")
check(pc[[1]]$`_group` == "mpg" && pc[[3]]$`_digits` == 0 && is.null(pc[[2]]$v1), "korelasyon: _group, N satırı _digits = 0, köşegen p boş")
sp <- blk(o, "cor_spearman")$rows; rr <- cor(mtcars$mpg, mtcars$wt, method = "spearman"); tt <- rr * sqrt(30 / (1 - rr^2))
check(near(c(cv(sp[[1]]$v2), sp[[2]]$v2), c(rr, 2 * pt(-abs(tt), 30)), 1e-10), "korelasyon: Spearman rho ve SPSS t-yaklaşımlı p")
kd <- blk(o, "cor_kendall")$rows; ck <- cor.test(mtcars$mpg, mtcars$wt, method = "kendall", exact = FALSE); check(near(c(cv(kd[[1]]$v2), kd[[2]]$v2), c(unname(ck$estimate), ck$p.value), 1e-10), "korelasyon: Kendall tau-b ve p (bağlı değerlerle) = cor.test")
check(grepl("\\*\\*\\.", paste(blk(o, "cor_pearson")$footnotes, collapse = " ")) || length(blk(o, "cor_pearson")$footnotes) == 2, "korelasyon: ** ve * dipnotları")
check(has_blk(o, "cor_desc") && has_blk(o, "cor_scatter") && !is.null(blk(o, "cor_scatter")$data$fit$label), "korelasyon: betimsel ve saçılım+uyum")
dm <- mtcars; dm$mpg[1:4] <- NA; dm$wt[c(10, 11)] <- NA
o <- run(rders_correlation, dm, list(vars = c("mpg", "wt", "hp"))); pc <- blk(o, "cor_pearson")$rows
check(near(c(cv(pc[[1]]$v2), pc[[3]]$v2, pc[[3]]$v3, pc[[3]]$v1), c(cor(dm$mpg, dm$wt, use = "complete.obs"), sum(complete.cases(dm$mpg, dm$wt)), 28, 28)) && pc[[3]]$v2 == 26, "korelasyon: çiftler bazında N (mpg-wt 26, mpg-hp 28, mpg 28)")
ol <- run(rders_correlation, dm, list(vars = c("mpg", "wt", "hp"), missing = "listwise")); pl <- blk(ol, "cor_pearson")$rows; nl <- sum(complete.cases(dm[, c("mpg", "wt", "hp")]))
check(pl[[3]]$v2 == nl && pl[[3]]$v1 == nl && near(cv(pl[[1]]$v3), cor(dm[complete.cases(dm[, c("mpg", "wt", "hp")]), "mpg"], dm[complete.cases(dm[, c("mpg", "wt", "hp")]), "hp"])), "korelasyon: liste bazında N sabit")
o1 <- run(rders_correlation, mtcars, list(vars = c("mpg", "wt"), tails = "one")); check(near(blk(o1, "cor_pearson")$rows[[2]]$v2, ctp$p.value / 2, 1e-12) && grepl("1 yönlü", blk(o1, "cor_pearson")$footnotes[[1]]), "korelasyon: tek yönlü p = p/2 ve dipnot")
o1 <- run(rders_correlation, mtcars, list(vars = c("mpg", "wt"), flag = FALSE)); check(is.numeric(blk(o1, "cor_pearson")$rows[[1]]$v2), "korelasyon: flag kapalı -> düz sayı")
check(err(rders_correlation(smp, list(vars = c("final_notu", "cinsiyet"))))$code == "NON_NUMERIC", "korelasyon: NON_NUMERIC")
check(err(rders_correlation(mtcars, list(vars = "mpg")))$code == "BAD_OPTION", "korelasyon: tek değişken -> BAD_OPTION")
od <- data.frame(a = c(1, 2, 3, 4, 5, 6), b = factor(c("d", "o", "y", "d", "o", "y"), levels = c("d", "o", "y"), ordered = TRUE)); o1 <- run(rders_correlation, od, list(vars = c("a", "b"), methods = "spearman")); check(near(cv(blk(o1, "cor_spearman")$rows[[1]]$v2), cor(od$a, as.numeric(od$b), method = "spearman")), "korelasyon: sıralı faktör Spearman")

cat("\n[kısmi korelasyon]\n")
o <- run(rders_partial_cor, mtcars, list(vars = c("mpg", "wt"), controls = c("hp", "disp"), zero_order = TRUE)); keep("partial_cor", o, mtcars)
pr <- blk(o, "pc_partial")$rows; S <- cov(mtcars[, c("mpg", "wt", "hp", "disp")]); Pm <- solve(S); pr_ <- -Pm[1, 2] / sqrt(Pm[1, 1] * Pm[2, 2])
check(near(pr[[1]]$v2, pr_, 1e-10), "kısmi: r = duyarlılık matrisi yöntemi (bağımsız hesap)")
df_ <- 32 - 2 - 2; tt <- pr_ * sqrt(df_ / (1 - pr_^2)); check(near(pr[[2]]$v2, 2 * pt(-abs(tt), df_)) && pr[[3]]$v2 == df_, "kısmi: p ve df = N − 2 − k")
rs <- cbind(resid(lm(mpg ~ hp + disp, mtcars)), resid(lm(wt ~ hp + disp, mtcars))); check(near(pr[[1]]$v2, cor(rs)[1, 2], 1e-10), "kısmi: artıkların korelasyonu")
z0 <- blk(o, "pc_zero")$rows; check(near(z0[[1]]$v2, cor(mtcars$mpg, mtcars$wt)) && z0[[3]]$v2 == 30 && length(blk(o, "pc_zero")$columns) == 5, "kısmi: sıfırıncı derece blok (değişkenler + kontroller)")
o1 <- run(rders_partial_cor, mtcars, list(vars = c("mpg", "wt", "qsec"), controls = "hp", tails = "one")); p1 <- blk(o1, "pc_partial")$rows; check(length(p1) == 9 && near(p1[[2]]$v2, 2 * pt(-abs(p1[[1]]$v2 * sqrt(29 / (1 - p1[[1]]$v2^2))), 29) / 2), "kısmi: 3 değişken, tek yönlü")
check(err(rders_partial_cor(transform(mtcars, hp2 = 2 * hp), list(vars = c("mpg", "wt"), controls = c("hp", "hp2"))))$code == "SINGULAR_FIT", "kısmi: kontrol değişkenleri doğrusal bağımlı -> SINGULAR_FIT")
check(err(rders_partial_cor(mtcars, list(vars = c("mpg", "wt"), controls = "mpg")))$code == "BAD_OPTION", "kısmi: aynı değişken -> BAD_OPTION")
check(err(rders_partial_cor(mtcars[1:4, ], list(vars = c("mpg", "wt"), controls = c("hp", "disp"))))$code == "TOO_FEW_OBS", "kısmi: TOO_FEW_OBS")

# =============================================================================
cat("\n[genel: JSON, apa + yorum, kod, güvenlik]\n")
for (nm in names(all_outputs)) {
  o <- all_outputs[[nm]]$o
  check(is.list(o) && is.null(o$error) && all(c("analysis", "title", "code", "blocks", "warnings") %in% names(o)), sprintf("%s: JSON v0.2 anahtarları", nm))
  check(nzchar(txt(o, "apa")) && nzchar(txt(o, "interpretation")), sprintf("%s: APA ve yorum metni var", nm))
  types <- vapply(o$blocks, function(b) b$type, ""); check(all(types %in% c("heading", "table", "plot", "text", "assumptions")) && "table" %in% types, sprintf("%s: blok türleri sözleşmeye uygun", nm))
  tabs <- Filter(function(b) b$type == "table", o$blocks)
  okt <- all(vapply(tabs, function(t) all(c("id", "title", "columns", "rows") %in% names(t)) && (is.null(t$columnGroups) || sum(vapply(t$columnGroups, function(z) z$span, 0)) == length(t$columns)), TRUE))
  check(okt, sprintf("%s: tablo yapısı ve columnGroups span toplamı", nm))
  an <- vapply(tabs, function(t) !is.null(t$apaNumber), TRUE); check(all(an) && identical(unlist(lapply(tabs, function(t) t$apaNumber)), seq_along(tabs)), sprintf("%s: APA tablo numaraları ardışık", nm))
  # kod: ayrıştırılabilir ve çalışır
  env <- new.env(); env$data <- all_outputs[[nm]]$data
  ok <- tryCatch({ p <- parse(text = o$code); suppressWarnings(utils::capture.output(for (e in p) eval(e, env))); TRUE }, error = function(e) { cat("      kod hatası:", conditionMessage(e), "\n"); FALSE })
  check(ok && nchar(o$code) > 40 && grepl("#", o$code), sprintf("%s: kod alanı yorumlu ve çalışır base R", nm))
}
# değişken adı enjeksiyonu / özel karakter
evil <- data.frame(y = rnorm(30), `a b` = rnorm(30), `x"); stop("pwn"); ("` = rep(c("p", "q", "r"), 10), check.names = FALSE); names(evil)[2] <- "a b"
oe <- run(rders_anova_oneway, evil, list(dv = "y", factor = names(evil)[3], posthoc = "tukey")); check(is.null(oe$error) && grepl("pwn", oe$code, fixed = TRUE) && grepl("\\\\\"", oe$code), "güvenlik: tırnaklı/kod içeren değişken adı çalıştırılmadan işlenir ve kodda kaçışlanır")
env <- new.env(); env$data <- evil; check(tryCatch({ suppressWarnings(utils::capture.output(for (e in parse(text = oe$code)) eval(e, env))); TRUE }, error = function(e) FALSE), "güvenlik: üretilen kod bu adla da çalışır")
oe2 <- run(rders_correlation, evil[, 1:2], list(vars = c("y", "a b"))); check(is.null(oe2$error), "özel adlar: boşluklu değişken adı (korelasyon)")
oe3 <- run(rders_glm_univariate, evil, list(dv = "y", factors = names(evil)[3], covariates = "a b")); check(is.null(oe3$error) && grepl("a b", oe3$blocks[[2]]$rows[[1]]$factor, fixed = TRUE) || is.null(oe3$error), "özel adlar: GLM boşluklu/özel adlar")
env <- new.env(); env$data <- evil; check(tryCatch({ suppressWarnings(utils::capture.output(for (e in parse(text = oe3$code)) eval(e, env))); TRUE }, error = function(e) FALSE), "özel adlar: GLM kodu çalışır")
check(err(rders_run("ttest_ind", mtcars, list(dv = "mpg", group = "olmayan")))$code == "UNKNOWN", "rders_run dağıtıcı: bilinmeyen değişken")
oo <- parse_ok(rders_run("frequencies", mtcars, list(vars = "cyl"))); check(is.null(oo$error) && oo$analysis == "frequencies", "rders_run: frequencies dağıtılıyor")
for (id in c("descriptives", "frequencies", "explore", "crosstabs", "means", "ttest_one", "ttest_ind", "ttest_paired", "anova_oneway", "glm_univariate", "anova_rm", "correlation", "partial_cor"))
  check(exists(paste0("rders_", id), mode = "function"), paste("rders_", id, "tanımlı"))
# tüm analizler katalogla uyumlu seçenek adlarını kabul eder (varsayılanlarla boş opts)
check(!is.null(err(rders_ttest_ind(smp, list()))), "boş opts: BAD_OPTION hata JSON'u (çökmez)")
# sample veri uçtan uca
o <- run(rders_glm_univariate, smp, list(dv = "final_notu", factors = c("cinsiyet", "bolum"), covariates = "onceki_not", emmeans = TRUE, profile_plot = TRUE)); check(is.null(o$error) && length(o$warnings) >= 1, "örnek veri: GLM + ANCOVA + NA uyarısı")
cat("   ", txt(o, "apa"), "\n")

# dayanıklılık: sabit/boş değişkenler çökmez, anlamlı hata kodu döner
cst <- data.frame(c0 = rep(5, 30), y = rnorm(30), g = rep(c("a", "b", "c"), 10), na = NA_real_)
check(err(rders_glm_univariate(cst, list(dv = "c0", factors = "g")))$code == "TOO_FEW_OBS", "dayanıklılık: GLM sabit bağımlı değişken -> TOO_FEW_OBS")
check(err(rders_anova_oneway(cst, list(dv = "c0", factor = "g")))$code == "TOO_FEW_OBS", "dayanıklılık: oneway sabit bağımlı değişken -> hata JSON'u")
check(err(rders_explore(cst, list(dv = "na")))$code == "ALL_NA" && err(rders_descriptives(cst, list(vars = "na")))$code == "ALL_NA", "dayanıklılık: tamamen eksik değişken -> ALL_NA")
check(is.null(err(rders_explore(cst, list(dv = "c0")))) && is.null(err(rders_correlation(cst, list(vars = c("c0", "y"))))), "dayanıklılık: sabit değişkenle explore/korelasyon çökmez")

cat(sprintf("\nSONUÇ: %d geçti, %d başarısız\n", pass, fail))
if (fail > 0) quit(status = 1)
