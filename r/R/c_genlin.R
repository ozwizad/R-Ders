# Genelleştirilmiş doğrusal modeller (SPSS: Analiz > Genelleştirilmiş Doğrusal Modeller > GENLIN). Sözleşme v0.3.
# stats::glm.fit ile tahmin; SPSS'in tablo düzeni: model bilgisi, uyum iyiliği, omnibus, Tip III Wald, parametre tahminleri.
# Yalnızca base R + stats (K20).

.gl_links <- list(normal = c("identity", "log", "inverse"), poisson = c("log", "identity"), negbin = "log",
                  binomial = c("logit", "probit", "cloglog", "log"), gamma = c("log", "inverse", "identity"))
.gl_default_link <- c(normal = "identity", poisson = "log", negbin = "log", binomial = "logit", gamma = "log")
.gl_dist_label <- c(normal = "Normal", poisson = "Poisson", negbin = "Negatif binom", binomial = "Binom", gamma = "Gamma")
.gl_link_label <- c(identity = "Özdeşlik", log = "Log", logit = "Logit", probit = "Probit", cloglog = "Tamamlayıcı log-log", inverse = "Ters (1/μ)")
# NB2: kullanıcı θ'yı sabitler. Sapma = 2 × (doymuş model − uyarlanan model) log olabilirliği.
.gl_negbin <- function(theta) {
  family <- stats::poisson("log")
  family$family <- "Negative Binomial"
  family$variance <- function(mu) mu + mu^2 / theta
  family$dev.resids <- function(y, mu, wt) {
    saturated <- stats::dnbinom(y, size = theta, mu = y, log = TRUE)
    fitted <- stats::dnbinom(y, size = theta, mu = mu, log = TRUE)
    2 * wt * pmax(0, saturated - fitted)
  }
  family$aic <- function(y, n, mu, wt, dev) -2 * sum(wt * stats::dnbinom(y, size = theta, mu = mu, log = TRUE))
  family$simulate <- function(object, nsim) {
    mu <- fitted(object)
    stats::rnbinom(length(mu) * nsim, size = theta, mu = mu)
  }
  family$dispersion <- 1
  family
}

.gl_family <- function(dist, link, theta) switch(dist, normal = stats::gaussian(link), poisson = stats::poisson(link),
    negbin = .gl_negbin(theta), binomial = stats::binomial(link), gamma = stats::Gamma(link))

# Gamma ML ölçek parametresi: log(ν) − ψ(ν) = D / (2n), φ = 1/ν
.gl_gamma_phi <- function(D, n) {
  r <- D / (2 * n)
  if (!is.finite(r) || r <= 0) return(NA_real_)
  f <- function(v) log(v) - digamma(v) - r
  1 / stats::uniroot(f, c(1e-6, 1e8), tol = 1e-12)$root
}

.gl_loglik <- function(dist, y, mu, phi, theta) {
  switch(dist,
    normal = sum(stats::dnorm(y, mu, sqrt(phi), log = TRUE)),
    poisson = sum(stats::dpois(y, mu, log = TRUE)),
    negbin = sum(stats::dnbinom(y, size = theta, mu = mu, log = TRUE)),
    binomial = sum(stats::dbinom(y, 1, mu, log = TRUE)),
    gamma = { nu <- 1 / phi; sum(stats::dgamma(y, shape = nu, scale = mu / nu, log = TRUE)) })
}

.rders_genlin_code <- function(dv, factors, covs, offv, dist, link, scale, event_first, vars, theta) {
  rhs <- c(rders_bt(factors), rders_bt(covs))
  fam <- switch(dist, normal = sprintf("gaussian(link = \"%s\")", link), poisson = sprintf("poisson(link = \"%s\")", link),
                binomial = sprintf("binomial(link = \"%s\")", link), gamma = sprintf("Gamma(link = \"%s\")", link))
  code <- c(sprintf("# Genelleştirilmiş doğrusal model: %s dağılımı, %s bağı (SPSS: Analiz > Genelleştirilmiş Doğrusal Modeller)", .gl_dist_label[[dist]], .gl_link_label[[link]]),
    sprintf("d <- na.omit(data[, %s])   # liste bazında eksik değer silme", rders_b_qv(vars)))
  if (dist == "binomial") code <- c(code, sprintf("d[[%s]] <- as.numeric(factor(d[[%s]]) == levels(factor(d[[%s]]))[%s])   # olay = %s düzey",
    rders_b_q(dv), rders_b_q(dv), rders_b_q(dv), if (event_first) "1" else "nlevels(factor(d[[" %+% rders_b_q(dv) %+% "]]))", if (event_first) "ilk" else "son"))
  for (v in factors) code <- c(code, sprintf("d[[%s]] <- factor(d[[%s]]); contrasts(d[[%s]]) <- contr.treatment(nlevels(d[[%s]]), base = nlevels(d[[%s]]))   # SPSS: son düzey referans",
    rders_b_q(v), rders_b_q(v), rders_b_q(v), rders_b_q(v), rders_b_q(v)))
  fml <- sprintf("%s ~ %s%s", rders_bt(dv), paste(rhs, collapse = " + "), if (length(offv)) sprintf(" + offset(%s)", rders_bt(offv)) else "")
  if (dist == "negbin") {
    code <- c(code, paste0("negatif_binom <- ", paste(deparse(.gl_negbin), collapse = "\n")))
    fam <- sprintf("negatif_binom(%.17g)", theta)
  }
  code <- c(code, sprintf("model <- glm(%s, data = d, family = %s, control = glm.control(epsilon = 1e-12, maxit = 100))", fml, fam))
  phi <- switch(scale,
    one = "phi <- 1                                   # sabit ölçek",
    pearson = "phi <- sum(residuals(model, \"pearson\")^2) / df.residual(model)   # Pearson ki-kare / sd",
    deviance = "phi <- deviance(model) / df.residual(model)   # sapma / sd",
    ml = if (dist == "normal") "phi <- deviance(model) / nobs(model)        # normal dağılım: ML ölçek = KT/n"
         else c("D <- deviance(model); n <- nobs(model)   # gamma: ML ölçek (1/şekil)",
                "phi <- 1 / uniroot(function(v) log(v) - digamma(v) - D / (2 * n), c(1e-6, 1e8))$root"))
  code <- c(code, phi, "ozet <- summary(model, dispersion = phi)",
    "tablo <- ozet$coefficients; wald <- (tablo[, 1] / tablo[, 2])^2   # Wald ki-kare",
    "cbind(B = tablo[, 1], SH = tablo[, 2], Wald = wald, Sig = pchisq(wald, 1, lower.tail = FALSE),",
    "      Alt = tablo[, 1] - qnorm(.975) * tablo[, 2], Üst = tablo[, 1] + qnorm(.975) * tablo[, 2])",
    if (link %in% c("log", "logit")) "exp(cbind(`Exp(B)` = coef(model), confint.default(model)))   # Exp(B) ve %95 GA (Wald)",
    "# Uyum iyiliği ve bilgi ölçütleri",
    "D1 <- deviance(model); X2 <- sum(residuals(model, \"pearson\")^2); dfr <- df.residual(model)",
    "c(Sapma = D1, Pearson = X2, sd = dfr)",
    "# Omnibus test: yalnızca sabit (ve offset) modele karşı, ölçek tam modelinki",
    if (length(offv)) sprintf("model0 <- update(model, . ~ 1 + offset(%s))", rders_bt(offv)) else "model0 <- update(model, . ~ 1)",
    "(deviance(model0) - D1) / phi")
  code[!vapply(code, is.null, TRUE)]
}

rders_genlin <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  dv <- rders_b_vars(opts, "dv"); sp <- .c_split_ivs(data, opts); factors <- sp$factors; covs <- sp$covs; offv <- rders_b_vars(opts, "offset")
  if (!length(factors) && !length(covs)) rders_stop("UNKNOWN", "En az bir faktör ya da ortak değişken (kovaryat) seçin.")
  if (length(dv) != 1) rders_stop("UNKNOWN", "Tek bir bağımlı değişken seçin.")
  if (length(offv) > 1) rders_stop("UNKNOWN", "En çok bir offset değişkeni seçilebilir.")
  allv <- c(dv, factors, covs, offv)
  if (anyDuplicated(allv)) rders_stop("UNKNOWN", "Bir değişken yalnızca bir kutuda yer alabilir (bağımlı, faktör, kovaryat, offset).")
  rders_check_vars(data, allv)
  dist <- rders_b_enum(opts, "dist", names(.gl_links), "normal")
  theta <- if (is.null(opts$theta)) 1 else rders_b_num(opts, "theta", NA_real_)
  if (dist == "negbin" && (!is.finite(theta) || theta < 0.0001 || theta > 1e6))
    rders_stop("BAD_OPTION", "Negatif binom için θ, 0,0001 ile 1.000.000 arasında olmalı.", message = "invalid theta")
  link <- rders_b_enum(opts, "link", c("auto", "identity", "log", "logit", "probit", "cloglog", "inverse"), "auto")
  if (link == "auto") link <- .gl_default_link[[dist]]
  if (!link %in% .gl_links[[dist]]) rders_stop("BAD_OPTION", sprintf("%s dağılımı için '%s' bağ fonksiyonu desteklenmiyor. Geçerli bağlar: %s.", .gl_dist_label[[dist]], link, paste(.gl_links[[dist]], collapse = ", ")), message = "invalid link for distribution")
  scale <- rders_b_enum(opts, "scale", c("auto", "ml", "pearson", "deviance", "one"), "auto")
  if (scale == "auto") scale <- if (dist %in% c("normal", "gamma")) "ml" else "one"
  if (scale == "ml" && dist %in% c("poisson", "binomial", "negbin")) scale <- "one"
  event_first <- identical(rders_b_str(opts, "event", "last"), "first")
  orb <- rders_b_bool(opts, "expb", TRUE); conf <- rders_b_num(opts, "conf", 95)
  if (!is.finite(conf) || conf <= 50 || conf >= 100) rders_stop("BAD_OPTION", "Güven düzeyi 50 ile 100 arasında olmalı.", message = "invalid conf")
  zc <- stats::qnorm(1 - (1 - conf / 100) / 2)
  save <- rders_b_multi(opts, "save")

  cc <- rders_b_cc(data, allv)
  if (cc$n == 0) rders_stop("ALL_NA", "Seçilen değişkenlerde eksik olmayan hiç gözlem kalmadı.", fix = "colSums(!is.na(data))", message = "0 (non-NA) cases")
  d <- cc$d; n <- cc$n; warnings <- rders_b_na_warning(cc$removed)
  # bağımlı değişken
  yv <- d[[dv]]; event_lab <- NULL
  if (dist == "binomial") {
    lv <- if (is.factor(yv)) levels(droplevels(yv)) else as.character(sort(unique(yv)))
    if (length(lv) != 2) rders_stop("NOT_TWO_LEVELS", sprintf("Binom dağılımı için bağımlı değişken '%s' iki düzeyli olmalı; %d düzey bulundu.", dv, length(lv)), message = "binary dependent variable required")
    event_lab <- if (event_first) lv[1] else lv[2]
    y <- as.numeric(as.character(yv) == event_lab)
  } else {
    y <- rders_b_numeric(yv, dv, allow_ordered = FALSE)
    if (dist == "negbin" && (any(!is.finite(y)) || any(y < 0 | y != round(y)) || !any(y > 0)))
      rders_stop("BAD_OPTION", "Negatif binom için negatif olmayan tam sayılar ve en az bir pozitif sayım gerekli.", message = "invalid count response")
    if (dist == "poisson" && (any(y < 0) || any(abs(y - round(y)) > 1e-8)))
      rders_stop("UNKNOWN", sprintf("Poisson dağılımı için '%s' negatif olmayan tam sayılar (sayım verisi) içermeli.", dv), message = "Poisson response must be non-negative integers")
    if (dist == "gamma" && any(y <= 0))
      rders_stop("UNKNOWN", sprintf("Gamma dağılımı için '%s' yalnızca pozitif değerler içermeli.", dv), message = "Gamma response must be positive")
  }
  off <- if (length(offv)) rders_b_numeric(d[[offv]], offv, allow_ordered = FALSE) else rep(0, n)
  ds <- .or_design(d, factors, covs)
  X <- cbind(1, ds$X); colnames(X) <- c("(Sabit)", ds$lab); p <- ncol(X)
  if (n <= p) rders_stop("TOO_FEW_OBS", "Gözlem sayısı parametre sayısından fazla olmalı.", message = "too few observations")
  if (qr(X)$rank < p) rders_stop("SINGULAR_FIT", "Bağımsız değişkenler arasında tam doğrusal bağımlılık var; model tahmin edilemedi.", fix = "cor(data[sapply(data, is.numeric)], use = 'complete.obs')", message = "singular fit")
  fam <- .gl_family(dist, link, theta)
  gw <- character(0)
  fitg <- withCallingHandlers(
    tryCatch(stats::glm.fit(X, y, family = fam, offset = off, control = list(epsilon = 1e-12, maxit = 100)),
      error = function(e) rders_stop("SINGULAR_FIT", "Model tahmin edilemedi (geçersiz başlangıç değerleri ya da ayrışma). Bağ fonksiyonunu ya da değişkenleri değiştirmeyi deneyin.", message = conditionMessage(e))),
    warning = function(w) { gw <<- c(gw, conditionMessage(w)); invokeRestart("muffleWarning") })
  if (!isTRUE(fitg$converged)) warnings[[length(warnings) + 1]] <- rders_warning("NO_CONVERGENCE", "Tahmin yakınsamadı; sonuçlar güvenilir olmayabilir.")
  if (any(grepl("fitted probabilities", gw))) warnings[[length(warnings) + 1]] <- rders_warning("SEPARATION", "Tahmin edilen olasılıklar 0 ya da 1'e çok yakın: ayrışma (separation) olabilir.")
  b <- fitg$coefficients; mu <- fitg$fitted.values; eta <- fitg$linear.predictors
  D1 <- fitg$deviance; dfr <- n - p
  fit0 <- tryCatch(stats::glm.fit(X[, 1, drop = FALSE], y, family = fam, offset = off, control = list(epsilon = 1e-12, maxit = 100)), error = function(e) NULL)
  D0 <- if (!is.null(fit0)) fit0$deviance else NA_real_
  pe <- if (dist == "gamma") sum(((y - mu) / mu)^2) else sum((y - mu)^2 / fam$variance(mu))
  phi <- switch(scale, one = 1, pearson = pe / dfr, deviance = D1 / dfr,
                ml = if (dist == "normal") D1 / n else .gl_gamma_phi(D1, n))
  if (!is.finite(phi) || phi <= 0) rders_stop("SINGULAR_FIT", "Ölçek parametresi tahmin edilemedi (tam uyum ya da sabit yanıt).", message = "invalid scale")
  Vu <- chol2inv(fitg$qr$qr[seq_len(p), seq_len(p), drop = FALSE]); colnames(Vu) <- rownames(Vu) <- colnames(X)
  V <- phi * Vu; se <- sqrt(diag(V))
  ll <- .gl_loglik(dist, y, mu, if (dist %in% c("normal", "gamma")) phi else 1, theta)
  kpar <- p + if (dist %in% c("normal", "gamma") && scale == "ml") 1 else 0
  aic <- -2 * ll + 2 * kpar; aicc <- aic + 2 * kpar * (kpar + 1) / max(n - kpar - 1, 1)
  bic <- -2 * ll + kpar * log(n); caic <- -2 * ll + kpar * (log(n) + 1)

  blocks <- list(rders_block_heading(sprintf("Genelleştirilmiş Doğrusal Model: %s", dv)))
  # Model bilgisi
  mi <- rders_b_df(k = c("Bağımlı değişken", "Olasılık dağılımı", "Bağ fonksiyonu", "Ölçek parametresi", "Offset değişkeni", if (dist == "binomial") "Modellenen olay"),
    v = c(dv, .gl_dist_label[[dist]], .gl_link_label[[link]], c(ml = "Maksimum olabilirlik tahmini", pearson = "Pearson ki-kare / sd", deviance = "Sapma / sd", one = "Sabit değer (1)")[[scale]],
          if (length(offv)) offv else "Yok", if (dist == "binomial") sprintf("%s = %s", dv, event_lab)))
  if (dist == "negbin") mi <- rbind(mi, rders_b_df(k = "Sabit θ (varyans = μ + μ²/θ)", v = format(theta)))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("model_info", "Model Bilgisi", mi, list(list("k", "", "text"), list("v", "", "text")))
  cp <- rders_b_df(k = c("Dahil edilen", "Dışlanan (eksik)", "Toplam"), n = c(n, cc$removed, cc$n_total), pct = 100 * c(n, cc$removed, cc$n_total) / cc$n_total)
  blocks[[length(blocks) + 1]] <- rders_b_tbl("case_processing", "Olgu İşlem Özeti", cp, list(list("k", "", "text"), list("n", "N", "integer"), list("pct", "Yüzde", "percent", 1)))
  fcs <- Filter(function(u) u$type == "factor", ds$units)
  if (length(fcs)) blocks[[length(blocks) + 1]] <- rders_b_tbl("categorical_info", "Kategorik Değişken Bilgisi",
    do.call(rbind, lapply(fcs, function(u) rders_b_df(lev = u$levels, n = u$freq, pct = 100 * u$freq / n, `_group` = u$name))),
    list(list("lev", "Düzey", "text"), list("n", "N", "integer"), list("pct", "Yüzde", "percent", 1)))

  # Uyum iyiliği
  gf <- rders_b_df(k = c("Sapma", "Ölçeklenmiş sapma", "Pearson ki-kare", "Ölçeklenmiş Pearson ki-kare", "Log olabilirlik", "Akaike bilgi ölçütü (AIC)",
                          "Sonlu örneklem düzeltmeli AIC (AICC)", "Bayes bilgi ölçütü (BIC)", "Tutarlı AIC (CAIC)"),
    v = c(D1, D1 / phi, pe, pe / phi, ll, aic, aicc, bic, caic), df = c(dfr, dfr, dfr, dfr, NA, NA, NA, NA, NA), vdf = c(D1 / dfr, D1 / phi / dfr, pe / dfr, pe / phi / dfr, NA, NA, NA, NA, NA))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("goodness_of_fit", "Uyum İyiliği", gf,
    list(list("k", "", "text"), list("v", "Değer"), list("df", "sd", "integer"), list("vdf", "Değer/sd")),
    footnotes = c("Bilgi ölçütleri log olabilirliğin genişletilmiş (sabit terimli) biçimini kullanır; küçük değer daha iyi uyumu gösterir.",
                  if (dist %in% c("poisson", "binomial", "negbin") && scale != "one") "Log olabilirlik ölçek = 1 varsayımıyla hesaplandı.",
                  sprintf("Parametre sayısı k = %d%s.", kpar, if (kpar > p) " (ölçek parametresi dahil)" else "")))
  # Omnibus
  chi <- (D0 - D1) / phi; dfo <- p - 1
  if (is.finite(chi) && dfo > 0) blocks[[length(blocks) + 1]] <- rders_b_tbl("omnibus", "Omnibus Test",
    rders_b_df(chi = max(chi, 0), df = dfo, p = stats::pchisq(max(chi, 0), dfo, lower.tail = FALSE)),
    list(list("chi", "Olabilirlik Oranı Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")),
    footnotes = sprintf("Bağımlı değişken: %s. Model: sabit%s karşılaştırması; ölçek tam modelden alınır.", dv, if (length(offv)) paste0(", offset: ", offv) else ""))

  # Tip III Wald
  eff <- list(); pos <- 1
  w0 <- (b[1] / se[1])^2
  eff[[1]] <- rders_b_df(src = "(Sabit)", wald = w0, df = 1, p = stats::pchisq(w0, 1, lower.tail = FALSE))
  for (u in ds$units) {
    ix <- pos + seq_len(u$ncol); pos <- pos + u$ncol
    wd <- as.numeric(t(b[ix]) %*% solve(V[ix, ix, drop = FALSE], b[ix]))
    eff[[length(eff) + 1]] <- rders_b_df(src = u$name, wald = wd, df = u$ncol, p = stats::pchisq(wd, u$ncol, lower.tail = FALSE))
  }
  blocks[[length(blocks) + 1]] <- rders_b_tbl("effects", "Model Etkilerinin Testleri (Tip III)", do.call(rbind, eff),
    list(list("src", "Kaynak", "text"), list("wald", "Wald Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")),
    footnotes = sprintf("Bağımlı değişken: %s.", dv))

  # Parametre tahminleri
  showexp <- orb && link %in% c("log", "logit")
  prow <- list(); pos <- 1
  addrow <- function(term, bi, sei, grp = NULL) {
    w <- (bi / sei)^2
    rders_b_df(term = term, b = bi, se = sei, lo = bi - zc * sei, hi = bi + zc * sei, wald = w, df = 1, p = stats::pchisq(w, 1, lower.tail = FALSE),
               expb = exp(bi), elo = exp(bi - zc * sei), ehi = exp(bi + zc * sei))
  }
  prow[[1]] <- addrow("(Sabit)", b[1], se[1])
  for (u in ds$units) {
    if (u$type == "cov") { pos <- pos + 1; prow[[length(prow) + 1]] <- addrow(u$name, b[pos], se[pos]) }
    else for (l in seq_along(u$levels)) {
      if (l < length(u$levels)) { pos <- pos + 1; prow[[length(prow) + 1]] <- addrow(sprintf("[%s = %s]", u$name, u$levels[l]), b[pos], se[pos]) }
      else prow[[length(prow) + 1]] <- rders_b_df(term = sprintf("[%s = %s]", u$name, u$levels[l]), b = 0, se = NA_real_, lo = NA_real_, hi = NA_real_, wald = NA_real_, df = NA_real_, p = NA_real_, expb = 1, elo = NA_real_, ehi = NA_real_)
    }
  }
  prow[[length(prow) + 1]] <- rders_b_df(term = "(Ölçek)", b = phi, se = NA_real_, lo = NA_real_, hi = NA_real_, wald = NA_real_, df = NA_real_, p = NA_real_, expb = NA_real_, elo = NA_real_, ehi = NA_real_)
  pe_df <- do.call(rbind, prow)
  spec <- list(list("term", "Parametre", "text"), list("b", "B"), list("se", "S.H."), list("lo", sprintf("%%%s GA Alt", format(conf))), list("hi", sprintf("%%%s GA Üst", format(conf))),
               list("wald", "Wald Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue"))
  if (showexp) spec <- c(spec, list(list("expb", "Exp(B)"), list("elo", "Exp(B) GA Alt"), list("ehi", "Exp(B) GA Üst")))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("parameter_estimates", "Parametre Tahminleri", pe_df, spec,
    footnotes = c(sprintf("Bağımlı değişken: %s. Model: %s.", dv, paste(c("(Sabit)", factors, covs), collapse = ", ")),
                  "Değeri 0 olan parametreler gereksizdir (son düzey referans).",
                  if (scale == "one") "Ölçek parametresi 1'e sabitlenmiştir." else if (scale == "ml") "Ölçek parametresi maksimum olabilirlik ile tahmin edilmiştir."
                  else "Ölçek parametresi ki-kare ya da sapma yöntemiyle tahmin edilmiştir."))
  # üst başlık grupları (toplam = tablo sütun sayısı: 8 ya da 11)
  blocks[[length(blocks)]]$columnGroups <- if (showexp) list(rders_b_grp("", 3), rders_b_grp(sprintf("%%%s Wald Güven Aralığı", format(conf)), 2), rders_b_grp("Hipotez Testi", 3), rders_b_grp("Exp(B)", 3))
                                           else list(rders_b_grp("", 3), rders_b_grp(sprintf("%%%s Wald Güven Aralığı", format(conf)), 2), rders_b_grp("Hipotez Testi", 3))

  # kaydet
  saved <- NULL
  if (length(save)) {
    full <- function(v) { o <- rep(NA_real_, cc$n_total); o[cc$idx] <- v; o }
    cols_ <- list()
    if ("pred" %in% save) cols_[[length(cols_) + 1]] <- rders_b_saved_col("MeanPredicted", "Tahmin edilen ortalama", full(mu))
    if ("linpred" %in% save) cols_[[length(cols_) + 1]] <- rders_b_saved_col("XBPredicted", "Doğrusal yordayıcı", full(eta))
    if ("resid" %in% save) cols_[[length(cols_) + 1]] <- rders_b_saved_col("PearsonResidual", "Pearson artığı", full((y - mu) / sqrt(phi * fam$variance(mu))))
    if (length(cols_)) saved <- list(columns = cols_)
  }

  # APA ve yorum
  po <- stats::pchisq(max(chi, 0), dfo, lower.tail = FALSE)
  cf <- pe_df[!(pe_df$term %in% c("(Sabit)", "(Ölçek)")) & !is.na(pe_df$se), , drop = FALSE]
  sg <- cf[cf$p < .05, , drop = FALSE]
  apa <- sprintf("%s dağılımlı ve %s bağlı genelleştirilmiş doğrusal model, yalnızca sabit içeren modele göre %s, χ²(%d, N = %d) = %s, %s.",
    .gl_dist_label[[dist]], tolower(.gl_link_label[[link]]), if (is.finite(po) && po < .05) "anlamlı bir iyileşme sağladı" else "anlamlı bir iyileşme sağlamadı", as.integer(dfo), n, rders_fmt(max(chi, 0)), rders_b_pp(po))
  if (nrow(sg)) apa <- paste0(apa, " Anlamlı etkiler: ", paste(sprintf("%s (B = %s, SH = %s, Wald χ²(1) = %s, %s%s)", sg$term, rders_fmt_sig(sg$b), rders_fmt_sig(sg$se), rders_fmt(sg$wald), rders_b_pp(sg$p),
    if (showexp) sprintf(", Exp(B) = %s", rders_fmt_sig(sg$expb)) else ""), collapse = "; "), ".")
  else if (nrow(cf)) apa <- paste0(apa, " Hiçbir yordayıcı tek başına anlamlı değildi.")
  interp <- sprintf("Model, bağımlı değişkeni (%s) %s dağılımı ve %s bağıyla açıklıyor. Omnibus test %s. AIC = %s, BIC = %s (farklı modelleri karşılaştırırken küçük olan daha iyidir).",
    dv, .gl_dist_label[[dist]], tolower(.gl_link_label[[link]]), if (is.finite(po) && po < .05) "anlamlı: yordayıcılar modeli iyileştiriyor" else "anlamlı değil: yordayıcılar modeli anlamlı biçimde iyileştirmiyor", rders_fmt(aic), rders_fmt(bic))
  if (showexp && nrow(sg)) interp <- paste0(interp, if (link == "log") " Log bağda Exp(B), yordayıcı bir birim arttığında beklenen ortalamanın çarpanıdır: " else " Logit bağda Exp(B), olayın odds'unun çarpanıdır (odds oranı): ",
    paste(sprintf("%s için %s", sg$term, rders_fmt_sig(sg$expb)), collapse = "; "), ".")
  if (dist == "poisson" && pe / dfr > 1.5) interp <- paste0(interp, sprintf(" Uyarı: Pearson ki-kare/sd = %s > 1; aşırı yayılım (overdispersion) olabilir, standart hatalar küçük çıkmış olabilir (ölçek olarak 'Pearson ki-kare' seçeneğini deneyin).", rders_fmt(pe / dfr)))
  rders_b_finish("genlin", "Genelleştirilmiş Doğrusal Model", blocks, .rders_genlin_code(dv, factors, covs, offv, dist, link, scale, event_first, allv, theta), warnings, apa, interp, saved)
}
