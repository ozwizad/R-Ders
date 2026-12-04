# Çalıştırma: cd r && Rscript tests/test_all.R   (UTF-8 yerel ayar önerilir: LC_ALL=C.UTF-8)
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")

pass <- 0; fail <- 0
check <- function(cond, label) {
  if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") }
  else { fail <<- fail + 1; cat("  FAIL ", label, "\n") }
}
parse_ok <- function(js) tryCatch(jsonlite::fromJSON(js, simplifyVector = FALSE), error = function(e) NULL)
contract_keys <- c("analysis", "title", "code", "blocks", "warnings")
tbl <- function(o, id) Filter(function(b) identical(b$id, id), o$blocks)[[1]]
apa_text <- function(o) { b <- Filter(function(b) identical(b$type, "text") && identical(b$style, "apa"), o$blocks); if (length(b)) b[[1]]$text else "" }
n_type <- function(o, type) sum(vapply(o$blocks, function(b) identical(b$type, type), TRUE))

# ---- Veri: bilinen ilişki ----------------------------------------------------
set.seed(1)
n <- 200
x1 <- rnorm(n); x2 <- rnorm(n); g <- factor(sample(c("A", "B"), n, TRUE))
y <- 2 + 1.5 * x1 - 0.8 * x2 + 1 * (g == "B") + rnorm(n, 0, 0.5)
sim <- data.frame(y, x1, x2, g)

cat("\n[betimsel]\n")
blk <- function(o, id) Filter(function(b) identical(b$id, id), o$blocks)[[1]]
v2_keys <- c("analysis", "title", "code", "blocks", "warnings")
js <- rders_descriptives(sim, list(vars = c("y", "x1"), stats = c("n", "mean", "sd", "skew", "kurt")))
o <- parse_ok(js)
check(!is.null(o) && is.null(o$error), "JSON geçerli (v0.2)")
check(all(v2_keys %in% names(o)), "sözleşme v0.2 anahtarları var")
tb <- blk(o, "descriptives")
check(abs(tb$rows[[1]]$mean - mean(y)) < 1e-12 && abs(tb$rows[[1]]$sd - sd(y)) < 1e-12, "ortalama ve SS doğru")
check(tb$rows[[1]]$n == n, "n doğru")
chk_skew <- { m <- mean(y); s2 <- mean((y - m)^2); g1 <- mean((y - m)^3) / s2^1.5; g1 * sqrt(n * (n - 1)) / (n - 2) }
check(abs(tb$rows[[1]]$skew - chk_skew) < 1e-10, "çarpıklık SPSS G1 ile uyumlu")
check(tb$rows[[length(tb$rows)]]$n == n, "Geçerli N (liste bazında) satırı")
fr <- parse_ok(rders_frequencies(sim, list(vars = "g")))
check(abs(sum(vapply(blk(fr, "freq_g")$rows, function(r) if (identical(r$level, "Toplam")) 0 else r$pct, 0)) - 100) < 1e-8, "frekans yüzdeleri 100'e toplanıyor")
o2 <- parse_ok(rders_descriptives(sim, list(vars = "y", stats = c("n", "mean"))))
check(length(blk(o2, "descriptives")$columns) == 3, "stats alt kümesi uygulanıyor")

cat("\n[linreg - simüle]\n")
js <- rders_linreg(sim, list(dv = "y", ivs = c("x1", "x2", "g")))
o <- parse_ok(js)
check(!is.null(o) && is.null(o$error), "JSON geçerli, hata yok")
check(all(contract_keys %in% names(o)), "sözleşme anahtarları var")
fit <- lm(y ~ x1 + x2 + g, sim)
cf <- coef(fit)
rows <- tbl(o, "coefficients")$rows
b <- vapply(rows, function(r) r$b, 0)
check(max(abs(b - unname(cf))) < 1e-10, "B katsayıları lm() ile aynı")
se <- vapply(rows, function(r) r$se, 0)
check(max(abs(se - summary(fit)$coefficients[, 2])) < 1e-10, "SE lm() ile aynı")
p <- vapply(rows, function(r) r$p, 0)
check(max(abs(p - summary(fit)$coefficients[, 4])) < 1e-10, "p lm() ile aynı")
ci <- confint(fit)
check(abs(rows[[2]]$lo - ci[2, 1]) < 1e-10, "GA alt sınırı confint() ile aynı")
check(abs(b[2] - 1.5) < 0.2 && abs(b[3] + 0.8) < 0.2, "gerçek parametreler kurtarıldı")
beta_chk <- cf[2] * sd(x1) / sd(y)
check(abs(rows[[2]]$beta - beta_chk) < 1e-10, "standardize beta doğru")
ms <- tbl(o, "model_summary")$rows[[1]]
check(abs(ms$r2 - summary(fit)$r.squared) < 1e-12 && abs(ms$adj - summary(fit)$adj.r.squared) < 1e-12, "R² ve düzeltilmiş R²")
check(abs(ms$se - summary(fit)$sigma) < 1e-12, "tahmin std. hatası")
an <- tbl(o, "anova")$rows
check(abs(an[[1]]$f - summary(fit)$fstatistic[1]) < 1e-8 && an[[1]]$df == 3 && an[[2]]$df == n - 4, "ANOVA F ve sd")
check(grepl("^Model anlamlıydı, F\\(3, 196\\) = ", apa_text(o)), paste("APA metni:", apa_text(o)))
asm <- Filter(function(b) identical(b$type, "assumptions"), o$blocks)[[1]]
check(length(asm$items) == 4, "4 varsayım kontrolü")
check(n_type(o, "plot") == 4 && length(tbl(o, "resid_scatter")$data$series[[1]]$x) == n, "grafik verisi var (histogram, P-P, Q-Q, ZRESID-ZPRED)")
vif_own <- .rders_vif_own(fit)
check(abs(rows[[2]]$vif - vif_own[["x1"]]) < 1e-8, "VIF alanı dolu")
if (rders_has("car")) {
  nf <- lm(y ~ x1 + x2, sim)
  check(max(abs(.rders_vif_own(nf) - car::vif(nf))) < 1e-8, "kendi VIF = car::vif")
}
if (rders_has("lmtest")) {
  nf <- lm(y ~ x1 + x2 + g, sim)
  mine <- { X <- model.matrix(nf); u2 <- resid(nf)^2; a <- lm.fit(X, u2)
            stat <- n * (1 - sum(a$residuals^2) / sum((u2 - mean(u2))^2)); stat }
  check(abs(mine - unname(lmtest::bptest(nf)$statistic)) < 1e-8, "kendi Breusch-Pagan = lmtest::bptest")
}
dw_chk <- sum(diff(resid(fit))^2) / sum(resid(fit)^2)
check(abs(rders_dw(fit, use_lmtest = FALSE)$statistic - dw_chk) < 1e-12, "Durbin-Watson")
o_na <- parse_ok(rders_linreg(sim, list(dv = "y", ivs = c("x1", "x2"), assumptions = FALSE, ci = FALSE, plots = FALSE)))
check(n_type(o_na, "assumptions") == 0 && n_type(o_na, "plot") == 0, "assumptions=FALSE, plots=FALSE çalışıyor")
check(is.null(tbl(o_na, "coefficients")$rows[[1]]$lo), "ci=FALSE çalışıyor")

cat("\n[linreg - mtcars]\n")
o <- parse_ok(rders_linreg(mtcars, list(dv = "mpg", ivs = c("wt", "hp"))))
fit <- lm(mpg ~ wt + hp, mtcars)
rows <- tbl(o, "coefficients")$rows
check(max(abs(vapply(rows, function(r) r$b, 0) - coef(fit))) < 1e-10, "mtcars B = lm()")
check(abs(rows[[2]]$vif - 1.766625) < 1e-4, "mtcars VIF(wt) ~ 1.77")
check(grepl("F\\(2, 29\\) = 69\\.21, p < \\.001, R² = \\.83", apa_text(o)), paste("mtcars APA:", apa_text(o)))
o <- parse_ok(rders_linreg(mtcars, list(dv = "mpg", ivs = "wt")))
check(is.null(o$error) && abs(tbl(o, "coefficients")$rows[[2]]$vif - 1) < 1e-12, "tek yordayıcı VIF = 1")

cat("\n[linreg - eksik veri]\n")
dna <- sim; dna$x1[1:5] <- NA
o <- parse_ok(rders_linreg(dna, list(dv = "y", ivs = c("x1", "x2"))))
check(length(o$warnings) >= 1 && o$warnings[[1]]$code == "NA_REMOVED", "NA_REMOVED uyarısı")
check(tbl(o, "residual_stats")$rows[[1]]$n == n - 5, "n eksikler çıkarılınca güncel")

cat("\n[hata JSON'u]\n")
err <- function(js) { o <- parse_ok(js); o$error }
rl <- function(...) rders_safe(rders_linreg(...))
check(!is.null(err(rl(data.frame(y = letters[1:10], x = 1:10), list(dv = "y", ivs = "x")))) &&
      err(rl(data.frame(y = letters[1:10], x = 1:10), list(dv = "y", ivs = "x")))$code == "NON_NUMERIC", "NON_NUMERIC (dv metin)")
e <- err(rl(data.frame(y = rep(NA_real_, 10), x = 1:10), list(dv = "y", ivs = "x")))
check(e$code == "ALL_NA", "ALL_NA")
e <- err(rl(data.frame(y = c(1, 2, 3), x = c(1, 2, 4), z = c(2, 1, 5)), list(dv = "y", ivs = c("x", "z"))))
check(e$code == "TOO_FEW_OBS", "TOO_FEW_OBS")
e <- err(rl(transform(sim, x3 = 2 * x1), list(dv = "y", ivs = c("x1", "x3"))))
check(e$code == "SINGULAR_FIT", "SINGULAR_FIT")
e <- err(rl(sim, list(dv = "y", ivs = "olmayan")))
check(e$code == "UNKNOWN" && nzchar(e$trMessage) && nzchar(e$fix), "UNKNOWN (değişken yok), trMessage+fix dolu")
e <- err(rl(data.frame(y = rnorm(10), g = factor(rep("a", 10))), list(dv = "y", ivs = "g")))
check(!is.null(e) && grepl("tek düzeyi", e$trMessage), "tek düzeyli faktör hatası çevrildi")
check(all(c("code", "message", "trMessage", "fix") %in% names(e)), "hata nesnesi sözleşme anahtarları")
check(err(rders_safe(rders_require("olmayanpaket123")))$code == "MISSING_PACKAGE", "MISSING_PACKAGE")
check(err(rders_safe(stop("there is no package called ‘foo’")))$fix == "install.packages('foo')", "genel hata çevirisi + fix")

cat("\n[hata çeviri tablosu]\n")
check(length(rders_error_table) >= 12, sprintf("tablo >= 12 girdi (%d)", length(rders_error_table)))
tests <- c("object 'abc' not found", "could not find function \"foo\"", "there is no package called ‘car’",
           "non-numeric argument to binary operator", "contrasts can be applied only to factors with 2 or more levels",
           "0 (non-NA) cases", "subscript out of bounds", "unexpected symbol in \"a b\"",
           "argument is not numeric or logical: returning NA", "undefined columns selected")
ok <- vapply(tests, function(m) rders_translate_error(m)$matched, TRUE)
check(all(ok), "örnek mesajların hepsi eşleşiyor")
check(grepl("abc", rders_translate_error("object 'abc' not found")$trMessage), "yakalama grubu yerleştiriliyor")
real <- tryCatch(log("a"), error = function(e) conditionMessage(e))
check(rders_translate_error(real)$code == "NON_NUMERIC", "gerçek R hatası çevrildi (log('a'))")

cat("\n[meta]\n")
raw <- data.frame(cins = c(1, 2, 99, 1), puan = c(5, 99, 3, 4), mem = c("lise", "yuksek", "lise", "ilk"), stringsAsFactors = FALSE)
meta <- list(variables = list(
  list(name = "cins", measure = "nominal", labels = list("1" = "Kadın", "2" = "Erkek"), missing = list(99)),
  list(name = "puan", measure = "scale", missing = list(99), label = "Puan"),
  list(name = "mem", measure = "ordinal", labels = list(ilk = "İlk", lise = "Lise", yuksek = "Yüksek"))))
m <- rders_apply_meta(raw, meta)
check(is.factor(m$cins) && !is.ordered(m$cins) && identical(levels(m$cins), c("Kadın", "Erkek")) && is.na(m$cins[3]), "nominal -> factor, 99 -> NA")
check(is.numeric(m$puan) && is.na(m$puan[2]), "scale -> numeric, 99 -> NA")
check(is.ordered(m$mem) && identical(levels(m$mem), c("İlk", "Lise", "Yüksek")), "ordinal -> ordered")
m2 <- rders_apply_meta(raw, list(variables = unname(meta$variables)))
check(identical(levels(m2$cins), c("Kadın", "Erkek")), "meta liste (variables sarmalı) kabul ediliyor")
check(!is.null(err(rders_safe(rders_apply_meta(raw, "{\"variables\": []}")))), "metin meta artık desteklenmiyor (jsonlite yok): hata JSON'u")

cat("\n[veri yükleme + örnek veri]\n")
smp <- rders_read(file.path(root, "inst/sample/ornek-veri.csv"))
check(nrow(smp) == 100 && ncol(smp) >= 6, "örnek veri 100 satır, en az 6 sütun")
check(is.numeric(smp$final_notu) && is.character(smp$cinsiyet) && "Kadın" %in% smp$cinsiyet, "tipler ve UTF-8 doğru")
tf <- tempfile(fileext = ".csv")
writeLines(c("a;b;c", "1,5;x;3", "2,5;y;4"), tf)
tr <- rders_read(tf)
check(identical(attr(tr, "rders_sep"), ";") && is.numeric(tr$a) && tr$a[1] == 1.5, "; ayraç + virgüllü ondalık")
writeBin(c(as.raw(0xEF), as.raw(0xBB), as.raw(0xBF), charToRaw("ad,deg\nx,1\n")), tf)
check(identical(names(rders_read(tf)), c("ad", "deg")), "BOM temizleniyor")
check(!is.null(err(rders_safe(rders_read("yok.xyz")))), "desteklenmeyen biçim hata JSON'u")

cat("\n[örnek veri üzerinde uçtan uca]\n")
o <- parse_ok(rders_linreg(smp, list(dv = "final_notu", ivs = c("ders_calisma_saati", "devamsizlik", "onceki_not", "cinsiyet", "bolum"))))
check(is.null(o$error) && o$warnings[[1]]$code == "NA_REMOVED", "örnek veri regresyonu + NA uyarısı")
cat("   ", apa_text(o), "\n")
if (rders_has("readxl") && rders_has("haven")) {
  check(TRUE, "readxl ve haven kurulu (isteğe bağlı)")
}

cat(sprintf("\nSONUÇ: %d geçti, %d başarısız\n", pass, fail))
if (fail > 0) quit(status = 1)
