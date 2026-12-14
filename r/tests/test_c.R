# C mühendisi (Analiz-1) testleri: ordreg, curvefit, loglinear, genlin, ts_acf, ts_arima, ts_expsmooth, ts_decompose, custom_tables.
# Çalıştırma: cd r && LC_ALL=C.UTF-8 Rscript tests/test_c.R   (jsonlite/MASS yalnızca doğrulama için; yoksa ilgili kontroller atlanır)
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("test için jsonlite gerekli")
have <- function(p) requireNamespace(p, quietly = TRUE)
# glm ile karşılaştırmada R varsayılan yakınsaması (1e-8) yetersiz; sıkı ölçüt
glmt <- function(..., control = stats::glm.control(epsilon = 1e-12, maxit = 100)) stats::glm(..., control = control)

pass <- 0; fail <- 0
check <- function(cond, label) {
  if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") }
  else { fail <<- fail + 1; cat("  FAIL ", label, "\n") }
}
near <- function(a, b, tol = 1e-6) { a <- as.numeric(unlist(a)); b <- as.numeric(unlist(b)); length(a) == length(b) && all(is.finite(a)) && all(is.finite(b)) && max(abs(a - b)) < tol }
rel <- function(a, b, tol = 1e-6) { a <- as.numeric(unlist(a)); b <- as.numeric(unlist(b)); length(a) == length(b) && max(abs(a - b) / pmax(1, abs(b))) < tol }
J <- function(js) jsonlite::fromJSON(js, simplifyVector = FALSE)
run <- function(id, data, opts) J(rders_run(id, data, opts))
blk <- function(o, id) { b <- Filter(function(b) identical(b$id, id), o$blocks); if (length(b)) b[[1]] else NULL }
col <- function(tb, key) vapply(tb$rows, function(r) { v <- r[[key]]; if (is.null(v)) NA_real_ else as.numeric(v) }, 0)
colc <- function(tb, key) vapply(tb$rows, function(r) { v <- r[[key]]; if (is.null(v)) NA_character_ else as.character(v) }, "")
txt <- function(o, style) { b <- Filter(function(b) identical(b$type, "text") && identical(b$style, style), o$blocks); if (length(b)) b[[1]]$text else "" }
nplots <- function(o, kind = NULL) sum(vapply(o$blocks, function(b) identical(b$type, "plot") && (is.null(kind) || identical(b$kind, kind)), TRUE))
code_runs <- function(o, data) {
  tryCatch({
    env <- new.env(); env$data <- data
    grDevices::pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
    utils::capture.output(suppressWarnings(suppressMessages(eval(parse(text = o$code), env)))); TRUE
  }, error = function(e) { cat("      kod hatası:", conditionMessage(e), "\n"); FALSE })
}
std_ok <- function(o) is.null(o$error) && all(c("analysis", "title", "code", "blocks", "warnings") %in% names(o)) && nzchar(txt(o, "apa")) && nzchar(txt(o, "interpretation")) && nzchar(o$code)
is_err <- function(o, code = NULL) !is.null(o$error) && (is.null(code) || identical(o$error$code, code))

# ===================================================================================
cat("\n[genlin: Poisson-log, warpbreaks]\n")
wb <- warpbreaks
o <- run("genlin", wb, list(dv = "breaks", ivs = c("wool", "tension"), dist = "poisson", save = c("pred", "linpred", "resid")))
check(std_ok(o), "v0.3 sözleşme + APA + yorum")
m <- glmt(breaks ~ wool + tension, family = poisson, data = wb); sm <- summary(m)
pe <- blk(o, "parameter_estimates")
# SPSS: son düzey referans -> glm için düzeyleri ters çevir
wb2 <- wb; wb2$wool <- factor(wb2$wool, levels = rev(levels(wb$wool))); wb2$tension <- factor(wb2$tension, levels = rev(levels(wb$tension)))
m2 <- glmt(breaks ~ wool + tension, family = poisson, data = wb2); s2 <- summary(m2)
bi <- col(pe, "b"); se_ <- col(pe, "se"); keep <- !is.na(se_) & colc(pe, "term") != "(Ölçek)"
ord <- c("(Intercept)", "woolA", "tensionL", "tensionM"); cm2 <- coef(m2)[ord]; sm2 <- s2$coefficients[ord, 2]
check(near(bi[keep], cm2) && near(se_[keep], sm2), "B ve SH = glm() (referans: son düzey)")
check(near(col(pe, "wald")[keep], (cm2 / sm2)^2) && near(col(pe, "p")[keep], pchisq((cm2 / sm2)^2, 1, lower.tail = FALSE)), "Wald ki-kare ve Sig.")
check(near(col(pe, "expb")[keep], exp(cm2)), "Exp(B)")
ci <- cbind(col(pe, "lo"), col(pe, "hi"))[keep, ]
check(near(ci, confint.default(m2)[ord, ]), "Wald güven aralığı = confint.default()")
gf <- blk(o, "goodness_of_fit"); gv <- col(gf, "v")
check(near(gv[1], deviance(m)) && near(gv[3], sum(residuals(m, "pearson")^2)) && near(gv[5], as.numeric(logLik(m))) && near(gv[6], AIC(m)) && near(gv[8], BIC(m)), "sapma, Pearson, log olabilirlik, AIC, BIC = glm")
check(near(gv[7], AIC(m) + 2 * 4 * 5 / (54 - 4 - 1)) && near(gv[9], BIC(m) + 4), "AICC ve CAIC formülleri")
om <- blk(o, "omnibus")
check(near(om$rows[[1]]$chi, m$null.deviance - m$deviance) && om$rows[[1]]$df == 3, "omnibus LR ki-kare = null − artık sapma")
ef <- blk(o, "effects"); eff_w <- col(ef, "wald")
vt <- vcov(m2); bt <- coef(m2)
wald_term <- function(ix) as.numeric(t(bt[ix]) %*% solve(vt[ix, ix, drop = FALSE], bt[ix]))
check(near(eff_w[2:3], c(wald_term(2), wald_term(3:4)), 1e-5) && near(eff_w[1], bt[1]^2 / vt[1, 1]), "Tip III Wald (çok df'li faktör dahil) bağımsız hesapla")
check(near(unlist(o$saved$columns[[1]]$values), fitted(m)) && near(unlist(o$saved$columns[[2]]$values), predict(m, type = "link")) && near(unlist(o$saved$columns[[3]]$values), residuals(m, "pearson")), "kaydedilen: ortalama, doğrusal yordayıcı, Pearson artığı")
check(code_runs(o, wb), "üretilen kod çalışıyor (Poisson)")

cat("\n[genlin: Poisson + offset, aşırı yayılım, Pearson ölçek]\n")
wo <- wb; wo$expo <- rep(c(1, 2, 3), length.out = nrow(wo)); wo$lexpo <- log(wo$expo)
o <- run("genlin", wo, list(dv = "breaks", ivs = c("wool", "tension"), dist = "poisson", offset = "lexpo", scale = "pearson"))
mo <- glmt(breaks ~ wool + tension + offset(lexpo), poisson, wo)
sc <- sum(residuals(mo, "pearson")^2) / df.residual(mo)
wo2 <- wo; wo2$wool <- factor(wo2$wool, levels = rev(levels(wo$wool))); wo2$tension <- factor(wo2$tension, levels = rev(levels(wo$tension)))
mo2 <- glmt(breaks ~ wool + tension + offset(lexpo), poisson, wo2); so2 <- summary(mo2, dispersion = sc)
pe <- blk(o, "parameter_estimates"); se_ <- col(pe, "se"); keep <- !is.na(se_) & colc(pe, "term") != "(Ölçek)"
check(near(col(pe, "b")[keep], coef(mo2)[ord]) && near(se_[keep], so2$coefficients[ord, 2]), "offset + Pearson ölçekli SH = summary(dispersion)")
check(near(col(pe, "b")[colc(pe, "term") == "(Ölçek)"], sc), "(Ölçek) = Pearson ki-kare / sd")
check(near(blk(o, "omnibus")$rows[[1]]$chi, (mo$null.deviance - mo$deviance) / sc), "omnibus: ölçeklenmiş sapma farkı (offset'li boş model)")
check(code_runs(o, wo), "üretilen kod çalışıyor (offset)")

cat("\n[genlin: negatif binom, sabit θ, log bağı]\n")
counts <- data.frame(y = c(0, 5, 1, 10, 0, 22, 8, 6, 3, 9, 15, 35), x = 1:12, off = log(rep(c(1, 2), 6)))
nb_opts <- list(dv = "y", ivs = "x", dist = "negbin", theta = 2.5, offset = "off", save = "pred")
nb <- run("genlin", counts, nb_opts)
check(std_ok(nb) && code_runs(nb, counts), "negatif binom: sözleşme ve bağımsız R kodu")
if (have("MASS")) {
  ref <- glmt(y ~ x + offset(off), family = MASS::negative.binomial(2.5), data = counts)
  nb_est <- blk(nb, "parameter_estimates")
  check(near(col(nb_est, "b")[1:2], coef(ref)) &&
        near(col(nb_est, "se")[1:2], summary(ref, dispersion = 1)$coefficients[, 2]),
        "negatif binom: katsayı ve standart hata = MASS")
  nb_gof <- col(blk(nb, "goodness_of_fit"), "v")
  check(near(nb_gof[c(1, 3, 5, 6)], c(deviance(ref), sum(residuals(ref, "pearson")^2), logLik(ref), AIC(ref))) &&
        near(blk(nb, "omnibus")$rows[[1]]$chi, ref$null.deviance - deviance(ref)),
        "negatif binom: sapma, Pearson, log olabilirlik, AIC ve omnibus = MASS")
}
for (bad in list(list(theta = 0), list(theta = -1), list(link = "identity"))) {
  check(is_err(run("genlin", counts, modifyList(nb_opts, bad)), "BAD_OPTION"), "negatif binom: geçersiz θ ya da bağ reddedilir")
}
check(is_err(run("genlin", transform(counts, y = y + 0.5), nb_opts), "BAD_OPTION"), "negatif binom: kesirli sayım reddedilir")

cat("\n[genlin: binom-logit / probit, mtcars]\n")
mt <- mtcars
o <- run("genlin", mt, list(dv = "am", ivs = c("wt", "hp"), dist = "binomial"))
mb <- glmt(am ~ wt + hp, binomial, mt)
pe <- blk(o, "parameter_estimates"); k <- colc(pe, "term") %in% c("(Sabit)", "wt", "hp")
check(near(col(pe, "b")[k], coef(mb), 1e-6) && near(col(pe, "se")[k], summary(mb)$coefficients[, 2], 1e-6), "binom-logit B, SH = glm()")
gv <- col(blk(o, "goodness_of_fit"), "v"); check(near(gv[6], AIC(mb)) && near(gv[8], BIC(mb)) && near(gv[1], deviance(mb)), "binom AIC, BIC, sapma")
check(near(blk(o, "omnibus")$rows[[1]]$chi, mb$null.deviance - mb$deviance), "binom omnibus")
mt$amf <- factor(mt$am, labels = c("otomatik", "manuel"))
o <- run("genlin", mt, list(dv = "amf", ivs = "wt", dist = "binomial", link = "probit"))
mp <- glmt(am ~ wt, binomial("probit"), mt)
check(near(col(blk(o, "parameter_estimates"), "b")[1:2], coef(mp), 1e-4), "faktör yanıtlı binom-probit (olay = son düzey)")
o <- run("genlin", mt, list(dv = "amf", ivs = "wt", dist = "binomial", event = "first"))
check(near(col(blk(o, "parameter_estimates"), "b")[1:2], -coef(glmt(am ~ wt, binomial, mt)), 1e-6), "olay = ilk düzey işareti tersine çevirir")
check(code_runs(o, mt), "üretilen kod çalışıyor (binom, faktör yanıt)")

cat("\n[genlin: normal-özdeş (ML ölçek) ve gamma-log]\n")
o <- run("genlin", mtcars, list(dv = "mpg", ivs = c("wt", "hp")))
ml <- lm(mpg ~ wt + hp, mtcars); n <- 32
phi <- sum(resid(ml)^2) / n
pe <- blk(o, "parameter_estimates"); k <- colc(pe, "term") %in% c("(Sabit)", "wt", "hp")
check(near(col(pe, "b")[k], coef(ml)) && near(col(pe, "se")[k], summary(ml)$coefficients[, 2] * sqrt(phi / summary(ml)$sigma^2)), "normal: B = lm, SH ML ölçeğiyle (KT/n)")
check(near(col(pe, "b")[!k], phi), "normal: (Ölçek) = KT/n")
gv <- col(blk(o, "goodness_of_fit"), "v"); check(near(gv[5], as.numeric(logLik(ml))) && near(gv[6], AIC(ml)) && near(gv[8], BIC(ml)), "normal: log olabilirlik, AIC, BIC = R'ın glm/lm (ölçek parametresi dahil, k = 4)")
check(near(blk(o, "omnibus")$rows[[1]]$chi, (sum((mtcars$mpg - mean(mtcars$mpg))^2) - sum(resid(ml)^2)) / phi), "normal: omnibus = (KT0 − KT1)/φ")
og <- run("genlin", wb, list(dv = "breaks", ivs = c("wool", "tension"), dist = "gamma"))
mg <- glmt(breaks ~ wool + tension, Gamma("log"), wb)
D <- deviance(mg); phi_g <- 1 / uniroot(function(v) log(v) - digamma(v) - D / (2 * 54), c(1e-6, 1e8), tol = 1e-12)$root
pg <- blk(og, "parameter_estimates"); kg <- colc(pg, "term") != "(Ölçek)" & !is.na(col(pg, "se"))
wb3 <- wb; wb3$wool <- factor(wb3$wool, levels = rev(levels(wb$wool))); wb3$tension <- factor(wb3$tension, levels = rev(levels(wb$tension)))
mg3 <- glmt(breaks ~ wool + tension, Gamma("log"), wb3)
check(near(col(pg, "b")[kg], coef(mg3)[ord]) && near(col(pg, "se")[kg], summary(mg3, dispersion = phi_g)$coefficients[ord, 2]), "gamma-log: B, SH (ML ölçek)")
check(near(col(pg, "b")[colc(pg, "term") == "(Ölçek)"], phi_g), "gamma ML ölçek (log ν − ψ(ν) = D/2n)")
if (have("MASS")) check(near(1 / MASS::gamma.shape(mg)$alpha, phi_g, 1e-6), "gamma ML ölçek = MASS::gamma.shape")
check(code_runs(og, wb), "üretilen kod çalışıyor (gamma)")
check(is_err(run("genlin", wb, list(dv = "breaks", ivs = "wool", dist = "poisson", link = "logit")), "BAD_OPTION"), "geçersiz dağılım-bağ bileşimi reddedilir")
check(is_err(run("genlin", mtcars, list(dv = "mpg", ivs = "wt", dist = "binomial")), "NOT_TWO_LEVELS"), "binom: iki düzeysiz yanıt reddedilir")
check(is_err(run("genlin", data.frame(y = c(-1, 2, 3, 4, 5), x = 1:5), list(dv = "y", ivs = "x", dist = "gamma"))), "gamma: pozitif olmayan yanıt reddedilir")
check(is_err(run("genlin", data.frame(y = c(1.5, 2, 3, 4, 5), x = 1:5), list(dv = "y", ivs = "x", dist = "poisson"))), "Poisson: sayım olmayan yanıt reddedilir")
wn <- data.frame(`ders saati` = mtcars$wt, `y"z` = mtcars$mpg, check.names = FALSE)
check(code_runs(run("genlin", wn, list(dv = "y\"z", ivs = "ders saati")), wn), "özel karakterli değişken adlarıyla üretilen kod çalışır (genlin)")

# ===================================================================================
cat("\n[loglinear: UCBAdmissions]\n")
u <- as.data.frame(UCBAdmissions); ucb <- u[rep(seq_len(nrow(u)), u$Freq), c("Admit", "Gender", "Dept")]
o <- run("loglinear", ucb, list(factors = c("Admit", "Gender", "Dept"), method = "enter"))
check(is.null(blk(o, "parameter_estimates")), "loglineer: parametre tahminleri isteğe bağlı")
local({
  fitted <- run("loglinear", ucb, list(factors = c("Admit", "Gender", "Dept"), method = "enter", enter_order = 2, parameters = TRUE))
  estimates <- blk(fitted, "parameter_estimates")
  ref <- summary(glmt(Freq ~ (Admit + Gender + Dept)^2, poisson, data = u))$coefficients
  check(near(col(estimates, "b"), ref[, 1]), "loglineer: etkileşimli B = Poisson glm")
  check(near(col(estimates, "se"), ref[, 2]) && near(col(estimates, "p"), ref[, 4]), "loglineer: SH ve p = Poisson glm")
  check(code_runs(fitted, ucb), "loglineer: üretilen parametre kodu çalışır")
  check(is.null(.ll_parameters(as.table(matrix(c(1, 0, 3, 2), 2)), list(1:2))), "loglineer: boş hücreli doymuş modelde tahmin gösterilmez")
  check(is.null(.ll_parameters(array(1, c(8, 8, 8)), list(1:3))), "loglineer: büyük tasarım matrisi kurulmaz")
})
check(std_ok(o), "v0.3 sözleşme + APA + yorum")
dev_of <- function(f) { m <- glmt(f, poisson, data = u); c(deviance(m), df.residual(m), sum(residuals(m, "pearson")^2)) }
kw <- blk(o, "kway_tests"); lr <- col(kw, "lr"); dfk <- col(kw, "df"); pe_ <- col(kw, "pe")
m_main <- dev_of(Freq ~ Admit + Gender + Dept); m_two <- dev_of(Freq ~ (Admit + Gender + Dept)^2)
check(near(lr[1], 2 * sum(ucb_o <- as.vector(xtabs(~ Admit + Gender + Dept, ucb)) * log(as.vector(xtabs(~ Admit + Gender + Dept, ucb)) / (nrow(ucb) / 24)))), "K=1 (eş olasılık) G² bağımsız hesapla")
check(near(lr[2], m_main[1], 1e-5) && dfk[2] == m_main[2] && near(pe_[2], m_main[3], 1e-5), "K=2: yalnız ana etkiler modeli = glm Poisson sapması/Pearson")
check(near(lr[3], m_two[1], 1e-5) && dfk[3] == m_two[2] && near(pe_[3], m_two[3], 1e-5), "K=3: tüm 2-yönlü etkiler (UCB G² = 20.2, sd = 5)")
check(abs(lr[3] - 20.2) < 0.05 && dfk[3] == 5, "UCB Admissions bilinen sonuç: G²(5) ≈ 20.2")
check(near(col(kw, "lr")[4:6], c(lr[1] - lr[2], lr[2] - lr[3], lr[3]), 1e-8), "K-yönlü etkiler = ardışık fark")
pa <- blk(o, "partial_assoc"); pch <- col(pa, "chi")
d2 <- dev_of(Freq ~ Admit * Gender + Admit * Dept + Gender * Dept)[1]
check(near(pch[7], d2 - 0 + 0, 1e-5) || near(pch[7], m_two[1], 1e-5), "kısmi ki-kare: 3-yönlü = doymuş modelden farkı")
d_noAG <- dev_of(Freq ~ Admit * Dept + Gender * Dept)[1]
check(near(pch[4], d_noAG - m_two[1], 1e-5), "kısmi ki-kare: Admit*Gender = glm sapma farkı")
d_noA <- dev_of(Freq ~ Gender + Dept)[1]
check(near(pch[1], d_noA - m_main[1], 1e-5), "kısmi ki-kare: Admit ana etkisi")
fm <- blk(o, "final_model")
check(fm$rows[[2]]$df == 0 && is.null(fm$rows[[2]]$p) && length(blk(o, "cells")$rows) == 24, "doymuş model: sd = 0, 24 hücre, p tanımsız")
ce <- blk(o, "cells"); check(near(col(ce, "o"), col(ce, "e")) && near(sum(col(ce, "o")), 4526), "doymuş modelde beklenen = gözlenen")
check(code_runs(o, ucb), "üretilen kod çalışıyor (enter)")

cat("\n[loglinear: Titanic, geriye doğru eleme]\n")
ti <- as.data.frame(Titanic); tit <- ti[rep(seq_len(nrow(ti)), ti$Freq), c("Class", "Sex", "Age", "Survived")]
ob <- run("loglinear", tit, list(factors = c("Class", "Sex", "Age", "Survived")))
check(std_ok(ob), "geriye doğru eleme sonucu üretildi")
st <- blk(ob, "steps")
check(!is.null(st) && any(colc(st, "dec") == "Silindi"), "eleme adımları var ve en az bir etki silindi")
fin <- blk(ob, "final_model"); finlab <- colc(fin, "item")[1]
check(grepl("Class \\* Sex \\* Age", finlab) && grepl("Class \\* Sex \\* Survived", finlab) && grepl("Class \\* Age \\* Survived", finlab) && !grepl("Sex \\* Age \\* Survived", finlab), "final model: Titanic için bilinen üç üç-yönlü üretici sınıf")
mt3 <- glmt(Freq ~ Class * Sex * Age + Class * Sex * Survived + Class * Age * Survived, poisson, ti)
check(near(fin$rows[[2]]$v, deviance(mt3), 1e-5) && fin$rows[[2]]$df == df.residual(mt3) && near(fin$rows[[3]]$v, sum(residuals(mt3, "pearson")^2), 1e-4), "final model G², sd, Pearson = glm Poisson")
# her kalan aday için p <= alpha (tamamlık): son adımdaki tüm adaylar Korundu
last <- Filter(function(r) r$step == max(col(st, "step")), st$rows)
check(all(vapply(last, function(r) r$p <= 0.05, TRUE)), "son adımda her aday etki anlamlı (p <= .05): eleme durdu")
# bağımsız doğrulama: 4-yönlü silinmesi p
m4 <- glmt(Freq ~ (Class + Sex + Age + Survived)^3, poisson, ti); m4f <- glmt(Freq ~ Class * Sex * Age * Survived, poisson, ti)
check(near(st$rows[[1]]$chi, deviance(m4) - deviance(m4f), 1e-5) && near(deviance(m4f), 0, 1e-6) , "adım 0: 4-yönlü etkinin silinmesi = glm sapma farkı")
check(code_runs(ob, tit), "üretilen kod çalışıyor (geriye eleme)")
o2 <- run("loglinear", tit, list(factors = c("Class", "Sex", "Age", "Survived"), method = "enter", enter_order = 2))
check(near(blk(o2, "final_model")$rows[[2]]$v, deviance(glmt(Freq ~ (Class + Sex + Age + Survived)^2, poisson, ti)), 1e-5), "tek adım: 2. dereceye kadar etkiler = glm")
check(is_err(run("loglinear", tit, list(factors = "Class"))), "tek faktör reddedilir")

# ===================================================================================
cat("\n[ts_acf]\n")
ap <- data.frame(y = as.numeric(AirPassengers)); uk <- data.frame(g = as.numeric(UKgas))
o <- run("ts_acf", ap, list(var = "y", lags = 20, period = 12))
check(std_ok(o), "v0.3 sözleşme + APA + yorum")
a <- stats::acf(ap$y, lag.max = 20, plot = FALSE)$acf[-1]; tb <- blk(o, "acf_table")
check(near(col(tb, "r"), a, 1e-10), "ACF = stats::acf (1e-10)")
check(near(col(tb, "q"), vapply(1:20, function(k) unname(Box.test(ap$y, lag = k, type = "Ljung-Box")$statistic), 0), 1e-8) && near(col(tb, "p"), vapply(1:20, function(k) Box.test(ap$y, lag = k, type = "Ljung-Box")$p.value, 0), 1e-10), "Box-Ljung Q ve p = Box.test(Ljung-Box) her gecikmede")
bs <- sqrt((1 + 2 * c(0, cumsum(a^2)[-20])) / 144)
check(near(col(tb, "se"), bs, 1e-12) && near(col(tb, "se")[1], 1 / sqrt(144)), "Bartlett std. hata formülü")
check(near(col(blk(o, "pacf_table"), "r"), stats::pacf(ap$y, lag.max = 20, plot = FALSE)$acf, 1e-10), "PACF = stats::pacf")
ac <- Filter(function(b) identical(b$kind, "acf"), o$blocks)
check(length(ac) == 2 && near(unlist(ac[[1]]$data$values), a, 1e-10) && near(ac[[1]]$data$bound, 1.96 / sqrt(144)), "iki acf grafiği (ACF, PACF), sınır ±1.96/√n")
o <- run("ts_acf", ap, list(var = "y", lags = 15, log = TRUE, diff = 1, sdiff = 1, period = 12, se_method = "independence", pacf = FALSE))
xx <- diff(diff(log(ap$y)), lag = 12)
check(near(col(blk(o, "acf_table"), "r"), stats::acf(xx, lag.max = 15, plot = FALSE)$acf[-1], 1e-10) && nplots(o, "acf") == 1, "log + fark + mevsimsel fark dönüşümü, bağımsızlık SH")
check(near(col(blk(o, "acf_table"), "se"), rep(1 / sqrt(length(xx)), 15)), "bağımsızlık modeli SH = 1/√n")
check(code_runs(o, ap), "üretilen kod çalışıyor")
check(is_err(run("ts_acf", data.frame(y = c(1, 2)), list(var = "y")), "TOO_FEW_OBS"), "çok kısa seri reddedilir")
check(is_err(run("ts_acf", ap, list(var = "y", sdiff = 1, period = 1)), "BAD_OPTION"), "mevsimsel fark için periyot >= 2 gerekir")

# ===================================================================================
cat("\n[ts_arima]\n")
lhd <- data.frame(x = as.numeric(lh))
o <- run("ts_arima", lhd, list(var = "x", p = 1, d = 0, q = 0, h = 5))
check(std_ok(o), "v0.3 sözleşme + APA + yorum")
pt <- blk(o, "parameters")
check(near(col(pt, "b"), c(0.5739, 2.4133), 1e-4) && near(col(pt, "se"), c(0.1161, 0.1466), 1e-4), "lh AR(1): yayımlanmış (?arima) tahminler ve SH")
fm <- blk(o, "model_fit")$rows[[1]]
check(near(fm$aic, 64.76, 0.01), "lh AR(1) AIC = 64.76 (?arima)")
fa <- arima(lh, order = c(1, 0, 0), method = "ML")
check(near(col(pt, "b"), coef(fa), 1e-6) && near(fm$aic, fa$aic, 1e-8) && near(fm$bic, BIC(fa), 1e-8), "katsayı, AIC, BIC = stats::arima (ML)")
e <- as.numeric(residuals(fa)); y <- as.numeric(lh)
check(near(fm$rmse, sqrt(mean(e^2)), 1e-10) && near(fm$mape, mean(abs(e / y)) * 100, 1e-8), "RMSE, MAPE bağımsız hesap")
check(near(fm$r2, 1 - sum(e^2) / sum((y - mean(y))^2), 1e-10) && near(fm$r2s, 1 - sum(e^2) / sum((y - mean(y))^2), 1e-10), "R², durağan R² (d = 0: ortalama modeli)")
lb <- blk(o, "ljung_box")$rows[[1]]; bx <- Box.test(e, lag = 16, type = "Ljung-Box", fitdf = 1)
check(near(lb$q, unname(bx$statistic), 1e-8) && lb$df == 15 && near(lb$p, bx$p.value, 1e-8), "artık Ljung-Box = Box.test(fitdf = p+q)")
pr <- predict(fa, n.ahead = 5); fc <- blk(o, "forecast")
check(near(col(fc, "f"), pr$pred, 1e-8) && near(col(fc, "lo"), pr$pred - qnorm(.975) * pr$se, 1e-8), "öngörü ve %95 GA = predict()")
check(nplots(o, "xy") == 1 && nplots(o, "acf") == 1, "xy (gözlenen+uyum+öngörü+GA) ve artık ACF grafikleri")
sr <- Filter(function(b) identical(b$kind, "xy"), o$blocks)[[1]]$data$series
xd <- Filter(function(b) identical(b$kind, "xy"), o$blocks)[[1]]$data
check(length(sr) == 3 && isTRUE(sr[[2]]$thin) && isTRUE(sr[[3]]$dash), "xy: 3 seri (gözlenen düz, uyum ince, öngörü kesikli)")
check(length(xd$bands) == 1 && xd$bands[[1]]$name == "%95 GA" && length(xd$bands[[1]]$x) == 5 && near(unlist(xd$bands[[1]]$lower), pr$pred - qnorm(.975) * pr$se, 1e-8), "xy: tek %95 GA bandı (bands)")
check(code_runs(o, lhd), "üretilen kod çalışıyor (AR(1))")
usd <- data.frame(z = as.numeric(USAccDeaths))
o <- run("ts_arima", usd, list(var = "z", p = 0, d = 1, q = 1, sp = 0, sd = 1, sq = 1, period = 12, h = 12, const = FALSE))
pt <- blk(o, "parameters"); fu <- arima(USAccDeaths, order = c(0, 1, 1), seasonal = list(order = c(0, 1, 1)), method = "ML")
check(near(col(pt, "b"), -coef(fu), 1e-4) && near(-col(pt, "b"), c(-0.4303, -0.5528), 1e-4), "USAccDeaths (0,1,1)(0,1,1)12: yayımlanmış MA = -0.4303, SMA = -0.5528; SPSS işareti tersi")
check(near(blk(o, "model_fit")$rows[[1]]$aic, 856.88, 0.01) && identical(blk(o, "model_description")$rows[[3]]$v, "Yok"), "USAccDeaths AIC = 856.88; fark alınan modelde sabit yok")
fm <- blk(o, "model_fit")$rows[[1]]; e <- as.numeric(residuals(fu))[-(1:13)]; yy <- as.numeric(USAccDeaths)[-(1:13)]; w <- diff(diff(as.numeric(USAccDeaths), lag = 12))
check(near(fm$r2s, 1 - sum(e^2) / sum((w - mean(w))^2), 1e-10) && near(fm$rmse, sqrt(mean(e^2)), 1e-10), "durağan R² (Harvey) ve RMSE: ilk d + D·s gözlem dışlanır")
check(length(blk(o, "forecast")$rows) == 12 && code_runs(o, usd), "12 aylık öngörü; mevsimsel modelin kodu çalışır")
o <- run("ts_arima", lhd, list(var = "x", p = 1, d = 1, q = 0, const = TRUE))
check(length(o$warnings) >= 1 && is.null(o$error), "d > 0 iken sabit isteği uyarıyla yok sayılır")
check(is_err(run("ts_arima", ap, list(var = "y", sp = 1, period = 1)), "BAD_OPTION"), "mevsimsel terim için periyot >= 2 gerekir")
check(is_err(run("ts_arima", ap, list(var = "y", p = 9)), "BAD_OPTION"), "p aralık dışı reddedilir")
check(is_err(run("ts_arima", data.frame(y = 1:6 + 0.1), list(var = "y", p = 3, q = 3))), "çok kısa seri için büyük model reddedilir")

# ===================================================================================
cat("\n[ts_expsmooth]\n")
o <- run("ts_expsmooth", ap, list(var = "y", type = "hw_mult", period = 12, h = 12))
check(std_ok(o), "v0.3 sözleşme + APA + yorum")
hw <- HoltWinters(ts(ap$y, frequency = 12), seasonal = "multiplicative")
pm <- blk(o, "parameters")
check(near(col(pm, "v"), c(hw$alpha, hw$beta, hw$gamma), 1e-8) && identical(colc(pm, "rname"), c("alpha", "beta", "gamma")), "α, β(Gamma), γ(Delta) = stats::HoltWinters")
check(near(blk(o, "model_fit")$rows[[1]]$sse, hw$SSE, 1e-6) && near(col(blk(o, "states"), "v"), as.numeric(hw$coefficients), 1e-8), "SSE ve son durum = HoltWinters")
xh <- as.numeric(hw$fitted[, "xhat"]); ee <- ap$y[-(1:12)] - xh
fm <- blk(o, "model_fit")$rows[[1]]
check(near(fm$rmse, sqrt(mean(ee^2)), 1e-8) && near(fm$mae, mean(abs(ee)), 1e-8), "RMSE, MAE bağımsız hesap (ilk mevsim başlangıç)")
pp <- predict(hw, 12, prediction.interval = TRUE, level = .95)
check(near(col(blk(o, "forecast"), "f"), pp[, "fit"], 1e-8) && near(col(blk(o, "forecast"), "hi"), pp[, "upr"], 1e-8), "öngörü ve GA = predict.HoltWinters")
check(code_runs(o, ap), "üretilen kod çalışıyor (HW çarpımsal)")
oa <- run("ts_expsmooth", uk, list(var = "g", type = "hw_add", period = 4, h = 4))
ha <- HoltWinters(UKgas, seasonal = "additive")
check(near(col(blk(oa, "parameters"), "v"), c(ha$alpha, ha$beta, ha$gamma), 1e-8) && near(blk(oa, "model_fit")$rows[[1]]$sse, ha$SSE, 1e-6), "UKgas Holt-Winters toplamsal = HoltWinters")
os <- run("ts_expsmooth", lhd, list(var = "x", type = "simple", h = 3))
hs <- HoltWinters(lh, gamma = FALSE, beta = FALSE); al <- hs$alpha; xv <- as.numeric(lh)
lv <- xv[1]; sse <- 0; for (t in 2:length(xv)) { sse <- sse + (xv[t] - lv)^2; lv <- al * xv[t] + (1 - al) * lv }
check(near(blk(os, "model_fit")$rows[[1]]$sse, sse, 1e-8) && near(sse, hs$SSE, 1e-8), "basit düzeltme: elle özyineleme SSE = HoltWinters")
oh <- run("ts_expsmooth", ap, list(var = "y", type = "holt", h = 6))
hh <- HoltWinters(ts(ap$y), gamma = FALSE)
check(near(col(blk(oh, "parameters"), "v"), c(hh$alpha, hh$beta), 1e-8) && is.null(oh$error), "Holt doğrusal eğilim = HoltWinters")
check(is_err(run("ts_expsmooth", ap, list(var = "y", type = "hw_add", period = 1)), "BAD_OPTION"), "mevsimsel modelde periyot < 2 reddedilir")
check(is_err(run("ts_expsmooth", data.frame(y = c(-1, 5, 3, 8, 9, 12, 7, 6, 11, 13, 4, 9, 14, 3, 8, 6, 5)), list(var = "y", type = "hw_mult", period = 4)), "BAD_OPTION"), "çarpımsal: pozitif olmayan değer reddedilir")

# ===================================================================================
cat("\n[ts_decompose]\n")
for (tp in c("additive", "multiplicative")) {
  o <- run("ts_decompose", ap, list(var = "y", period = 12, type = tp, save = TRUE))
  de <- decompose(ts(ap$y, frequency = 12), type = tp)
  check(std_ok(o), paste(tp, ": sözleşme + APA + yorum"))
  check(near(col(blk(o, "seasonal_factors"), "f"), de$figure, 1e-10), paste(tp, ": mevsimsel faktörler = decompose()$figure"))
  cp <- blk(o, "components"); tr <- col(cp, "tr"); ra <- col(cp, "ra")
  check(near(tr[is.finite(tr)], as.numeric(de$trend)[is.finite(as.numeric(de$trend))], 1e-8) && near(ra[is.finite(ra)], as.numeric(de$random)[is.finite(as.numeric(de$random))], 1e-8), paste(tp, ": trend ve düzensiz bileşen"))
  sa <- if (tp == "additive") ap$y - as.numeric(de$seasonal) else ap$y / as.numeric(de$seasonal)
  check(near(col(cp, "sa"), sa, 1e-8) && near(unlist(o$saved$columns[[2]]$values), sa, 1e-8) && identical(vapply(o$saved$columns, function(z) z$name, ""), c("SAF_1", "SAS_1", "STC_1", "ERR_1")), paste(tp, ": mevsimden arındırılmış seri, kaydedilen sütunlar"))
  check(nplots(o, "xy") == 3 && code_runs(o, ap), paste(tp, ": 3 bileşen grafiği, kod çalışır"))
}
check(abs(sum(col(blk(run("ts_decompose", ap, list(var = "y", period = 12)), "seasonal_factors"), "f"))) < 1e-8, "toplamsal faktörlerin toplamı 0")
check(is_err(run("ts_decompose", data.frame(y = 1:20 + 0.5), list(var = "y", period = 12)), "TOO_FEW_OBS"), "iki periyottan kısa seri reddedilir")
check(is_err(run("ts_decompose", ap, list(var = "y", period = 1)), "BAD_OPTION"), "periyot 1 reddedilir")
dna <- ap; dna$y[c(5, 50)] <- NA
o <- run("ts_decompose", dna, list(var = "y", period = 12, save = TRUE))
check(length(o$saved$columns[[1]]$values) == 144 && is.null(o$saved$columns[[1]]$values[[5]]) && o$warnings[[1]]$code == "NA_REMOVED", "eksik değerli satırlarda kaydedilen sütun özgün satırlara hizalı")

# ===================================================================================
cat("\n[curvefit]\n")
cr <- data.frame(y = as.numeric(cars$dist), x = cars$speed)
allm <- c("linear", "logarithmic", "inverse", "quadratic", "cubic", "compound", "power", "s", "growth", "exponential", "logistic")
o <- run("curvefit", cr, list(dv = "y", x = "x", models = allm, upper = 1000))
check(std_ok(o), "v0.3 sözleşme + APA + yorum (11 model)")
ms <- blk(o, "model_summary"); rows <- ms$rows; names(rows) <- allm
L <- list(linear = lm(y ~ x, cr), logarithmic = lm(y ~ log(x), cr), inverse = lm(y ~ I(1 / x), cr), quadratic = lm(y ~ x + I(x^2), cr), cubic = lm(y ~ x + I(x^2) + I(x^3), cr),
          compound = lm(log(y) ~ x, cr), power = lm(log(y) ~ log(x), cr), s = lm(log(y) ~ I(1 / x), cr), growth = lm(log(y) ~ x, cr), exponential = lm(log(y) ~ x, cr), logistic = lm(log(1 / y - 1 / 1000) ~ x, cr))
ok_r2 <- all(vapply(allm, function(m) near(rows[[m]]$r2, summary(L[[m]])$r.squared, 1e-10) && near(rows[[m]]$f, unname(summary(L[[m]])$fstatistic[1]), 1e-6), TRUE))
check(ok_r2, "R² ve F: 11 modelin hepsi lm (dönüştürülmüş ölçek) ile eşit")
check(near(c(rows$linear$b0, rows$linear$b1), coef(L$linear)) && near(c(rows$quadratic$b0, rows$quadratic$b1, rows$quadratic$b2), coef(L$quadratic)) &&
      near(c(rows$cubic$b0, rows$cubic$b1, rows$cubic$b2, rows$cubic$b3), coef(L$cubic)), "doğrusal, ikinci ve üçüncü derece parametreleri = lm")
check(near(c(rows$compound$b0, rows$compound$b1), exp(coef(L$compound))) && near(c(rows$power$b0, rows$power$b1), c(exp(coef(L$power)[1]), coef(L$power)[2])) &&
      near(c(rows$s$b0, rows$s$b1), coef(L$s)) && near(c(rows$growth$b0, rows$growth$b1), coef(L$growth)) &&
      near(c(rows$exponential$b0, rows$exponential$b1), c(exp(coef(L$exponential)[1]), coef(L$exponential)[2])) && near(c(rows$logistic$b0, rows$logistic$b1), exp(coef(L$logistic))), "bileşik, kuvvet, S, büyüme, üstel, lojistik: model parametreleri (ters dönüşüm)")
cq <- blk(o, "coefficients_quadratic"); sq <- summary(L$quadratic)$coefficients
check(near(col(cq, "se")[c(1, 2, 3)], sq[c(2, 3, 1), 2]) && near(col(cq, "t")[1:3], sq[c(2, 3, 1), 3]) && near(col(cq, "p")[1:3], sq[c(2, 3, 1), 4]), "ikinci derece: SH, t, Sig. = lm")
aq <- blk(o, "anova_quadratic")$rows; a0 <- anova(L$quadratic)
check(near(aq[[1]]$ss, sum(a0[["Sum Sq"]][1:2])) && near(aq[[2]]$ss, a0[["Sum Sq"]][3]) && near(aq[[1]]$f, unname(summary(L$quadratic)$fstatistic[1])), "ANOVA tablosu (regresyon/artık/toplam)")
# nls ile doğrulama: lm'nin (log ölçekte) çözümü nls başlangıcı; özgün ölçekte nls SSE <= lm tabanlı SSE
cx <- tryCatch(nls(y ~ b0 * exp(b1 * x), cr, start = list(b0 = rows$exponential$b0, b1 = rows$exponential$b1)), error = function(e) NULL)
if (!is.null(cx)) check(deviance(cx) <= sum((cr$y - rows$exponential$b0 * exp(rows$exponential$b1 * cr$x))^2) + 1e-9 && abs(coef(cx)[2] - rows$exponential$b1) < 0.1, "üstel: nls çözümü, doğrusallaştırılmış çözüme yakın ve özgün ölçekte SSE ≤")
cn <- tryCatch(nls(y ~ b0 * x^b1, cr, start = list(b0 = rows$power$b0, b1 = rows$power$b1)), error = function(e) NULL)
if (!is.null(cn)) check(deviance(cn) <= sum((cr$y - rows$power$b0 * cr$x^rows$power$b1)^2) + 1e-9, "kuvvet: nls SSE ≤ doğrusallaştırılmış çözümün özgün ölçekte SSE'si")
xyp <- Filter(function(b) identical(b$kind, "xy"), o$blocks)[[1]]$data$series
check(length(xyp) == 12 && identical(xyp[[1]]$mode, "points") && identical(xyp[[2]]$mode, "line"), "xy grafiği: gözlenen noktalar + 11 eğri")
check(code_runs(o, cr), "üretilen kod çalışıyor (11 model)")
# zaman (x yok), uygunsuz modeller atlanır
neg <- data.frame(y = c(-2, 1, 4, 9, 20, 30, 41, 62, 80, 99))
o <- run("curvefit", neg, list(dv = "y", models = c("linear", "compound", "logistic", "power")))
check(is.null(o$error) && length(blk(o, "model_summary")$rows) == 1 && sum(vapply(o$warnings, function(w) w$code == "MODEL_SKIPPED", TRUE)) == 3, "x yok (sıra = zaman); negatif Y için log/lojistik modeller uyarıyla atlanır")
check(near(blk(o, "model_summary")$rows[[1]]$b1, unname(coef(lm(neg$y ~ seq_along(neg$y)))[2])), "x yokken t = 1..n")
check(is_err(run("curvefit", neg, list(dv = "y", models = "compound")), "BAD_OPTION"), "hiçbir model uygulanamazsa hata")
cw <- data.frame(`ürün y` = cr$y, `hız x` = cr$x, check.names = FALSE)
check(code_runs(run("curvefit", cw, list(dv = "ürün y", x = "hız x", models = c("linear", "cubic", "power"))), cw), "özel karakterli değişken adlarıyla kod çalışır (curvefit)")

# ===================================================================================
cat("\n[ordreg]\n")
# polr katsayıları ile terim adına göre eşleştirerek karşılaştır (b ve SH)
cmp_polr <- function(pe, fp, tb = 1e-4, ts = 2e-4) {
  kk <- !is.na(col(pe, "se")); nt <- length(fp$zeta)
  tm <- colc(pe, "term")[kk]; tm[-seq_len(nt)] <- gsub("\\[(\\w+) = (\\w+)\\]", "\\1\\2", tm[-seq_len(nt)])
  b <- setNames(col(pe, "b")[kk], c(names(fp$zeta), tm[-seq_len(nt)])); se <- setNames(col(pe, "se")[kk], names(b))
  pb <- c(fp$zeta, coef(fp)); ps <- setNames(sqrt(diag(vcov(fp))), rownames(vcov(fp)))
  all(names(pb) %in% names(b)) && length(pb) == length(b) && near(b[names(pb)], pb, tb) && near(se[names(pb)], ps[names(pb)], ts)
}
if (have("MASS")) {
  hs <- MASS::housing; h <- hs[rep(seq_len(nrow(hs)), hs$Freq), c("Sat", "Infl", "Type", "Cont")]
  o <- run("ordreg", h, list(dv = "Sat", ivs = c("Infl", "Type", "Cont")))
  check(std_ok(o), "v0.3 sözleşme + APA + yorum")
  pe <- blk(o, "parameter_estimates"); tm <- colc(pe, "term")
  # MASS::polr (yayımlanmış: 3479.149; InflHigh 1.2888191, ...) — SPSS gibi son düzey referans için düzeyler ters çevrilir
  h2 <- h; for (v in c("Infl", "Type", "Cont")) h2[[v]] <- factor(h2[[v]], levels = rev(levels(h[[v]])))
  fp <- MASS::polr(Sat ~ Infl + Type + Cont, h2, Hess = TRUE, control = list(reltol = 1e-14, maxit = 1000))
  se_p <- sqrt(diag(vcov(fp)))
  kk <- !is.na(col(pe, "se"))
  check(cmp_polr(pe, fp), "eşikler, konum parametreleri ve SH = MASS::polr (1e-4)")
  check(near(blk(o, "model_fitting")$rows[[2]]$m2ll, fp$deviance, 1e-6), "−2LL (son) = polr deviance (1e-6)")
  fp0 <- MASS::polr(Sat ~ Infl + Type + Cont, h, Hess = TRUE, control = list(reltol = 1e-14, maxit = 1000))
  check(near(coef(fp0)[c("InflHigh", "TypeApartment", "TypeAtrium", "TypeTerrace", "ContHigh")], c(1.2888191, -0.5723500, -0.3661864, -1.0910146, 0.3602840), 1e-5) && abs(fp0$deviance - 3479.149) < 1e-3, "yayımlanmış MASS örneği (Venables-Ripley housing): katsayılar ve deviance = 3479.149")
  check(near(-col(pe, "b")[tm == "[Infl = Low]"], coef(fp0)["InflHigh"], 1e-4), "referans değişimi: [Infl=Low] (ref High) = −InflHigh (ref Low)")
  mfi <- blk(o, "model_fitting")$rows
  ll0 <- sum(table(h$Sat) * log(table(h$Sat) / nrow(h)))
  check(near(mfi[[1]]$m2ll, -2 * ll0, 1e-8) && near(mfi[[2]]$chi, -2 * ll0 - fp$deviance, 1e-6) && mfi[[2]]$df == 6, "yalnız eşik modeli −2LL ve ki-kare farkı (sd = 6)")
  n <- nrow(h); ll1 <- -fp$deviance / 2; cs <- 1 - exp(2 / n * (ll0 - ll1)); nr <- cs / (1 - exp(2 / n * ll0))
  check(near(col(blk(o, "pseudo_r2"), "v"), c(cs, nr, 1 - ll1 / ll0), 1e-8), "Cox-Snell, Nagelkerke, McFadden formülleri")
  # uyum iyiliği: altnüfus (Infl x Type x Cont) bağımsız hesap
  pb <- predict(fp, type = "probs"); key <- paste(h$Infl, h$Type, h$Cont)
  Ob <- table(key, h$Sat); Pb <- apply(pb, 2, function(z) tapply(z, key, function(q) q[1]))[rownames(Ob), ]; Eb <- Pb * rowSums(Ob)
  gof <- blk(o, "goodness_of_fit")$rows
  check(near(gof[[1]]$chi, sum((Ob - Eb)^2 / Eb), 1e-5) && near(gof[[2]]$chi, 2 * sum(ifelse(Ob > 0, Ob * log(Ob / Eb), 0)), 1e-5) && gof[[1]]$df == 40, "Pearson ve sapma uyum iyiliği (36 altnüfus, sd = 40)")
  pl <- blk(o, "parallel_lines")$rows
  # bağımsız genel model: nlminb ile aynı olabilirlik
  X <- model.matrix(~ Infl + Type + Cont, h2)[, -1]; yi <- as.integer(h2$Sat); K <- 3; nX <- ncol(X)
  ll_gen <- function(par) { th <- par[1:2]; B <- matrix(par[-(1:2)], nX, 2)
    C <- cbind(0, plogis(th[1] - X %*% B[, 1]), plogis(th[2] - X %*% B[, 2]), 1); P <- C[cbind(seq_along(yi), yi + 1)] - C[cbind(seq_along(yi), yi)]
    if (any(!is.finite(P)) || any(P <= 0)) return(1e10); -sum(log(P)) }
  st <- c(fp$zeta, rep(coef(fp), 2)); gf <- nlminb(st, ll_gen, control = list(iter.max = 5000, rel.tol = 1e-14))
  check(near(pl[[2]]$m2ll, 2 * gf$objective, 1e-4) && pl[[2]]$df == 6 && near(pl[[2]]$chi, fp$deviance - 2 * gf$objective, 1e-4) && pl[[2]]$chi >= 0, "paralel çizgiler: genel model −2LL bağımsız nlminb ile; ki-kare farkı, sd = 6")
  for (lnk in c("probit", "cloglog")) {
    ol <- run("ordreg", h, list(dv = "Sat", ivs = c("Infl", "Type", "Cont"), link = lnk, parallel = FALSE))
    fl <- MASS::polr(Sat ~ Infl + Type + Cont, h2, method = lnk, Hess = TRUE, control = list(reltol = 1e-14, maxit = 1000))
    pl_ <- blk(ol, "parameter_estimates"); kl <- !is.na(col(pl_, "se"))
    check(is.null(ol$error) && cmp_polr(pl_, fl) && near(blk(ol, "model_fitting")$rows[[2]]$m2ll, fl$deviance, 1e-6), paste0(lnk, " bağı = MASS::polr(method = '", lnk, "')"))
  }
  check(code_runs(o, h), "üretilen kod çalışıyor (3 faktör)")
  check(is.null(blk(run("ordreg", h, list(dv = "Sat", ivs = c("Infl", "Type", "Cont"), parallel = FALSE)), "parallel_lines")), "paralel çizgiler isteğe bağlı")
} else cat("  (MASS yok: polr karşılaştırmaları atlandı)\n")
# kovaryatlı, MASS'sız bağımsız doğrulama: skor ≈ 0 ve polr (varsa)
set.seed(7); n <- 300; x1 <- rnorm(n); x2 <- rnorm(n); g <- factor(sample(c("a", "b", "c"), n, TRUE))
lat <- 0.9 * x1 - 0.6 * x2 + 0.5 * (g == "a") + rlogis(n)
yy <- cut(lat, c(-Inf, -1, 0.3, 1.4, Inf), labels = c("d", "o", "y", "ç"), ordered_result = TRUE)
sim <- data.frame(yy, x1, x2, g)
o <- run("ordreg", sim, list(dv = "yy", ivs = c("x1", "x2", "g")))
check(std_ok(o), "kovaryat + faktör, 4 kategori: sonuç üretildi")
lk <- .or_link("logit"); dsn <- .or_design(sim, "g", c("x1", "x2")); fitc <- .or_fit(dsn$X, as.integer(sim$yy), 4, lk)
check(max(abs(.or_ll(fitc$par, dsn$X, as.integer(sim$yy), 4, lk)$grad)) < 1e-6, "ML noktasında gradyan ≈ 0 (kendi analitik gradyanı)")
gnum <- vapply(seq_along(fitc$par), function(i) { h_ <- 1e-6; pp <- fitc$par; pm <- fitc$par; pp[i] <- pp[i] + h_; pm[i] <- pm[i] - h_
  (.or_ll(pp, dsn$X, as.integer(sim$yy), 4, lk, FALSE)$ll - .or_ll(pm, dsn$X, as.integer(sim$yy), 4, lk, FALSE)$ll) / (2 * h_) }, 0)
chk_g <- .or_ll(fitc$par + 0.05, dsn$X, as.integer(sim$yy), 4, lk)
gnum2 <- vapply(seq_along(fitc$par), function(i) { h_ <- 1e-6; pp <- fitc$par + 0.05; pm <- pp; pp[i] <- pp[i] + h_; pm[i] <- pm[i] - h_
  (.or_ll(pp, dsn$X, as.integer(sim$yy), 4, lk, FALSE)$ll - .or_ll(pm, dsn$X, as.integer(sim$yy), 4, lk, FALSE)$ll) / (2 * h_) }, 0)
check(near(chk_g$grad, gnum2, 1e-4), "analitik gradyan = sayısal gradyan")
if (have("MASS")) {
  sim2 <- sim; sim2$g <- factor(sim2$g, levels = rev(levels(sim2$g)))
  fq <- MASS::polr(yy ~ x1 + x2 + g, sim2, Hess = TRUE, control = list(reltol = 1e-14, maxit = 1000)); pe <- blk(o, "parameter_estimates")
  check(cmp_polr(pe, fq) && near(blk(o, "model_fitting")$rows[[2]]$m2ll, fq$deviance, 1e-6), "kovaryat + faktör: polr ile eşit")
}
check(is_err(run("ordreg", sim, list(dv = "yy", ivs = "yy")), "UNKNOWN") || !is.null(run("ordreg", sim, list(dv = "yy", ivs = "yy"))$error), "bağımlı değişken yordayıcı olamaz")
check(is_err(run("ordreg", data.frame(y = rnorm(40), x = rnorm(40)), list(dv = "y", ivs = "x"))), "sürekli bağımlı değişken (çok düzeyli) reddedilir")
sw <- data.frame(`kat y` = sim$yy, `x 1` = sim$x1, check.names = FALSE)
check(code_runs(run("ordreg", sw, list(dv = "kat y", ivs = "x 1")), sw), "özel karakterli değişken adlarıyla kod çalışır (ordreg)")

# ===================================================================================
cat("\n[custom_tables]\n")
ex <- read.csv(file.path(root, "inst", "sample", "ornek-veri.csv"), encoding = "UTF-8")
o <- run("custom_tables", ex, list(rows = "bolum", col = "cinsiyet", summary = "final_notu", stats = c("n", "row_pct", "col_pct", "total_pct", "mean", "sd", "median")))
check(std_ok(o), "v0.3 sözleşme + APA + yorum")
tb <- blk(o, "custom_table"); nm <- colc(tb, "label"); bl <- sort(unique(ex$bolum)); gl <- sort(unique(ex$cinsiyet))
tt <- table(ex$bolum, ex$cinsiyet)
ok <- TRUE
for (i in seq_along(bl)) for (j in seq_along(gl)) {
  r <- tb$rows[[i]]; sel <- ex$bolum == bl[i] & ex$cinsiyet == gl[j]
  ok <- ok && near(r[[paste0("c", j, "_n")]], tt[i, j]) && near(r[[paste0("c", j, "_row_pct")]], 100 * tt[i, j] / sum(tt[i, ])) && near(r[[paste0("c", j, "_col_pct")]], 100 * tt[i, j] / sum(tt[, j])) &&
    near(r[[paste0("c", j, "_total_pct")]], 100 * tt[i, j] / 100) && near(r[[paste0("c", j, "_mean")]], mean(ex$final_notu[sel])) && near(r[[paste0("c", j, "_sd")]], sd(ex$final_notu[sel])) && near(r[[paste0("c", j, "_median")]], median(ex$final_notu[sel]))
}
check(ok, "N, satır %, sütun %, toplam %, ortalama, SS, ortanca = table/prop.table/tapply")
tr <- tb$rows[[length(tb$rows)]]
check(identical(tr$label, "Toplam") && near(tr$t_n, 100) && near(tr$c1_n, sum(tt[, 1])) && near(tr$t_mean, mean(ex$final_notu)) && near(tb$rows[[1]]$t_n, sum(tt[1, ]), 1e-12), "toplam satırı ve sütunu")
check(length(tb$columnGroups) == 4 && sum(vapply(tb$columnGroups, function(g) g$span, 0)) == length(tb$columns), "üst başlık grupları sütun sayısıyla uyumlu")
o2 <- run("custom_tables", ex, list(rows = c("bolum", "cinsiyet"), col = "gecti", stats = c("n", "col_pct")))
t2 <- blk(o2, "custom_table"); x3 <- table(ex$bolum, ex$cinsiyet, ex$gecti)
check(length(t2$rows) == 7 && identical(t2$rows[[1]][["_group"]], bl[1]) && near(t2$rows[[1]]$c1_n, x3[1, 1, 1]) && near(t2$rows[[1]]$c2_n, x3[1, 1, 2]), "iki katmanlı (iç içe) satırlar: N")
check(near(t2$rows[[1]]$c1_col_pct, 100 * x3[1, 1, 1] / sum(x3[1, , 1])) && near(t2$rows[[2]]$c1_col_pct, 100 * x3[1, 2, 1] / sum(x3[1, , 1])), "iç içe: sütun % en dış kategori içinde")
check(code_runs(o2, ex) && code_runs(o, ex), "üretilen kod çalışıyor")
o3 <- run("custom_tables", ex, list(rows = "bolum", stats = c("n", "mean"), summary = "final_notu", totals = FALSE))
check(is.null(o3$error) && length(blk(o3, "custom_table")$rows) == 3 && near(blk(o3, "custom_table")$rows[[2]]$c1_mean, mean(ex$final_notu[ex$bolum == bl[2]])), "sütun değişkeni yok, toplam satırı yok")
check(is_err(run("custom_tables", ex, list(rows = "bolum", stats = "mean")), "BAD_OPTION"), "ortalama için özet değişkeni gerekir")
check(is_err(run("custom_tables", ex, list(rows = c("bolum", "cinsiyet", "gecti", "memnuniyet"))), NULL), "4 iç içe satır düzeyi reddedilir")
ex_na <- ex; ex_na$bolum[1:3] <- NA
o4 <- run("custom_tables", ex_na, list(rows = "bolum", col = "cinsiyet"))
check(is.null(o4$error) && o4$warnings[[1]]$code == "NA_REMOVED" && near(tail(blk(o4, "custom_table")$rows, 1)[[1]]$t_n, 97), "eksik değerli satırlar çıkarılır ve uyarılır")


# ---- v0.4: 3 düzey iç içe, alt alta, katman, ara toplam, karşılaştırma testleri ----
set.seed(11)
sy <- data.frame(g = factor(sample(c("a", "b", "c"), 600, TRUE)), h = factor(sample(c("u", "v"), 600, TRUE)), k = factor(sample(c("p", "q", "r"), 600, TRUE)),
                 sc = factor(sample(c("e", "f"), 600, TRUE)), stringsAsFactors = FALSE)
sy$y <- factor(ifelse(runif(600) < c(a = .25, b = .5, c = .75)[as.character(sy$g)], "evet", "hayir"))
sy$x <- rnorm(600, c(a = 10, b = 12, c = 15)[as.character(sy$g)], 3); sy$x[sample(600, 20)] <- NA
rowsOf <- function(tb) tb$rows
find_row <- function(tb, ...) { q <- list(...); for (r in tb$rows) if (all(vapply(names(q), function(n) identical(r[[n]], q[[n]]), TRUE))) return(r); NULL }
cv <- function(r, key) { v <- r[[key]]; if (is.list(v)) v$v else v }
cf <- function(r, key) { v <- r[[key]]; if (is.list(v)) v$flag else "" }
# 3 düzey iç içe satır × 2 düzey iç içe sütun
o5 <- run("custom_tables", sy, list(rows = c("g", "h", "k"), col = c("sc", "y"), stats = c("n", "row_pct", "col_pct", "total_pct")))
t5 <- blk(o5, "custom_table"); x5 <- table(sy$g, sy$h, sy$k, sy$sc, sy$y)
r5 <- find_row(t5, `_group` = "b", g2 = "v", label = "p")
check(std_ok(o5) && !is.null(r5), "3 düzey iç içe satırlar (g2 sütunu, grup başında)")
# sütunlar: (e,evet)=c? yaprak sırası: sc düzeyi × y düzeyi
cl_ok <- TRUE
for (a in 1:2) for (b in 1:2) { j <- (a - 1) * 2 + b; n <- x5["b", "v", "p", a, b]
  cl_ok <- cl_ok && near(r5[[paste0("c", j, "_n")]], n) && near(r5[[paste0("c", j, "_total_pct")]], 100 * n / 600) &&
    near(r5[[paste0("c", j, "_col_pct")]], 100 * n / sum(x5["b", "v", , a, b])) && near(r5[[paste0("c", j, "_row_pct")]], 100 * n / sum(x5["b", "v", "p", a, ])) }
check(cl_ok, "3×2 iç içe: Sayı, Satır % (en iç sütun düzeyi), Sütun % (en iç satır düzeyi), Tablo %")
check(!is.null(t5$columnGroups2) && sum(vapply(t5$columnGroups2, function(g) g$span, 0)) == length(t5$columns) &&
      sum(vapply(t5$columnGroups, function(g) g$span, 0)) == length(t5$columns) && length(t5$columnGroups2) == 4, "columnGroups2: iki sıra üst başlık, açıklıklar sütun sayısıyla uyumlu")
check(code_runs(o5, sy), "iç içe kod çalışıyor")
# alt alta
o6 <- run("custom_tables", sy, list(rows = c("g", "h"), col = "y", rowmode = "stacked", stats = c("n", "col_pct")))
t6 <- blk(o6, "custom_table")
check(length(t6$rows) == 4 + 3 && identical(t6$rows[[1]][["_group"]], "g") && identical(t6$rows[[5]][["_group"]], "h") && near(t6$rows[[5]]$c1_n, sum(sy$h == "u" & sy$y == "evet")) &&
      near(t6$rows[[6]]$c1_col_pct, 100 * sum(sy$h == "v" & sy$y == "evet") / sum(sy$y == "evet")), "alt alta (stacking): her değişken ayrı blok, kendi sütun %")
check(code_runs(o6, sy), "alt alta kod çalışıyor")
check(is_err(run("custom_tables", sy, list(rows = c("g", "h"), layer = "k", rowmode = "stacked")), NULL), "alt alta + katman reddedilir")
# ölçek istatistikleri ve eksik değer
o7 <- run("custom_tables", sy, list(rows = "g", col = "h", summary = "x", stats = c("mean", "median", "sd", "min", "max", "sv_n", "sum")))
t7 <- blk(o7, "custom_table"); s7 <- sy[sy$g == "b" & sy$h == "v" & !is.na(sy$x), ]; r7 <- find_row(t7, label = "b")
check(near(r7$c2_mean, mean(s7$x)) && near(r7$c2_median, median(s7$x)) && near(r7$c2_sd, sd(s7$x)) && near(r7$c2_min, min(s7$x)) && near(r7$c2_max, max(s7$x)) && near(r7$c2_sv_n, nrow(s7)) && near(r7$c2_sum, sum(s7$x)), "Ortalama/Ortanca/SS/Min/Maks/Geçerli N/Toplam = base R")
check(near(r7$t_sv_n, sum(!is.na(sy$x[sy$g == "b"]))) && code_runs(o7, sy), "ölçek özetinde eksikler dışlanır; toplam sütunu; kod çalışır")
# katman % ve tablo %
o8 <- run("custom_tables", sy, list(rows = "g", col = "y", layer = "k", stats = c("n", "layer_pct", "total_pct")))
t8 <- blk(o8, "custom_table"); r8 <- find_row(t8, `_group` = "q", label = "b"); x8 <- table(sy$k, sy$g, sy$y)
check(near(r8$c1_layer_pct, 100 * x8["q", "b", "evet"] / sum(x8["q", , ])) && near(r8$c1_total_pct, 100 * x8["q", "b", "evet"] / 600), "Katman % = hücre / katman toplamı; Tablo % = hücre / tablo")
check(code_runs(o8, sy), "katman kodu çalışıyor")
# ara toplamlar
o9 <- run("custom_tables", sy, list(rows = c("g", "h"), col = "y", subtotals = TRUE, stats = "n"))
t9 <- blk(o9, "custom_table"); sub <- find_row(t9, `_group` = "a", label = "Toplam")
check(length(t9$rows) == 3 * 3 + 1 && near(sub$c1_n, sum(sy$g == "a" & sy$y == "evet")) && isTRUE(sub[["_bold"]]), "ara toplam satırları (üst kategori başına) + genel toplam")
# sütun oranı z testi: prop.test ile birebir
o10 <- run("custom_tables", sy, list(rows = "g", col = "y", stats = c("n", "col_pct"), test_props = TRUE, adjust = "none"))
t10 <- blk(o10, "custom_table"); ok10 <- TRUE; any_flag <- FALSE
tb10 <- table(sy$g, sy$y)
for (gi in c("a", "b", "c")) { r <- find_row(t10, label = gi); x <- tb10[gi, ]
  pt <- stats::prop.test(x, colSums(tb10), correct = FALSE)$p.value; p1 <- x[1] / sum(tb10[, 1]); p2 <- x[2] / sum(tb10[, 2])
  exp1 <- if (pt < .05 && p1 > p2) "B" else ""; exp2 <- if (pt < .05 && p2 > p1) "A" else ""
  ok10 <- ok10 && identical(cf(r, "c1_col_pct"), exp1) && identical(cf(r, "c2_col_pct"), exp2); any_flag <- any_flag || nzchar(exp1) || nzchar(exp2) }
check(ok10 && any_flag, "sütun oranı testi: harfler prop.test (z, birleşik) ile birebir")
check(any(grepl("(A)", vapply(t10$columnGroups, function(g) g$label, ""), fixed = TRUE)), "sütun başlığında SPSS harfi (A)")
# Bonferroni: 3 sütunlu karşılaştırma; α/3
o11 <- run("custom_tables", sy, list(rows = "y", col = "g", stats = "col_pct", test_props = TRUE, adjust = "bonferroni"))
t11 <- blk(o11, "custom_table"); r11 <- find_row(t11, label = "evet"); tb11 <- table(sy$y, sy$g)
exp_flags <- vapply(1:3, function(i) { out <- ""; for (j in setdiff(1:3, i)) { pt <- stats::prop.test(tb11["evet", c(i, j)], colSums(tb11)[c(i, j)], correct = FALSE)$p.value
  if (pt < .05 / 3 && tb11["evet", i] / sum(tb11[, i]) > tb11["evet", j] / sum(tb11[, j])) out <- paste0(out, c("A", "B", "C")[j]) }; out }, "")
check(identical(vapply(1:3, function(i) cf(r11, paste0("c", i, "_col_pct")), ""), exp_flags) && any(nzchar(exp_flags)), "Bonferroni düzeltmeli çoklu sütun oranı testi")
# sütun ortalaması t testi (eşit varyans)
o12 <- run("custom_tables", sy, list(rows = "h", col = "g", summary = "x", stats = c("n", "mean"), test_means = TRUE, adjust = "none", totals = FALSE))
t12 <- blk(o12, "custom_table"); r12 <- find_row(t12, label = "u"); ok12 <- TRUE; any12 <- FALSE
for (i in 1:3) { out <- ""; for (j in setdiff(1:3, i)) { a <- sy$x[sy$h == "u" & sy$g == c("a", "b", "c")[i]]; b <- sy$x[sy$h == "u" & sy$g == c("a", "b", "c")[j]]; a <- a[!is.na(a)]; b <- b[!is.na(b)]
  if (stats::t.test(a, b, var.equal = TRUE)$p.value < .05 && mean(a) > mean(b)) out <- paste0(out, c("A", "B", "C")[j]) }
  ok12 <- ok12 && identical(cf(r12, paste0("c", i, "_mean")), out); any12 <- any12 || nzchar(out) }
check(ok12 && any12, "sütun ortalaması testi: harfler t.test(var.equal = TRUE) ile birebir")
check(code_runs(o10, sy) && code_runs(o11, sy) && code_runs(o12, sy), "test kodları çalışıyor")
check(is_err(run("custom_tables", sy, list(rows = "g", stats = "n", test_props = TRUE, test_means = TRUE)), NULL) || length(run("custom_tables", sy, list(rows = "g", stats = "n", test_props = TRUE))$warnings) >= 1, "sütun yokken test uyarısı")
check(is_err(run("custom_tables", sy, list(rows = "g", col = "y", summary = "x", stats = "n", test_means = TRUE)), "BAD_OPTION"), "ortalama testi için Ortalama istatistiği gerekir")

# ===================================================================================
cat("\n[genel]\n")
all_ids <- c("ordreg", "curvefit", "loglinear", "genlin", "ts_acf", "ts_arima", "ts_expsmooth", "ts_decompose", "custom_tables")
kat <- jsonlite::fromJSON(file.path(dirname(root), "shared", "katalog.json"), simplifyVector = FALSE)
check(all(all_ids %in% names(kat$analyses)) && all(vapply(all_ids, function(i) exists(paste0("rders_", i), mode = "function"), TRUE)), "dokuz analiz katalogda ve R işlevi var")
menu_items <- unlist(lapply(kat$menus, function(m) m$items))
check(all(all_ids %in% menu_items), "dokuz analiz bir menüde yer alıyor")
def_opts <- function(id) { a <- kat$analyses[[id]]; o <- list(); for (op in a$options) o[[op$id]] <- if (op$type == "multi") unlist(op$default) else op$default; o }
check(all(vapply(all_ids, function(id) { o <- def_opts(id); o$.x <- NULL; TRUE }, TRUE)), "katalog varsayılan seçenekleri okunabilir")
dflt <- list(ordreg = list(data = ex, slots = list(dv = "memnuniyet", ivs = c("ders_calisma_saati", "cinsiyet"))),
             curvefit = list(data = ex, slots = list(dv = "final_notu", x = "ders_calisma_saati")),
             loglinear = list(data = ex, slots = list(factors = c("cinsiyet", "bolum", "gecti"))),
             genlin = list(data = ex, slots = list(dv = "final_notu", ivs = c("ders_calisma_saati", "cinsiyet"))),
             ts_acf = list(data = ex, slots = list(var = "final_notu")), ts_arima = list(data = ex, slots = list(var = "final_notu")),
             ts_expsmooth = list(data = ex, slots = list(var = "final_notu")), ts_decompose = list(data = ex, slots = list(var = "final_notu")),
             custom_tables = list(data = ex, slots = list(rows = "bolum", col = "cinsiyet")))
ex_ord <- ex; ex_ord$memnuniyet <- factor(ex_ord$memnuniyet, ordered = TRUE)
dflt$ordreg$data <- ex_ord
for (id in all_ids) {
  s <- dflt[[id]]; op <- c(s$slots, def_opts(id))
  o <- run(id, s$data, op)
  check(std_ok(o) && length(o$blocks) >= 3 && code_runs(o, s$data), paste0(id, ": katalog varsayılan seçenekleriyle çalışır, JSON geçerli, kod çalışır"))
}
cat(sprintf("\nSonuç: %d geçti, %d kaldı\n", pass, fail))
quit(status = if (fail) 1 else 0)
