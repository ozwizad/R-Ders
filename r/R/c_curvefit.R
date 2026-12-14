# Eğri tahmini (SPSS: Analiz > Regresyon > Eğri Tahmini = CURVEFIT). Sözleşme v0.3.
# Doğrusallaştırılabilir modeller SPSS gibi dönüştürülmüş ölçekte en küçük kareler (lm) ile tahmin edilir.
# Yalnızca base R + stats (K20).

.cf_defs <- list(
  linear      = list(label = "Doğrusal", np = 1, eq = "Y = b0 + b1·t"),
  logarithmic = list(label = "Logaritmik", np = 1, eq = "Y = b0 + b1·ln(t)"),
  inverse     = list(label = "Ters", np = 1, eq = "Y = b0 + b1/t"),
  quadratic   = list(label = "İkinci derece", np = 2, eq = "Y = b0 + b1·t + b2·t²"),
  cubic       = list(label = "Üçüncü derece", np = 3, eq = "Y = b0 + b1·t + b2·t² + b3·t³"),
  compound    = list(label = "Bileşik", np = 1, eq = "Y = b0·(b1^t)"),
  power       = list(label = "Kuvvet", np = 1, eq = "Y = b0·(t^b1)"),
  s           = list(label = "S", np = 1, eq = "Y = e^(b0 + b1/t)"),
  growth      = list(label = "Büyüme", np = 1, eq = "Y = e^(b0 + b1·t)"),
  exponential = list(label = "Üstel", np = 1, eq = "Y = b0·e^(b1·t)"),
  logistic    = list(label = "Lojistik", np = 1, eq = "Y = 1 / (1/u + b0·(b1^t))"))

# Model için geçerlilik denetimi (SPSS gibi: uygun olmayan modeller atlanır). NULL = uygun, aksi halde neden.
.cf_check <- function(m, x, y, u) {
  if (m %in% c("logarithmic", "power") && any(x <= 0)) return("t değerleri pozitif olmalı")
  if (m %in% c("inverse", "s") && any(x == 0)) return("t değerleri sıfır olamaz")
  if (m %in% c("compound", "power", "s", "growth", "exponential") && any(y <= 0)) return("Y değerleri pozitif olmalı")
  if (m == "logistic" && (any(y <= 0) || any(y >= u))) return("Y değerleri 0 ile üst sınır arasında olmalı")
  NULL
}

# Dönüştürülmüş bağımlı (yt) ve tasarım sütunları (T: 1..np sütun)
.cf_trans <- function(m, x, y, u) {
  switch(m,
    linear = list(yt = y, T = cbind(x)), logarithmic = list(yt = y, T = cbind(log(x))), inverse = list(yt = y, T = cbind(1 / x)),
    quadratic = list(yt = y, T = cbind(x, x^2)), cubic = list(yt = y, T = cbind(x, x^2, x^3)),
    compound = list(yt = log(y), T = cbind(x)), power = list(yt = log(y), T = cbind(log(x))),
    s = list(yt = log(y), T = cbind(1 / x)), growth = list(yt = log(y), T = cbind(x)),
    exponential = list(yt = log(y), T = cbind(x)), logistic = list(yt = log(1 / y - 1 / u), T = cbind(x)))
}
# Doğrusal ölçekteki katsayılardan (a, b...) model parametreleri b0, b1.. ve tahmin işlevi
.cf_params <- function(m, a, b) {
  switch(m,
    compound = c(exp(a), exp(b[1])), power = c(exp(a), b[1]), exponential = c(exp(a), b[1]), logistic = c(exp(a), exp(b[1])),
    c(a, b))
}
.cf_predict <- function(m, par, x, u) {
  switch(m,
    linear = par[1] + par[2] * x, logarithmic = par[1] + par[2] * log(x), inverse = par[1] + par[2] / x,
    quadratic = par[1] + par[2] * x + par[3] * x^2, cubic = par[1] + par[2] * x + par[3] * x^2 + par[4] * x^3,
    compound = par[1] * par[2]^x, power = par[1] * x^par[2], s = exp(par[1] + par[2] / x),
    growth = exp(par[1] + par[2] * x), exponential = par[1] * exp(par[2] * x), logistic = 1 / (1 / u + par[1] * par[2]^x))
}

.rders_curvefit_code <- function(dv, xv, models, u) {
  code <- c("# Eğri tahmini (SPSS: Analiz > Regresyon > Eğri Tahmini)",
    "# Bileşik, kuvvet, S, büyüme, üstel ve lojistik modeller SPSS gibi dönüştürülmüş ölçekte doğrusal regresyonla (lm) tahmin edilir.",
    if (!is.null(xv)) sprintf("d <- na.omit(data[, %s])", rders_b_qv(c(dv, xv))) else sprintf("d <- na.omit(data[, %s, drop = FALSE])", rders_b_qv(dv)),
    sprintf("y <- as.numeric(d[[%s]])", rders_b_q(dv)),
    if (!is.null(xv)) sprintf("t <- as.numeric(d[[%s]])", rders_b_q(xv)) else "t <- seq_along(y)   # bağımsız değişken yoksa: olgu sırası (zaman)",
    if ("logistic" %in% models) sprintf("u <- %s   # lojistik modelin üst sınırı", format(u)))
  M <- list(linear = "lm(y ~ t)", logarithmic = "lm(y ~ log(t))", inverse = "lm(y ~ I(1 / t))", quadratic = "lm(y ~ t + I(t^2))",
    cubic = "lm(y ~ t + I(t^2) + I(t^3))", compound = "lm(log(y) ~ t)", power = "lm(log(y) ~ log(t))", s = "lm(log(y) ~ I(1 / t))",
    growth = "lm(log(y) ~ t)", exponential = "lm(log(y) ~ t)", logistic = "lm(log(1 / y - 1 / u) ~ t)")
  B <- list(compound = "b0 = exp(a), b1 = exp(b)", power = "b0 = exp(a), b1 = b", exponential = "b0 = exp(a), b1 = b", logistic = "b0 = exp(a), b1 = exp(b)")
  for (m in models) {
    code <- c(code, sprintf("# --- %s model: %s", .cf_defs[[m]]$label, .cf_defs[[m]]$eq),
      sprintf("m_%s <- %s", m, M[[m]]), sprintf("print(summary(m_%s))   # R², F, katsayılar (dönüştürülmüş ölçek)", m))
    if (!is.null(B[[m]])) code <- c(code, sprintf("# model parametreleri: %s  (a = sabit, b = eğim; lm çıktısından)", B[[m]]),
      sprintf("coef(m_%s)", m))
  }
  code[!vapply(code, is.null, TRUE)]
}

rders_curvefit <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  dv <- rders_b_vars(opts, "dv"); xs <- rders_b_vars(opts, "x")
  if (length(dv) != 1) rders_stop("UNKNOWN", "Tek bir bağımlı değişken seçin.")
  if (length(xs) > 1) rders_stop("UNKNOWN", "En çok bir bağımsız değişken seçilebilir (boş bırakılırsa olgu sırası kullanılır).")
  xv <- if (length(xs)) xs else NULL
  all_m <- names(.cf_defs)
  models <- intersect(all_m, rders_b_multi(opts, "models", c("linear", "quadratic")))
  if (!length(models)) rders_stop("BAD_OPTION", "En az bir model seçin.", message = "no model")
  u <- rders_b_num(opts, "upper", 99999)
  if ("logistic" %in% models && (!is.finite(u) || u <= 0)) rders_stop("BAD_OPTION", "Lojistik model için üst sınır (u) pozitif olmalı.", message = "invalid upper bound")
  detail <- rders_b_bool(opts, "detail", TRUE); plot <- rders_b_bool(opts, "plot", TRUE)
  rders_check_vars(data, c(dv, xv))
  cc <- rders_b_cc(data, c(dv, xv))
  if (cc$n == 0) rders_stop("ALL_NA", "Seçilen değişkenlerde eksik olmayan hiç gözlem kalmadı.", fix = "colSums(!is.na(data))", message = "0 (non-NA) cases")
  n <- cc$n; warnings <- rders_b_na_warning(cc$removed)
  y <- rders_b_numeric(cc$d[[dv]], dv)
  x <- if (!is.null(xv)) rders_b_numeric(cc$d[[xv]], xv) else seq_len(n)
  xlab <- if (!is.null(xv)) xv else "Olgu sırası (zaman)"
  if (n < 4) rders_stop("TOO_FEW_OBS", "Eğri tahmini için en az 4 gözlem gerekir.", message = "too few observations")

  blocks <- list(rders_block_heading(sprintf("Eğri Tahmini: %s", dv)))
  fits <- list(); skipped <- character(0)
  for (m in models) {
    why <- .cf_check(m, x, y, u)
    np <- .cf_defs[[m]]$np
    if (is.null(why) && n <= np + 1) why <- "gözlem sayısı yetersiz"
    if (!is.null(why)) { skipped <- c(skipped, m); warnings[[length(warnings) + 1]] <- rders_warning("MODEL_SKIPPED",
      sprintf("%s model atlandı: %s.", .cf_defs[[m]]$label, why)); next }
    tr <- .cf_trans(m, x, y, u)
    if (qr(cbind(1, tr$T))$rank < np + 1) { skipped <- c(skipped, m); warnings[[length(warnings) + 1]] <- rders_warning("MODEL_SKIPPED",
      sprintf("%s model atlandı: tasarım matrisi tekil (t değişmiyor ya da yetersiz farklı değer).", .cf_defs[[m]]$label)); next }
    fit <- stats::lm(tr$yt ~ tr$T); s <- summary(fit)
    a <- unname(coef(fit)[1]); b <- unname(coef(fit)[-1])
    fits[[m]] <- list(fit = fit, s = s, tr = tr, par = .cf_params(m, a, b), a = a, b = b, np = np)
  }
  if (!length(fits)) rders_stop("BAD_OPTION", "Seçilen modellerin hiçbiri bu veriye uygulanamadı (bkz. uyarılar).", message = "no model fitted")

  # ---- Model özeti ve parametre tahminleri (SPSS birleşik tablo) ----
  mx <- max(vapply(fits, function(f) f$np, 0))
  rows <- lapply(names(fits), function(m) {
    f <- fits[[m]]; fs <- f$s$fstatistic
    r <- rders_b_df(model = .cf_defs[[m]]$label, r2 = f$s$r.squared, f = unname(fs[1]), df1 = unname(fs[2]), df2 = unname(fs[3]),
                    p = stats::pf(fs[1], fs[2], fs[3], lower.tail = FALSE), b0 = f$par[1])
    for (j in seq_len(mx)) r[[paste0("b", j)]] <- if (j <= f$np) f$par[1 + j] else NA_real_
    r
  })
  sp <- c(list(list("model", "Denklem", "text"), list("r2", "R Kare", "number", 3), list("f", "F"), list("df1", "sd1", "integer"), list("df2", "sd2", "integer"),
               list("p", "Sig.", "pvalue"), list("b0", "Sabit (b0)", "number", 4)),
          lapply(seq_len(mx), function(j) list(paste0("b", j), sprintf("b%d", j), "number", 4)))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("model_summary", "Model Özeti ve Parametre Tahminleri", do.call(rbind, rows), sp,
    footnotes = c(sprintf("Bağımlı değişken: %s. Bağımsız değişken: %s.", dv, xlab),
                  "R², F ve Sig. doğrusallaştırılmış (dönüştürülmüş) ölçekte hesaplanır (SPSS CURVEFIT ile aynı).",
                  if ("logistic" %in% names(fits)) sprintf("Lojistik modelin üst sınırı u = %s.", format(u))),
    groups = list(rders_b_grp("", 1), rders_b_grp("Model Özeti", 5), rders_b_grp("Parametre Tahminleri", 1 + mx)))

  if (detail) for (m in names(fits)) {
    f <- fits[[m]]; lab <- .cf_defs[[m]]$label; s <- f$s
    sst <- sum((f$tr$yt - mean(f$tr$yt))^2); sse <- sum(stats::resid(f$fit)^2); ssr <- sst - sse
    blocks[[length(blocks) + 1]] <- rders_block_heading(sprintf("%s modeli: %s", lab, .cf_defs[[m]]$eq))
    blocks[[length(blocks) + 1]] <- rders_b_tbl(paste0("summary_", m), sprintf("Model Özeti (%s)", lab),
      rders_b_df(r = sqrt(s$r.squared), r2 = s$r.squared, adj = s$adj.r.squared, se = s$sigma),
      list(list("r", "R", "number", 3), list("r2", "R Kare", "number", 3), list("adj", "Düzeltilmiş R Kare", "number", 3), list("se", "Tahminin Std. Hatası", "number", 4)),
      footnotes = if (m %in% c("compound", "power", "s", "growth", "exponential", "logistic")) "Dönüştürülmüş (doğrusallaştırılmış) bağımlı değişken üzerinden." else NULL)
    fs <- s$fstatistic
    blocks[[length(blocks) + 1]] <- rders_b_tbl(paste0("anova_", m), sprintf("ANOVA (%s)", lab),
      rders_b_df(src = c("Regresyon", "Artık", "Toplam"), ss = c(ssr, sse, sst), df = c(f$np, n - f$np - 1, n - 1),
                 ms = c(ssr / f$np, sse / (n - f$np - 1), NA_real_), f = c(unname(fs[1]), NA_real_, NA_real_),
                 p = c(stats::pf(fs[1], fs[2], fs[3], lower.tail = FALSE), NA_real_, NA_real_)),
      list(list("src", "", "text"), list("ss", "Kareler Toplamı"), list("df", "sd", "integer"), list("ms", "Kareler Ortalaması"), list("f", "F"), list("p", "Sig.", "pvalue")))
    cm <- s$coefficients
    tnames <- switch(m, linear = "t", logarithmic = "ln(t)", inverse = "t'nin tersi (1/t)", quadratic = c("t", "t²"), cubic = c("t", "t²", "t³"),
      compound = "t", power = "ln(t)", s = "1/t", growth = "t", exponential = "t", logistic = "t")
    sdy <- stats::sd(f$tr$yt)
    beta <- c(NA_real_, cm[-1, 1] * apply(f$tr$T, 2, stats::sd) / sdy)
    cdf <- rders_b_df(term = c(tnames, "(Sabit)"), b = c(f$par[-1], f$par[1]), se = c(cm[-1, 2], cm[1, 2]), beta = c(beta[-1], NA_real_),
                      t = c(cm[-1, 3], cm[1, 3]), p = c(cm[-1, 4], cm[1, 4]))
    blocks[[length(blocks) + 1]] <- rders_b_tbl(paste0("coefficients_", m), sprintf("Katsayılar (%s)", lab), cdf,
      list(list("term", "", "text"), list("b", "B", "number", 4), list("se", "S.H.", "number", 4), list("beta", "Beta", "number", 3), list("t", "t"), list("p", "Sig.", "pvalue")),
      footnotes = if (m %in% c("compound", "power", "exponential", "logistic"))
        "B değerleri model denklemindeki parametrelerdir (b0, b1: ters dönüştürülmüş). S.H., t ve Sig. doğrusallaştırılmış modelden gelir (b1 = 1 ya da ilgili doğrusal katsayı = 0 testi)." else NULL)
  }

  if (plot) {
    ordx <- order(x); xg <- seq(min(x), max(x), length.out = 120)
    ser <- list(list(name = "Gözlenen", x = rders_b_arr(x[rders_b_thin(n, 500)]), y = rders_b_arr(y[rders_b_thin(n, 500)]), mode = "points"))
    for (m in names(fits)) {
      yg <- tryCatch(.cf_predict(m, fits[[m]]$par, xg, u), error = function(e) rep(NA_real_, length(xg)))
      ok <- is.finite(yg)
      if (any(ok)) ser[[length(ser) + 1]] <- list(name = .cf_defs[[m]]$label, x = rders_b_arr(xg[ok]), y = rders_b_arr(yg[ok]), mode = "line")
    }
    blocks[[length(blocks) + 1]] <- rders_block_plot("curve_plot", "Eğri Tahmini", "xy", list(series = ser), xLabel = xlab, yLabel = dv)
  }

  best <- names(fits)[which.max(vapply(fits, function(f) f$s$r.squared, 0))]
  bf <- fits[[best]]
  apa <- sprintf("Eğri tahmini sonuçlarına göre %s modelinin R² değeri %s idi, F(%d, %d) = %s, %s.",
    .cf_defs[[best]]$label, rders_fmt_nolead(bf$s$r.squared), as.integer(bf$s$fstatistic[2]), as.integer(bf$s$fstatistic[3]), rders_fmt(bf$s$fstatistic[1]),
    rders_b_pp(stats::pf(bf$s$fstatistic[1], bf$s$fstatistic[2], bf$s$fstatistic[3], lower.tail = FALSE)))
  interp <- sprintf("%d model denendi; dönüştürülmüş ölçekte en yüksek R² %s modelinde (R² = %s). Bu denklem: %s; b0 = %s%s. R² değerleri yalnızca aynı bağımlı değişken ölçeğinde karşılaştırılabilir: logaritmik dönüşüm gerektiren modeller (bileşik, kuvvet, S, büyüme, üstel, lojistik) log(Y) üzerinden, diğerleri Y üzerinden hesaplandığı için bu kıyas yaklaşıktır; model seçerken grafiği ve artıkları da inceleyin.",
    length(fits), .cf_defs[[best]]$label, rders_fmt_nolead(bf$s$r.squared), .cf_defs[[best]]$eq, rders_fmt_sig(bf$par[1]),
    if (length(bf$par) > 1) paste0(", ", paste(sprintf("b%d = %s", seq_len(bf$np), rders_fmt_sig(bf$par[-1])), collapse = ", ")) else "")
  rders_b_finish("curvefit", "Eğri Tahmini", blocks, .rders_curvefit_code(dv, xv, names(fits), u), warnings, apa, interp)
}
