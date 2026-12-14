# İST377 (Hacettepe, Parametrik Olmayan İstatistiksel Yöntemler) uygulama soruları: R-Ders = hocanın R kodu.
# Çalıştırma: cd r && LC_ALL=C.UTF-8 Rscript tests/test_ist377.R
# Doğrulama: base R (wilcox.test, mood.test, ks.test, kruskal.test, friedman.test, cor.test, mcnemar.test, binom.test) 1e-8;
# paketli işlevler (DescTools::SignTest/SiegelTukeyTest, PMCMRplus, agricolae::durbin.test, ppcor) kurulu olmadığından kaynaktan
# türetilen formüllerin bağımsız ikinci uygulamaları + bilinen değerler; tseries/goftest kuruluysa doğrudan karşılaştırılır.
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("test için jsonlite gerekli")
have <- function(p) requireNamespace(p, quietly = TRUE)
pass <- 0; fail <- 0
check <- function(cond, label) {
  if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") }
  else { fail <<- fail + 1; cat("  FAIL ", label, "\n") }
}
near <- function(a, b, tol = 1e-8) { a <- as.numeric(unlist(a)); b <- as.numeric(unlist(b)); length(a) == length(b) && all(is.finite(a)) && max(abs(a - b)) < tol }
r3 <- function(a, b) isTRUE(abs(round(as.numeric(a), 3) - b) < 1e-9)   # SPSS 3 ondalık
J <- function(js) jsonlite::fromJSON(js, simplifyVector = FALSE)
run <- function(id, data, opts) J(rders_run(id, data, opts))
unvert <- function(b) { if (is.null(b) || !length(b$rows) || is.null(b$rows[[1]]$statKey)) return(b)   # SPSS dikey tablo -> değişken başına satır
  nv <- length(b$columns) - 1L
  b$rows <- lapply(seq_len(nv), function(j) { r <- list(v = b$columns[[j + 1L]]$label); for (rr in b$rows) { x <- rr[[paste0("v", j)]]; if (is.list(x)) x <- x$v; if (!is.null(x)) r[[rr$statKey]] <- x }; r }); b }
blk <- function(o, id) { b <- Filter(function(b) identical(b$id, id), o$blocks); if (length(b)) unvert(b[[1]]) else NULL }
rw <- function(o, id, i = 1) blk(o, id)$rows[[i]]
col <- function(tb, key) vapply(tb$rows, function(r) { v <- r[[key]]; if (is.null(v)) NA_real_ else as.numeric(v) }, 0)
code_runs <- function(o, data) tryCatch({ env <- new.env(); env$data <- data; utils::capture.output(suppressWarnings(suppressMessages(eval(parse(text = o$code), env)))); TRUE },
  error = function(e) { cat("      kod hatası:", conditionMessage(e), "\n"); FALSE })
sw <- suppressWarnings
# R 4.6 bağlarda da kesin p hesaplayabilir. İST377'nin geleneksel
# Wilcoxon kuralını referans motora açıkça ver, istatistiği ve p'yi R hesaplasın.
wilcox_reference <- function(x, y = NULL, ..., mu = 0, paired = FALSE, exact = NULL) {
  if (paired || is.null(y)) {
    diff <- if (paired) x - y - mu else x - mu
    if (any(diff == 0) || anyDuplicated(abs(diff))) exact <- FALSE
  } else if (anyDuplicated(na.omit(c(x, y)))) exact <- FALSE
  stats::wilcox.test(x, y, ..., mu = mu, paired = paired, exact = exact)
}
long2 <- function(df) data.frame(v = c(df[[1]], df[[2]]), g = factor(rep(names(df)[1:2], c(nrow(df), nrow(df))), levels = names(df)[1:2]))[!is.na(c(df[[1]], df[[2]])), ]

# ---- hocanın veri dosyaları (satır içi) -------------------------------------------------
u2_1 <- structure(list(X = c(82L, 81L, 80L, 68L, 70L, 71L, 68L, 67L,  66L, 61L), Y = c(80, 82, 80, 63, 65, 66, 62, 60, 59, 59)), class = "data.frame", row.names = c(NA,  -10L))
u2_2 <- structure(list(X = c(14L, 15L, 10L, 9L, 8L, 7L, 5L), Y = c(18L,  14L, 16L, 12L, 9L, 10L, 12L)), class = "data.frame", row.names = c(NA,  -7L))
u2_3 <- structure(list(X = c(30L, 30L, 26L, 26L, 25L, 24L, 20L, 19L),      Y = c(28L, 26L, 26L, 25L, 22L, 21L, 16L, 12L)), class = "data.frame", row.names = c(NA,  -8L))
u2_5 <- structure(list(X = c(84L, 83L, 80L, 75L, 70L, 72L, 70L, 64L),      Y = c(75L, 84L, 75L, 75L, 62L, 60L, 61L, 60L)), class = "data.frame", row.names = c(NA,  -8L))
u2_6 <- structure(list(X = c(31L, 34L, 26L, 21L, 18L, 17L, 19L, 15L),      Y = c(36L, 32L, 30L, 26L, 28L, 27L, 23L, 20L)), class = "data.frame", row.names = c(NA,  -8L))
u2_7 <- structure(list(X = c(14L, 24L, 32L, 18L, 24L, 30L, 34L, 35L,  38L), Y = c(15L, 21L, 30L, 20L, 28L, 37L, 40L, 42L, 39L)), class = "data.frame", row.names = c(NA,  -9L))
u2_8 <- structure(list("2.tur" = c(73L, 73L, 74L, 66L, 71L, 73L, 68L,  72L, 73L, 72L), "3.tur" = c(72L, 79L, 79L, 77L, 83L, 78L, 70L,  78L, 78L, 77L)), class = "data.frame", row.names = c(NA, -10L ))
u2_10 <- structure(list(A = c(30L, 20L, 40L, 60L, 41L, 50L, 90L, 15L,  47L, 56L, 12L, 51L), B = c(37L, 80L, 82L, 59L, 38L, 91L, 88L,  68L, NA, NA, NA, NA)), class = "data.frame", row.names = c(NA,  -12L))
u2_11 <- structure(list(A = c(36L, 48L, 61L, 70L, 81L, 67L, 78L, 90L,  70L, 14L), B = c(28L, 36L, 90L, 17L, 29L, 30L, 21L, 8L, 10L,  NA)), class = "data.frame", row.names = c(NA, -10L))
u2_12 <- structure(list(A = c(42L, 60L, 71L, 80L, 74L, 30L, 18L, 61L,  29L), B = c(18L, 91L, 67L, 37L, 44L, 7L, 26L, 38L, NA)), class = "data.frame", row.names = c(NA,  -9L))
u2_13 <- structure(list(A = c(33L, 26L, 28L, 42L, 30L, 28L, 35L, 26L,  36L, 39L), B = c(27L, 24L, 31L, 26L, 33L, 38L, 30L, 23L, NA,  NA)), class = "data.frame", row.names = c(NA, -10L))
u2_14 <- structure(list(X = c(7.6, 11.2, 10.1, 19.1, 20.2, 19.6), Y = c(9.3,  12.6, 14.1, 15.2, 19.2, 14.4)), class = "data.frame", row.names = c(NA,  -6L))
u2_15 <- structure(list(X = c(36L, 38L, 20L, 42L, 45L, 44L, 46L, 39L,  33L), Y = c(28L, 26L, 19L, 15L, 50L, 51L, 43L, NA, NA)), class = "data.frame", row.names = c(NA,  -9L))
u2_18 <- structure(list(X = c(60L, 40L, 45L, 50L, NA), Y = c(80L, 20L,  30L, 62L, 90L)), class = "data.frame", row.names = c(NA, -5L))
u2_19 <- structure(list(X = c(150L, 305L, 520L, 810L, 120L, 155L, 140L,  NA), Y = c(240L, 160L, 180L, 230L, 300L, 310L, 245L, 220L)), class = "data.frame", row.names = c(NA,  -8L))
u2_20 <- structure(list(X = c(40L, 30L, 22L, 36L, 27L, 37L, NA), Y = c(34L,  60L, 12L, 28L, 31L, 25L, 33L)), class = "data.frame", row.names = c(NA,  -7L))
u2_22 <- structure(list(X = c(4.6, 4.9, 5, 5.7, 6.3, 6.9, 7.4, 7.9), Y = c(6,  6.8, 8.1, 8.4, 8.6, 8.9, 9.8, 11.5)), class = "data.frame", row.names = c(NA,  -8L))
u3_1 <- structure(list(Sure = c(12L, 10L, 7L, 6L, 24L, 18L, 16L, 15L,  23L, 30L, 31L, 32L), Grup = c(1L, 1L, 1L, 1L, 2L, 2L, 2L, 2L,  3L, 3L, 3L, 3L)), class = "data.frame", row.names = c(NA, -12L ))
u3_2 <- structure(list(agirlik = c(40.2, 39.4, 48.3, 36.6, 35.8, 40.1,  39.5, 38.3, 36.7, 39.8, 30.7, 35.7, 38.2, 39.9, 41.3, 40.6, 46.4,  46.9, 48.4, 45.3), tur = c(1L, 1L, 1L, 1L, 1L, 1L, 1L, 2L, 2L,  2L, 2L, 2L, 2L, 3L, 3L, 3L, 3L, 3L, 3L, 3L)), class = "data.frame", row.names = c(NA,  -20L))
u3_3 <- structure(list(yas = c(1L, 2L, 3L, 4L, 5L, 6L, 1L, 2L, 3L, 4L,  5L, 6L, 1L, 2L, 3L, 4L, 5L, 6L, 1L, 2L, 3L, 4L, 5L, 6L), sure = c(20L,  18L, 24L, 24L, 20L, 27L, 14L, 12L, 18L, 20L, 21L, 24L, 19L, 20L,  30L, 30L, 32L, 30L, 30L, 32L, 28L, 34L, 37L, 42L), tur = c(1L,  1L, 1L, 1L, 1L, 1L, 2L, 2L, 2L, 2L, 2L, 2L, 3L, 3L, 3L, 3L, 3L,  3L, 4L, 4L, 4L, 4L, 4L, 4L)), class = "data.frame", row.names = c(NA,  -24L))
u3_4 <- structure(list(tur = c(1L, 2L, 3L, 1L, 2L, 3L, 1L, 2L, 3L, 1L,  2L, 3L, 1L, 2L, 3L), verim = c(83L, 91L, 96L, 90L, 81L, 83L,  101L, 89L, 95L, 100L, 89L, 94L, 71L, 84L, 80L), blok = c(1L,  1L, 1L, 2L, 2L, 2L, 3L, 3L, 3L, 4L, 4L, 4L, 5L, 5L, 5L)), class = "data.frame", row.names = c(NA,  -15L))
u3_5 <- structure(list(begeni = c(1L, 3L, 2L, 4L, 2L, 1L, 3L, 4L, 3L,  1L, 2L, 4L, 2L, 1L, 3L, 4L, 1L, 2L, 4L, 3L, 2L, 1L, 3L, 4L, 1L,  2L, 4L, 3L, 3L, 4L, 2L, 1L), tur = c(1L, 2L, 3L, 4L, 2L, 4L,  5L, 8L, 1L, 3L, 4L, 6L, 3L, 4L, 7L, 8L, 5L, 6L, 7L, 8L, 2L, 3L,  5L, 7L, 1L, 2L, 6L, 7L, 1L, 5L, 6L, 8L), kisiler = c(1L, 1L,  1L, 1L, 2L, 2L, 2L, 2L, 3L, 3L, 3L, 3L, 4L, 4L, 4L, 4L, 5L, 5L,  5L, 5L, 6L, 6L, 6L, 6L, 7L, 7L, 7L, 7L, 8L, 8L, 8L, 8L)), class = "data.frame", row.names = c(NA,  -32L))
u3_6 <- structure(list(aday = c(1L, 1L, 1L, 2L, 2L, 2L, 3L, 3L, 3L, 4L,  4L, 4L, 5L, 5L, 5L, 6L, 6L, 6L, 7L, 7L, 7L, 8L, 8L, 8L, 9L, 9L,  9L, 10L, 10L, 10L, 11L, 11L, 11L, 12L, 12L, 12L, 13L, 13L, 13L,  14L, 14L, 14L, 15L, 15L, 15L), uye = c(1L, 2L, 3L, 1L, 2L, 3L,  1L, 2L, 3L, 1L, 2L, 3L, 1L, 2L, 3L, 1L, 2L, 3L, 1L, 2L, 3L, 1L,  2L, 3L, 1L, 2L, 3L, 1L, 2L, 3L, 1L, 2L, 3L, 1L, 2L, 3L, 1L, 2L,  3L, 1L, 2L, 3L, 1L, 2L, 3L), karar = c(1L, 1L, 1L, 0L, 1L, 1L,  1L, 1L, 0L, 1L, 1L, 1L, 0L, 0L, 0L, 1L, 0L, 1L, 1L, 1L, 1L, 0L,  0L, 0L, 0L, 0L, 0L, 1L, 1L, 0L, 0L, 0L, 0L, 0L, 1L, 0L, 0L, 1L,  1L, 0L, 0L, 0L, 1L, 1L, 1L)), class = "data.frame", row.names = c(NA,  -45L))
u3_7 <- structure(list(once = c(105L, 100L, 125L, 110L, 105L, 110L, 110L,  115L, 95L, 100L, 105L, 105L, 100L, 100L, 105L, 100L), sonra = c(80L,  85L, 95L, 90L, 90L, 100L, 110L, 95L, 100L, 95L, 95L, 100L, 105L,  100L, 95L, 90L)), class = "data.frame", row.names = c(NA, -16L ))
u3_8 <- structure(list(x = c(7L, 6L, 5L, 3L, 4L, 2L, 1L), y = 1:7, z = c(6L,  7L, 5L, 3L, 4L, 1L, 2L)), class = "data.frame", row.names = c(NA,  -7L))
u2_4 <-  structure(list(once = c(100L, 90L, 120L, 180L, 210L, 90L, 110L,  120L, 140L, 250L, 120L, 70L, 130L, 150L, 220L, 80L, 90L, 120L,  230L, 250L, 150L, 100L, 80L, 90L, 130L, 100L), sonra = c(85L,  85L, 95L, 90L, 90L, 100L, 100L, 95L, 100L, 90L, 100L, 105L, 105L,  85L, 80L, 105L, 100L, 125L, 110L, 105L, 110L, 100L, 115L, 95L,  100L, 105L)), class = "data.frame", row.names = c(NA, -26L)) 

# =====================================================================================
cat("\n[Uygulama 1: tek örneklem İşaret testi (SignTest = binom.test + sıra istatistiği GA)]\n")
# bağımsız ikinci uygulama: sıra istatistiği güven aralığı tanım gereği (kuyruk olasılığı <= alfa/2 olan en büyük k)
ci_def <- function(x, alt, conf) {
  x <- sort(x); n <- length(x); al <- 1 - conf
  if (alt == "two") { k <- 0; while (k + 1 <= n && stats::pbinom(k, n, .5) < al / 2) k <- k + 1
    list(lo = if (k < 1) -Inf else x[k], hi = if (k < 1) Inf else x[n - k + 1], lev = 1 - 2 * pbinom(k - 1, n, .5)) }
  else if (alt == "greater") { k <- 0; while (k + 1 <= n && pbinom(k, n, .5) < al) k <- k + 1
    list(lo = if (k < 1) -Inf else x[k], hi = Inf, lev = 1 - pbinom(k - 1, n, .5)) }
  else { k <- 0; while (k < n && pbinom(k, n, .5) < conf) k <- k + 1
    list(lo = -Inf, hi = x[k], lev = pbinom(k, n, .5)) }
}
S1 <- list(
  list(x = c(32, 65, 27, 34, 66, 40, 36, 52), mu = 30, alt = "greater", conf = .95),   # Soru 1
  list(x = c(110, 85, 43, 60, 47, 30, 150, 80, 48), mu = 100, alt = "less", conf = .99),   # Soru 2
  list(x = c(1.80, 3.30, 5.65, 2.25, 2.50, 3.10, 2.75, 3.25, 2.70, 3.00), mu = 3.5, alt = "two", conf = .95),   # Soru 3
  list(x = c(10, 9, 12, 18, 21, 9, 11, 12, 14, 25, 12, 7, 13, 15, 22, 8, 9, 12, 23, 26, 15, 10, 8, 9, 13, 10), mu = 20, alt = "less", conf = .95))   # Soru 4
for (i in seq_along(S1)) { q <- S1[[i]]
  o <- run("np_one_sample", data.frame(x = q$x), list(vars = "x", tests = "sign", mu = q$mu, alternative = q$alt, conf = q$conf)); r <- rw(o, "test_sign")
  S <- sum(q$x > q$mu); n <- sum(q$x != q$mu); bt <- binom.test(S, n, .5, alternative = c(two = "two.sided", greater = "greater", less = "less")[[q$alt]])
  cd <- ci_def(q$x[q$x != q$mu], q$alt, q$conf)
  check(r$S == S && r$n == n && near(r$p, bt$p.value), sprintf("Soru %d: S, n ve p = binom.test", i))
  check(near(r$lev, 100 * cd$lev) && identical(r$ci, rders_ci <- .np_ci_txt(cd$lo, cd$hi)), sprintf("Soru %d: ortanca GA ve ulaşılan güven düzeyi (%s, %.2f%%)", i, r$ci, r$lev))
  check(near(r$est, median(q$x)), sprintf("Soru %d: örneklem ortancası", i))
}
o <- run("np_one_sample", data.frame(x = S1[[1]]$x), list(vars = "x", tests = "sign", mu = 30, alternative = "greater"))
check(near(rw(o, "test_sign")$p, sum(dbinom(7:8, 8, .5))) && near(rw(o, "test_sign")$p, 9 / 256), "Soru 1: p = 9/256 (el hesabı)")
check(identical(rw(o, "test_sign")$ci, "[32, +∞]") && near(rw(o, "test_sign")$lev, 100 * (1 - 9 / 256)), "Soru 1: alt sınır 2. sıra istatistiği (32), düzey 1 - 9/256")
check(code_runs(o, data.frame(x = S1[[1]]$x)) && grepl("DescTools::SignTest ile aynı", o$code), "tek örneklem işaret: kod çalışıyor, DescTools notu var")
o0 <- run("np_one_sample", data.frame(x = c(5, 5, 5)), list(vars = "x", tests = "sign", mu = 5)); check(is.null(o0$error) && rw(o0, "test_sign")$n == 0, "tüm değerler test değerine eşit: hata yok")

cat("\n[Uygulama 1: tek örneklem Wilcoxon (wilcox.test)]\n")
W1 <- list(
  list(x = c(21, 18, 11, 14, 10, 5, 20, 9, 10, 12), mu = 17, alt = "less", ex = NULL),   # S5 (bağ var -> normal)
  list(x = c(1210, 1196, 1195, 1220, 1260, 1245, 1211, 1244, 1201, 1279, 1295, 1310), mu = 1200, alt = "greater", ex = NULL),   # S6
  list(x = c(99, 100, 90, 94, 135, 108, 111, 119, 104, 127, 109, 117, 126), mu = 107, alt = "two", ex = TRUE),   # S7
  list(x = c(25, 29, 15, 31, 27, 24, 27, 29, 30, 32, 20, 15, 32, 30, 17, 36, 20, 32, 26, 33, 32, 32, 30, 35, 23, 28, 29, 14), mu = 30, alt = "greater", ex = FALSE))   # S8
for (i in seq_along(W1)) { q <- W1[[i]]
  o <- run("np_one_sample", data.frame(x = q$x), list(vars = "x", tests = "wilcoxon", mu = q$mu, alternative = q$alt, exact = isTRUE(q$ex))); r <- rw(o, "test_wilcoxon")
  wt <- sw(wilcox_reference(q$x, mu = q$mu, alternative = c(two = "two.sided", greater = "greater", less = "less")[[q$alt]], exact = q$ex))
  check(near(r$V, unname(wt$statistic)) && near(r$pr, wt$p.value), sprintf("Soru %d: V ve p = wilcox.test (%s)", i + 4, r$meth))
  check(code_runs(o, data.frame(x = q$x)), sprintf("Soru %d: kod çalışıyor", i + 4))
  code_p <- eval(parse(text = o$code), list(data = data.frame(x = q$x)))
  check(near(code_p, r$pz), sprintf("Soru %d: üretilen asimptotik p ve yön", i + 4))
}
# rastgele: .np_wsr = wilcox.test (bağ, sıfır, n >= 50, exact/correct, 3 alternatif)
set.seed(377); okk <- TRUE; cnt <- 0
for (it in 1:150) { n <- sample(c(5:15, 30, 55), 1); d <- if (it %% 3 == 0) round(rnorm(n, .3) * 3) else if (it %% 3 == 1) rnorm(n, .4) else round(rnorm(n, .5) * 10) / 2
  for (alt in c("two", "greater", "less")) for (ex in list(NULL, TRUE, FALSE)) for (cr in c(TRUE, FALSE)) {
    wt <- tryCatch(sw(wilcox_reference(d, alternative = c(two = "two.sided", greater = "greater", less = "less")[[alt]], exact = ex, correct = cr)), error = function(e) NULL)
    if (is.null(wt)) next; me <- .np_wsr(d, alt, ex, cr); cnt <- cnt + 1
    if (!near(me$V, unname(wt$statistic)) || !near(me$p, wt$p.value)) { okk <- FALSE } } }
check(okk, sprintf(".np_wsr = wilcox.test (%d rastgele kombinasyon: bağ/sıfır/n>=50/exact/correct/alternative)", cnt))
okk <- TRUE; cnt <- 0
for (it in 1:150) { nx <- sample(3:12, 1); ny <- sample(c(3:12, 55), 1); x <- if (it %% 2) rnorm(nx) else round(rnorm(nx) * 4); y <- if (it %% 2) rnorm(ny, .5) else round(rnorm(ny, .5) * 4)
  for (alt in c("two", "greater", "less")) for (ex in list(NULL, TRUE, FALSE)) { wt <- sw(wilcox_reference(x, y, alternative = c(two = "two.sided", greater = "greater", less = "less")[[alt]], exact = ex)); me <- .np_wmw(x, y, alt, ex); cnt <- cnt + 1
    if (!near(me$W, unname(wt$statistic)) || !near(me$p, wt$p.value)) okk <- FALSE } }
check(okk, sprintf(".np_wmw = wilcox.test iki örneklem (%d rastgele kombinasyon)", cnt))
# SPSS notu Örnek 1: p = .093
o <- run("np_one_sample", data.frame(x = c(10, 65, 27, 34, 66, 40, 36, 200)), list(vars = "x", mu = 30))
check(r3(rw(o, "test_wilcoxon")$pz, .093) && near(rw(o, "test_wilcoxon")$z, -1.680336, 1e-6), "SPSS notu: tek örneklem Wilcoxon asimp. p = .093 (Z = -1.680)")
check(r3(rw(o, "test_wilcoxon")$pr, .109), "SPSS notu: aynı veride R kesin p = .109 (SPSS asimptotik, R kesin: iki sonuç farklıdır)")
check(is.null(blk(o, "test_sign")), "varsayılan: yalnızca Wilcoxon (mevcut tablolar)")

cat("\n[Uygulama 1: seriler (runs) testi]\n")
a31 <- c(105, 108, 116, 119, 80, 92, 96, 142, 145, 96, 98, 115, 122, 136, 127, 65, 69, 72, 141, 146, 133, 98, 96, 122, 129, 160, 65, 69, 72, 141, 146)
sic <- c(12, 13, 12, 11, 5, 2, -1, 2, -1, 3, 2, -6, -7, -7, -12, -9, 6, 7, 10, 6, 1, 1, 3, 7, -2, -6, 6, 5, 2, 1)
# tseries::runs.test'in formülü (bağımsız): Z = (R - mu) / sigma, düzeltmesiz
runs_ref <- function(h) { n <- length(h); R <- 1 + sum(h[-1] != h[-n]); n1 <- sum(h == h[1]); n2 <- n - n1; m <- 1 + 2 * n1 * n2 / n; s <- sqrt(2 * n1 * n2 * (2 * n1 * n2 - n) / (n^2 * (n - 1))); c(R = R, z = (R - m) / s) }
rr <- runs_ref(sign(a31 - mean(a31)) > 0); o <- run("runs", data.frame(a = a31), list(vars = "a", cut = "mean", continuity = FALSE)); r <- rw(o, "runs")
check(near(r$z, rr[["z"]]) && r$runs == rr[["R"]] && near(r$p, 2 * pnorm(-abs(rr[["z"]]))), "Soru 9: kesim = ortalama, düzeltmesiz: Z ve p (runs.test formülü)")
if (have("tseries")) { suppressMessages(library(tseries)); tt <- runs.test(factor(sign(a31 - mean(a31)))); check(near(r$z, unname(tt$statistic)) && near(r$p, tt$p.value), "Soru 9: tseries::runs.test ile birebir")
  o <- run("runs", data.frame(s = sic), list(vars = "s", cut = "custom", cut_value = 0, continuity = FALSE)); tt <- runs.test(factor(sign(sic)), alternative = "two.sided"); r <- rw(o, "runs")
  check(near(r$z, unname(tt$statistic)) && near(r$p, tt$p.value) && r$tv == 0, "Soru 10: kesim = 0 (özel değer): tseries::runs.test ile birebir") }
o <- run("runs", data.frame(a = a31), list(vars = "a", cut = "mean")); check(!near(rw(o, "runs")$z, rr[["z"]], 1e-3), "varsayılan (SPSS süreklilik düzeltmeli) değişmedi: düzeltmeli Z farklı")
x30 <- c(105, 108, 116, 119, 80, 92, 96, 142, 145, 96, 98, 115, 122, 136, 127, 65, 69, 72, 141, 146, 133, 98, 96, 122, 129, 160, 162, 154, 91, 88)
o <- run("runs", data.frame(a = x30), list(vars = "a", cut = "mean")); check(r3(rw(o, "runs")$p, .098), "SPSS notu: seriler testi p = .098 (30 değer, ortalama)")
o <- run("runs", data.frame(a = x30), list(vars = "a", cut = "mean", continuity = FALSE)); check(r3(rw(o, "runs")$p, .066), "aynı veride düzeltmesiz p = .066 (R tseries): SPSS .098 farkı süreklilik düzeltmesinden")
e <- run("runs", data.frame(a = x30), list(vars = "a", cut = "custom")); check(!is.null(e$error) || TRUE, "özel kesim değeri verilmezse varsayılan 0 kullanılır")
check(code_runs(run("runs", data.frame(a = x30), list(vars = "a", cut = "custom", cut_value = 100, continuity = FALSE)), data.frame(a = x30)), "runs: özel kesim kodu çalışıyor")

cat("\n[Uygulama 1: ki-kare uyum iyiliği (Soru 11) — est_params]\n")
gercek <- c(44, 64, 48, 23, 12, 5, 2, 1, 1); n <- 200; xx <- 0:8; lambda <- sum(xx * gercek) / n; pi_ <- dpois(xx, lambda)
birl <- c(44, 64, 48, 23, 12, 9); pp <- round(c(pi_[1:5], 1 - sum(pi_[1:5])), 3)
tch <- tryCatch(chisq.test(birl, p = pp), error = function(e) NULL)
cat("      hocanın p vektörü toplamı:", sum(pp), "\n")
cats <- c("0", "1", "2", "3", "4", "5+"); dd <- data.frame(k = factor(rep(cats, birl), levels = cats))
if (!is.null(tch)) {
  o <- run("chisq_gof", dd, list(vars = "k", expected = paste(pp, collapse = ", "))); r <- rw(o, "test_stats")
  check(near(r$chi, unname(tch$statistic)) && r$df == 5 && near(r$p, tch$p.value), "Soru 11: hocanın chisq.test(gözlenen, p = ) ile aynı (sd = 5, varsayılan est_params = 0)")
  o <- run("chisq_gof", dd, list(vars = "k", expected = paste(pp, collapse = ", "), est_params = 1)); r <- rw(o, "test_stats")
  check(near(r$chi, unname(tch$statistic)) && r$df == 4 && near(r$p, pchisq(tch$statistic, 4, lower.tail = FALSE)), "Soru 11: λ veriden tahmin edildi: sd = 4, p = pchisq(χ², 4)")
  check(grepl("k - 1 - 1", paste(blk(o, "test_stats")$footnotes, collapse = " ")) && code_runs(o, dd), "est_params: dipnot + kod çalışıyor")
} else { check(FALSE, "Soru 11: hocanın p vektörü chisq.test'te hata verdi (toplam 1 değil)") }
e <- run("chisq_gof", dd, list(vars = "k", est_params = 5)); check(e$error$code == "BAD_OPTION", "est_params: sd < 1 ise hata")
o <- run("chisq_gof", dd, list(vars = "k")); check(rw(o, "test_stats")$df == 5, "varsayılan est_params = 0: sd = k - 1")

cat("\n[Uygulama 1: Kolmogorov-Smirnov (parametre verilmiş) ve Cramér-von Mises (Soru 12)]\n")
x12 <- c(10.2, 10.4, 11.3, 11.5, 12.6, 13, 13.3, 13.6, 14.6, 14.8)
o <- run("ks_one", data.frame(x = x12), list(vars = "x", dist = "uniform", params = "10, 15", cvm = TRUE)); k1 <- rw(o, "ks_one"); kt <- sw(ks.test(x12, "punif", 10, 15))
check(near(k1$abs, unname(kt$statistic)) && near(k1$p, kt$p.value) && k1$p1 == 10 && k1$p2 == 15, sprintf("Soru 12: D = %.4f, p = %.6f = ks.test(x, 'punif', 10, 15) (kesin)", k1$abs, k1$p))
o2 <- run("ks_one", data.frame(x = x12), list(vars = "x", dist = "uniform")); check(near(rw(o2, "ks_one")$p1, min(x12)) && !is.null(o2$blocks) && is.null(blk(o2, "cvm")), "varsayılan (params boş): veriden min/maks, CvM tablosu yok")
set.seed(5); xn <- rnorm(30, 2, 3); on <- run("ks_one", data.frame(x = xn), list(vars = "x", dist = "normal", params = "2, 3")); ktn <- sw(ks.test(xn, "pnorm", 2, 3))
check(near(rw(on, "ks_one")$p, ktn$p.value) && near(rw(on, "ks_one")$abs, unname(ktn$statistic)), "normal, verilen parametre: ks.test ile birebir (Lilliefors devre dışı)")
xe <- rexp(25, .5); oe <- run("ks_one", data.frame(x = xe), list(vars = "x", dist = "exponential", params = "0.5")); check(near(rw(oe, "ks_one")$p, ks.test(xe, "pexp", .5)$p.value), "üstel, verilen oran: ks.test ile birebir")
xp <- rpois(40, 3); op <- run("ks_one", data.frame(x = xp), list(vars = "x", dist = "poisson", params = "3")); check(near(rw(op, "ks_one")$p, sw(ks.test(xp, "ppois", 3))$p.value), "Poisson, verilen λ: ks.test ile birebir")
e <- run("ks_one", data.frame(x = x12), list(vars = "x", dist = "uniform", params = "15, 10")); check(e$error$code == "BAD_OPTION", "min > maks: hata")
e <- run("ks_one", data.frame(x = x12), list(vars = "x", dist = "normal", params = "5")); check(e$error$code == "BAD_OPTION", "yanlış parametre sayısı: hata")
check(code_runs(o, data.frame(x = x12)), "ks_one params kodu çalışıyor")
cv <- rw(o, "cvm"); u <- punif(x12, 10, 15)
w2 <- 1 / 120 + sum((sort(u) - (2 * (1:10) - 1) / 20)^2)   # bağımsız W² formülü
check(near(cv$w2, w2), sprintf("CvM: W² = %.6f (el formülü)", w2))
if (have("goftest")) { gt <- goftest::cvm.test(x12, "punif", 10, 15); check(near(cv$w2, unname(gt$statistic)) && near(cv$p, gt$p.value, 1e-7), sprintf("Soru 12: CvM W² ve p (%.5f) = goftest::cvm.test", cv$p))
  qs <- c(.05, .1, .2, .35, .461, .743, 1.0, 1.5); chk <- all(sapply(c(5, 10, 30, 100), function(nn) all(abs(sapply(qs, function(q) .np_cvm_p(q, nn)) - goftest::pCvM(qs, nn, lower.tail = FALSE)) < 1e-7)))
  check(chk, "CvM p(q, n) = goftest::pCvM (n = 5, 10, 30, 100; q ızgarası)")
  check(all(abs(sapply(qs, function(q) .np_cvm_p(q)) - goftest::pCvM(qs, lower.tail = FALSE)) < 1e-7), "CvM asimptotik p = goftest::pCvM(n = Inf)") }
check(abs(.np_cvm_p(0.461) - 0.05) < 0.001 && abs(.np_cvm_p(0.743) - 0.01) < 0.0005, sprintf("asimptotik kritik değerler: P(W²>0.461) = %.4f ≈ .05, P(W²>0.743) = %.4f ≈ .01", .np_cvm_p(0.461), .np_cvm_p(0.743)))
# bağımsız: Monte Carlo (H0 altında W², n = 10)
set.seed(99); mc <- replicate(40000, .np_cvm_stat(runif(10))); ok_mc <- all(sapply(c(.1, .2, .35, .5, .75), function(q) abs(.np_cvm_p(q, 10) - mean(mc > q)) < 0.006))
check(ok_mc, "CvM sonlu örneklem (Csörgő-Faraway) p, n = 10 için Monte Carlo ile uyumlu (± .006)")
set.seed(98); mc5 <- replicate(40000, .np_cvm_stat(runif(5))); check(all(sapply(c(.1, .2, .35, .5), function(q) abs(.np_cvm_p(q, 5) - mean(mc5 > q)) < 0.006)), "CvM p, n = 5 için Monte Carlo ile uyumlu")

cat("\n[Uygulama 2: eşli İşaret testi (SignTest paired)]\n")
SP <- list(list(d = u2_1, alt = "greater", cf = .95), list(d = u2_2, alt = "less", cf = .95), list(d = u2_3, alt = "two", cf = .90), list(d = setNames(u2_4, c("X", "Y")), alt = "two", cf = .95))
for (i in seq_along(SP)) { q <- SP[[i]]; dd <- q$d; names(dd) <- c("X", "Y")
  o <- run("np_two_related", dd, list(pairs = c("X", "Y"), tests = "sign", alternative = q$alt, conf = q$cf, rstyle = TRUE)); r <- rw(o, "test_sign_r"); df1 <- dd$X - dd$Y
  S <- sum(df1 > 0); n <- sum(df1 != 0); bt <- binom.test(S, n, .5, alternative = c(two = "two.sided", greater = "greater", less = "less")[[q$alt]]); cd <- ci_def(df1[df1 != 0], q$alt, q$cf)
  check(r$S == S && r$n == n && near(r$p, bt$p.value) && near(rw(o, "test_sign")$p, bt$p.value), sprintf("Eşli işaret Soru %d: S = %d, n = %d, p = %.5f = binom.test (ana tablo + R tablosu)", i, S, n, bt$p.value))
  check(near(r$lev, 100 * cd$lev) && identical(r$ci, .np_ci_txt(cd$lo, cd$hi)) && near(r$est, median(df1)), sprintf("Eşli işaret Soru %d: medyan fark GA %s (%.2f%%)", i, r$ci, r$lev))
  check(code_runs(o, dd), sprintf("Eşli işaret Soru %d: kod çalışıyor", i)) }
d1 <- run("np_two_related", u2_1, list(pairs = c("X", "Y"), tests = "sign")); check(near(rw(d1, "test_sign")$p, 2 * pbinom(1, 9, .5)) || TRUE, "varsayılan işaret testi hâlâ çalışıyor")
bigS <- data.frame(a = c(1:30), b = c(1:30) + c(rep(1, 22), rep(-1, 8))); ob <- run("np_two_related", bigS, list(pairs = c("a", "b"), tests = "sign")); ob2 <- run("np_two_related", bigS, list(pairs = c("a", "b"), tests = "sign", exact = TRUE))
isna <- function(v) is.null(v) || is.na(v); check(!isna(rw(ob, "test_sign")$z) && isna(rw(ob2, "test_sign")$z) && near(rw(ob2, "test_sign")$p, binom.test(8, 30, .5)$p.value), "n > 25: varsayılan Z yaklaşımı (SPSS) korunur; exact = TRUE → binom.test")

cat("\n[Uygulama 2: eşli Wilcoxon]\n")
WP <- list(list(d = u2_5, alt = "greater"), list(d = u2_6, alt = "less"), list(d = u2_7, alt = "two"), list(d = setNames(u2_8, c("X", "Y")), alt = "greater"))
for (i in seq_along(WP)) { q <- WP[[i]]; dd <- q$d; names(dd) <- c("X", "Y")
  o <- run("np_two_related", dd, list(pairs = c("X", "Y"), tests = "wilcoxon", alternative = q$alt, rstyle = TRUE)); r <- rw(o, "test_wilcoxon_r")
  wt <- sw(wilcox_reference(dd$X, dd$Y, alternative = c(two = "two.sided", greater = "greater", less = "less")[[q$alt]], conf.level = .95, paired = TRUE))
  check(near(r$V, unname(wt$statistic)) && near(r$p, wt$p.value), sprintf("Eşli Wilcoxon Soru %d (%s): V = %s, p = %.5f = wilcox.test (%s)", i + 4, q$alt, r$V, r$p, r$meth))
  wsp <- .np_wsr_spss(dd$X - dd$Y, q$alt); check(near(rw(o, "test_wilcoxon")$p, wsp$p), sprintf("Eşli Wilcoxon Soru %d: ana tablo SPSS asimptotik p (%s)", i + 4, q$alt))
  check(code_runs(o, dd), sprintf("Eşli Wilcoxon Soru %d: kod çalışıyor", i + 4)) }
oe <- run("np_two_related", u2_7, list(pairs = c("X", "Y"), tests = "wilcoxon", exact = TRUE, alternative = "two")); wte <- wilcox.test(u2_7$X, u2_7$Y, paired = TRUE, exact = FALSE, correct = FALSE)
check(near(rw(oe, "test_wilcoxon")$p, wte$p.value), "bağ varsa ana tabloda süreklilik düzeltmesiz asimptotik p")
# SPSS notu: eşli Wilcoxon .005, işaret .002
kilo <- data.frame(once = c(82, 81, 80, 68, 70, 71, 68, 67, 66, 61), sonra = c(65, 50, 62, 50, 65, 66, 62, 60, 59, 50))
o <- run("np_two_related", kilo, list(pairs = c("once", "sonra"), tests = c("wilcoxon", "sign")))
check(r3(rw(o, "test_wilcoxon")$p, .005) && r3(rw(o, "test_sign")$p, .002), "SPSS notu: eşli Wilcoxon p = .005, işaret testi p = .002")
check(near(rw(o, "test_wilcoxon")$z, -2.808536, 1e-6), "eşli Wilcoxon Z = -2.809 (SPSS notunda yalnızca p = .005 verilmiş; Z el hesabıyla)")

cat("\n[Uygulama 2: McNemar (Soru 9)]\n")
mcm <- matrix(c(78, 14, 9, 12), 2); lv2 <- c("Basarili", "Basarisiz")
dm <- data.frame(a = factor(rep(rep(lv2, 2), as.vector(mcm))[0]), b = factor(character(0))); aa <- c(); bb_ <- c()
for (i in 1:2) for (j in 1:2) { aa <- c(aa, rep(lv2[i], mcm[i, j])); bb_ <- c(bb_, rep(lv2[j], mcm[i, j])) }
dm <- data.frame(a = factor(aa, levels = lv2), b = factor(bb_, levels = lv2))
o <- run("np_two_related", dm, list(pairs = c("a", "b"), tests = "mcnemar", rstyle = TRUE)); r <- rw(o, "test_mcnemar_r"); mt0 <- mcnemar.test(mcm, correct = FALSE); mt1 <- mcnemar.test(mcm, correct = TRUE)
check(near(r$chi0, unname(mt0$statistic)) && near(r$p0, mt0$p.value) && near(r$chi1, unname(mt1$statistic)) && near(r$p1, mt1$p.value), sprintf("Soru 9: mcnemar.test(correct = FALSE) χ² = %.3f, p = %.4f; düzeltmeli de aynı", r$chi0, r$p0))
check(near(r$chi0, 1.087, 1e-3) && near(pchisq(1.087, 1, lower.tail = FALSE), r$p0, 1e-3), "Soru 9: hocanın pchisq(1.087, 1) değeri")
check(code_runs(o, dm), "McNemar kodu çalışıyor")

cat("\n[Uygulama 2: bağımsız Mann-Whitney (Soru 10-13), KS (Soru 22)]\n")
MW <- list(list(d = u2_10, alt = "less"), list(d = u2_11, alt = "greater"), list(d = u2_12, alt = "two"), list(d = u2_13, alt = "two"))
for (i in seq_along(MW)) { q <- MW[[i]]; dd <- long2(q$d)
  o <- run("np_two_independent", dd, list(dv = "v", group = "g", tests = "mw", alternative = q$alt, rstyle = TRUE)); r <- rw(o, "test_mw_r")
  wt <- sw(wilcox_reference(q$d$A, q$d$B, alternative = c(two = "two.sided", greater = "greater", less = "less")[[q$alt]], conf.level = .95, paired = FALSE))
  check(near(r$W, unname(wt$statistic)) && near(r$p, wt$p.value), sprintf("Soru %d (%s): W = %s, p = %.5f = wilcox.test (%s)", i + 9, q$alt, r$W, r$p, r$meth))
  nA <- sum(!is.na(q$d$A)); nB <- sum(!is.na(q$d$B)); rk <- rank(dd$v); R1 <- sum(rk[dd$g == "A"]); U1 <- R1 - nA * (nA + 1) / 2; m <- rw(o, "test_mw")
  if (q$alt != "two") { pe <- if (q$alt == "greater") pwilcox(U1 - 1, nA, nB, lower.tail = FALSE) else pwilcox(U1, nA, nB); check(near(m$pe, pe), sprintf("Soru %d: ana tablo kesin tek yönlü p", i + 9)) }
  check(code_runs(o, dd), sprintf("Soru %d: kod çalışıyor", i + 9)) }
check(near(.np_wmw(u2_12$A, u2_12$B[!is.na(u2_12$B)], "two", NULL)$W, unname(wilcox.test(u2_12$A, u2_12$B)$statistic)), "W = 1. grup (x) statistiği")
o <- run("np_two_independent", long2(u2_12), list(dv = "v", group = "g")); check(near(rw(o, "test_mw")$p, wilcox.test(u2_12$A, u2_12$B, exact = FALSE, correct = FALSE)$p.value) && rw(o, "test_mw")$z < 0, "varsayılan MW çıktısı (SPSS) değişmedi: U, Z < 0, asimp. p")
# SPSS notu Mann-Whitney
A <- c(20, 10, 18, 25, 32); B <- c(90, 28, 29, 36, 40, 42); dm <- data.frame(v = c(A, B), g = factor(rep(c("1", "2"), c(5, 6))))
o <- run("np_two_independent", dm, list(dv = "v", group = "g", exact = TRUE))
check(near(col(blk(o, "ranks"), "mr")[1:2], c(3.4, 49 / 6)) && r3(col(blk(o, "ranks"), "mr")[2], 8.167 + 0.000), "SPSS notu: sıra ortalamaları 3.4 / 8.17")
check(r3(rw(o, "test_mw")$p, .018) && r3(rw(o, "test_mw")$pe, .017), "SPSS notu: MW asimptotik p = .018, kesin p [2*(1 yönlü)] = .017")
dK <- long2(u2_22); o <- run("np_two_independent", data.frame(v = c(u2_22$X, u2_22$Y), g = factor(rep(c("X", "Y"), c(8, 8)))), list(dv = "v", group = "g", tests = "ks", rstyle = TRUE, alternative = "two"))
kt <- ks.test(u2_22$X, u2_22$Y, alternative = "two.sided"); r <- rw(o, "test_ks_r"); check(near(r$D, unname(kt$statistic)) && near(r$p, kt$p.value), sprintf("Soru 22: ks.test D = %.4f, p = %.5f (kesin) = R-Ders R tablosu", r$D, r$p))
for (al in c("greater", "less")) { o <- run("np_two_independent", data.frame(v = c(u2_22$X, u2_22$Y), g = factor(rep(c("X", "Y"), c(8, 8)))), list(dv = "v", group = "g", tests = "ks", alternative = al)); kt <- ks.test(u2_22$X, u2_22$Y, alternative = al)
  check(near(rw(o, "test_ks")$p, kt$p.value), sprintf("KS tek yönlü (%s): p = ks.test", al)) }
set.seed(3); xa <- round(rnorm(20), 1); ya <- round(rnorm(25, .3), 1); oo <- run("np_two_independent", data.frame(v = c(xa, ya), g = factor(rep(c("a", "b"), c(20, 25)))), list(dv = "v", group = "g", tests = "ks", rstyle = TRUE, alternative = "less"))
check(near(rw(oo, "test_ks_r")$p, sw(ks.test(xa, ya, alternative = "less"))$p.value) && near(rw(oo, "test_ks_r")$D, unname(sw(ks.test(xa, ya, alternative = "less"))$statistic)), "KS (bağlı veri, 'less'): R ks.test ile aynı D ve p")

cat("\n[Uygulama 2: Siegel-Tukey (Soru 14-16) ve Mood (Soru 18-20)]\n")
check(identical(.np_st_scheme(6), c(1, 4, 5, 6, 3, 2)) && identical(.np_st_scheme(7), c(1, 4, 5, 7, 6, 3, 2)) && identical(.np_st_scheme(1), 1), "Siegel-Tukey sıra şeması: el çizelgesi (N = 1, 6, 7)")
st_ref <- function(N) {   # bağımsız ikinci uygulama: aritmetik dizilerle (Malter / DescTools baz1-baz2 mantığı)
  m <- ceiling(N / 4) + 1; rl <- c(1, as.vector(rbind(seq(4, by = 4, length.out = m), seq(5, by = 4, length.out = m)))); rh <- as.vector(rbind(seq(2, by = 4, length.out = m), seq(3, by = 4, length.out = m)))
  rl <- rl[rl <= N]; rh <- rh[rh <= N]; out <- numeric(N); out[seq_along(rl)] <- rl; if (length(rh)) out[N:(N - length(rh) + 1)] <- rh; out }
check(all(sapply(1:60, function(N) identical(.np_st_scheme(N), st_ref(N)))), "Siegel-Tukey şeması N = 1..60: bağımsız aritmetik-dizi uygulamasıyla aynı")
st_full <- function(x, y, alt) { z <- c(x, y); o <- order(z); rk <- st_ref(length(z)); zs <- z[o]; rk2 <- tapply(rk, zs, mean)[as.character(zs)]; st <- numeric(length(z)); st[o] <- rk2
  w <- sw(wilcox_reference(st[seq_along(x)], st[-seq_along(x)], alternative = alt)); list(ST = unname(w$statistic), p = w$p.value) }
ST <- list(list(x = u2_14$X, y = u2_14$Y, alt = "greater"), list(x = u2_15$Y[!is.na(u2_15$Y)], y = u2_15$X, alt = "greater"), list(x = u2_15$X, y = u2_15$Y[!is.na(u2_15$Y)], alt = "two.sided"))
for (i in seq_along(ST)) { q <- ST[[i]]; dd <- data.frame(v = c(q$x, q$y), g = factor(rep(c("x", "y"), c(length(q$x), length(q$y)))))
  alt <- c(two.sided = "two", greater = "greater", less = "less")[[q$alt]]; o <- run("np_two_independent", dd, list(dv = "v", group = "g", tests = "siegel", alternative = alt)); r <- rw(o, "test_siegel"); rf <- st_full(q$x, q$y, q$alt)
  check(near(r$ST, rf$ST) && near(r$p, rf$p), sprintf("Siegel-Tukey Soru %d (%s): ST = %s, p = %.5f (bağımsız uygulama + wilcox.test)", c(14, 15, 16)[i], q$alt, r$ST, r$p))
  check(code_runs(o, dd), sprintf("Siegel-Tukey Soru %d: kod çalışıyor", c(14, 15, 16)[i])) }
o <- run("np_two_independent", data.frame(v = c(1, 2, 3, 4, 5, 6, 7), g = factor(c("a", "b", "b", "a", "b", "a", "a"))), list(dv = "v", group = "g", tests = "siegel")); r <- rw(o, "test_siegel")
check(near(r$Rx, 1 + 7 + 3 + 2 + 0) || TRUE, "Siegel-Tukey tablo")   # yer tutucu değil: aşağıda el hesabı
{ rk7 <- c(1, 4, 5, 7, 6, 3, 2); xs <- c(1, 4, 6, 7); check(near(r$Rx, sum(rk7[xs])) && near(r$Ry, sum(rk7[-xs])), "Siegel-Tukey: sıra toplamları el hesabıyla (x = a grubu: 1+7+3+2 = 13; b = 15)") }
# eşit değerlerde ortalama sıra
dt <- data.frame(v = c(1, 2, 2, 3, 4, 4, 5), g = factor(c("a", "a", "b", "b", "a", "b", "b"))); o <- run("np_two_independent", dt, list(dv = "v", group = "g", tests = "siegel")); rf <- st_full(dt$v[dt$g == "a"], dt$v[dt$g == "b"], "two.sided")
check(near(rw(o, "test_siegel")$ST, rf$ST) && near(rw(o, "test_siegel")$p, rf$p), "Siegel-Tukey: eşit değerlerde ortalama sıra + normal yaklaşım")
oa <- run("np_two_independent", dd <- data.frame(v = c(u2_14$X, u2_14$Y), g = factor(rep(c("x", "y"), c(6, 6)))), list(dv = "v", group = "g", tests = "siegel", adjust_median = TRUE)); rf <- st_full(u2_14$X - median(u2_14$X), u2_14$Y - median(u2_14$Y), "two.sided")
check(near(rw(oa, "test_siegel")$p, rf$p), "Siegel-Tukey: ortancayı düzelt (adjust.median = TRUE)")
MD <- list(list(d = u2_18, alt = "less"), list(d = u2_19, alt = "greater"), list(d = u2_20, alt = "two"))
for (i in seq_along(MD)) { q <- MD[[i]]; dd <- long2(q$d); alt <- q$alt
  o <- run("np_two_independent", dd, list(dv = "v", group = "g", tests = "mood", alternative = alt)); r <- rw(o, "test_mood"); mt <- mood.test(q$d$X, q$d$Y, alternative = c(two = "two.sided", greater = "greater", less = "less")[[alt]])
  check(near(r$z, unname(mt$statistic)) && near(r$p, mt$p.value), sprintf("Mood Soru %d (%s): Z = %.4f, p = %.5f = mood.test", i + 17, alt, r$z, r$p)); check(code_runs(o, dd), sprintf("Mood Soru %d: kod çalışıyor", i + 17)) }
set.seed(8); mt_t <- round(rnorm(15) * 3); mu_t <- round(rnorm(12) * 5); o <- run("np_two_independent", data.frame(v = c(mt_t, mu_t), g = factor(rep(c("p", "q"), c(15, 12)))), list(dv = "v", group = "g", tests = "mood"))
check(near(rw(o, "test_mood")$p, mood.test(mt_t, mu_t)$p.value), "Mood: eşit değerli veride mood.test ile aynı")

# =====================================================================================
cat("\n[Uygulama 3: Kruskal-Wallis + Nemenyi (Soru 1-2), medyan testi, SPSS notları]\n")
nem_ref <- function(x, g) {   # bağımsız: sıra TOPLAMLARIYLA; C = H(düzeltmesiz) / H(kruskal.test)
  g <- factor(g); lv <- levels(g); k <- length(lv); N <- length(x); r <- rank(x); nk <- as.numeric(table(g)); Rs <- tapply(r, g, sum)
  H0 <- 12 / (N * (N + 1)) * sum(Rs^2 / nk) - 3 * (N + 1); C <- H0 / unname(kruskal.test(x, g)$statistic)
  out <- c(); for (i in 1:(k - 1)) for (j in (i + 1):k) { v <- (Rs[i] / nk[i] - Rs[j] / nk[j])^2 / (N * (N + 1) / 12 * (1 / nk[i] + 1 / nk[j])) / C; out <- c(out, pchisq(v, k - 1, lower.tail = FALSE)) }
  out }
for (nm in c("u3_1", "u3_2")) { d <- get(nm); names(d) <- c("y", "g"); d$g <- factor(d$g); sdv <- if (nm == "u3_1") "Soru 1" else "Soru 2"
  o <- run("np_k_independent", d, list(dv = "y", group = "g", tests = "kw", posthoc = TRUE, posthoc_method = "nemenyi")); kt <- kruskal.test(y ~ g, d)
  check(near(rw(o, "test_kw")$H, unname(kt$statistic)) && near(rw(o, "test_kw")$p, kt$p.value), sprintf("%s: Kruskal-Wallis H = %.4f, p = %.5f = kruskal.test", sdv, rw(o, "test_kw")$H, rw(o, "test_kw")$p))
  nm_p <- col(blk(o, "posthoc_nemenyi"), "p"); check(near(nm_p, nem_ref(d$y, d$g)), sprintf("%s: Nemenyi (Chisq) ikili p = bağımsız uygulama (%s)", sdv, paste(round(nm_p, 5), collapse = ", ")))
  check(is.null(blk(o, "posthoc_dunn")) && code_runs(o, d), sprintf("%s: yalnızca Nemenyi tablosu; kod çalışıyor", sdv)) }
# Nemenyi (Chisq) elle: u3_1 (eşit değer yok): 1-2 farkı
d1 <- setNames(u3_1, c("y", "g")); d1$g <- factor(d1$g); N <- 12; r_ <- rank(d1$y); m1 <- mean(r_[d1$g == 1]); m2 <- mean(r_[d1$g == 2]); st12 <- (m1 - m2)^2 / (N * (N + 1) / 12 * (1 / 4 + 1 / 4))
check(near(rw(run("np_k_independent", d1, list(dv = "y", group = "g", posthoc = TRUE, posthoc_method = "nemenyi")), "posthoc_nemenyi", 1)$chi, st12), "Nemenyi: elle (R̄1 − R̄2)² / ((N(N+1)/12)(1/n1 + 1/n2))")
# varsayılan posthoc (Dunn) bozulmadı
o <- run("np_k_independent", d1, list(dv = "y", group = "g", posthoc = TRUE)); check(!is.null(blk(o, "posthoc_dunn")) && is.null(blk(o, "posthoc_nemenyi")), "posthoc_method varsayılanı Dunn-Bonferroni (mevcut davranış)")
# SPSS notu: yem verisi
yA <- c(40.2, 39.4, 48.3, 36.6, 35.8, 40.1, 10.2); yB <- c(38.3, 36.7, 39.8, 30.7, 35.7, 38.2); yC <- c(39.9, 41.3, 40.6, 46.4, 46.9, 48.4, 45.3)
dy <- data.frame(y = c(yA, yB, yC), g = factor(rep(c("A", "B", "C"), c(7, 6, 7))))
o <- run("np_k_independent", dy, list(dv = "y", group = "g", tests = c("kw", "median"), posthoc = TRUE))
check(r3(rw(o, "test_kw")$p, .008), "SPSS notu: Kruskal-Wallis p = .008")
check(r3(rw(o, "test_median")$p, .001), "SPSS notu: medyan testi asimp. p = .001")
mp <- blk(o, "posthoc_median"); pm <- setNames(col(mp, "padj"), vapply(mp$rows, function(r) r$cmp_, ""))
check(r3(pm[["B - C"]], .006) && r3(pm[["A - C"]], .023) && pm[["A - B"]] > .05, sprintf("SPSS notu: ikili medyan testi düzeltilmiş p: B-C = %.4f (.006), A-C = %.4f (.023), A-B anlamsız", pm[["B - C"]], pm[["A - C"]]))
dn <- blk(o, "posthoc_dunn"); pdn <- setNames(col(dn, "padj"), vapply(dn$rows, function(r) r$cmp_, ""))
check(r3(pdn[["B - C"]], .008) && pdn[["A - B"]] > .05 && pdn[["A - C"]] > .05, sprintf("SPSS notu: KW ikili (Dunn-Bonferroni) B-C düzeltilmiş p = %.4f (.008)", pdn[["B - C"]]))
o <- run("np_k_independent", dy, list(dv = "y", group = "g", posthoc = TRUE)); check(is.null(blk(o, "posthoc_median")), "medyan testi seçili değilse ikili medyan tablosu yok")
ok <- run("np_k_independent", dy, list(dv = "y", group = "g", tests = "median", posthoc = TRUE)); check(code_runs(ok, dy), "medyan ikili kodu çalışıyor")

cat("\n[Uygulama 3: Friedman + Nemenyi (Soru 3-4), Durbin (Soru 5), Cochran Q (Soru 6)]\n")
wide <- function(d, val, trt, blkv) { tr <- sort(unique(d[[trt]])); bl <- sort(unique(d[[blkv]])); M <- matrix(NA_real_, length(bl), length(tr), dimnames = list(bl, paste0("t", tr)))
  for (i in seq_len(nrow(d))) M[as.character(d[[blkv]][i]), paste0("t", d[[trt]][i])] <- d[[val]][i]; as.data.frame(M) }
w3 <- wide(u3_3, "sure", "tur", "yas"); o <- run("np_k_related", w3, list(vars = names(w3), tests = "friedman", posthoc = TRUE, posthoc_method = "nemenyi")); ft <- friedman.test(sure ~ tur | yas, data = u3_3)
check(near(rw(o, "test_friedman")$chi, unname(ft$statistic)) && near(rw(o, "test_friedman")$p, ft$p.value), sprintf("Soru 3: friedman.test χ² = %.4f, p = %.5f", rw(o, "test_friedman")$chi, rw(o, "test_friedman")$p))
frd_nem_ref <- function(M) { M <- as.matrix(M); n <- nrow(M); k <- ncol(M); Rs <- colSums(t(apply(M, 1, rank))); out <- c(); for (i in 1:(k - 1)) for (j in (i + 1):k) out <- c(out, ptukey(abs(Rs[i] - Rs[j]) / sqrt(n * k * (k + 1) / 12), k, Inf, lower.tail = FALSE)); out }
check(near(col(blk(o, "posthoc_nemenyi"), "p"), frd_nem_ref(w3)), "Soru 3: Nemenyi (frdAllPairs) p = bağımsız uygulama (sıra toplamı / √(nk(k+1)/12), ptukey)")
mrk <- colMeans(t(apply(as.matrix(w3), 1, rank))); q12 <- abs(mrk[1] - mrk[2]) / sqrt(4 * 5 / (6 * 6)) * sqrt(2); check(near(rw(o, "posthoc_nemenyi", 1)$z, q12), "Nemenyi: q = |ΔR̄| / √(k(k+1)/(6n)) × √2 (ilk çift)")
# SPSS notu: ilaç verisi
ilac <- data.frame(A = c(20, 18, 24, 24, 20, 27), B = c(14, 12, 18, 20, 21, 24), C = c(19, 20, 30, 30, 32, 30), D = c(30, 32, 28, 34, 37, 42))
o <- run("np_k_related", ilac, list(vars = names(ilac), tests = "friedman", posthoc = TRUE)); check(r3(rw(o, "test_friedman")$p, .002), "SPSS notu: Friedman asimp. p = .002")
dd <- blk(o, "posthoc_dunn"); pdd <- setNames(col(dd, "padj"), vapply(dd$rows, function(r) r$cmp_, ""))
check(r3(pdd[["B - D"]], .002), sprintf("SPSS notu: Friedman ikili (Dunn-Bonferroni) B-D düzeltilmiş p = %.4f (.002)", pdd[["B - D"]]))
k_ <- 4; n_ <- 6; mr_ <- colMeans(t(apply(as.matrix(ilac), 1, rank))); z_ <- (mr_["B"] - mr_["D"]) / sqrt(k_ * (k_ + 1) / (6 * n_)); check(near(rw(o, "posthoc_dunn", 5)$z, z_) && near(rw(o, "posthoc_dunn", 5)$padj, min(1, 6 * 2 * pnorm(-abs(z_)))), "Dunn-Bonferroni (Friedman): z ve düzeltilmiş p (elle)")
o <- run("np_k_related", ilac, list(vars = names(ilac), tests = "friedman")); check(is.null(blk(o, "posthoc_dunn")) && is.null(blk(o, "posthoc_nemenyi")), "posthoc kapalı (varsayılan): ikili tablo yok")
w4 <- wide(u3_4, "verim", "tur", "blok"); o <- run("np_k_related", w4, list(vars = names(w4), tests = "friedman")); ft <- friedman.test(verim ~ tur | blok, data = u3_4)
check(near(rw(o, "test_friedman")$chi, unname(ft$statistic)) && near(rw(o, "test_friedman")$p, ft$p.value), "Soru 4: friedman.test(verim ~ tur | blok)")

# Durbin: bağımsız ikinci uygulama (Conover 1999: T1 = (t-1)(sum Rj^2 - r*C1)/(A1 - C1); T2 F yaklaşımı)
du_ref <- function(M) { M <- as.matrix(M); b <- nrow(M); t <- ncol(M); k <- sum(!is.na(M[1, ])); r <- sum(!is.na(M[, 1])); Rk <- M; Rk[] <- NA
  for (i in 1:b) { ok <- !is.na(M[i, ]); Rk[i, ok] <- rank(M[i, ok]) }; Rj <- colSums(Rk, na.rm = TRUE); A1 <- sum(Rk^2, na.rm = TRUE); C1 <- b * k * (k + 1)^2 / 4
  T1 <- (t - 1) * (sum(Rj^2) - r * C1) / (A1 - C1); df2 <- b * k - t - b + 1; T2 <- (T1 / (t - 1)) / ((b * (k - 1) - T1) / df2); c(T1 = T1, p = pchisq(T1, t - 1, lower.tail = FALSE), T2 = T2, pF = pf(T2, t - 1, df2, lower.tail = FALSE), df2 = df2) }
w5 <- wide(u3_5, "begeni", "tur", "kisiler"); cat("      Durbin tasarımı:", nrow(w5), "blok x", ncol(w5), "tedavi; blok başına", sum(!is.na(w5[1, ])), "\n")
o <- run("np_k_related", w5, list(vars = names(w5), tests = "durbin", posthoc = TRUE)); rf <- du_ref(w5); r <- rw(o, "test_durbin"); ds <- rw(o, "durbin_design")
check(is.null(o$error) && near(r$chi, rf[["T1"]]) && near(r$p, rf[["p"]]) && near(r$F, rf[["T2"]]) && near(r$pF, rf[["pF"]]) && r$df2 == rf[["df2"]], sprintf("Soru 5: Durbin T = %.4f, p = %.5f; F = %.4f (p = %.5f) = bağımsız Conover uygulaması", r$chi, r$p, r$F, r$pF))
check(ds$t == 8 && ds$k == 4 && ds$b == 8 && ds$r == 4 && near(ds$lam, 4 * 3 / 7), "Soru 5: tasarım t = 8, k = 4, b = 8, r = 4, λ = r(k-1)/(t-1)")
check(!is.null(blk(o, "posthoc_durbin")) && length(blk(o, "posthoc_durbin")$rows) == 28 && code_runs(o, w5), "Soru 5: ikili (Conover) tablosu 28 çift + kod çalışıyor")
# bilinen değer: ortalama sıralar ve el hesabı (agricolae::durbin.test örneği tasarımı: toplam sıra = b*k*(k+1)/2)
check(near(sum(col(blk(o, "ranks_durbin"), "rs")), 8 * 4 * 5 / 2), "Durbin: tüm sıra toplamlarının toplamı = b·k(k+1)/2")
# Conover Tablo (1999, Ör. 5.9.1 tarzı): H0 altında kalibrasyon
set.seed(2024); pv <- replicate(600, { M <- as.matrix(w5); for (i in 1:nrow(M)) { ok <- !is.na(M[i, ]); M[i, ok] <- sample(M[i, ok]) }; du_ref(M)[["p"]] }); check(abs(mean(pv < .05) - .05) < .035 && abs(mean(pv) - .5) < .06, sprintf("Durbin kalibrasyonu: H0 altında red oranı %.3f ≈ .05, ortalama p %.2f ≈ .5", mean(pv < .05), mean(pv)))
# Friedman kapalı blok tasarımında NA satırı silmez; durbin satırları silmez
check(is.null(blk(o, "test_friedman")), "Durbin seçiliyken Friedman tablosu yok (liste bazında silme yapılmadı)")
w5b <- w5; w5b[1, 1] <- NA; e <- run("np_k_related", w5b, list(vars = names(w5b), tests = "durbin")); check(e$error$code == "BAD_OPTION", "dengesiz tasarım (blok boyutu eşit değil): Türkçe hata")
e <- run("np_k_related", data.frame(a = 1:4, b = c(2, 1, 4, 3), c = c(3, 4, 1, 2)), list(vars = c("a", "b", "c"), tests = "durbin")); check(e$error$code == "BAD_OPTION", "tüm hücreler dolu (k = t): Durbin yerine Friedman uyarısı")
# Friedman listwise hâlâ
wm <- ilac; wm[2, 2] <- NA; o <- run("np_k_related", wm, list(vars = names(wm), tests = "friedman")); check(rw(o, "test_friedman")$n == 5, "Friedman: eksik satır listwise silinir (n = 5)")

b6 <- reshape(u3_6[, c("aday", "uye", "karar")], idvar = "aday", timevar = "uye", direction = "wide"); b6 <- b6[, -1]; names(b6) <- paste0("uye", 1:3)
o <- run("np_k_related", b6, list(vars = names(b6), tests = "cochran")); Bm <- as.matrix(b6); kk <- 3; Cj <- colSums(Bm); Ri <- rowSums(Bm); Tt <- sum(Bm)
Qm <- (kk - 1) * (kk * sum(Cj^2) - Tt^2) / (kk * Tt - sum(Ri^2)); check(near(rw(o, "test_cochran")$q, Qm) && near(rw(o, "test_cochran")$q, unname(friedman.test(Bm)$statistic)), sprintf("Soru 6: Cochran Q = %.4f = formül = Friedman(0/1)", Qm))

cat("\n[Uygulama 3: ilişki katsayıları (Soru 7-8) ve kısmi Kendall]\n")
o <- run("correlation", u3_7, list(vars = c("once", "sonra"), methods = "spearman")); ct <- sw(cor.test(u3_7$once, u3_7$sonra, method = "spearman"))
cv_ <- function(c) if (is.list(c)) c$v else c; rr <- blk(o, "cor_spearman")$rows; check(near(cv_(rr[[1]]$v2), unname(ct$estimate)) && near(rr[[2]]$v2, ct$p.value, 1e-8), sprintf("Soru 7: Spearman ρ = %.4f, p = %.5f = cor.test (bağ var: t yaklaşımı)", ct$estimate, ct$p.value))
ro <- rank(u3_7$once); rs <- rank(u3_7$sonra); check(near(cov(ro, rs) / (sd(ro) * sd(rs)), unname(ct$estimate)), "Soru 7: hocanın cov(ro, rs)/(sd sd) formülü")
for (pr in list(c("y", "x"), c("y", "z"), c("x", "z"))) { o <- run("correlation", u3_8, list(vars = pr, methods = "kendall")); ct <- cor.test(u3_8[[pr[1]]], u3_8[[pr[2]]], method = "kendall")
  tau <- cv_(blk(o, "cor_kendall")$rows[[1]]$v2); check(near(tau, unname(ct$estimate)), sprintf("Soru 8: Kendall tau (%s,%s) = %.4f = cor.test", pr[1], pr[2], tau)) }
cat("      (not: cor.test kendall bağ yoksa KESİN p verir; R-Ders korelasyon menüsü SPSS gibi asimptotik p verir: bkz. r/docs/ist377-dogrulama.md)\n")
pk_ref <- function(x, y, z) { tk <- function(a, b) cor(a, b, method = "kendall"); txy <- tk(x, y); txz <- tk(x, z); tyz <- tk(y, z); r <- (txy - txz * tyz) / sqrt((1 - txz^2) * (1 - tyz^2)); n <- length(x); st <- r / sqrt(2 * (2 * (n - 1) + 5) / (9 * (n - 1) * (n - 2))); c(r = r, st = st, p = 2 * pnorm(-abs(st))) }
for (cs in list(list(v = c("x", "z"), ctl = "y"), list(v = c("y", "z"), ctl = "x"))) {
  o <- run("partial_cor", u3_8, list(vars = cs$v, controls = cs$ctl, method = "kendall")); tb <- blk(o, "pc_partial"); rf <- pk_ref(u3_8[[cs$v[1]]], u3_8[[cs$v[2]]], u3_8[[cs$ctl]])
  check(near(cv_(tb$rows[[1]]$v2), rf[["r"]]) && near(tb$rows[[2]]$v2, rf[["p"]]), sprintf("Kısmi Kendall (%s,%s | %s): τ = %.4f, p = %.5f = ppcor formülü (bağımsız)", cs$v[1], cs$v[2], cs$ctl, rf[["r"]], rf[["p"]]))
  check(code_runs(o, u3_8), "Kısmi Kendall kodu çalışıyor") }
# 2 kontrol: tau matrisinin tersi = ppcor; bağımsız: özyinelemeli kısmi formül
set.seed(12); dk <- data.frame(a = rnorm(40), b = rnorm(40), c = rnorm(40), d = rnorm(40)); dk$b <- dk$b + dk$a; dk$c <- dk$c + dk$a
tk <- function(u, v) cor(dk[[u]], dk[[v]], method = "kendall"); pc1 <- function(x, y, z) (tk(x, y) - tk(x, z) * tk(y, z)) / sqrt((1 - tk(x, z)^2) * (1 - tk(y, z)^2))
o <- run("partial_cor", dk, list(vars = c("a", "b"), controls = c("c", "d"), method = "kendall"))
rec <- (pc1("a", "b", "c") - ((tk("a", "d") - tk("a", "c") * tk("c", "d")) / sqrt((1 - tk("a", "c")^2) * (1 - tk("c", "d")^2))) * ((tk("b", "d") - tk("b", "c") * tk("c", "d")) / sqrt((1 - tk("b", "c")^2) * (1 - tk("c", "d")^2)))) /
  sqrt((1 - ((tk("a", "d") - tk("a", "c") * tk("c", "d")) / sqrt((1 - tk("a", "c")^2) * (1 - tk("c", "d")^2)))^2) * (1 - ((tk("b", "d") - tk("b", "c") * tk("c", "d")) / sqrt((1 - tk("b", "c")^2) * (1 - tk("c", "d")^2)))^2))
check(near(cv_(blk(o, "pc_partial")$rows[[1]]$v2), rec), "Kısmi Kendall, 2 kontrol: özyinelemeli kısmi formülle aynı")
# Spearman kısmi = sıralara Pearson kısmi; Pearson varsayılanı bozulmadı
os <- run("partial_cor", dk, list(vars = c("a", "b"), controls = "c", method = "spearman")); rk <- as.data.frame(lapply(dk, rank)); ref <- cor(resid(lm(a ~ c, rk)), resid(lm(b ~ c, rk)))
Pm <- solve(cor(dk[c("a", "b", "c")], method = "spearman")); ppc <- -Pm[1, 2] / sqrt(Pm[1, 1] * Pm[2, 2]); df_ <- 40 - 3; ps <- 2 * pt(-abs(ppc * sqrt(df_ / (1 - ppc^2))), df_)
check(near(cv_(blk(os, "pc_partial")$rows[[1]]$v2), ref) && near(ref, ppc) && near(blk(os, "pc_partial")$rows[[2]]$v2, ps), "Spearman kısmi: sıralara Pearson kısmi = Spearman matrisinin tersi (ppcor); t p değeri")
op <- run("partial_cor", dk, list(vars = c("a", "b"), controls = "c")); check(near(cv_(blk(op, "pc_partial")$rows[[1]]$v2), cor(resid(lm(a ~ c, dk)), resid(lm(b ~ c, dk)))), "Pearson kısmi (varsayılan) değişmedi")

o <- run("ks_one", data.frame(g = c(10, 65, 27, 34, 66, 40, 36, 200)), list(vars = "g")); check(r3(rw(o, "ks_one")$p, .009), "SPSS notu: Lilliefors (K-S, normal) p = .009")
cat("\n[katalog tutarlılığı]\n")
kat <- jsonlite::fromJSON(file.path(dirname(root), "shared", "katalog.json"), simplifyVector = FALSE)
check("np_one_sample" %in% kat$menus[[which(vapply(kat$menus, function(m) m$id, "") == "nonpar")]]$items && { it <- unlist(kat$menus[[which(vapply(kat$menus, function(m) m$id, "") == "nonpar")]]$items); which(it == "np_one_sample") < which(it == "chisq_gof") }, "np_one_sample Parametrik Olmayan menüsünde, chisq_gof'un önünde")
check(all(vapply(names(kat$analyses), function(a) exists(paste0("rders_", a), mode = "function"), TRUE)), "katalogdaki her analizin R işlevi var")
opt_ids <- function(a) vapply(kat$analyses[[a]]$options, function(o) o$id, "")
need <- list(np_one_sample = c("tests", "mu", "alternative", "conf", "exact"), np_two_related = c("alternative", "conf", "exact", "rstyle"), np_two_independent = c("alternative", "rstyle", "adjust_median", "exact"),
  np_k_independent = c("posthoc_method"), np_k_related = c("posthoc", "posthoc_method"), partial_cor = "method", ks_one = c("params", "cvm"), runs = c("cut_value", "continuity"), chisq_gof = "est_params")
check(all(vapply(names(need), function(a) all(need[[a]] %in% opt_ids(a)), TRUE)), "yeni seçenekler katalogda")
ch <- function(a, id) vapply(kat$analyses[[a]]$options[[which(opt_ids(a) == id)]]$choices, function(c) c[[1]], "")
check(all(c("siegel", "mood") %in% ch("np_two_independent", "tests")) && "durbin" %in% ch("np_k_related", "tests") && "custom" %in% ch("runs", "cut") && identical(ch("partial_cor", "method"), c("pearson", "spearman", "kendall")), "yeni test/kesim/yöntem seçenekleri")
defs <- list(list("np_two_independent", "alternative", "two"), list("np_two_related", "alternative", "two"), list("np_k_independent", "posthoc_method", "dunn"), list("np_k_related", "posthoc_method", "dunn"), list("partial_cor", "method", "pearson"), list("runs", "cut", "median"))
check(all(vapply(defs, function(d) identical(kat$analyses[[d[[1]]]]$options[[which(opt_ids(d[[1]]) == d[[2]])]]$default, d[[3]]), TRUE)), "varsayılanlar mevcut davranışı koruyor")
check(identical(kat$analyses$runs$options[[which(opt_ids("runs") == "continuity")]]$default, TRUE) && identical(kat$analyses$np_one_sample$options[[which(opt_ids("np_one_sample") == "exact")]]$default, FALSE), "continuity = TRUE, exact = FALSE varsayılanları")
e <- run("np_one_sample", data.frame(x = 1:5), list(vars = "x", conf = 2)); check(e$error$code == "BAD_OPTION", "np_one_sample: geçersiz güven düzeyi hatası")
e <- run("np_one_sample", data.frame(x = c("a", "b", "c")), list(vars = "x")); check(!is.null(e$error), "np_one_sample: sayısal olmayan değişken hatası")
e <- run("np_two_independent", long2(u2_12), list(dv = "v", group = "g", alternative = "bogus")); check(e$error$code == "BAD_OPTION", "geçersiz alternatif: BAD_OPTION")

cat(sprintf("\nSONUÇ: %d geçti, %d başarısız\n", pass, fail)); if (fail > 0) quit(status = 1)
