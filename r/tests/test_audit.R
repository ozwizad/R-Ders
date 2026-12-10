# Denetim (docs/DENETIM.md) istatistik/metin hataları için gerileme testleri.
# Çalıştırma: cd r && LC_ALL=C.UTF-8 Rscript tests/test_audit.R
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("test için jsonlite gerekli")
pass <- 0; fail <- 0
check <- function(cond, label) {
  if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") } else { fail <<- fail + 1; cat("  FAIL ", label, "\n") }
}
J <- function(js) jsonlite::fromJSON(js, simplifyVector = FALSE)
run <- function(id, d, o) J(rders_run(id, d, o))
alltxt <- function(o) paste(vapply(Filter(function(b) identical(b$type, "text"), o$blocks), function(b) b$text, ""), collapse = " ")
ok_res <- function(o) is.null(o$error) && length(o$blocks) > 0

cat("\n[descriptives n = 3 (basıklık NA)]\n")
d3 <- data.frame(x = c(1, 2, 4), y = c(2, 3, 9))
for (st in list(c("n", "mean"), c("n", "mean", "sd", "skew", "kurt", "min", "max"))) {
  o <- run("descriptives", d3, list(vars = c("x", "y"), stats = st))
  check(ok_res(o), paste("n=3 sonuç üretir:", paste(st, collapse = ",")))
}

cat("\n[means eta: grup başına 1 gözlem / sabit]\n")
d1 <- data.frame(y = c(1, 2), g = factor(c("a", "b")))
o <- run("means", d1, list(dv = "y", group = "g", eta = TRUE))
check(ok_res(o) && length(o$warnings) >= 1, "means+eta, her grupta n=1: hata yok, uyarı var")
d1b <- data.frame(y = c(1, 2, 3, 4), g = factor(c("a", "b", "c", "d")))
check(ok_res(run("means", d1b, list(dv = "y", group = "g", eta = TRUE))), "means+eta, 4 grup n=1")
dk <- data.frame(y = rep(5, 6), g = factor(rep(c("a", "b"), 3)))
o <- run("means", dk, list(dv = "y", group = "g", eta = TRUE))
check(ok_res(o) && any(vapply(o$warnings, function(w) identical(w$code, "CONSTANT"), TRUE)), "means+eta, sabit değişken: CONSTANT uyarısı, çökme yok")

cat("\n[np_k_independent JT: grup başına 1 gözlem]\n")
d2 <- data.frame(y = c(1, 2), g = factor(c("a", "b")))
o <- run("np_k_independent", d2, list(dv = "y", group = "g", tests = c("kw", "jt")))
check(is.null(o$error) || o$error$code != "UNKNOWN", "JT n=1/grup: anlamsız UNKNOWN hatası yok")
o <- run("np_k_independent", data.frame(y = 1:3, g = factor(c("a", "b", "c"))), list(dv = "y", group = "g", tests = c("jt")))
check(is.null(o$error) || o$error$code != "UNKNOWN", "JT 3 grup n=1: UNKNOWN yok")

cat("\n[sabit sütun -> CONSTANT]\n")
set.seed(1); n <- 30
dc <- data.frame(a = rnorm(n), b = rnorm(n), c = rnorm(n), k = rep(5, n))
o <- run("reliability", dc, list(items = c("a", "b", "k")))
check(identical(o$error$code, "CONSTANT") && grepl("k", o$error$trMessage), "reliability sabit madde: CONSTANT + ad")
o <- run("factor", dc, list(vars = c("a", "b", "c", "k")))
check(identical(o$error$code, "CONSTANT") && grepl("k", o$error$trMessage), "factor sabit değişken: CONSTANT + ad")
o <- run("partial_cor", dc, list(vars = c("a", "k"), controls = "b"))
check(identical(o$error$code, "CONSTANT"), "partial_cor sabit değişken: CONSTANT")

cat("\n[Türkçe metin kusurları]\n")
set.seed(2); n <- 60
d <- data.frame(y = rnorm(n), g = factor(rep(c("A", "B"), 30)))
d$ypw <- d$y + rnorm(n, 0, .1)
t1 <- alltxt(run("ttest_one", d, list(vars = "y", mu = 20)))
check(!grepl("olmayan şekilde|anlamlı derecede", t1) && grepl("anlamlı olarak farklıydı", t1), "ttest_one anlamlı: düzgün cümle")
t1b <- alltxt(run("ttest_one", d, list(vars = "y", mu = 0)))
check(grepl("anlamlı olarak farklı değildi", t1b) && !grepl("olmayan", t1b), "ttest_one anlamsız: 'anlamlı olarak farklı değildi'")
t2 <- alltxt(run("np_two_independent", d, list(dv = "y", group = "g")))
check(!grepl("olmayan düzeyde", t2) && grepl("anlamlı bir fark olmadığını", t2), "np_two_independent anlamsız: düzgün cümle")
d$yy <- d$y + (d$g == "B") * 3
t2b <- alltxt(run("np_two_independent", d, list(dv = "yy", group = "g")))
check(grepl("anlamlı olarak yüksek olduğunu gösterdi", t2b), "np_two_independent anlamlı: düzgün cümle")
dp <- data.frame(a = rnorm(60), b = NA_real_); dp$b <- dp$a * 0.8 + rexp(60) # farklar normal değil
tp <- alltxt(run("ttest_paired", dp, list(pairs = c("a", "b"))))
check(!grepl("\\.\\.", tp), "ttest_paired: çift nokta yok")
set.seed(5); xx <- rexp(40)
tp <- alltxt(run("ttest_paired", data.frame(a = xx, b = xx + rexp(40, 3)), list(pairs = c("a", "b"))))
check(grepl("Uyarı", tp) && !grepl("\\.\\.|r = [0-9.-]*[0-9] Uyarı", tp) && grepl("r = [0-9.]+\\. Uyarı", tp), "ttest_paired uyarılı yorum: cümle sonu düzgün")

cat("\n[küçük katsayı / OR gösterimi]\n")
set.seed(3); n <- 80
dl <- data.frame(big = rnorm(n, 1000, 300)); dl$out <- -0.0318 * dl$big + rnorm(n, 0, 5)
al <- alltxt(run("linreg", dl, list(dv = "out", ivs = "big")))
check(grepl("B = -0\\.03[0-9]{2}", al) && !grepl("B = -0\\.03[,)]", al), "linreg: küçük B 3 anlamlı basamakla (-0.0318 gibi)")
dg <- data.frame(huge = rnorm(n, 0, 1e4)); dg$yb <- factor(ifelse(-1e-3 * dg$huge + rnorm(n, 0, 1.2) > 0, "B", "A"))
dg$tiny <- rnorm(n, 0, 1); dg$yt <- factor(ifelse(-9 * dg$tiny + rnorm(n, 0, 3) > 0, "B", "A"))
lg <- alltxt(run("logreg", dg, list(dv = "yb", ivs = "huge")))
check(!grepl("%100 düşüş|%100 azalma|OR = 0\\.00[^0-9]", lg), "logreg: %100 düşüş / OR = 0.00 yok")
set.seed(11); nq <- 600; xq <- rnorm(nq)
dq <- data.frame(x = xq, y = factor(ifelse(-9 * xq + stats::rlogis(nq) > 0, "B", "A")))
lq <- run("logreg", dq, list(dv = "y", ivs = "x")); lq_t <- alltxt(lq)
orv <- Filter(function(b) identical(b$id, "vars_in_eq"), lq$blocks)
check(is.null(lq$error) && grepl("OR = [0-9.]+e-|OR = 0\\.000[0-9]+", lq_t), "logreg çok küçük OR: bilimsel/anlamlı basamaklı gösterim")
check(!grepl("%100|OR = 0\\.00[^0-9]", lq_t) && grepl("0\\.001 katının altına|katına düşer", lq_t), "logreg çok küçük OR: '%100 düşüş' yok")
check(rders_fmt_sig(-0.0318) == "-0.0318" && rders_fmt_sig(3.1e-4) == "0.000310" && rders_fmt_sig(3.1e-6) == "3.10e-06" && rders_fmt_sig(123.456) == "123" && rders_fmt_sig(1.5) == "1.50", "rders_fmt_sig biçimleri")

# ---- QA 2026-12-10: çok küçük n / boş hücre dayanıklılığı ----
cat("\n[QA-1210 küçük n]\n")
dq3 <- data.frame(y = c(62.6, 57, 39.8), g = factor(c("a", "a", "b")))
q1 <- run("anova_oneway", dq3, list(dv = "y", factor = "g", posthoc = c("tukey", "snk", "dunnett", "bonferroni"), effect = TRUE))
check(is.null(q1$error) && any(vapply(q1$warnings, function(w) w$code == "TOO_FEW_OBS", TRUE)), "oneway sd=1: Tukey/S-N-K atlanır (uyarı), Dunnett kritik değeri çökmez")
dm <- data.frame(a = factor(c("x", "y", "x")), b = factor(c("x", "y", "y")))
q2 <- run("np_two_related", dm, list(pairs = c("a", "b"), tests = c("mcnemar", "mh")))
check(is.null(q2$error) || !grepl("koşulda", q2$error$trMessage), "np_two_related: tekil kovaryansta Stuart-Maxwell NA koşulu çökmez")

cat(sprintf("\nSonuç: %d geçti, %d kaldı\n", pass, fail))
quit(status = if (fail) 1 else 0)

