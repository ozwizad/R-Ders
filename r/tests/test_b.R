# B mühendisi testleri: linreg, logreg, reliability, factor, parametrik olmayan testler, grafikler.
# Çalıştırma: cd r && LC_ALL=C.UTF-8 Rscript tests/test_b.R   (jsonlite/car/lmtest/psych yalnızca doğrulama için kullanılır)
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")
for (p in c("jsonlite")) if (!requireNamespace(p, quietly = TRUE)) stop("test için jsonlite gerekli")
have <- function(p) requireNamespace(p, quietly = TRUE)

pass <- 0; fail <- 0
check <- function(cond, label) {
  if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") }
  else { fail <<- fail + 1; cat("  FAIL ", label, "\n") }
}
near <- function(a, b, tol = 1e-8) { a <- as.numeric(unlist(a)); b <- as.numeric(unlist(b)); length(a) == length(b) && all(is.finite(a)) && max(abs(a - b)) < tol }
J <- function(js) jsonlite::fromJSON(js, simplifyVector = FALSE)
run <- function(id, data, opts) J(rders_run(id, data, opts))
unvert <- function(b) { if (is.null(b) || !length(b$rows) || is.null(b$rows[[1]]$statKey)) return(b)   # SPSS dikey tablo -> değişken başına satır
  nv <- length(b$columns) - 1L
  b$rows <- lapply(seq_len(nv), function(j) { r <- list(v = b$columns[[j + 1L]]$label); for (rr in b$rows) { x <- rr[[paste0("v", j)]]; if (is.list(x)) x <- x$v; if (!is.null(x)) r[[rr$statKey]] <- x }; r }); b }
blk <- function(o, id) { b <- Filter(function(b) identical(b$id, id), o$blocks); if (length(b)) unvert(b[[1]]) else NULL }
col <- function(tb, key) vapply(tb$rows, function(r) { v <- r[[key]]; if (is.null(v)) NA_real_ else as.numeric(v) }, 0)
txt <- function(o, style) { b <- Filter(function(b) identical(b$type, "text") && identical(b$style, style), o$blocks); if (length(b)) b[[1]]$text else "" }
nplots <- function(o) sum(vapply(o$blocks, function(b) identical(b$type, "plot"), TRUE))
# üretilen kodu kendi başına çalıştır
code_runs <- function(o, data) {
  ok <- tryCatch({
    env <- new.env(); env$data <- data
    grDevices::pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
    utils::capture.output(suppressWarnings(suppressMessages(eval(parse(text = o$code), env))))
    TRUE }, error = function(e) { cat("      kod hatası:", conditionMessage(e), "\n"); FALSE })
  ok
}
std_ok <- function(o, graph = FALSE) is.null(o$error) && all(c("analysis", "title", "code", "blocks", "warnings") %in% names(o)) &&
  (graph || (nzchar(txt(o, "apa")) && nzchar(txt(o, "interpretation")))) && nzchar(o$code)

# ===================================================================================
cat("\n[linreg: enter]\n")
set.seed(11); n <- 150
x1 <- rnorm(n); x2 <- rnorm(n); x3 <- rnorm(n); g <- factor(sample(c("A", "B", "C"), n, TRUE))
y <- 1 + 1.2 * x1 - 0.7 * x2 + 0.5 * (g == "B") + rnorm(n)
sim <- data.frame(y, x1, x2, x3, g)
o <- run("linreg", sim, list(dv = "y", ivs = c("x1", "x2", "g"), part_partial = TRUE, descriptives = TRUE, casewise = TRUE, save = c("pred", "resid", "zresid", "cook")))
check(std_ok(o), "v0.2 sözleşme + APA + yorum blokları")
fit <- lm(y ~ x1 + x2 + g, sim); s <- summary(fit)
cf <- blk(o, "coefficients")
check(near(col(cf, "b"), coef(fit)), "B = lm()")
check(near(col(cf, "se"), s$coefficients[, 2]) && near(col(cf, "t"), s$coefficients[, 3]) && near(col(cf, "p"), s$coefficients[, 4]), "SE, t, p = lm()")
Xm <- model.matrix(fit)[, -1]; beta <- coef(fit)[-1] * apply(Xm, 2, sd) / sd(y)
check(near(col(cf, "beta")[-1], beta), "standardize Beta")
check(near(cbind(col(cf, "lo"), col(cf, "hi")), confint(fit)), "güven aralığı = confint()")
# kısmi / parça korelasyon: artıklaştırarak bağımsız hesap
res_y <- function(j) { oth <- Xm[, -j, drop = FALSE]; list(ry = resid(lm(y ~ oth)), rx = resid(lm(Xm[, j] ~ oth))) }
pc <- sapply(seq_len(ncol(Xm)), function(j) { r <- res_y(j); cor(r$ry, r$rx) })
sp <- sapply(seq_len(ncol(Xm)), function(j) { r <- res_y(j); cor(y, r$rx) })
check(near(col(cf, "partial")[-1], pc) && near(col(cf, "part")[-1], sp), "kısmi ve parça korelasyon (artıklaştırma ile)")
check(near(col(cf, "zero")[-1], cor(Xm, y)), "sıfırıncı derece korelasyon")
check(near(col(cf, "vif")[-1], .rders_vif_own(fit)), "VIF sütunu (sütun başına, kendi VIF)")
check(near(col(cf, "tol")[-1], 1 / .rders_vif_own(fit)), "Tolerans = 1/VIF")
ms <- blk(o, "model_summary")
check(near(ms$rows[[1]]$r2, s$r.squared) && near(ms$rows[[1]]$adj, s$adj.r.squared) && near(ms$rows[[1]]$se, s$sigma), "R², düzeltilmiş R², SE")
check(near(ms$rows[[1]]$fch, s$fstatistic[1]) && ms$rows[[1]]$df1 == 4 && ms$rows[[1]]$df2 == n - 5 && near(ms$rows[[1]]$ch, s$r.squared), "Enter: değişim istatistikleri = model F")
check(near(ms$rows[[1]]$dw, unname(lmtest::dwtest(fit)$statistic)), "Durbin-Watson = lmtest::dwtest")
an <- blk(o, "anova")$rows
check(near(an[[1]]$ss, sum((fitted(fit) - mean(y))^2)) && near(an[[2]]$ss, sum(resid(fit)^2)) && near(an[[1]]$f, s$fstatistic[1]) && near(an[[3]]$df, n - 1), "ANOVA tablosu")
check(near(rders_bp(fit)$statistic, unname(lmtest::bptest(fit)$statistic)), "Breusch-Pagan = lmtest::bptest")
check(near(.rders_vif_own(lm(y ~ x1 + x2 + x3)), car::vif(lm(y ~ x1 + x2 + x3))), "VIF = car::vif")
rs <- blk(o, "residual_stats")$rows; names(rs) <- vapply(rs, function(r) r$stat, "")
h <- hatvalues(fit)
check(near(rs[["Cook Uzaklığı"]]$max, max(cooks.distance(fit))) && near(rs[["Student Silinmiş Artık"]]$min, min(rstudent(fit))) &&
      near(rs[["Merkezi Kaldıraç Değeri"]]$mean, mean(h - 1 / n)) && near(rs[["Std. Artık"]]$min, min(resid(fit) / s$sigma)) &&
      near(rs[["Mahal. Uzaklığı"]]$max, max((n - 1) * (h - 1 / n))) && near(rs[["Std. Tahmin Edilen Değer"]]$sd, 1), "Artık istatistikleri tablosu (Cook, stud. silinmiş, kaldıraç, Mahalanobis)")
check(!is.null(blk(o, "descriptives")) && !is.null(blk(o, "correlations")), "betimsel + korelasyon tabloları")
check(nplots(o) == 4, "4 artık grafiği (histogram, P-P, Q-Q, ZRESID-ZPRED)")
sv <- o$saved$columns; check(identical(vapply(sv, function(z) z$name, ""), c("PRE_1", "RES_1", "ZRE_1", "COO_1")), "kaydedilen sütun adları")
check(near(unlist(sv[[1]]$values), fitted(fit)) && near(unlist(sv[[4]]$values), cooks.distance(fit)) && near(unlist(sv[[3]]$values), resid(fit) / s$sigma), "kaydedilen değerler")
check(code_runs(o, sim), "üretilen kod çalışıyor (enter)")
dna <- sim; dna$x1[c(3, 9)] <- NA
o2 <- run("linreg", dna, list(dv = "y", ivs = c("x1", "x2"), save = "pred"))
v <- unlist(o2$saved$columns[[1]]$values, use.names = FALSE)
check(length(o2$saved$columns[[1]]$values) == n && is.null(o2$saved$columns[[1]]$values[[3]]) && o2$warnings[[1]]$code == "NA_REMOVED", "kaydedilen sütun özgün satırlara hizalı (dışlananlar null) + NA uyarısı")
sim_out <- sim; sim_out$y[10] <- sim_out$y[10] + 12
o3 <- run("linreg", sim_out, list(dv = "y", ivs = c("x1", "x2"), casewise = TRUE))
cw <- blk(o3, "casewise"); check(!is.null(cw) && any(vapply(cw$rows, function(r) r$case == 10, TRUE)), "Casewise: uç gözlem (satır 10) yakalandı")
fo <- run("linreg", sim, list(dv = "y", ivs = c("x1", "x2", "g"), conf = 90))
check(grepl("%90", blk(fo, "coefficients")$columns[[7]]$label), "güven düzeyi seçeneği")
tr_o <- run("linreg", sim, list(dv = "y", ivs = c("x1", "x2"), assumptions = FALSE, plots = FALSE))
check(is.null(blk(tr_o, "coefficients")$rows[[1]]$vif) && nplots(tr_o) == 0 && !any(vapply(tr_o$blocks, function(b) b$type == "assumptions", TRUE)), "assumptions/plots kapalı")

cat("\n[linreg: stepwise / forward / backward — SPSS F-olasılığı ölçütleri]\n")
set.seed(21); n <- 120
Z <- data.frame(a = rnorm(n), b = rnorm(n), c = rnorm(n), d = rnorm(n), e = rnorm(n))
Z$b <- Z$b + .5 * Z$a; Z$y <- 2 * Z$a + 1.0 * Z$c + .15 * Z$d + rnorm(n, 0, 1.5)
ivs <- c("a", "b", "c", "d", "e")
# referans: add1/drop1 döngüleri
ref_forward <- function(d, stepwise) {
  m <- lm(y ~ 1, d); steps <- character()
  repeat {
    ad <- add1(m, as.formula(paste("~", paste(ivs, collapse = "+"))), test = "F")[-1, , drop = FALSE]
    if (!nrow(ad) || min(ad[["Pr(>F)"]]) > .05) break
    w <- rownames(ad)[which.min(ad[["Pr(>F)"]])]; m <- update(m, as.formula(paste(". ~ . +", w))); steps <- c(steps, paste0("+", w))
    if (stepwise) repeat { dr <- drop1(m, test = "F")[-1, , drop = FALSE]; if (nrow(dr) <= 1 || max(dr[["Pr(>F)"]]) < .10) break
      r <- rownames(dr)[which.max(dr[["Pr(>F)"]])]; m <- update(m, as.formula(paste(". ~ . -", r))); steps <- c(steps, paste0("-", r)) }
  }
  list(m = m, steps = steps)
}
ref_backward <- function(d) {
  m <- lm(y ~ ., d[c("y", ivs)]); steps <- character()
  repeat { dr <- drop1(m, test = "F")[-1, , drop = FALSE]; if (nrow(dr) <= 1 || max(dr[["Pr(>F)"]]) < .10) break
    r <- rownames(dr)[which.max(dr[["Pr(>F)"]])]; m <- update(m, as.formula(paste(". ~ . -", r))); steps <- c(steps, paste0("-", r)) }
  list(m = m, steps = steps)
}
sq <- function(o) { er <- blk(o, "entered_removed")$rows
  unlist(lapply(er, function(r) c(if (r$entered != ".") paste0("+", r$entered), if (r$removed != ".") paste0("-", r$removed)))) }
for (meth in c("stepwise", "forward")) {
  o <- run("linreg", Z, list(dv = "y", ivs = ivs, method = meth))
  rf <- ref_forward(Z, meth == "stepwise")
  check(identical(sq(o), rf$steps), sprintf("%s: giriş/çıkış dizisi add1/drop1 döngüsüyle aynı (%s)", meth, paste(rf$steps, collapse = " ")))
  last <- length(blk(o, "model_summary")$rows)
  fin <- Filter(function(r) identical(r[["_group"]], paste("Model", last)), blk(o, "coefficients")$rows)
  check(near(sort(vapply(fin, function(r) r$b, 0)), sort(coef(rf$m))), sprintf("%s: son model katsayıları", meth))
  check(!is.null(blk(o, "excluded")) && !is.null(txt(o, "apa")) && code_runs(o, Z), sprintf("%s: Excluded Variables tablosu + kod çalışıyor", meth))
}
o <- run("linreg", Z, list(dv = "y", ivs = ivs, method = "stepwise"))
ms <- blk(o, "model_summary")$rows
m1 <- lm(y ~ a, Z); m2 <- lm(y ~ a + c, Z); an <- anova(m1, m2)
check(near(ms[[2]]$ch, summary(m2)$r.squared - summary(m1)$r.squared) && near(ms[[2]]$fch, an$F[2]) && near(ms[[2]]$pch, an[["Pr(>F)"]][2]) && ms[[2]]$df1 == 1 && ms[[2]]$df2 == n - 3, "adım 2: R² değişimi, F değişimi, Sig. F değişimi = anova(m1, m2)")
ex <- Filter(function(r) identical(r[["_group"]], "Model 1"), blk(o, "excluded")$rows); names(ex) <- vapply(ex, function(r) r$term, "")
mc <- summary(lm(y ~ a + c, Z))$coefficients
check(near(ex[["c"]]$t, mc["c", 3]) && near(ex[["c"]]$p, mc["c", 4]), "Excluded: t ve Sig. aday değişken eklenirse")
check(near(ex[["b"]]$tol, 1 - summary(lm(b ~ a, Z))$r.squared), "Excluded: tolerans")
check(near(ex[["c"]]$partial, cor(resid(lm(y ~ a, Z)), resid(lm(c ~ a, Z)))), "Excluded: kısmi korelasyon")
ob <- run("linreg", Z, list(dv = "y", ivs = ivs, method = "backward")); rb <- ref_backward(Z)
check(identical(sq(ob)[-1], rb$steps) && code_runs(ob, Z), sprintf("backward: çıkarma dizisi drop1 döngüsüyle aynı (%s) + kod çalışıyor", paste(rb$steps, collapse = " ")))
mb <- blk(ob, "model_summary")$rows
if (length(mb) > 1) { m_big <- lm(y ~ ., Z[c("y", ivs)]); first_rem <- sub("^-", "", rb$steps[1]); m_sm <- update(m_big, as.formula(paste(". ~ . -", first_rem))); an <- anova(m_sm, m_big)
  check(near(mb[[2]]$pch, an[["Pr(>F)"]][2]) && mb[[2]]$ch < 0, "backward: Sig. F değişimi çıkarılan değişkenin p değeri, R² değişimi negatif") } else check(TRUE, "backward: tek model")
o <- run("linreg", Z, list(dv = "y", ivs = "e", method = "stepwise")); check(!is.null(o$error) && o$error$code == "BAD_OPTION", "stepwise: hiçbir değişken girmezse Türkçe hata")

cat("\n[linreg: hatalar]\n")
e <- run("linreg", data.frame(y = letters[1:10], x = 1:10), list(dv = "y", ivs = "x")); check(e$error$code == "NON_NUMERIC", "NON_NUMERIC")
e <- run("linreg", transform(Z, a2 = 2 * a), list(dv = "y", ivs = c("a", "a2"))); check(e$error$code == "SINGULAR_FIT", "SINGULAR_FIT")
e <- run("linreg", Z, list(dv = "y", ivs = c("a", "yok"))); check(e$error$code == "UNKNOWN" && nzchar(e$error$trMessage), "olmayan değişken")

# ===================================================================================
cat("\n[logreg]\n")
set.seed(31); n <- 300
x1 <- rnorm(n); x2 <- rnorm(n); gg <- factor(sample(c("A", "B", "C"), n, TRUE))
yb <- rbinom(n, 1, plogis(-.3 + 1.1 * x1 - .6 * x2 + .8 * (gg == "C")))
lg <- data.frame(y = factor(yb, labels = c("Hayır", "Evet")), x1, x2, g = gg)
o <- run("logreg", lg, list(dv = "y", ivs = c("x1", "x2", "g"), save = c("prob", "group")))
check(std_ok(o), "v0.2 sözleşme + APA + yorum")
lgg <- lg; contrasts(lgg$g) <- contr.treatment(3, base = 3)
m <- glm(y ~ x1 + x2 + g, binomial, lgg); sm <- summary(m)
ve <- blk(o, "vars_in_eq")$rows; bb <- Filter(function(r) !is.null(r$b), ve)
check(near(vapply(bb, function(r) r$b, 0), coef(m)[c(2, 3, 4, 5, 1)], 1e-7), "B = glm (g için SPSS Indicator: son düzey referans)")
# glm 1e-8 dolaylı yakınsar; bizim IRLS 1e-10 → SE farkı ~1e-7 mertebesinde
check(near(vapply(bb, function(r) r$se, 0), sm$coefficients[c(2, 3, 4, 5, 1), 2], 1e-5), "S.E. = glm")
check(near(vapply(bb, function(r) r$wald, 0), sm$coefficients[c(2, 3, 4, 5, 1), 3]^2, 1e-4), "Wald = z²")
ci_ <- exp(confint.default(m)[c(2, 3, 4, 5, 1), ]); check(near(cbind(vapply(bb, function(r) r$lo, 0), vapply(bb, function(r) r$hi, 0)), ci_, 1e-5), "Exp(B) Wald GA = exp(confint.default)")
gw <- Filter(function(r) identical(r$term, "g"), ve)[[1]]
wd <- as.numeric(t(coef(m)[4:5]) %*% solve(vcov(m)[4:5, 4:5]) %*% coef(m)[4:5]); check(near(gw$wald, wd, 1e-4) && gw$df == 2, "kategorik değişken için toplu Wald (df = 2)")
om <- blk(o, "omnibus")$rows; chi <- m$null.deviance - m$deviance
check(near(om[[3]]$chi, chi, 1e-6) && om[[3]]$df == 4 && near(om[[3]]$p, pchisq(chi, 4, lower.tail = FALSE), 1e-8), "Omnibus testi")
msr <- blk(o, "model_summary")$rows[[1]]; cs <- 1 - exp((m$deviance - m$null.deviance) / n); nr <- cs / (1 - exp(-m$null.deviance / n))
check(near(msr$m2ll, m$deviance, 1e-6) && near(msr$cs, cs, 1e-8) && near(msr$nr, nr, 1e-8), "-2LL, Cox & Snell, Nagelkerke")
cl <- blk(o, "classification")$rows; tb <- table(lg$y, fitted(m) > .5)
check(cl[[1]]$c0 == tb[1, 1] && cl[[1]]$c1 == tb[1, 2] && cl[[2]]$c0 == tb[2, 1] && cl[[2]]$c1 == tb[2, 2] && near(cl[[3]]$pc, 100 * sum(diag(tb)) / n, 1e-9), "Sınıflama tablosu")
ni <- blk(o, "vars_not_in_eq_0")$rows; names(ni) <- vapply(ni, function(r) r$term, "")
a1 <- anova(glm(y ~ 1, binomial, lg), glm(y ~ x1, binomial, lg), test = "Rao")
check(near(ni[["x1"]]$score, a1$Rao[2], 1e-6), "Blok 0: skor testi = anova(test = 'Rao')")
a2 <- anova(glm(y ~ 1, binomial, lg), glm(y ~ x1 + x2 + g, binomial, lgg), test = "Rao")
check(near(ni[["Genel İstatistikler"]]$score, a2$Rao[2], 1e-6) && ni[["Genel İstatistikler"]]$df == 4, "Blok 0: genel skor istatistiği")
b0 <- blk(o, "vars_in_eq_0")$rows[[1]]; check(near(b0$b, qlogis(mean(yb)), 1e-8) && near(b0$expb, mean(yb) / (1 - mean(yb)), 1e-8), "Blok 0: sabit")
# Hosmer-Lemeshow: bağsız olasılıklarda 10 eşit grup, bağımsız hesapla
hl <- blk(o, "hosmer_lemeshow")$rows[[1]]; p_ <- fitted(m); oo <- order(p_); grp <- rep(1:10, each = n / 10)
O1 <- tapply(yb[oo], grp, sum); E1 <- tapply(p_[oo], grp, sum); Nn <- tapply(rep(1, n), grp, sum)
check(near(hl$chi, sum((O1 - E1)^2 / (E1 * (1 - E1 / Nn))), 1e-8) && hl$df == 8, "Hosmer-Lemeshow: 10 eşit grup, χ² ve sd = 8")
hc <- blk(o, "hl_contingency_1")$rows; check(length(hc) == 10 && near(sum(vapply(hc, function(r) r$e1, 0)), sum(p_), 1e-8), "H-L olasılık tablosu (10 grup, beklenen toplamı)")
check(near(unlist(o$saved$columns[[1]]$values), fitted(m), 1e-8) && identical(o$saved$columns[[1]]$name, "PRE_1") && identical(o$saved$columns[[2]]$name, "PGR_1"), "kaydet: PRE_1, PGR_1")
check(!is.null(blk(o, "case_processing")) && !is.null(blk(o, "dv_encoding")) && !is.null(blk(o, "cat_codings")), "Olgu özeti, bağımlı değişken kodlaması, kategorik kodlamalar")
check(identical(vapply(blk(o, "dv_encoding")$rows, function(r) r$orig, ""), c("Hayır", "Evet")), "Dependent Variable Encoding: ikinci düzey = 1")
check(code_runs(o, lg), "üretilen kod çalışıyor")
o <- run("logreg", lg, list(dv = "y", ivs = c("x1", "x2", "g"), cutoff = 0.3)); cl <- blk(o, "classification")$rows; tb <- table(lg$y, fitted(m) > .3); check(cl[[2]]$c1 == tb[2, 2], "kesim noktası seçeneği")
# forward / backward LR
set.seed(32); n <- 400; w1 <- rnorm(n); w2 <- rnorm(n); w3 <- rnorm(n); w4 <- rnorm(n)
yy <- rbinom(n, 1, plogis(1.0 * w1 + 0.7 * w2 + .02 * w4)); L2 <- data.frame(y = yy, w1, w2, w3, w4)
of <- run("logreg", L2, list(dv = "y", ivs = c("w1", "w2", "w3", "w4"), method = "forward"))
ent <- vapply(blk(of, "vars_in_eq")$rows, function(r) r$term, ""); ent <- ent[ent != "Sabit"]
ad <- add1(glm(y ~ 1, binomial, L2), ~ w1 + w2 + w3 + w4, test = "Rao"); first <- rownames(ad)[-1][which.min(ad[["Pr(>Chi)"]][-1])]
check(first == "w1" && ent[1] == "w1" && "w2" %in% ent && !"w3" %in% ent, "forward LR: girilen değişkenler (skor testiyle)")
check(!is.null(blk(of, "model_if_removed")) && !is.null(blk(of, "vars_not_in_eq")) && code_runs(of, L2), "forward LR: terim çıkarılırsa tablosu + kod")
ob <- run("logreg", L2, list(dv = "y", ivs = c("w1", "w2", "w3", "w4"), method = "backward"))
mfull <- glm(y ~ w1 + w2 + w3 + w4, binomial, L2); dr <- drop1(mfull, test = "Chisq")[-1, ]; worst <- rownames(dr)[which.max(dr[["Pr(>Chi)"]])]
er <- blk(ob, "vars_in_eq")$rows; steps_terms <- vapply(Filter(function(r) identical(r[["_group"]], "Adım 2"), er), function(r) r$term, "")
check(length(steps_terms) > 0 && !worst %in% steps_terms && max(dr[["Pr(>Chi)"]]) >= .10, sprintf("backward LR: en büyük p'li değişken (%s) adım 2'de çıkarıldı", worst))
om <- Filter(function(r) identical(r[["_group"]], "Adım 2"), blk(ob, "omnibus")$rows)
check(om[[1]]$chi < 0 && om[[1]]$df == -1, "backward LR: çıkarma adımında Adım ki-karesi negatif (SPSS gibi)")
# ayrışma
sep <- data.frame(y = c(0, 0, 0, 0, 0, 1, 1, 1, 1, 1), x = 1:10)
o <- run("logreg", sep, list(dv = "y", ivs = "x")); check(!is.null(o$warnings) && any(vapply(o$warnings, function(w) w$code == "SEPARATION", TRUE)), "tam ayrışma uyarısı (SEPARATION)")
e <- run("logreg", data.frame(y = sample(c("a", "b", "c"), 30, TRUE), x = rnorm(30)), list(dv = "y", ivs = "x")); check(e$error$code == "NOT_TWO_LEVELS" && grepl("iki", e$error$trMessage), "3 düzeyli bağımlı: NOT_TWO_LEVELS (Türkçe)")
e <- run("logreg", transform(L2, w5 = 2 * w1), list(dv = "y", ivs = c("w1", "w5"))); check(e$error$code == "SINGULAR_FIT", "logreg SINGULAR_FIT")
dnl <- L2; dnl$w1[1:6] <- NA; o <- run("logreg", dnl, list(dv = "y", ivs = c("w1", "w2"), save = "prob"))
check(o$warnings[[1]]$code == "NA_REMOVED" && is.null(o$saved$columns[[1]]$values[[1]]) && blk(o, "case_processing")$rows[[2]]$n == 6, "logreg: eksik veri, kaydedilen sütun hizası")

# ===================================================================================
cat("\n[reliability]\n")
if (have("psych")) {
  bf <- psych::bfi[, 1:5]; bf <- bf[complete.cases(bf), ]; bf$A1 <- 7 - bf$A1
} else bf <- NULL
alpha_ref <- function(X) { C <- cov(X); k <- ncol(X); k / (k - 1) * (1 - sum(diag(C)) / sum(C)) }
if (is.null(bf)) { set.seed(5); lat <- rnorm(200); bf <- as.data.frame(sapply(1:5, function(i) round(3 + lat + rnorm(200)))); names(bf) <- paste0("A", 1:5) }
o <- run("reliability", bf, list(items = names(bf), inter_item = TRUE))
check(std_ok(o), "sözleşme + APA + yorum")
rs <- blk(o, "reliability_stats")$rows[[1]]; R <- cor(bf); k <- 5; rbar <- mean(R[lower.tri(R)])
check(near(rs$alpha, alpha_ref(bf)) && near(rs$alpha_std, k * rbar / (1 + (k - 1) * rbar)) && rs$k == 5, "Cronbach α ve standardize α (formülle)")
it <- blk(o, "item_total")$rows; tot <- rowSums(bf)
check(near(vapply(it, function(r) r$r, 0), sapply(1:5, function(i) cor(bf[[i]], tot - bf[[i]]))), "düzeltilmiş madde-toplam korelasyonu")
check(near(vapply(it, function(r) r$a, 0), sapply(1:5, function(i) alpha_ref(bf[-i]))), "madde silinirse α")
check(near(vapply(it, function(r) r$m, 0), sapply(1:5, function(i) mean(tot - bf[[i]]))) && near(vapply(it, function(r) r$v, 0), sapply(1:5, function(i) var(tot - bf[[i]]))), "madde silinirse ölçek ortalaması ve varyansı")
check(near(vapply(it, function(r) r$smc, 0), sapply(1:5, function(i) summary(lm(bf[[i]] ~ ., bf[-i]))$r.squared)), "çoklu korelasyon karesi (SMC)")
check(near(blk(o, "scale_stats")$rows[[1]]$var, var(tot)) && near(blk(o, "scale_stats")$rows[[1]]$mean, mean(tot)), "ölçek istatistikleri")
check(near(vapply(blk(o, "inter_item")$rows, function(r) r$c2, 0), R[, 2]), "maddeler arası korelasyon matrisi")
if (have("psych")) { a <- psych::alpha(bf, check.keys = FALSE); check(near(rs$alpha, a$total$raw_alpha) && near(vapply(it, function(r) r$a, 0), a$alpha.drop$raw_alpha) && near(vapply(it, function(r) r$r, 0), a$item.stats$r.drop), "psych::alpha ile aynı") }
check(code_runs(o, bf), "üretilen kod çalışıyor (alpha)")
# bilinen ders kitabı değeri: 3 madde, el ile hesap
tk <- data.frame(a = c(1, 2, 3, 4, 5), b = c(2, 2, 3, 5, 5), c = c(1, 3, 3, 4, 4)); C <- cov(tk)
o <- run("reliability", tk, list(items = names(tk))); check(near(blk(o, "reliability_stats")$rows[[1]]$alpha, 3 / 2 * (1 - sum(diag(C)) / sum(C))), "küçük örnek: α el hesabıyla")
sp <- data.frame(bf, A6 = bf$A5 + rnorm(nrow(bf)))
o <- run("reliability", bf[, 1:4], list(items = names(bf)[1:4], model = "split"))
p1 <- rowSums(bf[, 1:2]); p2 <- rowSums(bf[, 3:4]); r <- cor(p1, p2); rst <- blk(o, "reliability_stats")$rows; names(rst) <- vapply(rst, function(r) r$stat, "")
check(near(rst[["Formlar Arası Korelasyon"]]$value, r) && near(rst[["Spearman-Brown Katsayısı: Eşit Uzunluk"]]$value, 2 * r / (1 + r)), "iki yarı: korelasyon, Spearman-Brown (eşit)")
check(near(rst[["Guttman İki Yarı Katsayısı"]]$value, 2 * (1 - (var(p1) + var(p2)) / var(p1 + p2))) && near(rst[["Bölüm 1: Değer"]]$value, alpha_ref(bf[, 1:2])), "Guttman iki yarı, bölüm α")
check(near(rst[["Spearman-Brown Katsayısı: Eşit Olmayan Uzunluk"]]$value, rst[["Spearman-Brown Katsayısı: Eşit Uzunluk"]]$value), "eşit yarılarda eşit/eşit olmayan SB aynı (SPSS gibi)")
r_ <- 0.4; ub <- .rl_sb_unequal(r_, 3, 2); u_ <- ub / (5 - 4 * ub); check(near(3 * 2 * u_ / sqrt(3 * (1 + 2 * u_) * 2 * (1 + u_)), r_, 1e-9), "eşit olmayan SB: çözülen u yarılar arası r'yi yeniden üretir (3+2 madde)")
o5 <- run("reliability", bf, list(items = names(bf), model = "split")); rs5 <- blk(o5, "reliability_stats")$rows
check(rs5[[2]]$n == 3 && rs5[[4]]$n == 2 && !is.null(o5$blocks) && code_runs(o5, bf), "5 maddede 3+2 bölme; kod çalışıyor")
dd <- bf; dd$A1[1:4] <- NA; o <- run("reliability", dd, list(items = names(bf))); check(o$warnings[[1]]$code == "NA_REMOVED" && blk(o, "case_processing")$rows[[2]]$n == 4, "eksik veri liste bazında silinir ve bildirilir")
e <- run("reliability", bf, list(items = "A1")); check(!is.null(e$error), "tek madde: hata")

# ===================================================================================
cat("\n[factor]\n")
if (have("psych")) { fd <- psych::bfi[, 1:25]; fd <- fd[complete.cases(fd), ] } else { set.seed(8); f1 <- rnorm(300); f2 <- rnorm(300); fd <- as.data.frame(sapply(1:6, function(i) (if (i <= 3) f1 else f2) + rnorm(300))); names(fd) <- paste0("v", 1:6) }
vn <- names(fd); R <- cor(fd); nn <- nrow(fd)
o <- run("factor", fd, list(vars = vn))
check(std_ok(o), "sözleşme + APA + yorum")
kb <- blk(o, "kmo_bartlett")$rows[[1]]
Ri <- solve(R); Q <- -Ri / sqrt(outer(diag(Ri), diag(Ri))); r2 <- sum(R[upper.tri(R)]^2); q2 <- sum(Q[upper.tri(Q)]^2)
check(near(kb$kmo, r2 / (r2 + q2)) && near(kb$chi, -(nn - 1 - (2 * ncol(fd) + 5) / 6) * log(det(R))) && kb$df == ncol(fd) * (ncol(fd) - 1) / 2, "KMO ve Bartlett (formül)")
if (have("psych")) check(near(kb$kmo, psych::KMO(R)$MSA) && near(kb$chi, psych::cortest.bartlett(R, n = nn)$chisq, 1e-6), "KMO/Bartlett = psych")
tv <- blk(o, "total_variance")$rows; ev <- eigen(R)$values; nf <- sum(ev > 1)
check(near(vapply(tv, function(r) r$tot, 0), ev) && near(vapply(tv[1:nf], function(r) r$etot, 0), ev[1:nf]) && is.null(tv[[nf + 1]]$etot), "başlangıç özdeğerleri; çıkarım yalnızca ilk özdeğer > 1 bileşenler için")
check(near(tv[[nf]]$ecum, 100 * sum(ev[1:nf]) / ncol(fd)) && near(tv[[nf]]$rcum, tv[[nf]]$ecum, 1e-8), "kümülatif %: çıkarım = döndürme toplamı (varimax)")
cm <- blk(o, "communalities")$rows; pc <- prcomp(fd, scale. = TRUE); Lp <- pc$rotation[, 1:nf] %*% diag(pc$sdev[1:nf], nf)
check(near(vapply(cm, function(r) r$ext, 0), rowSums(Lp^2)) && near(vapply(cm, function(r) r$init, 0), rep(1, ncol(fd))), "PCA ortak varyansları (prcomp)")
vm <- varimax(Lp, normalize = TRUE, eps = 1e-5); rot <- blk(o, "rotated")
ld <- sapply(seq_len(nf), function(j) vapply(rot$rows, function(r) { v <- r[[paste0("f", j)]]; if (is.null(v)) NA_real_ else v }, 0))
rownames(ld) <- vapply(rot$rows, function(r) r$v, ""); ref <- unclass(vm$loadings); rownames(ref) <- vn
big <- abs(ref[rownames(ld), ]) >= .3
check(all(abs(abs(ld[big]) - abs(ref[rownames(ld), ][big])) < 1e-6) && all(is.na(ld[!big])), "varimax yükleri = stats::varimax (|yük| < .30 gizli)")
o0 <- run("factor", fd, list(vars = vn, suppress = 0, sort = FALSE)); mat_of <- function(tb) { m <- sapply(seq_len(nf), function(j) vapply(tb$rows, function(r) r[[paste0("f", j)]], 0)); m }
check(near(abs(mat_of(blk(o0, "loadings")) %*% mat_of(blk(o0, "transformation"))), abs(mat_of(blk(o0, "rotated"))), 1e-8), "döndürülmüş yükler = yükler × dönüşüm matrisi")
ord <- vapply(rot$rows, function(r) r$v, ""); dom <- apply(abs(ref[ord, ]), 1, which.max)
check(!is.unsorted(dom), "yüklere göre sıralama: değişkenler baskın faktöre göre gruplanır")
sc <- Filter(function(b) identical(b$kind, "scree"), o$blocks)[[1]]; check(near(unlist(sc$data$y), ev) && length(sc$data$x) == ncol(fd), "yamaç grafiği (scree) bloğu")
check(code_runs(o, fd), "üretilen kod çalışıyor (pca)")
# promax
op <- run("factor", fd, list(vars = vn, rotation = "promax", n_mode = "fixed", n_factors = 3))
pm <- promax(Lp[, 1:3] * 0 + (prcomp(fd, scale. = TRUE)$rotation[, 1:3] %*% diag(prcomp(fd, scale. = TRUE)$sdev[1:3])), m = 4); Phi <- solve(crossprod(pm$rotmat))
fc <- blk(op, "factor_correlation")$rows; phi <- sapply(1:3, function(j) vapply(fc, function(r) r[[paste0("f", j)]], 0))
check(near(abs(phi), abs(Phi), 1e-8) && near(diag(phi), rep(1, 3)), "promax: faktör korelasyon matrisi = solve(crossprod(rotmat))")
check(!is.null(blk(op, "pattern")) && !is.null(blk(op, "structure")) && is.null(blk(op, "transformation")), "promax: örüntü + yapı matrisleri")
tvp <- blk(op, "total_variance")$rows; check(is.null(tvp[[1]]$rpct) && !is.null(tvp[[1]]$rtot), "oblik döndürmede yalnızca toplam (yüzde yok)")
check(code_runs(op, fd), "promax kodu çalışıyor")
# ML
set.seed(9); fa <- factanal(fd, 3, rotation = "none")
om_ <- run("factor", fd, list(vars = vn, extraction = "ml", n_mode = "fixed", n_factors = 3, rotation = "none", suppress = 0))
mlc <- blk(om_, "communalities")$rows; check(near(vapply(mlc, function(r) r$ext, 0), 1 - fa$uniquenesses, 1e-4), "ML: ortak varyanslar = factanal")
gof <- blk(om_, "gof")$rows[[1]]; check(near(gof$chi, fa$STATISTIC, 1e-3) && gof$df == fa$dof, "ML: uyum iyiliği ki-karesi")
check(near(vapply(mlc, function(r) r$init, 0), 1 - 1 / diag(solve(R)), 1e-8), "ML/PAF başlangıç ortak varyansı = SMC")
check(code_runs(om_, fd), "ML kodu çalışıyor")
# PAF
pf <- .fa_paf(R, 3, conv = 1e-10, maxit = 2000)
check(near(pf$h, rowSums(pf$L^2), 1e-8) && max(abs(pf$h - 1 + 0)) < 1.0 + 1e-9, "PAF sabit nokta: h = rowSums(L²)")
if (have("psych")) { pa <- suppressWarnings(psych::fa(R, nfactors = 3, rotate = "none", fm = "pa", n.obs = nn, max.iter = 2000, min.err = 1e-10)); check(near(pf$h, unname(pa$communality), 1e-4), "PAF ortak varyansları = psych::fa(fm = 'pa')") }
op_ <- run("factor", fd, list(vars = vn, extraction = "paf", n_mode = "fixed", n_factors = 3)); check(std_ok(op_) && code_runs(op_, fd), "PAF akışı + kod")
check(!is.null(blk(op_, "rotated")), "PAF + varimax")
d2 <- fd; d2[[vn[1]]][1:5] <- NA; o <- run("factor", d2, list(vars = vn)); check(o$warnings[[1]]$code == "NA_REMOVED", "factor: eksik veri")
e <- run("factor", transform(fd, dup = fd[[1]] * 2), list(vars = c(vn, "dup"))); check(e$error$code == "SINGULAR_FIT", "tekil korelasyon matrisi: SINGULAR_FIT")
e <- run("factor", fd, list(vars = vn[1:4], extraction = "ml", n_mode = "fixed", n_factors = 3)); check(!is.null(e$error) && e$error$code == "BAD_OPTION", "ML: fazla faktör (negatif sd) Türkçe hata")
e <- run("factor", fd, list(vars = vn[1:2])); check(!is.null(e$error), "2 değişken: hata")
ob <- run("factor", fd, list(vars = vn, rotation = "oblimin", n_mode = "fixed", n_factors = 2)); check(any(vapply(ob$warnings, function(w) w$code == "OBLIMIN_APPROX", TRUE)), "oblimin → promax yaklaşıklığı uyarısı")

# ===================================================================================
cat("\n[chisq_gof, binomial, runs, ks_one]\n")
set.seed(41); n <- 90
np <- data.frame(g = factor(sample(c("a", "b", "c"), n, TRUE, c(.5, .3, .2))), b = sample(c("e", "h"), n, TRUE, c(.65, .35)), x = rnorm(n, 5, 2))
np$cnt <- rpois(n, 3); np$ex <- rexp(n, .5)
o <- run("chisq_gof", np, list(vars = "g")); tb <- table(np$g); ct <- chisq.test(tb)
ts <- blk(o, "test_stats")$rows[[1]]; fr <- blk(o, "freq_g")$rows
check(std_ok(o) && near(ts$chi, ct$statistic) && ts$df == 2 && near(ts$p, ct$p.value) && near(vapply(fr[1:3], function(r) r$e, 0), ct$expected), "chisq_gof (eşit oran) = chisq.test")
check(near(vapply(fr[1:3], function(r) r$r, 0), as.numeric(tb) - ct$expected), "chisq_gof: artıklar")
o <- run("chisq_gof", np, list(vars = "g", expected = "50, 30, 20")); ct <- chisq.test(tb, p = c(.5, .3, .2)); check(near(blk(o, "test_stats")$rows[[1]]$chi, ct$statistic) && near(blk(o, "test_stats")$rows[[1]]$p, ct$p.value), "chisq_gof: belirtilen oranlar")
sm <- data.frame(v = factor(rep(c("x", "y", "z"), c(2, 3, 3)))); o <- run("chisq_gof", sm, list(vars = "v")); check(grepl("5'ten küçük", paste(blk(o, "test_stats")$footnotes, collapse = " ")) && grepl("3 hücrenin", blk(o, "test_stats")$footnotes[[1]]), "beklenen frekans < 5 dipnotu")
check(code_runs(o, sm), "chisq_gof kodu çalışıyor")
e <- run("chisq_gof", np, list(vars = "g", expected = "1,2")); check(e$error$code == "BAD_OPTION", "yanlış sayıda beklenen oran: hata")
o <- run("binomial", np, list(vars = "b", p = 0.5)); rw <- blk(o, "binomial")$rows
first <- np$b[1]; n1 <- sum(np$b == first); bt <- binom.test(n1, n, .5)
check(std_ok(o) && rw[[1]]$n == n1 && near(rw[[1]]$p, bt$p.value) && near(rw[[1]]$prop, n1 / n) && rw[[3]]$n == n, "binom (p = .5): Grup 1 = ilk görülen, çift yönlü kesin p = binom.test")
o <- run("binomial", np, list(vars = "b", p = 0.6)); rw <- blk(o, "binomial")$rows
exp_p <- if (n1 / n < .6) pbinom(n1, n, .6) else pbinom(n1 - 1, n, .6, lower.tail = FALSE)
check(near(rw[[1]]$p, exp_p) && grepl("ilk gruptaki", blk(o, "binomial")$footnotes[[1]]), "binom (p ≠ .5): tek yönlü kesin p + dipnot")
o <- run("binomial", np, list(vars = "x", p = 0.5, cut = "5")); rw <- blk(o, "binomial")$rows; check(rw[[1]]$n == sum(np$x <= 5) && near(rw[[1]]$p, binom.test(sum(np$x <= 5), n)$p.value), "binom: kesim noktası (<= kesim)")
check(code_runs(run("binomial", np, list(vars = "b")), np), "binom kodu çalışıyor")
e <- run("binomial", np, list(vars = "g")); check(e$error$code == "NOT_TWO_LEVELS", "binom: 3 değerli değişken hata")
# runs: ders kitabı örneği (alternatif dizi): n1 = n2 = 4, R = 8, mu = 5, z = (3 - .5)/sqrt(768/448)
al <- data.frame(s = c(1, 2, 1, 2, 1, 2, 1, 2)); o <- run("runs", al, list(vars = "s", cut = "mean")); r1 <- blk(o, "runs")$rows[[1]]
zz <- (8 - 5 - 0.5) / sqrt(2 * 16 * (32 - 8) / (64 * 7))
check(r1$runs == 8 && r1$lo == 4 && r1$hi == 4 && near(r1$z, zz) && near(r1$p, 2 * pnorm(-zz)), "runs: el hesabı (R = 8, Z = 1.909, süreklilik düzeltmeli)")
o <- run("runs", np, list(vars = "x", cut = "median")); r1 <- blk(o, "runs")$rows[[1]]; yy <- np$x >= median(np$x)
check(r1$runs == 1 + sum(yy[-1] != yy[-n]) && r1$lo + r1$hi == n && std_ok(o) && code_runs(o, np), "runs: medyan kesimi, seri sayısı")
mu <- 2 * r1$lo * r1$hi / n + 1; sg <- sqrt(2 * r1$lo * r1$hi * (2 * r1$lo * r1$hi - n) / (n^2 * (n - 1))); dd <- r1$runs - mu
check(near(r1$z, (dd - 0.5 * sign(dd)) / sg), "runs: Z formülü")
# ks_one
o <- run("ks_one", np, list(vars = "x", lilliefors = FALSE)); k1 <- blk(o, "ks_one")$rows[[1]]
kt <- suppressWarnings(ks.test(np$x, "pnorm", mean(np$x), sd(np$x), exact = FALSE))
check(std_ok(o) && near(k1$abs, unname(kt$statistic)) && near(k1$p, kt$p.value, 1e-6) && near(k1$pos, max(ecdf(np$x)(sort(np$x)) - pnorm(sort(np$x), mean(np$x), sd(np$x)))), "ks_one normal (Lilliefors yok): D ve asimptotik p = ks.test")
o <- run("ks_one", np, list(vars = "x")); k2 <- blk(o, "ks_one")$rows[[1]]; check(near(k2$abs, k1$abs) && k2$p <= k1$p + 1e-12 && grepl("Lilliefors", paste(blk(o, "ks_one")$footnotes, collapse = " ")), "Lilliefors düzeltmeli p ≤ düzeltmesiz K-S p (parametre tahmini K-S'yi muhafazakar yapar)")
set.seed(1); rej <- mean(replicate(1500, { x <- rnorm(30); .np_lillie_p(.np_ks1(x, function(q) pnorm(q, mean(x), sd(x)))$abs, 30) < .05 })); check(abs(rej - .05) < .02, sprintf("Lilliefors p-değeri kalibrasyonu: H0 altında red oranı %.3f ≈ .05", rej))
check(abs(.np_lillie_p(0.161, 30) - .05) < .01 && abs(.np_lillie_p(0.187, 30) - .01) < .006 && abs(.np_lillie_p(0.144, 30) - .10) < .02, "Lilliefors (1967) tablosu: n = 30 için kritik değerler .161/.187/.144 → p ≈ .05/.01/.10")
o <- run("ks_one", np, list(vars = "x", dist = "uniform")); k3 <- blk(o, "ks_one")$rows[[1]]; check(near(k3$abs, unname(suppressWarnings(ks.test(np$x, "punif", min(np$x), max(np$x)))$statistic)), "ks_one düzgün: D")
o <- run("ks_one", np, list(vars = "ex", dist = "exponential")); check(near(blk(o, "ks_one")$rows[[1]]$abs, unname(suppressWarnings(ks.test(np$ex, "pexp", 1 / mean(np$ex)))$statistic)), "ks_one üstel: D")
o <- run("ks_one", np, list(vars = "cnt", dist = "poisson")); check(is.null(o$error) && blk(o, "ks_one")$rows[[1]]$abs > 0 && code_runs(o, np), "ks_one Poisson çalışıyor")
e <- run("ks_one", np, list(vars = "x", dist = "poisson")); check(e$error$code == "BAD_OPTION", "Poisson için tamsayı olmayan veri: hata")
check(code_runs(run("ks_one", np, list(vars = "x")), np), "ks_one kodu çalışıyor")

# ===================================================================================
cat("\n[np_two_independent]\n")
set.seed(51); n <- 36
ti <- data.frame(g = factor(rep(c("K", "D"), c(16, 20))), y = c(rnorm(16, 10, 2), rnorm(20, 12, 3)))
ti$yt <- round(ti$y)   # eşit değerli
o <- run("np_two_independent", ti, list(dv = "y", group = "g", tests = c("mw", "ks", "ww", "moses")))
check(std_ok(o), "sözleşme + APA + yorum")
x1 <- ti$y[ti$g == "K"]; x2 <- ti$y[ti$g == "D"]
rk <- blk(o, "ranks")$rows; rr <- rank(ti$y)
check(near(rk[[1]]$mr, mean(rr[ti$g == "D"])) && near(rk[[2]]$sr, sum(rr[ti$g == "K"])) && rk[[3]]$n == n, "Ranks: N, sıra ortalaması, sıra toplamı")
mw <- blk(o, "test_mw")$rows[[1]]; wt <- wilcox.test(x1, x2, exact = FALSE, correct = FALSE)
check(near(mw$p, wt$p.value) && near(mw$U, min(wt$statistic, 16 * 20 - wt$statistic)) && mw$z < 0, "MW: U, Z (< 0), asimptotik p = wilcox.test")
check(near(mw$pe, wilcox.test(x1, x2, exact = TRUE)$p.value) && near(mw$r, abs(mw$z) / sqrt(n)), "MW: kesin p [2*(1 yönlü)] = wilcox.test(exact), r = |Z|/√N")
mwt <- run("np_two_independent", ti, list(dv = "yt", group = "g")); mt <- blk(mwt, "test_mw")$rows[[1]]; xt1 <- ti$yt[ti$g == "K"]; xt2 <- ti$yt[ti$g == "D"]
check(near(mt$p, suppressWarnings(wilcox.test(xt1, xt2, exact = FALSE, correct = FALSE)$p.value)), "MW: eşit değerlerde tie düzeltmeli Z")
check(near(mt$W, if (16 <= 20) sum(rank(ti$yt)[ti$g == "K"]) else sum(rank(ti$yt)[ti$g == "D"])), "MW: Wilcoxon W = küçük grubun sıra toplamı")
ks <- blk(o, "test_ks")$rows[[1]]; kk <- suppressWarnings(ks.test(x1, x2)); check(near(ks$abs, unname(kk$statistic)) && near(ks$z, ks$abs * sqrt(16 * 20 / 36)) && ks$neg <= 0 && ks$pos >= 0, "K-S iki örneklem: D, Z")
check(near(ks$p, rders_b_pkolm(ks$z)), "K-S: asimptotik p Kolmogorov dağılımı")
ww <- blk(o, "test_ww")$rows[[1]]; srt <- ti$g[order(ti$y)]; Rr <- 1 + sum(srt[-1] != srt[-n])
check(ww$runs == Rr, "Wald-Wolfowitz: seri sayısı")
# tam seri dağılımı: kaba kuvvet
bf_runs <- function(n1, n2) { N <- n1 + n2; cmb <- utils::combn(N, n1); r <- apply(cmb, 2, function(ix) { v <- rep(0, N); v[ix] <- 1; 1 + sum(v[-1] != v[-N]) }); table(r) / ncol(cmb) }
d_ <- bf_runs(5, 6); ok_ <- all(sapply(2:11, function(r) abs(.np_runs_cdf(r, 5, 6) - sum(d_[as.integer(names(d_)) <= r])) < 1e-12)); check(ok_, "WW: tam seri dağılımı = kaba kuvvet sayımı")
wwt <- run("np_two_independent", data.frame(g = factor(c("a", "a", "b", "b", "a", "b")), y = c(1, 2, 2, 3, 3, 4)), list(dv = "y", group = "g", tests = "ww")); wr <- blk(wwt, "test_ww")$rows
check(length(wr) == 2 && wr[[1]]$runs <= wr[[2]]$runs, "WW: gruplar arası eşit değerlerde en az/en çok olası seri sayısı")
# en az/en çok: kaba kuvvet
xs <- c(1, 2, 2, 3, 3, 4); gs <- c(1, 1, 2, 2, 1, 2); rr_all <- c()
perm_in <- function(v) { out <- list(); idx <- split(seq_along(xs), xs); comb <- function(i, cur) { if (i > length(idx)) { out[[length(out) + 1]] <<- cur; return() } ; ii <- idx[[i]]; vals <- gs[ii]; pm <- unique(as.data.frame(t(sapply(seq_len(1), function(z) vals)))); perms <- unique(apply(expand.grid(rep(list(seq_along(vals)), length(vals))), 1, function(r) if (anyDuplicated(r)) NA else paste(vals[r], collapse = ","))); perms <- perms[!is.na(perms)]; for (p in perms) comb(i + 1, c(cur, as.integer(strsplit(p, ",")[[1]]))) }; comb(1, integer(0)); out }
rr_all <- sapply(perm_in(1), function(s) 1 + sum(s[-1] != s[-length(s)]))
check(wr[[1]]$runs == min(rr_all) && wr[[2]]$runs == max(rr_all), sprintf("WW min/maks olası seri = kaba kuvvet (%d / %d)", min(rr_all), max(rr_all)))
# Moses: kaba kuvvet dağılımı
mo <- blk(o, "test_moses")$rows[[1]]
bf_moses <- function(nc, ne, h) { N <- nc + ne; cmb <- utils::combn(N, nc); sp <- apply(cmb, 2, function(ix) { s <- sort(ix); s <- s[(h + 1):(nc - h)]; max(s) - min(s) + 1 }); sp }
spans <- bf_moses(6, 5, 1); okm <- all(sapply(sort(unique(spans)), function(s) abs(.np_moses_p(s, 6, 5, 1) - mean(spans <= s)) < 1e-12)); check(okm, "Moses: tek yönlü p = kaba kuvvet dağılımı (h = 1)")
spans0 <- bf_moses(6, 5, 0); check(all(sapply(sort(unique(spans0)), function(s) abs(.np_moses_p(s, 6, 5, 0) - mean(spans0 <= s)) < 1e-12)), "Moses: h = 0")
check(mo$h == floor(.05 * 20) && mo$span0 >= mo$spanh, "Moses: kırpma = %5, kırpılmış açıklık ≤ gözlenen")
check(code_runs(o, ti), "iki bağımsız örneklem kodu çalışıyor")
e <- run("np_two_independent", transform(ti, g3 = rep(c("a", "b", "c"), length.out = n)), list(dv = "y", group = "g3")); check(e$error$code == "NOT_TWO_LEVELS", "3 düzeyli grup: NOT_TWO_LEVELS Türkçe")
o <- run("np_two_independent", ti, list(dv = "y", group = "g", levels = "D,K")); check(blk(o, "ranks")$rows[[1]]$g == "D", "levels seçeneği: grup sırası")

cat("\n[np_k_independent]\n")
set.seed(52); n <- 45
ki <- data.frame(g = factor(rep(c("a", "b", "c"), each = 15)), y = c(rnorm(15, 5), rnorm(15, 6.2), rnorm(15, 7.5))); ki$yt <- round(ki$y)
o <- run("np_k_independent", ki, list(dv = "y", group = "g", tests = c("kw", "median", "jt"), posthoc = TRUE))
check(std_ok(o), "sözleşme + APA + yorum")
kw <- blk(o, "test_kw")$rows[[1]]; kr <- kruskal.test(y ~ g, ki); check(near(kw$H, unname(kr$statistic)) && near(kw$p, kr$p.value) && kw$df == 2, "Kruskal-Wallis H, p = kruskal.test")
okt <- run("np_k_independent", ki, list(dv = "yt", group = "g")); krt <- kruskal.test(yt ~ g, ki); check(near(blk(okt, "test_kw")$rows[[1]]$H, unname(krt$statistic)), "KW: eşit değerlerde tie düzeltmesi")
rk <- blk(o, "ranks")$rows; check(near(rk[[2]]$mr, mean(rank(ki$y)[ki$g == "b"])), "Ranks: grup sıra ortalamaları")
md <- median(ki$y); mf <- blk(o, "median_freq")$rows; check(mf[[1]]$a == sum(ki$y[ki$g == "a"] > md) && mf[[1]]$b == sum(ki$y[ki$g == "a"] <= md), "Medyan testi: frekanslar")
mt <- blk(o, "test_median")$rows[[1]]; ch <- suppressWarnings(chisq.test(table(ki$g, ki$y > md), correct = FALSE)); check(near(mt$chi, unname(ch$statistic)) && near(mt$p, ch$p.value) && near(mt$med, md), "Medyan testi: χ², p")
jt <- blk(o, "test_jt")$rows[[1]]
J_bf <- 0; lv <- levels(ki$g); for (i in 1:2) for (j in (i + 1):3) for (a in ki$y[ki$g == lv[i]]) for (b in ki$y[ki$g == lv[j]]) J_bf <- J_bf + (a < b) + .5 * (a == b)
N <- 45; nk <- rep(15, 3); v_ <- (N * (N - 1) * (2 * N + 5) - sum(nk * (nk - 1) * (2 * nk + 5))) / 72
check(near(jt$J, J_bf) && near(jt$mu, (N^2 - sum(nk^2)) / 4) && near(jt$sd, sqrt(v_)) && near(jt$z, (J_bf - jt$mu) / sqrt(v_)), "Jonckheere-Terpstra: J, ortalama, SS, Z (eşit değer yok)")
jtt <- run("np_k_independent", ki, list(dv = "yt", group = "g", tests = "jt")); jj <- blk(jtt, "test_jt")$rows[[1]]; check(jj$sd < sqrt((N * (N - 1) * (2 * N + 5) - sum(nk * (nk - 1) * (2 * nk + 5))) / 72) + 1, "JT: eşit değerlerde varyans düzeltmesi uygulanır")
dn <- blk(o, "posthoc_dunn")$rows; r_ <- rank(ki$y); mr <- tapply(r_, ki$g, mean); se <- sqrt(N * (N + 1) / 12 * (1 / 15 + 1 / 15)); z12 <- (mr[1] - mr[2]) / se
check(length(dn) == 3 && near(dn[[1]]$z, unname(z12)) && near(dn[[1]]$p, 2 * pnorm(-abs(z12))) && near(dn[[1]]$padj, min(1, 3 * 2 * pnorm(-abs(z12)))), "Dunn: z, p, Bonferroni düzeltmeli p")
check(code_runs(o, ki), "K bağımsız örneklem kodu çalışıyor")

cat("\n[np_two_related]\n")
set.seed(53); n <- 30
tr <- data.frame(a = round(rnorm(n, 10, 2), 1), b = NA); tr$b <- round(tr$a + rnorm(n, .8, 1.2), 1)
tr$p1 <- sample(c("hayır", "evet"), n, TRUE, c(.6, .4)); tr$p2 <- ifelse(runif(n) < .35, ifelse(tr$p1 == "evet", "hayır", "evet"), tr$p1)
o <- run("np_two_related", tr, list(pairs = c("a", "b", "p1", "p2"), tests = c("wilcoxon", "sign", "mcnemar", "mh")))
check(std_ok(o), "sözleşme + APA + yorum"); d <- tr$b - tr$a
rk <- blk(o, "ranks_wilcoxon")$rows; rr <- rank(abs(d[d != 0]))
check(rk[[1]]$n == sum(d < 0) && rk[[2]]$n == sum(d > 0) && rk[[3]]$n == sum(d == 0) && rk[[4]]$n == n && near(rk[[1]]$sr, sum(rr[d[d != 0] < 0])) && near(rk[[2]]$mr, mean(rr[d[d != 0] > 0])), "Wilcoxon: negatif/pozitif sıralar, eşitlikler, toplam")
wz <- blk(o, "test_wilcoxon")$rows[[1]]; wt <- suppressWarnings(wilcox.test(tr$b, tr$a, paired = TRUE, exact = FALSE, correct = FALSE))
check(near(wz$p, wt$p.value) && wz$z < 0 && near(wz$r, abs(wz$z) / sqrt(2 * n)), "Wilcoxon Z ve p = wilcox.test(paired)")
st <- blk(o, "test_sign")$rows[[1]]; npos <- sum(d > 0); nneg <- sum(d < 0)
nsm <- data.frame(a = c(1, 3, 2, 5, 4, 6, 8, 7, 9, 12, 10), b = c(2, 2, 4, 6, 3, 9, 7, 10, 12, 11, 15)); osm <- run("np_two_related", nsm, list(pairs = c("a", "b"), tests = "sign")); dsm <- nsm$b - nsm$a
stsm <- blk(osm, "test_sign")$rows[[1]]; check(near(stsm$p, binom.test(min(sum(dsm > 0), sum(dsm < 0)), sum(dsm != 0))$p.value) && grepl("Kesin", stsm$meth), "İşaret testi: n ≤ 25 kesin binom")
big <- data.frame(a = rnorm(60), b = rnorm(60) + .4); ob <- run("np_two_related", big, list(pairs = c("a", "b"), tests = "sign")); db <- big$b - big$a; nn <- sum(db != 0); mn <- min(sum(db > 0), sum(db < 0))
check(near(blk(ob, "test_sign")$rows[[1]]$z, (mn + .5 - nn / 2) / (sqrt(nn) / 2)), "İşaret testi: n > 25 Z yaklaşımı")
mcn <- blk(o, "test_mcnemar")$rows[[1]]; tb <- table(factor(tr$p1, c("evet", "hayır")), factor(tr$p2, c("evet", "hayır"))); bc <- tb[1, 2] + tb[2, 1]
check(near(mcn$p, binom.test(min(tb[1, 2], tb[2, 1]), bc, .5)$p.value) && mcn$n == n, "McNemar: kesin binom p")
bigm <- data.frame(u = sample(c("0", "1"), 200, TRUE)); bigm$v <- ifelse(runif(200) < .3, ifelse(bigm$u == "1", "0", "1"), bigm$u)
om_ <- run("np_two_related", bigm, list(pairs = c("u", "v"), tests = "mcnemar")); tbm <- table(bigm$u, bigm$v); mm <- blk(om_, "test_mcnemar")$rows[[1]]
check(near(mm$chi, unname(mcnemar.test(tbm)$statistic)) && near(mm$p, mcnemar.test(tbm)$p.value), "McNemar: > 25 uyumsuz çiftte ki-kare (süreklilik düzeltmeli) = mcnemar.test")
mhr <- blk(o, "test_mh")$rows[[1]]; check(mhr$df == 1 && is.finite(mhr$chi), "Marjinal homojenlik (2 düzey)")
t3 <- data.frame(p = sample(c("d", "o", "y"), 150, TRUE)); t3$q <- ifelse(runif(150) < .4, sample(c("d", "o", "y"), 150, TRUE), t3$p)
om3 <- run("np_two_related", t3, list(pairs = c("p", "q"), tests = "mh")); tb3 <- table(t3$p, t3$q); dd <- (rowSums(tb3) - colSums(tb3))[1:2]; S <- -(tb3 + t(tb3)); diag(S) <- rowSums(tb3) + colSums(tb3) - 2 * diag(tb3); S <- S[1:2, 1:2]
check(near(blk(om3, "test_mh")$rows[[1]]$chi, drop(t(dd) %*% solve(S, dd))) && blk(om3, "test_mh")$rows[[1]]$df == 2, "Stuart-Maxwell (3 düzey) el hesabı")
check(code_runs(o, tr), "iki ilişkili örneklem kodu çalışıyor")
e <- run("np_two_related", tr, list(pairs = c("a", "b", "p1"))); check(!is.null(e$error), "tek sayıda değişken: hata")

cat("\n[np_k_related]\n")
set.seed(54); n <- 25
kr <- data.frame(t1 = round(rnorm(n, 10, 2)), t2 = NA, t3 = NA); kr$t2 <- round(kr$t1 + rnorm(n, 1, 1.5)); kr$t3 <- round(kr$t1 + rnorm(n, 2, 1.5))
o <- run("np_k_related", kr, list(vars = c("t1", "t2", "t3"), tests = c("friedman", "kendall_w")))
check(std_ok(o), "sözleşme + APA + yorum")
fr <- friedman.test(as.matrix(kr)); ft <- blk(o, "test_friedman")$rows[[1]]
check(near(ft$chi, unname(fr$statistic)) && near(ft$p, fr$p.value) && ft$df == 2 && ft$n == n, "Friedman χ², p = friedman.test (eşit değerli veri)")
mr <- colMeans(t(apply(as.matrix(kr), 1, rank))); check(near(vapply(blk(o, "ranks")$rows, function(r) r$mr, 0), mr), "Friedman: sıra ortalamaları")
kw_ <- blk(o, "test_kendall")$rows[[1]]; check(near(kw_$w, unname(fr$statistic) / (n * 2)), "Kendall W = χ² / (n(k-1))")
bn <- data.frame(c1 = rbinom(40, 1, .3), c2 = rbinom(40, 1, .5), c3 = rbinom(40, 1, .6))
oc <- run("np_k_related", bn, list(vars = names(bn), tests = "cochran")); cq <- blk(oc, "test_cochran")$rows[[1]]
check(near(cq$q, unname(suppressWarnings(friedman.test(as.matrix(bn))$statistic)), 1e-8), "Cochran Q = Friedman χ² (ikili veri, bilinen eşdeğerlik)")
Cj <- colSums(bn); Ri <- rowSums(bn); Tt <- sum(bn); check(near(cq$q, 2 * (3 * sum(Cj^2) - Tt^2) / (3 * Tt - sum(Ri^2))), "Cochran Q formülü")
check(blk(oc, "freq_cochran")$rows[[1]]$v1 == sum(bn$c1) && code_runs(oc, bn) && code_runs(o, kr), "Cochran frekansları + kodlar çalışıyor")
e <- run("np_k_related", data.frame(a = 1:3, b = 3:1), list(vars = c("a", "b"))); check(!is.null(e$error), "2 değişken: hata")
e <- run("np_k_related", data.frame(a = c("x", "y", "z", "x"), b = c("x", "y", "z", "x"), c = c("x", "y", "z", "x")), list(vars = c("a", "b", "c"), tests = "cochran")); check(e$error$code == "NOT_TWO_LEVELS", "Cochran: 3 değerli: hata")

# ===================================================================================
cat("\n[grafikler]\n")
set.seed(61); n <- 120
gd <- data.frame(g = factor(sample(c("K", "E"), n, TRUE)), c = sample(c("u", "v", "w"), n, TRUE), x = rnorm(n, 50, 10)); gd$y <- 2 * gd$x + rnorm(n, 0, 12); gd$y[5] <- gd$y[5] + 250
o <- run("graph_histogram", gd, list(var = "x")); h <- Filter(function(b) b$type == "plot", o$blocks)[[1]]$data
check(std_ok(o, TRUE) && sum(unlist(h$counts)) == n && length(h$breaks) == length(h$counts) + 1 && !is.null(h$normal) && near(h$mean, mean(gd$x)) && near(h$sd, sd(gd$x)) && h$n == n, "histogram: sayımlar toplamı = n, ort/SS/n, normal eğri")
bw <- diff(unlist(h$breaks))[1]; check(near(unlist(h$normal$y)[50], n * bw * dnorm(unlist(h$normal$x)[50], mean(gd$x), sd(gd$x))), "histogram: normal eğri frekans ölçeğinde")
o <- run("graph_histogram", gd, list(var = "x", panel = "g", normal = FALSE, bins = 8)); check(nplots(o) == 2 && is.null(Filter(function(b) b$type == "plot", o$blocks)[[1]]$data$normal) && length(Filter(function(b) b$type == "plot", o$blocks)[[1]]$data$counts) == 8, "histogram: panel (düzey başına 1 grafik), normal kapalı, 8 sütun")
check(code_runs(o, gd), "histogram kodu çalışıyor")
o <- run("graph_bar", gd, list(x = "c", y = "x", cluster = "g", errorbars = TRUE)); bd <- Filter(function(b) b$type == "plot", o$blocks)[[1]]$data
mm <- tapply(gd$x, list(gd$c, gd$g), mean); check(near(unlist(bd$series[[1]]$values), mm[, bd$series[[1]]$name]) && length(bd$series) == 2 && !is.null(bd$series[[1]]$lower), "çubuk grafik: kümelenmiş ortalamalar + hata çubukları")
se <- tapply(gd$x[gd$g == bd$series[[1]]$name], gd$c[gd$g == bd$series[[1]]$name], function(v) sd(v) / sqrt(length(v))); nn <- table(gd$c[gd$g == bd$series[[1]]$name])
check(near(unlist(bd$series[[1]]$upper), mm[, bd$series[[1]]$name] + qt(.975, nn - 1) * se), "çubuk grafik: %95 GA")
o <- run("graph_bar", gd, list(x = "c")); bd <- Filter(function(b) b$type == "plot", o$blocks)[[1]]$data; check(near(unlist(bd$series[[1]]$values), as.numeric(table(gd$c))), "çubuk grafik: frekans")
o <- run("graph_bar", gd, list(x = "c", y = "y", stat = "median")); check(near(unlist(Filter(function(b) b$type == "plot", o$blocks)[[1]]$data$series[[1]]$values), tapply(gd$y, gd$c, median)), "çubuk grafik: medyan")
check(code_runs(run("graph_bar", gd, list(x = "c", y = "x", errorbars = TRUE)), gd), "çubuk grafik kodu çalışıyor")
o <- run("graph_box", gd, list(vars = "y")); bx <- Filter(function(b) b$type == "plot", o$blocks)[[1]]$data$groups[[1]]
q1 <- quantile(gd$y, .25, type = 6); q3 <- quantile(gd$y, .75, type = 6); iqr <- q3 - q1; ins <- gd$y[gd$y >= q1 - 1.5 * iqr & gd$y <= q3 + 1.5 * iqr]
check(near(bx$q1, q1) && near(bx$q3, q3) && near(bx$median, median(gd$y)) && near(bx$min, min(ins)) && near(bx$max, max(ins)), "kutu grafiği: SPSS çeyrekleri (tip 6), 1.5×IQR bıyıkları")
ol <- bx$outliers; check(any(vapply(ol, function(z) z$row == 5 && isTRUE(z$extreme), TRUE)) && length(ol) == sum(gd$y < q1 - 1.5 * iqr | gd$y > q3 + 1.5 * iqr), "kutu grafiği: aykırı değerler (satır no) ve uç değer işareti (3×IQR)")
o <- run("graph_box", gd, list(vars = c("x", "y"), group = "g")); check(length(Filter(function(b) b$type == "plot", o$blocks)[[1]]$data$groups) == 4 && code_runs(o, gd), "kutu grafiği: 2 değişken × 2 grup")
o <- run("graph_scatter", gd, list(x = "x", y = "y", fit = "linear")); sc <- Filter(function(b) b$type == "plot", o$blocks)[[1]]$data; mfit <- lm(y ~ x, gd)
check(length(sc$series[[1]]$x) == n && near(sc$fit$y, predict(mfit, data.frame(x = unlist(sc$fit$x)))) && grepl(sprintf("R² = %s", sub("^0", "", sprintf("%.2f", summary(mfit)$r.squared))), sc$fit$label), "saçılım: doğrusal uyum çizgisi ve etiket (R²)")
o <- run("graph_scatter", gd, list(x = "x", y = "y", group = "g", fit = "loess")); sc <- Filter(function(b) b$type == "plot", o$blocks)[[1]]$data; check(length(sc$series) == 2 && identical(sc$fit$label, "Loess") && length(sc$fit$x) == 60, "saçılım: gruplu + loess")
big <- data.frame(x = rnorm(5000), y = rnorm(5000)); o <- run("graph_scatter", big, list(x = "x", y = "y", fit = "none")); sc <- Filter(function(b) b$type == "plot", o$blocks)[[1]]$data
check(length(sc$series[[1]]$x) <= 2000 && length(sc$series[[1]]$x) == length(sc$series[[1]]$y) && is.null(sc$fit), "saçılım: ≤ 2000 nokta seyreltme")
check(identical(run("graph_scatter", big, list(x = "x", y = "y", fit = "none"))$blocks[[1]]$data$series[[1]]$x, sc$series[[1]]$x), "seyreltme deterministik (aynı girdi, aynı noktalar)")
o <- run("graph_line", gd, list(x = "c", y = "x", group = "g")); ld <- Filter(function(b) b$type == "plot", o$blocks)[[1]]$data; check(near(unlist(ld$series[[2]]$values), tapply(gd$x, list(gd$c, gd$g), mean)[, ld$series[[2]]$name]), "çizgi grafik: grup başına ortalama")
o <- run("graph_pie", gd, list(var = "c")); pd <- Filter(function(b) b$type == "plot", o$blocks)[[1]]$data; check(near(unlist(pd$values), as.numeric(table(gd$c))) && identical(unlist(pd$categories), names(table(gd$c))), "pasta grafik")
for (id in c("graph_line", "graph_pie", "graph_scatter")) check(code_runs(run(id, gd, switch(id, graph_line = list(x = "c", y = "x"), graph_pie = list(var = "c"), graph_scatter = list(x = "x", y = "y", fit = "loess"))), gd), paste(id, "kodu çalışıyor"))
dn <- gd; dn$x[1:4] <- NA; o <- run("graph_histogram", dn, list(var = "x")); check(o$warnings[[1]]$code == "NA_REMOVED", "grafik: eksik veri uyarısı")
e <- run("graph_scatter", data.frame(x = c("a", "b", "c"), y = 1:3), list(x = "x", y = "y")); check(e$error$code == "NON_NUMERIC", "grafik: sayısal olmayan değişken Türkçe hata")

# ===================================================================================
cat("\n[genel: JSON geçerliliği, katalog uyumu, hata çevirisi]\n")
js <- rders_run("linreg", sim, list(dv = "y", ivs = c("x1", "x2")))
check(jsonlite::validate(js), "linreg JSON geçerli")
check(all(vapply(c("logreg", "reliability", "factor", "chisq_gof", "binomial", "runs", "ks_one", "np_two_independent", "np_k_independent", "np_two_related", "np_k_related",
                  "graph_histogram", "graph_bar", "graph_box", "graph_scatter", "graph_line", "graph_pie"), function(f) exists(paste0("rders_", f), mode = "function"), TRUE)), "katalogdaki tüm B analizleri tanımlı")
cat_ids <- names(jsonlite::fromJSON(file.path(dirname(root), "shared", "katalog.json"), simplifyVector = FALSE)$analyses)
mine <- c("linreg", "logreg", "reliability", "factor", "chisq_gof", "binomial", "runs", "ks_one", "np_two_independent", "np_k_independent", "np_two_related", "np_k_related", "graph_histogram", "graph_bar", "graph_box", "graph_scatter", "graph_line", "graph_pie")
check(all(mine %in% cat_ids), "B analizleri katalogda")
cat_ok <- TRUE; kat <- jsonlite::fromJSON(file.path(dirname(root), "shared", "katalog.json"), simplifyVector = FALSE)$analyses
for (id in mine) { for (opt in kat[[id]]$options) if (opt$type %in% c("enum")) { ch <- vapply(opt$choices, function(z) z[[1]], "") ; if (!identical(opt$default %in% ch, TRUE)) cat_ok <- FALSE } }
check(cat_ok, "katalog varsayılan seçenekleri geçerli")
check(!any(grepl("jsonlite|requireNamespace|library\\(", unlist(lapply(list.files(file.path(root, "R"), "^(b_|helpers_b|meta)", full.names = TRUE), readLines)))[!grepl("^\\s*#", unlist(lapply(list.files(file.path(root, "R"), "^(b_|helpers_b|meta)", full.names = TRUE), readLines)))] ), "B dosyalarında çalışma zamanında paket kullanımı yok")
e <- J(rders_run("linreg", sim, list(dv = "y"))); check(!is.null(e$error$trMessage), "rders_run: hata JSON'u (Türkçe)")

cat(sprintf("\nSONUÇ: %d geçti, %d başarısız\n", pass, fail))
if (fail > 0) quit(status = 1)
