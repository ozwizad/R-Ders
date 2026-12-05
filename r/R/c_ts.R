# Zaman dizileri (SPSS: Analiz > Zaman Dizileri). Sözleşme v0.3.
#   ts_acf (Otokorelasyonlar), ts_arima (ARIMA), ts_expsmooth (Üstel Düzeltme), ts_decompose (Mevsimsel Ayrıştırma)
# Yalnızca base R + stats (K20). Zaman değişkeni yoksa sıra = zaman; periyot (mevsim uzunluğu) seçenekle verilir.

# ---- ortak yardımcılar --------------------------------------------------------
# Tek sayısal seri: eksik değerli satırlar çıkarılır (idx = özgün satırlar). x ekseni = gözlem sırası.
.ts_series <- function(data, opts, need_period = FALSE, min_n = 5) {
  v <- rders_b_vars(opts, "var")
  if (length(v) != 1) rders_stop("UNKNOWN", "Tek bir zaman serisi (sayısal) değişkeni seçin.")
  rders_check_vars(data, v)
  cc <- rders_b_cc(data, v)
  if (cc$n == 0) rders_stop("ALL_NA", "Seçilen değişkende eksik olmayan hiç gözlem kalmadı.", fix = "colSums(!is.na(data))", message = "0 (non-NA) cases")
  y <- rders_b_numeric(cc$d[[v]], v, allow_ordered = FALSE)
  if (cc$n < min_n) rders_stop("TOO_FEW_OBS", sprintf("Zaman serisi analizi için en az %d gözlem gerekir (%d var).", min_n, cc$n), message = "too few observations")
  warnings <- rders_b_na_warning(cc$removed)
  if (cc$removed > 0 && length(cc$idx) > 1 && any(diff(cc$idx) > 1))
    warnings[[length(warnings) + 1]] <- rders_warning("TS_GAPS", "Serinin ortasında eksik değerler vardı; çıkarılan gözlemlerden sonra zaman aralığı düzensiz kalır, sonuçlar dikkatle yorumlanmalı.")
  period <- as.integer(round(rders_b_num(opts, "period", 1)))
  if (!is.finite(period) || period < 1 || period > 366) rders_stop("BAD_OPTION", "Periyot (mevsim uzunluğu) 1 ile 366 arasında bir tam sayı olmalı (aylık veri: 12, üç aylık: 4).", message = "invalid period")
  if (need_period && period < 2) rders_stop("BAD_OPTION", "Bu analiz için periyot (mevsim uzunluğu) en az 2 olmalı (aylık veri: 12, üç aylık: 4).", message = "period must be >= 2")
  list(name = v, y = y, n = cc$n, idx = cc$idx, n_total = cc$n_total, period = period, warnings = warnings)
}
.ts_int <- function(opts, name, default, lo, hi, label) {
  v <- rders_b_num(opts, name, default)
  if (!is.finite(v) || v != round(v) || v < lo || v > hi) rders_stop("BAD_OPTION", sprintf("%s %d ile %d arasında bir tam sayı olmalı.", label, lo, hi), message = paste("invalid", name))
  as.integer(v)
}
.ts_full <- function(S, v) { o <- rep(NA_real_, S$n_total); o[S$idx] <- v; o }
.ts_line <- function(name, x, y, dash = FALSE, mode = "line", thin = FALSE) {
  ok <- is.finite(y); s <- list(name = name, x = rders_b_arr(x[ok]), y = rders_b_arr(y[ok]), mode = mode)
  if (dash) s$dash <- TRUE
  if (thin) s$thin <- TRUE
  s
}
.ts_band <- function(name, x, lo, hi) { ok <- is.finite(lo) & is.finite(hi); if (!any(ok)) return(NULL); list(name = name, x = rders_b_arr(x[ok]), lower = rders_b_arr(lo[ok]), upper = rders_b_arr(hi[ok])) }
.ts_thin_series <- function(name, x, y, dash = FALSE, max_n = 2000, thin = FALSE) { i <- rders_b_thin(length(x), max_n); .ts_line(name, x[i], y[i], dash, thin = thin) }

# Uyum ölçüleri: e = tek adım ileri hata (NA = kullanılmadı), y gözlenen, w = durağanlaştırılmış seri (R²_dur için)
.ts_fit_stats <- function(y, e, w) {
  ok <- is.finite(e); e <- e[ok]; yy <- y[ok]; n <- length(e)
  sse <- sum(e^2); sst <- sum((yy - mean(yy))^2)
  ww <- w[is.finite(w)]; ssw <- sum((ww - mean(ww))^2)
  nz <- yy != 0; ape <- abs(e[nz] / yy[nz]) * 100
  list(n = n, sse = sse, rmse = sqrt(sse / n), mae = mean(abs(e)), maxae = max(abs(e)),
       mape = if (length(ape)) mean(ape) else NA_real_, maxape = if (length(ape)) max(ape) else NA_real_,
       r2 = if (sst > 0) 1 - sse / sst else NA_real_, r2s = if (ssw > 0) 1 - sse / ssw else NA_real_)
}
# d kez adi, D kez mevsimsel fark
.ts_diff <- function(x, d, D, s) {
  if (D > 0) for (i in seq_len(D)) x <- diff(x, lag = s)
  if (d > 0) for (i in seq_len(d)) x <- diff(x)
  x
}
.ts_fit_table <- function(id, title, st, extra = NULL, extra_labels = NULL, footnotes = NULL) {
  df <- rders_b_df(r2s = st$r2s, r2 = st$r2, rmse = st$rmse, mape = st$mape, mae = st$mae, maxape = st$maxape, maxae = st$maxae)
  spec <- list(list("r2s", "Durağan R Kare", "number", 3), list("r2", "R Kare", "number", 3), list("rmse", "RMSE"), list("mape", "MAPE"), list("mae", "MAE"),
               list("maxape", "MaxAPE"), list("maxae", "MaxAE"))
  if (!is.null(extra)) { for (k in names(extra)) df[[k]] <- extra[[k]]; spec <- c(spec, lapply(seq_along(extra), function(i) list(names(extra)[i], extra_labels[i], "number", 3))) }
  rders_b_tbl(id, title, df, spec, footnotes = footnotes)
}

# ============================================================================================
# 1) Otokorelasyonlar
# ============================================================================================
.rders_ts_acf_code <- function(v, lags, lg, d, D, s, se_method, pacf) {
  c("# Otokorelasyon ve kısmi otokorelasyon (SPSS: Analiz > Zaman Dizileri > Otokorelasyonlar)",
    sprintf("x <- na.omit(data[[%s]])   # zaman serisi (sıra = zaman)", rders_b_q(v)),
    if (lg) "x <- log(x)                  # doğal logaritma dönüşümü",
    if (D > 0) sprintf("for (i in 1:%d) x <- diff(x, lag = %d)   # mevsimsel fark", D, s),
    if (d > 0) sprintf("for (i in 1:%d) x <- diff(x)               # %d. dereceden fark", d, d),
    sprintf("n <- length(x); L <- min(%d, n - 1)", lags),
    "r <- acf(x, lag.max = L, plot = FALSE)$acf[-1]       # otokorelasyon katsayıları",
    if (se_method == "bartlett") "se <- sqrt((1 + 2 * c(0, cumsum(r^2)[-L])) / n)   # Bartlett yaklaşımı: SH_k = sqrt((1 + 2·Σ r_j²)/n)"
    else "se <- rep(1 / sqrt(n), L)                    # bağımsızlık modeli: SH = 1/√n",
    "Q <- n * (n + 2) * cumsum(r^2 / (n - 1:L))             # Box-Ljung istatistiği",
    "tablo <- data.frame(gecikme = 1:L, ACF = r, SH = se, BoxLjung = Q, sd = 1:L, p = pchisq(Q, 1:L, lower.tail = FALSE))",
    "print(round(tablo, 4))",
    "Box.test(x, lag = L, type = \"Ljung-Box\")              # tek gecikme için doğrulama",
    if (pacf) c("kisi <- pacf(x, lag.max = L, plot = FALSE)$acf[, 1, 1]   # kısmi otokorelasyon (Yule-Walker)",
                "print(round(data.frame(gecikme = 1:L, PACF = kisi, SH = 1 / sqrt(n)), 4))"),
    "acf(x, lag.max = L)   # ±1.96/√n sınırlı grafik")
}

rders_ts_acf <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  S <- .ts_series(data, opts, min_n = 5)
  lags <- .ts_int(opts, "lags", 16, 1, 100, "Gecikme sayısı")
  d <- .ts_int(opts, "diff", 0, 0, 3, "Fark derecesi"); D <- .ts_int(opts, "sdiff", 0, 0, 2, "Mevsimsel fark derecesi")
  lg <- rders_b_bool(opts, "log", FALSE); se_method <- rders_b_enum(opts, "se_method", c("bartlett", "independence"))
  want_pacf <- rders_b_bool(opts, "pacf", TRUE)
  if (D > 0 && S$period < 2) rders_stop("BAD_OPTION", "Mevsimsel fark için periyot en az 2 olmalı.", message = "period must be >= 2")
  warnings <- S$warnings; x <- S$y
  if (lg) { if (any(x <= 0)) rders_stop("BAD_OPTION", "Logaritma dönüşümü için seri yalnızca pozitif değerler içermeli.", message = "log of non-positive values"); x <- log(x) }
  x <- .ts_diff(x, d, D, S$period); n <- length(x)
  if (n < 4) rders_stop("TOO_FEW_OBS", "Fark alındıktan sonra en az 4 gözlem kalmalı.", message = "too few observations")
  L <- min(lags, n - 1); if (L < lags) warnings[[length(warnings) + 1]] <- rders_warning("LAGS_REDUCED", sprintf("Gecikme sayısı %d'e indirildi (seride yalnızca %d gözlem var).", L, n))
  r <- as.numeric(stats::acf(x, lag.max = L, plot = FALSE)$acf)[-1]
  se <- if (se_method == "bartlett") sqrt((1 + 2 * c(0, cumsum(r^2)[-L])) / n) else rep(1 / sqrt(n), L)
  Q <- n * (n + 2) * cumsum(r^2 / (n - seq_len(L)))
  tr <- c(if (lg) "doğal logaritma", if (d > 0) sprintf("%d kez fark", d), if (D > 0) sprintf("%d kez mevsimsel fark (%d)", D, S$period))
  blocks <- list(rders_block_heading(sprintf("Otokorelasyonlar: %s%s", S$name, if (length(tr)) paste0(" (", paste(tr, collapse = ", "), ")") else "")))
  t_acf <- rders_b_df(lag = seq_len(L), r = r, se = se, q = Q, df = seq_len(L), p = stats::pchisq(Q, seq_len(L), lower.tail = FALSE))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("acf_table", sprintf("Otokorelasyonlar: %s", S$name), t_acf,
    list(list("lag", "Gecikme", "integer"), list("r", "Otokorelasyon", "number", 3), list("se", "Std. Hata", "number", 3),
         list("q", "Box-Ljung İstatistiği", "number", 3), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")),
    footnotes = c(sprintf("Temel süreç %s varsayar.", if (se_method == "bartlett") "gecikmeye kadar Bartlett yaklaşımıyla hesaplanan std. hata: SH = √((1 + 2Σr²)/n)" else "bağımsızlık (beyaz gürültü) modelini: SH = 1/√n"),
                  "Box-Ljung istatistiği Q = n(n+2)Σ r_j²/(n−j); H0: ilk k gecikmenin otokorelasyonu sıfırdır (ki-kare, sd = k)."),
    note = sprintf("Seri uzunluğu n = %d.", n))
  pa <- NULL
  if (want_pacf) {
    pa <- as.numeric(stats::pacf(x, lag.max = L, plot = FALSE)$acf)
    blocks[[length(blocks) + 1]] <- rders_b_tbl("pacf_table", sprintf("Kısmi Otokorelasyonlar: %s", S$name),
      rders_b_df(lag = seq_len(L), r = pa, se = rep(1 / sqrt(n), L)),
      list(list("lag", "Gecikme", "integer"), list("r", "Kısmi Otokorelasyon", "number", 3), list("se", "Std. Hata", "number", 3)),
      footnotes = "Std. hata = 1/√n (Yule-Walker kısmi otokorelasyonları).")
  }
  bd <- 1.96 / sqrt(n)
  blocks[[length(blocks) + 1]] <- rders_block_plot("acf_plot", sprintf("Otokorelasyon (ACF): %s", S$name), "acf", list(lags = I(seq_len(L)), values = rders_b_arr(r), bound = bd), xLabel = "Gecikme", yLabel = "ACF")
  if (want_pacf) blocks[[length(blocks) + 1]] <- rders_block_plot("pacf_plot", sprintf("Kısmi Otokorelasyon (PACF): %s", S$name), "acf", list(lags = I(seq_len(L)), values = rders_b_arr(pa), bound = bd), xLabel = "Gecikme", yLabel = "PACF")

  qL <- Q[L]; pL <- stats::pchisq(qL, L, lower.tail = FALSE)
  sigl <- which(abs(r) > bd)
  apa <- sprintf("%s serisinin otokorelasyonları incelendi (n = %d, %d gecikme). Box-Ljung testi %s, Q(%d) = %s, %s.", S$name, n, L,
    if (pL < .05) "serinin beyaz gürültü olmadığını gösterdi" else "serinin beyaz gürültü olduğu hipotezini reddetmedi", L, rders_fmt(qL), rders_b_pp(pL))
  interp <- sprintf("Otokorelasyon (ACF), serinin kendi geçmiş değerleriyle ilişkisini; kısmi otokorelasyon (PACF) ise aradaki gecikmelerin etkisi çıkarıldıktan sonraki ilişkiyi gösterir. Beyaz gürültü varsayımıyla ±1.96/√n = ±%s sınırı dışındaki gecikmeler anlamlıdır%s. ",
    rders_fmt(bd, 3), if (length(sigl)) sprintf(" (bu seride anlamlı gecikmeler: %s)", paste(head(sigl, 10), collapse = ", ")) else " (bu seride hiçbir gecikme sınırı aşmıyor)")
  if (r[1] > 0.7 && (L < 3 || all(diff(r[1:min(L, 5)]) < 0.05))) interp <- paste0(interp, "ACF çok yavaş sönüyor: seri durağan olmayabilir (trend); fark almayı deneyin. ")
  if (S$period >= 2 && L >= S$period && abs(r[S$period]) > bd) interp <- paste0(interp, sprintf("%d. gecikmedeki belirgin korelasyon mevsimsellik olabileceğini düşündürür. ", S$period))
  interp <- paste0(interp, "ARIMA model derecesi seçerken: ACF kesilip PACF yavaş sönüyorsa MA, PACF kesilip ACF sönüyorsa AR terimleri düşünülür.")
  rders_b_finish("ts_acf", "Otokorelasyonlar", blocks, .rders_ts_acf_code(S$name, lags, lg, d, D, S$period, se_method, want_pacf), warnings, apa, interp)
}

# ============================================================================================
# 2) ARIMA
# ============================================================================================
.ts_ar_labels <- function(cn) {
  vapply(cn, function(z) {
    if (z == "intercept") return("Sabit (ortalama, μ)")
    k <- sub("^[a-z]+", "", z)
    switch(sub("[0-9]+$", "", z), ar = sprintf("AR(%s)", k), ma = sprintf("MA(%s)", k), sar = sprintf("Mevsimsel AR(%s)", k), sma = sprintf("Mevsimsel MA(%s)", k), z)
  }, "", USE.NAMES = FALSE)
}

.rders_ts_arima_code <- function(v, p, d, q, P, D, Q, s, const, h, lb, method, conf) {
  c("# ARIMA (SPSS: Analiz > Zaman Dizileri > ARIMA)",
    sprintf("x <- ts(na.omit(data[[%s]]), frequency = %d)   # sıra = zaman", rders_b_q(v), s),
    sprintf("fit <- arima(x, order = c(%d, %d, %d), seasonal = list(order = c(%d, %d, %d), period = %d), include.mean = %s, method = \"%s\")",
            p, d, q, P, D, Q, s, if (const) "TRUE" else "FALSE", method),
    "fit                                    # R'ın işaret kuralı: MA katsayıları SPSS'tekinin tersidir (SPSS: 1 − θB)",
    "est <- coef(fit); se <- sqrt(diag(vcov(fit)))",
    "tablo <- cbind(Tahmin = est, SH = se, t = est / se, p = 2 * pt(-abs(est / se), fit$nobs - length(est)))",
    "print(round(tablo, 4))",
    sprintf("atla <- %d + %d * %d                 # fark almayla kaybedilen ilk gözlemler", d, D, s),
    "e <- as.numeric(residuals(fit)); gozlenen <- as.numeric(x)",
    "e[seq_len(atla)] <- NA                  # köşe gözlemleri dışarıda bırak",
    "ok <- !is.na(e)",
    "RMSE <- sqrt(mean(e[ok]^2)); MAPE <- mean(abs(e[ok] / gozlenen[ok])) * 100",
    "w <- as.numeric(x)",
    if (D > 0) sprintf("for (i in 1:%d) w <- diff(w, lag = %d)", D, s),
    if (d > 0) sprintf("for (i in 1:%d) w <- diff(w)", d),
    "R2_durgan <- 1 - sum(e[ok]^2) / sum((w - mean(w))^2)   # Harvey: durağan seriye göre R²",
    "R2 <- 1 - sum(e[ok]^2) / sum((gozlenen[ok] - mean(gozlenen[ok]))^2)",
    "c(AIC = AIC(fit), BIC = BIC(fit), RMSE = RMSE, MAPE = MAPE, R2_durgan = R2_durgan, R2 = R2)",
    sprintf("Box.test(e[ok], lag = %d, type = \"Ljung-Box\", fitdf = %d)   # artıkların Ljung-Box testi", lb, p + q + P + Q),
    if (h > 0) c(sprintf("on <- predict(fit, n.ahead = %d)             # öngörü", h),
                 sprintf("data.frame(ongoru = on$pred, alt = on$pred - qnorm(%s) * on$se, ust = on$pred + qnorm(%s) * on$se)", format(1 - (1 - conf / 100) / 2), format(1 - (1 - conf / 100) / 2))))
}

rders_ts_arima <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  S <- .ts_series(data, opts, min_n = 10)
  p <- .ts_int(opts, "p", 1, 0, 5, "AR derecesi (p)"); d <- .ts_int(opts, "d", 0, 0, 2, "Fark derecesi (d)"); q <- .ts_int(opts, "q", 0, 0, 5, "MA derecesi (q)")
  P <- .ts_int(opts, "sp", 0, 0, 2, "Mevsimsel AR derecesi (P)"); D <- .ts_int(opts, "sd", 0, 0, 1, "Mevsimsel fark derecesi (D)"); Q <- .ts_int(opts, "sq", 0, 0, 2, "Mevsimsel MA derecesi (Q)")
  s <- S$period
  if ((P + D + Q) > 0 && s < 2) rders_stop("BAD_OPTION", "Mevsimsel terimler için periyot (mevsim uzunluğu) en az 2 olmalı.", message = "period must be >= 2")
  if (P + D + Q == 0) s <- max(s, 1L)
  const_req <- rders_b_bool(opts, "const", TRUE); h <- .ts_int(opts, "h", 10, 0, 200, "Öngörü ufku (h)")
  conf <- rders_b_num(opts, "conf", 95); if (!is.finite(conf) || conf <= 50 || conf >= 100) rders_stop("BAD_OPTION", "Güven düzeyi 50 ile 100 arasında olmalı.", message = "invalid conf")
  lb <- .ts_int(opts, "lb_lags", 16, 1, 60, "Ljung-Box gecikme sayısı")
  method <- rders_b_enum(opts, "method", c("ML", "CSS-ML", "CSS")); plots <- rders_b_bool(opts, "plots", TRUE); save <- rders_b_bool(opts, "save", FALSE)
  warnings <- S$warnings; n <- S$n; y <- S$y
  const <- const_req && d == 0 && D == 0
  if (const_req && !const) warnings[[length(warnings) + 1]] <- rders_warning("CONST_IGNORED", "Fark alınan modellerde sabit (ortalama) terimi modele eklenmedi (stats::arima, fark alınmış serilerde sabit içermez).")
  if (n <= p + q + P + Q + d + D * s + 2) rders_stop("TOO_FEW_OBS", "Seri, seçilen model derecesi için çok kısa.", message = "too few observations")
  x <- stats::ts(y, frequency = max(s, 1L))
  fit <- tryCatch(suppressWarnings(stats::arima(x, order = c(p, d, q), seasonal = list(order = c(P, D, Q), period = max(s, 1L)), include.mean = const, method = method)),
    error = function(e) rders_stop("SINGULAR_FIT", sprintf("ARIMA modeli tahmin edilemedi (%s). Model derecesini azaltmayı ya da yöntem olarak 'CSS-ML' denemeyi düşünün.", conditionMessage(e)), message = conditionMessage(e)))
  est <- fit$coef; npar <- length(est); vc <- fit$var.coef
  se <- if (npar) sqrt(diag(vc)) else numeric(0)
  if (npar && any(!is.finite(se))) warnings[[length(warnings) + 1]] <- rders_warning("SE_NA", "Bazı standart hatalar hesaplanamadı (Hessian tekil olabilir); model fazla karmaşık olabilir.")
  nu <- fit$nobs - npar
  e <- as.numeric(stats::residuals(fit)); atla <- d + D * max(s, 1L)
  if (atla > 0) e[seq_len(atla)] <- NA
  w <- .ts_diff(y, d, D, max(s, 1L))
  st <- .ts_fit_stats(y, e, w)
  aic <- fit$aic; bic <- stats::BIC(fit)
  fitdf <- p + q + P + Q; lbl <- max(lb, fitdf + 1L)
  if (lbl > lb) warnings[[length(warnings) + 1]] <- rders_warning("LB_LAGS", sprintf("Ljung-Box gecikme sayısı model parametre sayısından büyük olmalı; %d'e yükseltildi.", lbl))
  ee <- e[is.finite(e)]
  bt <- stats::Box.test(ee, lag = lbl, type = "Ljung-Box", fitdf = fitdf)

  blocks <- list(rders_block_heading(sprintf("ARIMA(%d,%d,%d)%s: %s", p, d, q, if (P + D + Q > 0) sprintf("(%d,%d,%d)%d", P, D, Q, s) else "", S$name)))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("model_description", "Model Tanımı",
    rders_b_df(k = c("Seri", "Model", "Sabit", "Tahmin yöntemi", "Gözlem sayısı"), v = c(S$name, sprintf("ARIMA(%d,%d,%d)%s", p, d, q, if (P + D + Q > 0) sprintf("(%d,%d,%d) periyot %d", P, D, Q, s) else ""),
      if (const) "Var" else "Yok", c(ML = "Maksimum olabilirlik", `CSS-ML` = "CSS ile başlayıp maksimum olabilirlik", CSS = "Koşullu en küçük kareler")[[method]], as.character(n))),
    list(list("k", "", "text"), list("v", "", "text")))
  if (npar) {
    sg <- ifelse(grepl("^s?ma", names(est)), -1, 1)
    pe <- rders_b_df(term = .ts_ar_labels(names(est)), b = est * sg, se = se, t = est * sg / se, df = nu, p = 2 * stats::pt(-abs(est / se), nu))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("parameters", "ARIMA Model Parametreleri", pe,
      list(list("term", "Parametre", "text"), list("b", "Tahmin", "number", 4), list("se", "Std. Hata", "number", 4), list("t", "t", "number", 3), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")),
      footnotes = c("MA katsayıları SPSS/Box-Jenkins işaret kuralıyla verilir (θ(B) = 1 − θ₁B − …); stats::arima'da bu katsayıların ters işaretlisi raporlanır.",
                    if (const) "Sabit terim serinin ortalamasıdır (μ); SPSS'in sabit terimi farklı parametrelendiği için doğrudan karşılaştırılamayabilir."),
      note = sprintf("Kalıntı varyansı σ² = %s.", rders_fmt_sig(fit$sigma2, 4)))
  }
  blocks[[length(blocks) + 1]] <- .ts_fit_table("model_fit", "Model Uyumu", st, extra = list(aic = aic, bic = bic), extra_labels = c("AIC", "BIC"),
    footnotes = c("Durağan R²: fark alınmış (durağanlaştırılmış) seriyi ortalamayla tahmin eden modele göre iyileşme (Harvey).",
                  sprintf("Ölçüler, fark almayla kaybedilen ilk %d gözlem dışındaki %d gözlem üzerinden tek adım ileri hatalardan hesaplanır.", atla, st$n)))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("ljung_box", "Artıkların Ljung-Box Testi",
    rders_b_df(q = unname(bt$statistic), df = lbl - fitdf, p = unname(bt$p.value), lag = lbl),
    list(list("lag", "Gecikme", "integer"), list("q", "Box-Ljung İstatistiği", "number", 3), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")),
    footnotes = sprintf("sd = gecikme − ARMA parametre sayısı (%d). H0: artıklar beyaz gürültüdür.", fitdf))
  fc <- NULL
  if (h > 0) {
    pr <- stats::predict(fit, n.ahead = h); zc <- stats::qnorm(1 - (1 - conf / 100) / 2)
    fc <- list(pred = as.numeric(pr$pred), lo = as.numeric(pr$pred) - zc * as.numeric(pr$se), hi = as.numeric(pr$pred) + zc * as.numeric(pr$se), se = as.numeric(pr$se))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("forecast", "Öngörüler", rders_b_df(t = n + seq_len(h), f = fc$pred, lo = fc$lo, hi = fc$hi),
      list(list("t", "Gözlem", "integer"), list("f", "Öngörü", "number", 3), list("lo", sprintf("%%%s GA Alt", format(conf)), "number", 3), list("hi", sprintf("%%%s GA Üst", format(conf)), "number", 3)),
      footnotes = "Öngörü güven aralıkları normal dağılımlı hata varsayımıyla hesaplanır.")
  }
  if (plots) {
    tt <- seq_len(n); fitted_v <- y - e; bands <- NULL
    ser <- list(.ts_thin_series("Gözlenen", tt, y), .ts_thin_series("Uyum", tt, fitted_v, thin = TRUE))
    if (!is.null(fc)) {
      th <- n + seq_len(h)
      ser <- c(ser, list(.ts_line("Öngörü", c(n, th), c(y[n], fc$pred), dash = TRUE))); bands <- .ts_band(sprintf("%%%s GA", format(conf)), th, fc$lo, fc$hi)
    }
    blocks[[length(blocks) + 1]] <- rders_block_plot("arima_plot", "Gözlenen, Uyum ve Öngörü", "xy", c(list(series = ser), if (!is.null(bands)) list(bands = list(bands))), xLabel = "Gözlem", yLabel = S$name)
    La <- min(lbl, length(ee) - 1)
    if (La >= 1) blocks[[length(blocks) + 1]] <- rders_block_plot("resid_acf", "Artıkların Otokorelasyonu (ACF)", "acf",
      list(lags = I(seq_len(La)), values = rders_b_arr(as.numeric(stats::acf(ee, lag.max = La, plot = FALSE)$acf)[-1]), bound = 1.96 / sqrt(length(ee))), xLabel = "Gecikme", yLabel = "ACF")
  }
  saved <- if (save) list(columns = list(rders_b_saved_col("FIT_1", "ARIMA uyum değerleri", .ts_full(S, y - e)), rders_b_saved_col("ERR_1", "ARIMA artıkları", .ts_full(S, e)))) else NULL

  pb <- bt$p.value
  mname <- sprintf("ARIMA(%d,%d,%d)%s", p, d, q, if (P + D + Q > 0) sprintf("(%d,%d,%d)%d", P, D, Q, s) else "")
  apa <- sprintf("%s serisine %s modeli uyduruldu (n = %d; AIC = %s, BIC = %s; RMSE = %s, MAPE = %s%%, durağan R² = %s). Artıkların Ljung-Box testi %s, Q(%d) = %s, %s.",
    S$name, mname, n, rders_fmt(aic), rders_fmt(bic), rders_fmt(st$rmse), rders_fmt(st$mape, 1), rders_fmt_nolead(st$r2s),
    if (pb >= .05) "anlamlı değildi (artıklarda kalan otokorelasyon yok)" else "anlamlıydı (artıklarda kalan otokorelasyon var)", as.integer(lbl - fitdf), rders_fmt(unname(bt$statistic)), rders_b_pp(pb))
  interp <- sprintf("%s modeli, serinin geçmiş değerlerinden ve hatalarından (AR, MA terimleri; fark alma d = %d) gelecek değeri öngörür. Artıkların Ljung-Box testi %s: %s Modelleri karşılaştırırken daha küçük AIC/BIC ve RMSE tercih edilir.",
    mname, d, if (pb >= .05) "anlamlı değil" else "anlamlı", if (pb >= .05) "artıklar beyaz gürültüye benziyor, model otokorelasyonu yeterince açıklamış." else "artıklarda hâlâ otokorelasyon var; model derecesini artırmayı ya da farklı bir model denemeyi düşünün.")
  if (npar && any(abs(est[grepl("^s?ar", names(est))]) > 0.98, na.rm = TRUE)) interp <- paste0(interp, " Uyarı: AR katsayısı 1'e çok yakın; seri hâlâ durağan olmayabilir, fark almayı (d) deneyin.")
  rders_b_finish("ts_arima", "ARIMA", blocks, .rders_ts_arima_code(S$name, p, d, q, P, D, Q, max(s, 1L), const, h, lbl, method, conf), warnings, apa, interp, saved)
}

# ============================================================================================
# 3) Üstel düzeltme
# ============================================================================================
.rders_ts_expsmooth_code <- function(v, type, s, h, conf, lb) {
  call <- switch(type,
    simple = "hw <- HoltWinters(x, gamma = FALSE, beta = FALSE)   # basit üstel düzeltme (yalnızca alfa)",
    holt = "hw <- HoltWinters(x, gamma = FALSE)                  # Holt doğrusal eğilim (alfa, beta)",
    hw_add = "hw <- HoltWinters(x, seasonal = \"additive\")        # Holt-Winters toplamsal (alfa, beta, gama)",
    hw_mult = "hw <- HoltWinters(x, seasonal = \"multiplicative\")  # Holt-Winters çarpımsal")
  c("# Üstel düzeltme (SPSS: Analiz > Zaman Dizileri > Üstel Düzeltme; R: stats::HoltWinters)",
    sprintf("x <- ts(na.omit(data[[%s]]), frequency = %d)   # sıra = zaman", rders_b_q(v), s), call,
    "c(alfa = hw$alpha, beta = hw$beta, gama = hw$gamma, SSE = hw$SSE)   # R: beta = SPSS Gamma (eğim), R: gamma = SPSS Delta (mevsim)",
    "hw$coefficients                          # son düzey, eğim ve mevsimsel değerler",
    "xhat <- hw$fitted[, \"xhat\"]; gozl <- window(x, start = time(xhat)[1])",
    "e <- as.numeric(gozl) - as.numeric(xhat)   # tek adım ileri hatalar",
    "c(RMSE = sqrt(mean(e^2)), MAE = mean(abs(e)), MAPE = mean(abs(e / as.numeric(gozl))) * 100)",
    sprintf("Box.test(e, lag = %d, type = \"Ljung-Box\")   # artıkların otokorelasyonu", lb),
    if (h > 0) sprintf("predict(hw, n.ahead = %d, prediction.interval = TRUE, level = %s)   # öngörü ve güven aralığı", h, format(conf / 100)))
}

rders_ts_expsmooth <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  type <- rders_b_enum(opts, "type", c("simple", "holt", "hw_add", "hw_mult"))
  S <- .ts_series(data, opts, need_period = type %in% c("hw_add", "hw_mult"), min_n = 6)
  h <- .ts_int(opts, "h", 6, 0, 200, "Öngörü ufku (h)"); lb <- .ts_int(opts, "lb_lags", 16, 1, 60, "Ljung-Box gecikme sayısı")
  conf <- rders_b_num(opts, "conf", 95); if (!is.finite(conf) || conf <= 50 || conf >= 100) rders_stop("BAD_OPTION", "Güven düzeyi 50 ile 100 arasında olmalı.", message = "invalid conf")
  plots <- rders_b_bool(opts, "plots", TRUE); save <- rders_b_bool(opts, "save", FALSE)
  warnings <- S$warnings; n <- S$n; y <- S$y; s <- S$period
  seasonal <- type %in% c("hw_add", "hw_mult")
  if (seasonal && n < 2 * s + 2) rders_stop("TOO_FEW_OBS", sprintf("Mevsimsel düzeltme için en az iki tam mevsim (2 × %d) ve birkaç gözlem gerekir.", s), message = "time series has no or less than 2 periods")
  if (type == "hw_mult" && any(y <= 0)) rders_stop("BAD_OPTION", "Çarpımsal Holt-Winters için seri yalnızca pozitif değerler içermeli.", message = "multiplicative needs positive data")
  x <- stats::ts(y, frequency = if (seasonal) s else 1)
  hw <- tryCatch(suppressWarnings(switch(type,
    simple = stats::HoltWinters(x, gamma = FALSE, beta = FALSE), holt = stats::HoltWinters(x, gamma = FALSE),
    hw_add = stats::HoltWinters(x, seasonal = "additive"), hw_mult = stats::HoltWinters(x, seasonal = "multiplicative"))),
    error = function(e) rders_stop("SINGULAR_FIT", sprintf("Üstel düzeltme tahmin edilemedi (%s).", conditionMessage(e)), message = conditionMessage(e)))
  xhat <- as.numeric(hw$fitted[, "xhat"]); m <- length(xhat); off <- n - m
  e <- rep(NA_real_, n); e[(off + 1):n] <- y[(off + 1):n] - xhat
  dd <- switch(type, simple = c(1, 0), holt = c(2, 0), hw_add = c(1, 1), hw_mult = c(1, 1))
  w <- .ts_diff(y, dd[1], dd[2], max(s, 1L))
  st <- .ts_fit_stats(y, e, w)
  npar <- 1 + (type != "simple") + seasonal
  lbl <- max(lb, npar + 1L); ee <- e[is.finite(e)]
  lbl <- min(lbl, length(ee) - 1)
  bt <- stats::Box.test(ee, lag = lbl, type = "Ljung-Box", fitdf = npar)
  tname <- c(simple = "Basit", holt = "Holt (doğrusal eğilim)", hw_add = "Holt-Winters (toplamsal)", hw_mult = "Holt-Winters (çarpımsal)")[[type]]

  blocks <- list(rders_block_heading(sprintf("Üstel Düzeltme (%s): %s", tname, S$name)))
  pr <- rders_b_df(name = c("Alfa (düzey)", if (type != "simple") "Gamma (eğim)", if (seasonal) "Delta (mevsim)"),
                   rname = c("alpha", if (type != "simple") "beta", if (seasonal) "gamma"),
                   v = c(hw$alpha, if (type != "simple") hw$beta, if (seasonal) hw$gamma))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("parameters", "Model Parametreleri", pr,
    list(list("name", "Parametre (SPSS adı)", "text"), list("rname", "R adı", "text"), list("v", "Tahmin", "number", 4)),
    footnotes = c(sprintf("Model: %s. Parametreler hata kareler toplamını (SSE = %s) en küçükleyecek biçimde stats::HoltWinters ile tahmin edildi.", tname, rders_fmt(hw$SSE)),
                  "SPSS'te eğim parametresi Gamma, mevsim parametresi Delta adını taşır; R'da sırasıyla beta ve gamma."))
  co <- hw$coefficients
  cn <- c(a = "Son düzey (a)", b = "Son eğim (b)"); lab <- ifelse(names(co) %in% names(cn), cn[names(co)], paste0("Mevsimsel ", sub("^s", "", names(co)), ". dönem"))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("states", "Son Durum Değerleri (öngörü başlangıcı)", rders_b_df(k = unname(lab), v = as.numeric(co)),
    list(list("k", "", "text"), list("v", "Değer", "number", 4)))
  blocks[[length(blocks) + 1]] <- .ts_fit_table("model_fit", "Model Uyumu", st, extra = list(sse = hw$SSE), extra_labels = "SSE",
    footnotes = c(sprintf("Ölçüler, ilk %d gözlem başlangıç değerleri için kullanıldığından kalan %d gözlemin tek adım ileri hatalarından hesaplanır.", off, st$n),
                  "Durağan R²: serinin uygun fark alınmış hâline göre (basit: d = 1, Holt: d = 2, Holt-Winters: d = 1 ve mevsimsel fark)."))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("ljung_box", "Artıkların Ljung-Box Testi",
    rders_b_df(lag = lbl, q = unname(bt$statistic), df = lbl - npar, p = unname(bt$p.value)),
    list(list("lag", "Gecikme", "integer"), list("q", "Box-Ljung İstatistiği", "number", 3), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")))
  fc <- NULL
  if (h > 0) {
    pp <- tryCatch(suppressWarnings(stats::predict(hw, n.ahead = h, prediction.interval = TRUE, level = conf / 100)), error = function(e) NULL)
    if (!is.null(pp)) {
      fc <- list(pred = as.numeric(pp[, "fit"]), lo = as.numeric(pp[, "lwr"]), hi = as.numeric(pp[, "upr"]))
      blocks[[length(blocks) + 1]] <- rders_b_tbl("forecast", "Öngörüler", rders_b_df(t = n + seq_len(h), f = fc$pred, lo = fc$lo, hi = fc$hi),
        list(list("t", "Gözlem", "integer"), list("f", "Öngörü", "number", 3), list("lo", sprintf("%%%s GA Alt", format(conf)), "number", 3), list("hi", sprintf("%%%s GA Üst", format(conf)), "number", 3)),
        footnotes = "Güven aralıkları stats::predict.HoltWinters'ın yaklaşık formülüyle hesaplanır (SPSS'in aralıklarından farklı olabilir).")
    } else warnings[[length(warnings) + 1]] <- rders_warning("FORECAST_FAILED", "Öngörü aralıkları hesaplanamadı.")
  }
  if (plots) {
    tt <- seq_len(n); bands <- NULL; ser <- list(.ts_thin_series("Gözlenen", tt, y), .ts_thin_series("Uyum", tt, y - e, thin = TRUE))
    if (!is.null(fc)) { th <- n + seq_len(h); ser <- c(ser, list(.ts_line("Öngörü", c(n, th), c(y[n], fc$pred), dash = TRUE))); bands <- .ts_band(sprintf("%%%s GA", format(conf)), th, fc$lo, fc$hi) }
    blocks[[length(blocks) + 1]] <- rders_block_plot("smooth_plot", "Gözlenen, Düzeltilmiş ve Öngörü", "xy", c(list(series = ser), if (!is.null(bands)) list(bands = list(bands))), xLabel = "Gözlem", yLabel = S$name)
  }
  saved <- if (save) list(columns = list(rders_b_saved_col("FIT_1", "Üstel düzeltme uyum değerleri", .ts_full(S, y - e)), rders_b_saved_col("ERR_1", "Üstel düzeltme artıkları", .ts_full(S, e)))) else NULL

  pb <- bt$p.value
  apa <- sprintf("%s serisine %s üstel düzeltme modeli uygulandı (α = %s%s%s; RMSE = %s, MAPE = %s%%, durağan R² = %s).", S$name, tolower(tname), rders_fmt_nolead(hw$alpha, 3),
    if (type != "simple") sprintf(", γ = %s", rders_fmt_nolead(hw$beta, 3)) else "", if (seasonal) sprintf(", δ = %s", rders_fmt_nolead(hw$gamma, 3)) else "",
    rders_fmt(st$rmse), rders_fmt(st$mape, 1), rders_fmt_nolead(st$r2s))
  interp <- sprintf("Alfa (düzey) parametresi %s: 1'e yakın değerler yakın geçmişe, 0'a yakın değerler uzak geçmişe daha çok ağırlık verildiğini gösterir. Artıkların Ljung-Box testi %s. %s",
    rders_fmt_nolead(hw$alpha, 3), if (pb >= .05) "anlamlı değil (artıklar beyaz gürültüye benziyor)" else "anlamlı (artıklarda otokorelasyon kalmış)",
    if (type == "simple") "Basit model eğilim ya da mevsimsellik içermeyen serilere uygundur; seride eğilim varsa Holt, mevsimsellik varsa Holt-Winters deneyin." else "Öngörü aralıkları ufuk uzadıkça genişler.")
  rders_b_finish("ts_expsmooth", "Üstel Düzeltme", blocks, .rders_ts_expsmooth_code(S$name, type, if (seasonal) s else 1L, h, conf, lbl), warnings, apa, interp, saved)
}

# ============================================================================================
# 4) Mevsimsel ayrıştırma
# ============================================================================================
.rders_ts_decompose_code <- function(v, type, s) {
  c("# Mevsimsel ayrıştırma (SPSS: Analiz > Zaman Dizileri > Mevsimsel Ayrıştırma; R: stats::decompose)",
    sprintf("x <- ts(na.omit(data[[%s]]), frequency = %d)   # sıra = zaman; periyot = %d", rders_b_q(v), s, s),
    sprintf("dec <- decompose(x, type = \"%s\")", type),
    "dec$figure                               # mevsimsel faktörler (periyot başına)",
    "trend <- dec$trend                       # merkezî hareketli ortalama (uçlarda NA)",
    "mevsim <- dec$seasonal; duzensiz <- dec$random",
    if (type == "additive") "duzeltilmis <- x - mevsim                # mevsimsellikten arındırılmış seri" else "duzeltilmis <- x / mevsim                # mevsimsellikten arındırılmış seri",
    "tablo <- data.frame(gozlenen = as.numeric(x), trend = as.numeric(trend), mevsim = as.numeric(mevsim), duzeltilmis = as.numeric(duzeltilmis), duzensiz = as.numeric(duzensiz))",
    "head(tablo, 15)",
    "plot(dec)")
}

rders_ts_decompose <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  S <- .ts_series(data, opts, need_period = TRUE, min_n = 6)
  type <- rders_b_enum(opts, "type", c("additive", "multiplicative")); plots <- rders_b_bool(opts, "plots", TRUE); save <- rders_b_bool(opts, "save", FALSE)
  warnings <- S$warnings; n <- S$n; y <- S$y; s <- S$period
  if (n < 2 * s) rders_stop("TOO_FEW_OBS", sprintf("Mevsimsel ayrıştırma için en az iki tam periyot (2 × %d = %d gözlem) gerekir; %d gözlem var.", s, 2 * s, n), message = "time series has no or less than 2 periods")
  if (type == "multiplicative" && any(y <= 0)) rders_stop("BAD_OPTION", "Çarpımsal ayrıştırma için seri yalnızca pozitif değerler içermeli.", message = "multiplicative needs positive data")
  dec <- stats::decompose(stats::ts(y, frequency = s), type = type)
  tr <- as.numeric(dec$trend); se <- as.numeric(dec$seasonal); ra <- as.numeric(dec$random)
  sa <- if (type == "additive") y - se else y / se
  fig <- as.numeric(dec$figure)
  blocks <- list(rders_block_heading(sprintf("Mevsimsel Ayrıştırma (%s): %s", if (type == "additive") "toplamsal" else "çarpımsal", S$name)))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("model_description", "Model Tanımı",
    rders_b_df(k = c("Seri", "Model", "Periyot (mevsim uzunluğu)", "Hareketli ortalama", "Gözlem sayısı"),
               v = c(S$name, if (type == "additive") "Toplamsal" else "Çarpımsal", as.character(s),
                     if (s %% 2 == 0) "Çift periyot: uç ağırlıkları 0.5" else "Tüm noktalar eşit ağırlıklı", as.character(n))),
    list(list("k", "", "text"), list("v", "", "text")))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("seasonal_factors", "Mevsimsel Faktörler", rders_b_df(period = seq_len(s), f = fig),
    list(list("period", "Periyot", "integer"), list("f", "Mevsimsel Faktör", "number", 4)),
    footnotes = if (type == "additive") "Toplamsal modelde faktörlerin toplamı sıfırdır; seri = trend + mevsim + düzensiz." else "Çarpımsal modelde faktörlerin ortalaması 1'dir; seri = trend × mevsim × düzensiz.")
  if (n <= 300) {
    cdf <- rders_b_df(t = seq_len(n), y = y, tr = tr, se = se, sa = sa, ra = ra)
    blocks[[length(blocks) + 1]] <- rders_b_tbl("components", "Bileşenler", cdf,
      list(list("t", "Gözlem", "integer"), list("y", "Gözlenen", "number", 3), list("tr", "Trend-Döngü", "number", 3), list("se", "Mevsimsel", "number", 4),
           list("sa", "Mevsimsellikten Arındırılmış", "number", 3), list("ra", "Düzensiz", "number", 4)),
      footnotes = "Trend ve düzensiz bileşen, hareketli ortalama nedeniyle serinin başında ve sonunda hesaplanamaz.")
  }
  if (plots) {
    tt <- seq_len(n)
    blocks[[length(blocks) + 1]] <- rders_block_plot("decomp_trend", "Gözlenen, Trend-Döngü ve Mevsimsellikten Arındırılmış Seri", "xy",
      list(series = list(.ts_thin_series("Gözlenen", tt, y), .ts_thin_series("Trend-Döngü", tt, tr), .ts_thin_series("Arındırılmış", tt, sa, dash = TRUE))), xLabel = "Gözlem", yLabel = S$name)
    blocks[[length(blocks) + 1]] <- rders_block_plot("decomp_seasonal", "Mevsimsel Bileşen", "xy", list(series = list(.ts_thin_series("Mevsimsel", tt, se))), xLabel = "Gözlem", yLabel = "Mevsimsel")
    blocks[[length(blocks) + 1]] <- rders_block_plot("decomp_random", "Düzensiz Bileşen", "xy",
      list(series = list(.ts_thin_series("Düzensiz", tt, ra)), hlines = list(list(y = if (type == "additive") 0 else 1, label = "referans", dash = TRUE))), xLabel = "Gözlem", yLabel = "Düzensiz")
  }
  saved <- if (save) list(columns = list(rders_b_saved_col("SAF_1", "Mevsimsel faktör", .ts_full(S, se)), rders_b_saved_col("SAS_1", "Mevsimsellikten arındırılmış seri", .ts_full(S, sa)),
    rders_b_saved_col("STC_1", "Trend-döngü bileşeni", .ts_full(S, tr)), rders_b_saved_col("ERR_1", "Düzensiz bileşen", .ts_full(S, ra)))) else NULL
  imax <- which.max(fig); imin <- which.min(fig)
  apa <- sprintf("%s serisi %s modelle mevsimsel olarak ayrıştırıldı (periyot = %d, n = %d). Mevsimsel faktör en yüksek %d. dönemde (%s), en düşük %d. dönemde (%s) idi.",
    S$name, if (type == "additive") "toplamsal" else "çarpımsal", s, n, imax, rders_fmt(fig[imax], 3), imin, rders_fmt(fig[imin], 3))
  interp <- sprintf("Seri; uzun dönemli eğilim (trend-döngü), her periyotta tekrarlanan mevsimsel örüntü ve düzensiz (rastlantısal) kalıntı olarak ayrıştırıldı. %s Mevsimsellikten arındırılmış seri, mevsim etkisi çıkarılarak gerçek eğilimi izlemeyi kolaylaştırır. Mevsimsel dalgalanmanın büyüklüğü seri düzeyiyle birlikte artıyorsa çarpımsal model daha uygundur.",
    if (type == "additive") sprintf("Toplamsal modelde faktörler seriye eklenen/çıkarılan miktarı gösterir (en yüksek %s, en düşük %s).", rders_fmt(fig[imax], 3), rders_fmt(fig[imin], 3))
    else sprintf("Çarpımsal modelde faktörler serinin ortalama düzeyinin kaç katı olduğunu gösterir (en yüksek %s, en düşük %s).", rders_fmt(fig[imax], 3), rders_fmt(fig[imin], 3)))
  rders_b_finish("ts_decompose", "Mevsimsel Ayrıştırma", blocks, .rders_ts_decompose_code(S$name, type, s), warnings, apa, interp, saved)
}
