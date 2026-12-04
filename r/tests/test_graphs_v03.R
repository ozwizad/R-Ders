# Grafik ajanı testleri (v0.3): graph_qq, graph_errorbar, graph_scattermatrix.
# Çalıştırma: cd r && LC_ALL=C.UTF-8 Rscript tests/test_graphs_v03.R   (jsonlite yalnızca doğrulama için)
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("test için jsonlite gerekli")
pass <- 0; fail <- 0
check <- function(cond, label) { if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") } else { fail <<- fail + 1; cat("  FAIL ", label, "\n") } }
near <- function(a, b, tol = 1e-8) { a <- as.numeric(unlist(a)); b <- as.numeric(unlist(b)); length(a) == length(b) && all(is.finite(a)) && max(abs(a - b)) < tol }
J <- function(js) jsonlite::fromJSON(js, simplifyVector = FALSE)
run <- function(id, data, opts) J(rders_run(id, data, opts))
plots <- function(o) Filter(function(b) identical(b$type, "plot"), o$blocks)
tbl <- function(o, id) { b <- Filter(function(b) identical(b$id, id), o$blocks); if (length(b)) b[[1]] else NULL }
code_runs <- function(o, data) {
  tryCatch({ env <- new.env(); env$data <- data; grDevices::pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
    utils::capture.output(suppressWarnings(suppressMessages(eval(parse(text = o$code), env)))); TRUE },
    error = function(e) { cat("      kod hatası:", conditionMessage(e), "\n"); FALSE })
}
std_ok <- function(o) is.null(o$error) && all(c("analysis", "title", "code", "blocks", "warnings") %in% names(o)) && nzchar(o$code)

set.seed(42); n <- 150
d <- data.frame(a = rnorm(n, 50, 10), b = rexp(n, .2), u = runif(n, 2, 9), g = sample(c("K", "L", "M"), n, TRUE), h = sample(c("e", "f"), n, TRUE))
d$a[3] <- NA

# ---- Q-Q / P-P ----------------------------------------------------------------
cat("\n[graph_qq]\n")
o <- run("graph_qq", d, list(vars = c("a", "b")))
check(std_ok(o) && length(plots(o)) == 2 && identical(plots(o)[[1]]$kind, "qq"), "iki değişken -> iki qq bloğu, sözleşme anahtarları")
x <- sort(d$a[!is.na(d$a)]); qn <- stats::qqnorm(x, plot.it = FALSE); pd <- plots(o)[[1]]$data
check(near(pd$theoretical, qn$x) && near(pd$sample, qn$y), "Q-Q noktaları qqnorm ile birebir aynı (kuramsal ve gözlenen)")
q <- stats::quantile(x, c(.25, .75)); tq <- stats::qnorm(c(.25, .75)); sl <- diff(q) / diff(tq); ic <- q[[1]] - sl * tq[[1]]
rng <- range(qn$x); check(near(pd$line$x, rng) && near(pd$line$y, ic + sl * rng), "referans çizgisi qqline ile aynı")
check(length(o$warnings) >= 1 && any(vapply(o$warnings, function(w) w$code == "NA_REMOVED", TRUE)), "eksik değer uyarısı")
check(identical(plots(o)[[1]]$xLabel != "", TRUE) && nzchar(plots(o)[[1]]$yLabel), "eksen etiketleri dolu")
# detrended Q-Q
o <- run("graph_qq", d, list(vars = "a", detrend = TRUE)); pd <- plots(o)[[1]]$data
check(near(pd$sample, x - (ic + sl * qn$x)) && near(pd$line$y, c(0, 0)), "eğilimden arındırılmış Q-Q: gözlenen - referans, çizgi y = 0")
# P-P
o <- run("graph_qq", d, list(vars = "a", type = "pp")); pd <- plots(o)[[1]]$data
check(near(pd$theoretical, stats::ppoints(length(x))) && near(pd$sample, stats::pnorm(x, mean(x), stats::sd(x))), "P-P: konumlar ppoints, beklenen = pnorm(x, ort, ss)")
check(near(pd$line$x, c(0, 1)) && near(pd$line$y, c(0, 1)), "P-P köşegeni")
o <- run("graph_qq", d, list(vars = "a", type = "pp", detrend = TRUE)); pd <- plots(o)[[1]]$data
check(near(pd$sample, stats::ppoints(length(x)) - stats::pnorm(x, mean(x), stats::sd(x))), "P-P eğilimden arındırılmış")
# üstel / düzgün
xb <- sort(d$b); o <- run("graph_qq", d, list(vars = "b", dist = "exponential")); pd <- plots(o)[[1]]$data
check(near(pd$theoretical, stats::qexp(stats::ppoints(length(xb)))) && near(pd$sample, xb), "üstel Q-Q: qexp(ppoints)")
o <- run("graph_qq", d, list(vars = "b", dist = "exponential", type = "pp")); pd <- plots(o)[[1]]$data
check(near(pd$sample, stats::pexp(xb, 1 / mean(xb))), "üstel P-P: pexp(x, 1/ort)")
xu <- sort(d$u); o <- run("graph_qq", d, list(vars = "u", dist = "uniform", type = "pp")); pd <- plots(o)[[1]]$data
check(near(pd$sample, stats::punif(xu, min(xu), max(xu))), "düzgün P-P: punif(x, min, maks)")
o <- run("graph_qq", d, list(vars = "u", dist = "uniform")); pd <- plots(o)[[1]]$data
check(near(pd$theoretical, stats::qunif(stats::ppoints(length(xu)))), "düzgün Q-Q kuramsal kuantiller")
# oran tahmini
nb <- length(xu); o <- run("graph_qq", d, list(vars = "u", prop = "blom")); pd <- plots(o)[[1]]$data
check(near(pd$theoretical, stats::qnorm((seq_len(nb) - 3/8) / (nb + 1/4))), "Blom oran tahmini")
for (pr in c("rankit", "tukey", "vdw")) { o <- run("graph_qq", d, list(vars = "u", prop = pr)); check(is.null(o$error), paste("oran tahmini", pr, "çalışır")) }
# hatalar
dn <- d; dn$b[1] <- -1
o <- run("graph_qq", dn, list(vars = "b", dist = "exponential")); check(!is.null(o$error) && identical(o$error$code, "BAD_OPTION") && nzchar(o$error$trMessage), "negatif değerle üstel dağılım -> Türkçe hata")
o <- run("graph_qq", data.frame(z = rep(3, 10)), list(vars = "z")); check(!is.null(o$error) && identical(o$error$code, "TOO_FEW_OBS"), "sabit değişken tek başına -> hata")
o <- run("graph_qq", d, list(vars = c("a", "g"))); check(!is.null(o$error) && identical(o$error$code, "NON_NUMERIC"), "kategorik değişken -> NON_NUMERIC")
o <- run("graph_qq", data.frame(z = c(1, 2), y = c(1, 5)), list(vars = "z")); check(!is.null(o$error), "2 gözlem -> hata")
o <- run("graph_qq", data.frame(z = rep(3, 10), y = rnorm(10)), list(vars = c("z", "y"))); check(is.null(o$error) && length(plots(o)) == 1 && any(vapply(o$warnings, function(w) w$code == "CONSTANT", TRUE)), "sabit değişken atlanır, diğeri çizilir (CONSTANT uyarısı)")
o <- run("graph_qq", d, list(vars = "a", dist = "gamma")); check(!is.null(o$error) && identical(o$error$code, "BAD_OPTION"), "geçersiz dağılım -> BAD_OPTION")
big <- data.frame(z = rnorm(5000)); o <- run("graph_qq", big, list(vars = "z")); check(length(plots(o)[[1]]$data$sample) <= 2000, "nokta sayısı <= 2000")
for (opt in list(list(vars = "a"), list(vars = "a", type = "pp", detrend = TRUE), list(vars = "b", dist = "exponential", detrend = TRUE), list(vars = "u", dist = "uniform", type = "pp"), list(vars = "u", dist = "uniform", prop = "blom"))) {
  o <- run("graph_qq", d, opt); check(code_runs(o, d), paste("üretilen kod çalışır:", paste(names(opt), unlist(opt), sep = "=", collapse = ",")))
}

# ---- Hata çubuğu --------------------------------------------------------------
cat("\n[graph_errorbar]\n")
d$y <- d$a + ifelse(d$g == "L", 6, 0) + ifelse(d$h == "f", 3, 0)
o <- run("graph_errorbar", d, list(x = "g", y = "y", level = 90))
p <- plots(o)[[1]]; pd <- p$data
check(std_ok(o) && identical(p$kind, "errorbar") && length(pd$series) == 1 && length(pd$categories) == 3, "sözleşme: kind=errorbar, categories + series")
okc <- !is.na(d$y); cis <- lapply(c("K", "L", "M"), function(l) stats::t.test(d$y[okc & d$g == l], conf.level = .90)$conf.int)
check(near(unlist(pd$series[[1]]$lower), sapply(cis, `[`, 1)) && near(unlist(pd$series[[1]]$upper), sapply(cis, `[`, 2)), "%90 GA sınırları t.test ile aynı")
check(near(unlist(pd$series[[1]]$mean), tapply(d$y[okc], d$g[okc], mean)), "ortalamalar")
check(grepl("90", pd$note), "not düzeyi yazıyor")
tb <- tbl(o, "errorbar_stats"); check(!is.null(tb) && length(tb$rows) == 3, "istatistik tablosu 3 satır")
o <- run("graph_errorbar", d, list(x = "g", y = "y")); cis <- lapply(c("K", "L", "M"), function(l) stats::t.test(d$y[okc & d$g == l])$conf.int)
check(near(unlist(plots(o)[[1]]$data$series[[1]]$lower), sapply(cis, `[`, 1)), "varsayılan %95 GA t.test ile aynı")
o <- run("graph_errorbar", d, list(x = "g", y = "y", group = "h", stat = "ci")); pd <- plots(o)[[1]]$data
check(length(pd$series) == 2 && identical(vapply(pd$series, function(s) s$name, ""), c("e", "f")), "grup -> iki seri")
ci_ef <- stats::t.test(d$y[okc & d$g == "L" & d$h == "f"])$conf.int
check(near(pd$series[[2]]$lower[[2]], ci_ef[1]) && near(pd$series[[2]]$upper[[2]], ci_ef[2]), "grup x kategori hücresi GA t.test ile aynı")
o <- run("graph_errorbar", d, list(x = "g", y = "y", stat = "se", mult = 2)); pd <- plots(o)[[1]]$data
mm <- tapply(d$y[okc], d$g[okc], mean); se <- tapply(d$y[okc], d$g[okc], function(v) stats::sd(v) / sqrt(length(v)))
check(near(unlist(pd$series[[1]]$lower), mm - 2 * se) && near(unlist(pd$series[[1]]$upper), mm + 2 * se), "ort ± 2 SH")
o <- run("graph_errorbar", d, list(x = "g", y = "y", stat = "sd", mult = 1)); pd <- plots(o)[[1]]$data
ss <- tapply(d$y[okc], d$g[okc], stats::sd); check(near(unlist(pd$series[[1]]$upper), mm + ss), "ort ± 1 SS")
dd <- data.frame(x = c("a", "a", "b"), y = c(1, 3, 5)); o <- run("graph_errorbar", dd, list(x = "x", y = "y"))
pd <- plots(o)[[1]]$data; check(is.null(o$error) && is.null(pd$series[[1]]$lower[[2]]) && near(pd$series[[1]]$mean[[2]], 5), "n = 1 hücresinde çubuk yok (null), ortalama var")
o <- run("graph_errorbar", d, list(x = "g", y = "y", level = 150)); check(!is.null(o$error) && identical(o$error$code, "BAD_OPTION"), "geçersiz düzey -> BAD_OPTION")
o <- run("graph_errorbar", d, list(x = "g", y = "h")); check(!is.null(o$error) && identical(o$error$code, "NON_NUMERIC"), "kategorik Y -> NON_NUMERIC")
o <- run("graph_errorbar", d, list(x = "g")); check(!is.null(o$error), "Y eksik -> hata")
for (opt in list(list(x = "g", y = "y"), list(x = "g", y = "y", group = "h", stat = "se"), list(x = "g", y = "y", stat = "sd", mult = 1))) check(code_runs(run("graph_errorbar", d, opt), d), paste("üretilen kod çalışır:", if (is.null(opt$stat)) "ci" else opt$stat))

# ---- Matris saçılım -----------------------------------------------------------
cat("\n[graph_scattermatrix]\n")
d$c <- d$a * 2 + rnorm(n)
o <- run("graph_scattermatrix", d, list(vars = c("a", "b", "c"))); p <- plots(o)[[1]]; pd <- p$data
ok <- stats::complete.cases(d[, c("a", "b", "c")])
check(std_ok(o) && identical(p$kind, "scattermatrix") && identical(unlist(pd$vars), c("a", "b", "c")) && length(pd$data) == 3, "sözleşme: kind=scattermatrix, vars + data")
check(near(pd$data[[1]], d$a[ok]) && near(pd$data[[3]], d$c[ok]), "sütun verileri eksiksiz gözlemlerle aynı")
check(any(vapply(o$warnings, function(w) w$code == "NA_REMOVED", TRUE)), "eksik değer uyarısı")
o <- run("graph_scattermatrix", d, list(vars = c("a", "b", "u", "c", "y", "a")))
check(!is.null(o$error) || length(plots(o)[[1]]$data$vars) <= 6, "6 değişken sınırı")
o <- run("graph_scattermatrix", cbind(d, e = d$a, f = d$b), list(vars = c("a", "b", "u", "c", "y", "e", "f"))); check(!is.null(o$error), "7 değişken -> hata")
o <- run("graph_scattermatrix", d, list(vars = "a")); check(!is.null(o$error), "tek değişken -> hata")
big <- data.frame(p = rnorm(5000), q = rnorm(5000)); o <- run("graph_scattermatrix", big, list(vars = c("p", "q"))); check(length(plots(o)[[1]]$data$data[[1]]) <= 2000, "nokta sayısı <= 2000")
check(code_runs(run("graph_scattermatrix", d, list(vars = c("a", "b", "c"))), d), "üretilen kod çalışır")

# ---- genel --------------------------------------------------------------------
cat("\n[genel]\n")
kat <- jsonlite::fromJSON(file.path(dirname(root), "shared", "katalog.json"), simplifyVector = FALSE)
for (id in c("graph_qq", "graph_errorbar", "graph_scattermatrix")) {
  check(exists(paste0("rders_", id), mode = "function") && !is.null(kat$analyses[[id]]) && id %in% unlist(kat$menus[[which(vapply(kat$menus, function(m) m$id, "") == "grafik")]]$items), paste(id, "katalogda ve menüde"))
  ok <- TRUE; for (opt in kat$analyses[[id]]$options) if (opt$type == "enum") ok <- ok && opt$default %in% vapply(opt$choices, function(z) z[[1]], "")
  check(ok, paste(id, "katalog varsayılanları geçerli"))
}
cat(sprintf("\nSONUÇ: %d geçti, %d başarısız\n", pass, fail))
if (fail > 0) quit(status = 1)
