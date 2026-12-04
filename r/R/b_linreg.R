# Doğrusal regresyon (SPSS: Analiz > Regresyon > Doğrusal). Sözleşme v0.2.
# Yalnızca base R + stats. VIF, Breusch-Pagan ve Durbin-Watson kendi kodumuzla (car/lmtest gerekmez).

.rders_vif_own <- function(fit) {
  X <- stats::model.matrix(fit)
  X <- X[, colnames(X) != "(Intercept)", drop = FALSE]
  k <- ncol(X)
  if (k < 2) return(stats::setNames(rep(1, k), colnames(X)))
  v <- vapply(seq_len(k), function(j) {
    r2 <- summary(stats::lm(X[, j] ~ X[, -j, drop = FALSE]))$r.squared
    1 / (1 - r2)
  }, numeric(1))
  stats::setNames(v, colnames(X))
}
# use_car yalnızca eski çağrılarla uyum için; çalışma zamanında paket kullanılmaz (K20).
rders_vif <- function(fit, use_car = FALSE) .rders_vif_own(fit)

# Breusch-Pagan (Koenker, studentized)
rders_bp <- function(fit, use_lmtest = FALSE) {
  X <- stats::model.matrix(fit)
  u2 <- stats::residuals(fit)^2
  aux <- stats::lm.fit(X, u2)
  r2 <- 1 - sum(aux$residuals^2) / sum((u2 - mean(u2))^2)
  df <- ncol(X) - 1
  stat <- length(u2) * r2
  list(statistic = stat, df = df, p = stats::pchisq(stat, df, lower.tail = FALSE))
}
# Durbin-Watson (p değeri hesaplanmaz; SPSS de vermez)
rders_dw <- function(fit, use_lmtest = FALSE) {
  e <- stats::residuals(fit)
  list(statistic = sum(diff(e)^2) / sum(e^2), p = NA_real_)
}

# ---- yardımcılar ------------------------------------------------------------
.lr_fit <- function(X, y, cols) {
  if (!length(cols)) return(stats::lm(y ~ 1))
  dd <- data.frame(y = y, X[, cols, drop = FALSE], check.names = FALSE)
  names(dd) <- c("y", paste0("V", cols))
  stats::lm(y ~ ., data = dd)
}
# j. sütunun diğer (others) sütunlara göre toleransı = 1 - R²
.lr_tol <- function(X, others, j) {
  if (!length(others)) return(1)
  xj <- X[, j]; ss <- sum((xj - mean(xj))^2)
  if (ss <= 0) return(0)
  r <- stats::lm.fit(cbind(1, X[, others, drop = FALSE]), xj)$residuals
  max(0, sum(r^2) / ss)
}
.lr_min_tol <- function(X, cols) {
  if (length(cols) == 0) return(NA_real_)
  min(vapply(cols, function(j) .lr_tol(X, setdiff(cols, j), j), 0))
}
# t istatistiği ve p: modele j eklenirse
.lr_add_stats <- function(X, y, cols, j) {
  f <- .lr_fit(X, y, c(cols, j))
  cf <- summary(f)$coefficients
  rn <- paste0("V", j)
  list(t = cf[rn, 3], p = cf[rn, 4], b = cf[rn, 1], df = f$df.residual)
}

.rders_linreg_code <- function(dv, ivs, method, ci, conf, assumptions, save, casewise) {
  vars <- c(dv, ivs)
  f_txt <- paste0(rders_bt(dv), " ~ ", paste(rders_bt(ivs), collapse = " + "))
  code <- c("# Doğrusal regresyon (SPSS: Analiz > Regresyon > Doğrusal)",
    sprintf("d <- na.omit(data[, %s])   # liste bazında eksik değer silme (SPSS varsayılanı)", rders_b_qv(vars)))
  if (method == "enter") {
    code <- c(code, sprintf("model <- lm(%s, data = d)   # Enter: tüm değişkenler birlikte", f_txt))
  } else {
    code <- c(code,
      sprintf("tam <- lm(%s, data = d)", f_txt),
      sprintf("model <- lm(%s ~ 1, data = d)   # yalnızca sabit", rders_bt(dv)),
      "PIN <- 0.05; POUT <- 0.10   # SPSS varsayılan giriş/çıkarma ölçütleri (F olasılığı)")
    if (method == "backward") {
      code <- c(code, "model <- tam",
        "repeat {   # Backward: en büyük p'li değişkeni (p >= POUT) çıkar",
        "  cik <- drop1(model, test = \"F\")[-1, , drop = FALSE]",
        "  if (nrow(cik) <= 1 || max(cik[[\"Pr(>F)\"]]) < POUT) break",
        "  model <- update(model, as.formula(paste(\". ~ . -\", rownames(cik)[which.max(cik[[\"Pr(>F)\"]])])))",
        "}")
    } else {
      code <- c(code,
        sprintf("repeat {   # %s: en küçük p'li değişkeni (p <= PIN) ekle", if (method == "forward") "Forward" else "Stepwise"),
        "  ekle <- add1(model, scope = formula(tam), test = \"F\")[-1, , drop = FALSE]",
        "  if (nrow(ekle) == 0 || min(ekle[[\"Pr(>F)\"]]) > PIN) break",
        "  model <- update(model, as.formula(paste(\". ~ . +\", rownames(ekle)[which.min(ekle[[\"Pr(>F)\"]])])))")
      if (method == "stepwise") code <- c(code,
        "  repeat {   # Stepwise: eklemeden sonra çıkarma kontrolü (p >= POUT)",
        "    cik <- drop1(model, test = \"F\")[-1, , drop = FALSE]",
        "    if (nrow(cik) == 0 || max(cik[[\"Pr(>F)\"]]) < POUT) break",
        "    model <- update(model, as.formula(paste(\". ~ . -\", rownames(cik)[which.max(cik[[\"Pr(>F)\"]])])))",
        "  }")
      code <- c(code, "}   # not: kategorik değişkenlerde R terimi bütün olarak ekler (SPSS ise kukla değişkenleri tek tek)")
    }
  }
  code <- c(code, "summary(model)   # Model özeti (R, R², düzeltilmiş R²), katsayılar, F",
    "anova(model)",
    "# Standardize katsayılar (Beta): B * sd(x) / sd(y)",
    "X <- model.matrix(model)[, -1, drop = FALSE]",
    "coef(model)[-1] * apply(X, 2, sd) / sd(model.frame(model)[[1]])")
  if (ci) code <- c(code, sprintf("confint(model, level = %s)   # B için güven aralıkları", format(conf)))
  code <- c(code, "# Sıfırıncı derece, kısmi ve parça korelasyonları",
    "t_ <- summary(model)$coefficients[-1, 3]; df_ <- df.residual(model)",
    "kismi <- t_ / sqrt(t_^2 + df_)                              # kısmi korelasyon",
    "parca <- t_ * sqrt(1 - summary(model)$r.squared) / sqrt(df_)  # parça (yarı kısmi) korelasyon",
    "cor(model.frame(model)[[1]], X)                             # sıfırıncı derece")
  if (assumptions) code <- c(code, "# Varsayım kontrolleri",
    "1 / (1 - sapply(seq_len(ncol(X)), function(j) summary(lm(X[, j] ~ X[, -j]))$r.squared))  # VIF (>= 2 yordayıcı)",
    "shapiro.test(residuals(model))   # artıkların normalliği",
    "e <- residuals(model); sum(diff(e)^2) / sum(e^2)   # Durbin-Watson",
    "u2 <- e^2; aux <- lm(u2 ~ X); length(e) * summary(aux)$r.squared   # Breusch-Pagan (sd = yordayıcı sayısı)")
  code <- c(code, "# Artık istatistikleri (SPSS: Std. artık = artık / tahmin standart hatası)",
    "zresid <- residuals(model) / summary(model)$sigma",
    "cooks.distance(model); hatvalues(model); rstudent(model)")
  if (casewise) code <- c(code, "which(abs(zresid) > 3)   # uç gözlemler (Casewise Diagnostics)")
  code <- c(code, "# Grafikler",
    "hist(zresid, freq = FALSE); curve(dnorm(x), add = TRUE)",
    "qqnorm(zresid); qqline(zresid)",
    "plot(scale(fitted(model)), zresid, xlab = \"ZPRED\", ylab = \"ZRESID\")")
  code
}

rders_linreg <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  dv <- rders_b_vars(opts, "dv"); ivs <- rders_b_vars(opts, "ivs")
  if (length(dv) != 1) rders_stop("UNKNOWN", "Tek bir bağımlı değişken seçin.", "opts$dv = \"degisken_adi\"")
  if (!length(ivs)) rders_stop("UNKNOWN", "En az bir bağımsız değişken seçin.", "opts$ivs = c(\"x1\", \"x2\")")
  if (dv %in% ivs) rders_stop("UNKNOWN", "Bağımlı değişken aynı zamanda bağımsız değişken olamaz.")
  rders_check_vars(data, c(dv, ivs))
  method <- rders_b_enum(opts, "method", c("enter", "stepwise", "forward", "backward"))
  ci <- rders_b_bool(opts, "ci", TRUE); conf <- rders_b_num(opts, "conf", 95) / 100
  if (!is.finite(conf) || conf <= 0 || conf >= 1) conf <- 0.95
  descr <- rders_b_bool(opts, "descriptives", FALSE)
  part_partial <- rders_b_bool(opts, "part_partial", FALSE)
  assumptions <- rders_b_bool(opts, "assumptions", TRUE)
  casewise <- rders_b_bool(opts, "casewise", FALSE)
  plots <- rders_b_bool(opts, "plots", TRUE)
  save <- rders_b_multi(opts, "save")
  PIN <- 0.05; POUT <- 0.10

  if (!is.numeric(data[[dv]])) {
    rders_stop("NON_NUMERIC",
      sprintf("Bağımlı değişken '%s' sayısal değil (%s). Doğrusal regresyon sayısal (Scale) bağımlı değişken gerektirir.", dv, class(data[[dv]])[1]),
      fix = "Değişken Görünümü'nde bu değişkenin Ölçü sütununu 'Ölçek' yapın (yalnızca sayı içeriyorsa); metin ise analizde kategorik bir değişken kullanın.",
      message = "dependent variable is not numeric")
  }
  cc <- rders_b_cc(data, c(dv, ivs))
  if (cc$n == 0) rders_stop("ALL_NA", "Seçilen değişkenlerde eksik olmayan hiç gözlem kalmadı.",
    fix = "colSums(!is.na(data))", message = "0 (non-NA) cases")
  d <- cc$d; n <- cc$n
  for (v in ivs) {
    if (is.ordered(d[[v]])) d[[v]] <- factor(as.character(d[[v]]), levels = levels(d[[v]]))
    else if (is.character(d[[v]]) || is.logical(d[[v]])) d[[v]] <- factor(d[[v]])
    if (is.factor(d[[v]])) d[[v]] <- droplevels(d[[v]])
  }
  warnings <- rders_b_na_warning(cc$removed)

  # Y2: değişken adları ASLA formüle yazılmaz (model.matrix formülü R kodu olarak değerlendirirdi).
  # Çalışma verisi iç adlarla (.v1, .v2, ...) kurulur; görünen adlar aşağıda `ivs` üzerinden yazılır.
  wd <- stats::setNames(d[ivs], paste0(".v", seq_along(ivs)))
  mm <- stats::model.matrix(stats::reformulate(names(wd)), wd)   # tek düzeyli faktör burada hata verir (çevrilir)
  asg <- attr(mm, "assign")
  X <- mm[, -1, drop = FALSE]; asg <- asg[-1]
  y <- as.numeric(d[[dv]])
  p <- ncol(X)
  # sütun etiketleri
  lab <- character(p)
  for (t in seq_along(ivs)) {
    cl <- which(asg == t); v <- ivs[t]
    if (is.factor(d[[v]])) { lv <- levels(d[[v]]); lab[cl] <- sprintf("%s: %s (ref. %s)", v, lv[-1], lv[1]) }
    else lab[cl] <- v
  }
  colnames(X) <- paste0("V", seq_len(p))
  if (n < p + 2) rders_stop("TOO_FEW_OBS",
    sprintf("Gözlem sayısı (%d) model için yetersiz: %d tahmin edilecek katsayı için en az %d gözlem gerekir.", n, p + 1, p + 2),
    fix = "nrow(na.omit(data[, c(dv, ivs)]))", message = "too few observations")

  # tam model tekil mi? (yalnızca Enter ve Backward için gerekir)
  if (method %in% c("enter", "backward")) {
    ft <- .lr_fit(X, y, seq_len(p))
    if (anyNA(stats::coef(ft))) {
      bad <- lab[which(is.na(stats::coef(ft))[-1])]
      rders_stop("SINGULAR_FIT",
        sprintf("Şu terimler diğer değişkenlerle tam doğrusal bağımlı olduğu için tahmin edilemedi: %s.", paste(bad, collapse = ", ")),
        fix = "cor(data[sapply(data, is.numeric)], use = 'complete.obs')",
        message = "singular fit: aliased coefficients")
    }
  }

  # ---- değişken seçimi (SPSS ölçütleri: F olasılığı) ---------------------------
  steps <- list()   # her adım: cols, entered, removed
  if (method == "enter") {
    steps[[1]] <- list(cols = seq_len(p), entered = seq_len(p), removed = integer(0))
  } else if (method == "backward") {
    cols <- seq_len(p); steps[[1]] <- list(cols = cols, entered = cols, removed = integer(0))
    repeat {
      if (length(cols) <= 1) break
      cf <- summary(.lr_fit(X, y, cols))$coefficients
      pv <- cf[paste0("V", cols), 4]
      w <- which.max(pv)
      if (!is.finite(pv[w]) || pv[w] < POUT) break
      rem <- cols[w]; cols <- cols[-w]
      steps[[length(steps) + 1]] <- list(cols = cols, entered = integer(0), removed = rem)
    }
  } else {
    cols <- integer(0); guard <- 0
    repeat {
      guard <- guard + 1; if (guard > 4 * p + 10) break
      cand <- setdiff(seq_len(p), cols)
      cand <- cand[vapply(cand, function(j) .lr_tol(X, cols, j) > 1e-4, TRUE)]
      if (!length(cand) || length(cols) >= n - 2) break
      pv <- vapply(cand, function(j) .lr_add_stats(X, y, cols, j)$p, 0)
      w <- which.min(pv)
      if (!is.finite(pv[w]) || pv[w] > PIN) break
      cols <- c(cols, cand[w])
      steps[[length(steps) + 1]] <- list(cols = cols, entered = cand[w], removed = integer(0))
      if (method == "stepwise") repeat {
        if (length(cols) <= 1) break
        cf <- summary(.lr_fit(X, y, cols))$coefficients
        pr <- cf[paste0("V", cols), 4]
        w2 <- which.max(pr)
        if (!is.finite(pr[w2]) || pr[w2] < POUT) break
        rem <- cols[w2]; cols <- cols[-w2]
        steps[[length(steps) + 1]] <- list(cols = cols, entered = integer(0), removed = rem)
      }
    }
    if (!length(steps)) rders_stop("BAD_OPTION",
      sprintf("Hiçbir değişken giriş ölçütünü (F olasılığı <= %s) karşılamadı; model kurulamadı. Enter yöntemini deneyin.", sub("^0", "", format(PIN))),
      message = "no variables entered")
  }
  nm <- length(steps)
  pct <- format(conf * 100, trim = TRUE)

  # ---- her model için istatistikler ------------------------------------------------
  sy <- stats::sd(y); sst <- sum((y - mean(y))^2)
  M <- vector("list", nm)
  for (m in seq_len(nm)) {
    cols <- steps[[m]]$cols; k <- length(cols)
    fit <- .lr_fit(X, y, cols); s <- summary(fit)
    r2 <- s$r.squared; sse <- sum(stats::residuals(fit)^2); ssr <- sst - sse
    df1 <- k; df2 <- n - k - 1
    fst <- (ssr / df1) / (sse / df2)
    prev <- if (m == 1) list(r2 = 0, k = 0) else list(r2 = M[[m - 1]]$r2, k = M[[m - 1]]$k)
    dk <- k - prev$k
    if (dk > 0) { ch <- r2 - prev$r2; fch <- (ch / dk) / ((1 - r2) / df2); c1 <- dk; c2 <- df2 }
    else { ch <- r2 - prev$r2; c1 <- -dk; c2 <- n - prev$k - 1; fch <- ((prev$r2 - r2) / c1) / ((1 - prev$r2) / c2) }
    M[[m]] <- list(cols = cols, k = k, fit = fit, s = s, r2 = r2, adj = s$adj.r.squared, sigma = s$sigma,
                   ssr = ssr, sse = sse, df1 = df1, df2 = df2, F = fst, pF = stats::pf(fst, df1, df2, lower.tail = FALSE),
                   ch = ch, fch = fch, c1 = c1, c2 = c2, pch = stats::pf(fch, c1, c2, lower.tail = FALSE),
                   dw = sum(diff(stats::residuals(fit))^2) / sum(stats::residuals(fit)^2))
  }
  fin <- M[[nm]]; fit <- fin$fit
  pred_text <- function(cols) paste(c("(Sabit)", lab[cols]), collapse = ", ")

  blocks <- list(rders_block_heading(sprintf("Regresyon: %s", dv)))

  # ---- Betimsel istatistikler ----------------------------------------------------
  allcols <- seq_len(p)
  if (descr) {
    vn <- c(dv, lab); Z <- cbind(y, X)
    dd <- rders_b_df(variable = vn, mean = colMeans(Z), sd = apply(Z, 2, stats::sd), n = n)
    blocks[[length(blocks) + 1]] <- rders_b_tbl("descriptives", "Betimsel İstatistikler", dd,
      list(list("variable", "Değişken", "text"), list("mean", "Ortalama"), list("sd", "Std. Sapma"), list("n", "N", "integer")))
    R <- stats::cor(Z); nv <- length(vn)
    rtt <- R * sqrt((n - 2) / pmax(1e-300, 1 - R^2)); pone <- stats::pt(-abs(rtt), n - 2); diag(pone) <- NA
    # Karma satırlar (r, p, N) tek sütunda: hücreleri SPSS biçiminde metin olarak hazırla
    fmt_cell <- function(v, type) {
      if (is.na(v)) return("")
      switch(type,
        number = sub("^(-?)0\\.", "\\1.", sprintf("%.3f", v)),
        pvalue = if (v < .001) "< .001" else sub("^0\\.", ".", sprintf("%.3f", v)),
        integer = sprintf("%d", as.integer(round(v))))
    }
    mkrow <- function(stat, mat, type) {
      df <- rders_b_df(stat = stat, variable = vn)
      for (j in seq_len(nv)) df[[paste0("c", j)]] <- vapply(mat[, j], fmt_cell, "", type = type)
      df
    }
    cdf <- rbind(mkrow("Pearson Korelasyonu", R, "number"), mkrow("Sig. (tek yönlü)", pone, "pvalue"),
                 mkrow("N", matrix(n, nv, nv), "integer"))
    cdf[["_group"]] <- cdf$stat; cdf$stat <- NULL
    spec <- c(list(list("variable", "", "text")), lapply(seq_len(nv), function(j) list(paste0("c", j), vn[j], "number", 3)))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("correlations", "Korelasyonlar", cdf, spec)
  }

  # ---- Variables Entered/Removed ---------------------------------------------------
  mtext <- switch(method, enter = "Enter",
    stepwise = "Stepwise (Ölçüt: F-giriş olasılığı <= .050, F-çıkarma olasılığı >= .100).",
    forward = "Forward (Ölçüt: F-giriş olasılığı <= .050).",
    backward = "Backward (Ölçüt: F-çıkarma olasılığı >= .100).")
  er <- rders_b_df(model = as.character(seq_len(nm)),
    entered = vapply(steps, function(s) if (length(s$entered)) paste(lab[s$entered], collapse = ", ") else ".", ""),
    removed = vapply(steps, function(s) if (length(s$removed)) paste(lab[s$removed], collapse = ", ") else ".", ""),
    method = vapply(seq_len(nm), function(m) if (method == "backward" && m == 1) "Enter" else mtext, ""))
  fn <- sprintf("a. Bağımlı Değişken: %s", dv)
  if (method == "enter" || method == "backward") fn <- c(fn, "b. İstenen tüm değişkenler girildi.")
  blocks[[length(blocks) + 1]] <- rders_b_tbl("entered_removed", "Girilen/Çıkarılan Değişkenler", er,
    list(list("model", "Model", "text"), list("entered", "Girilen Değişkenler", "text"),
         list("removed", "Çıkarılan Değişkenler", "text"), list("method", "Yöntem", "text")), footnotes = fn)

  # ---- Model özeti ----------------------------------------------------------------
  ms <- rders_b_df(model = as.character(seq_len(nm)),
    r = vapply(M, function(m) sqrt(m$r2), 0), r2 = vapply(M, function(m) m$r2, 0),
    adj = vapply(M, function(m) m$adj, 0), se = vapply(M, function(m) m$sigma, 0),
    ch = vapply(M, function(m) m$ch, 0), fch = vapply(M, function(m) m$fch, 0),
    df1 = vapply(M, function(m) m$c1, 0), df2 = vapply(M, function(m) m$c2, 0),
    pch = vapply(M, function(m) m$pch, 0), dw = vapply(M, function(m) m$dw, 0))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("model_summary", "Model Özeti", ms,
    list(list("model", "Model", "text"), list("r", "R"), list("r2", "R Kare"), list("adj", "Düzeltilmiş R Kare"),
         list("se", "Tahminin Std. Hatası"), list("ch", "R Kare Değişimi"), list("fch", "F Değişimi"),
         list("df1", "sd1", "integer"), list("df2", "sd2", "integer"), list("pch", "Sig. F Değişimi", "pvalue"),
         list("dw", "Durbin-Watson")),
    footnotes = c(paste0(letters[seq_len(nm)], ". Yordayıcılar (Model ", seq_len(nm), "): ", vapply(M, function(m) pred_text(m$cols), "")),
                  sprintf("%s. Bağımlı Değişken: %s", letters[nm + 1], dv)),
    groups = list(rders_b_grp("", 5), rders_b_grp("Değişim İstatistikleri", 5), rders_b_grp("", 1)))

  # ---- ANOVA -----------------------------------------------------------------------
  arows <- do.call(rbind, lapply(seq_len(nm), function(m) {
    x <- M[[m]]
    rders_b_df(source = c("Regresyon", "Artık", "Toplam"), ss = c(x$ssr, x$sse, sst), df = c(x$df1, x$df2, n - 1),
               ms = c(x$ssr / x$df1, x$sse / x$df2, NA), f = c(x$F, NA, NA), p = c(x$pF, NA, NA),
               `_group` = paste("Model", m))
  }))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("anova", "ANOVA", arows,
    list(list("source", "Kaynak", "text"), list("ss", "Kareler Toplamı"), list("df", "sd", "integer"),
         list("ms", "Kareler Ortalaması"), list("f", "F"), list("p", "Sig.", "pvalue")),
    footnotes = c(sprintf("a. Bağımlı Değişken: %s", dv),
                  paste0(letters[seq_len(nm) + 1], ". Yordayıcılar (Model ", seq_len(nm), "): ", vapply(M, function(m) pred_text(m$cols), ""))))

  # ---- Katsayılar ------------------------------------------------------------------
  crow <- list(); coef_ci_all <- list()
  for (m in seq_len(nm)) {
    x <- M[[m]]; cols <- x$cols; cf <- x$s$coefficients
    rn <- c("(Intercept)", paste0("V", cols)); cf <- cf[rn, , drop = FALSE]
    b <- cf[, 1]; sdx <- c(NA, apply(X[, cols, drop = FALSE], 2, stats::sd))
    beta <- b * sdx / sy; beta[1] <- NA
    cim <- stats::confint(x$fit, level = conf)[rn, , drop = FALSE]
    tt <- cf[, 3]
    zero <- c(NA, vapply(cols, function(j) stats::cor(X[, j], y), 0))
    part <- c(NA, tt[-1] / sqrt(tt[-1]^2 + x$df2))
    semi <- c(NA, tt[-1] * sqrt(1 - x$r2) / sqrt(x$df2))
    tol <- c(NA, vapply(cols, function(j) .lr_tol(X, setdiff(cols, j), j), 0))
    crow[[m]] <- rders_b_df(term = c("(Sabit)", lab[cols]), b = unname(b), se = unname(cf[, 2]), beta = unname(beta),
      t = unname(tt), p = unname(cf[, 4]), lo = unname(cim[, 1]), hi = unname(cim[, 2]),
      zero = zero, partial = part, part = semi, tol = tol, vif = ifelse(is.na(tol), NA, 1 / tol),
      `_group` = paste("Model", m))
  }
  cdf <- do.call(rbind, crow)
  spec <- list(list("term", "Terim", "text"), list("b", "B"), list("se", "Std. Hata"), list("beta", "Beta"),
               list("t", "t"), list("p", "Sig.", "pvalue"))
  grp <- list(rders_b_grp("", 1), rders_b_grp("Standardize Edilmemiş Katsayılar", 2), rders_b_grp("Standardize Katsayılar", 1),
              rders_b_grp("", 2))
  if (ci) { spec <- c(spec, list(list("lo", paste0("%", pct, " GA Alt")), list("hi", paste0("%", pct, " GA Üst"))))
            grp <- c(grp, list(rders_b_grp(paste0("B için %", pct, " Güven Aralığı"), 2))) }
  if (part_partial) { spec <- c(spec, list(list("zero", "Sıfırıncı Derece"), list("partial", "Kısmi"), list("part", "Parça")))
                      grp <- c(grp, list(rders_b_grp("Korelasyonlar", 3))) }
  if (assumptions) { spec <- c(spec, list(list("tol", "Tolerans"), list("vif", "VIF")))
                     grp <- c(grp, list(rders_b_grp("Eşdoğrusallık İstatistikleri", 2))) }
  # kullanılmayan sütunları at
  keep <- c(vapply(spec, `[[`, "", 1), "_group"); cdf <- cdf[, keep, drop = FALSE]
  blocks[[length(blocks) + 1]] <- rders_b_tbl("coefficients", "Katsayılar", cdf, spec,
    footnotes = sprintf("a. Bağımlı Değişken: %s", dv), groups = grp)

  # ---- Dışlanan değişkenler ------------------------------------------------------
  erows <- list()
  for (m in seq_len(nm)) {
    cols <- M[[m]]$cols; ex <- setdiff(seq_len(p), cols)
    if (!length(ex)) next
    rr <- lapply(ex, function(j) {
      a <- .lr_add_stats(X, y, cols, j)
      f2 <- .lr_fit(X, y, c(cols, j))
      tolj <- .lr_tol(X, cols, j)
      rders_b_df(term = lab[j], beta_in = a$b * stats::sd(X[, j]) / sy, t = a$t, p = a$p,
        partial = a$t / sqrt(a$t^2 + a$df), tol = tolj, vif = if (tolj > 0) 1 / tolj else NA,
        mintol = .lr_min_tol(X, c(cols, j)), `_group` = paste("Model", m))
    })
    erows[[length(erows) + 1]] <- do.call(rbind, rr)
  }
  if (length(erows)) {
    edf <- do.call(rbind, erows)
    espec <- list(list("term", "Terim", "text"), list("beta_in", "Beta Giriş"), list("t", "t"), list("p", "Sig.", "pvalue"),
                  list("partial", "Kısmi Korelasyon"), list("tol", "Tolerans"))
    if (assumptions) espec <- c(espec, list(list("vif", "VIF"), list("mintol", "Minimum Tolerans")))
    edf <- edf[, c(vapply(espec, `[[`, "", 1), "_group"), drop = FALSE]
    blocks[[length(blocks) + 1]] <- rders_b_tbl("excluded", "Dışlanan Değişkenler", edf, espec,
      footnotes = c(sprintf("a. Bağımlı Değişken: %s", dv), "b. Modeldeki yordayıcılar: Sabit ve ilgili modelde girilmiş değişkenler."))
  }

  # ---- Eşdoğrusallık tanılamaları ------------------------------------------------------
  if (assumptions) for (m in seq_len(nm)) {
    cols <- M[[m]]$cols
    if (!length(cols)) next
    Z <- cbind(1, X[, cols, drop = FALSE]); Zs <- sweep(Z, 2, sqrt(colSums(Z^2)), "/")
    ev <- eigen(crossprod(Zs), symmetric = TRUE); lam <- pmax(ev$values, 0); V <- ev$vectors
    ci_ <- sqrt(max(lam) / pmax(lam, 1e-300))
    phi <- sweep(V^2, 2, lam, "/")                 # [değişken j, boyut k]
    prop <- phi / rowSums(phi)                      # her değişken için boyutlara oran (toplam 1)
    df <- rders_b_df(dim = as.character(seq_along(lam)), eig = lam, cond = ci_)
    nms <- c("(Sabit)", lab[cols])
    for (j in seq_along(nms)) df[[paste0("v", j)]] <- prop[j, ]
    sp <- c(list(list("dim", "Boyut", "text"), list("eig", "Özdeğer"), list("cond", "Koşul İndeksi")),
            lapply(seq_along(nms), function(j) list(paste0("v", j), nms[j])))
    blocks[[length(blocks) + 1]] <- rders_b_tbl(paste0("collinearity_", m), sprintf("Eşdoğrusallık Tanılamaları (Model %d)", m), df, sp,
      footnotes = sprintf("a. Bağımlı Değişken: %s", dv),
      groups = list(rders_b_grp("", 3), rders_b_grp("Varyans Oranları", length(nms))))
  }

  # ---- son model artık istatistikleri ---------------------------------------------------
  e <- stats::residuals(fit); fv <- stats::fitted(fit); h <- stats::hatvalues(fit); sg <- fin$sigma
  zres <- e / sg; zpred <- (fv - mean(fv)) / stats::sd(fv)
  cook <- stats::cooks.distance(fit); rs <- stats::rstandard(fit); rt <- stats::rstudent(fit)
  statrow <- function(name, v) rders_b_df(stat = name, min = min(v), max = max(v), mean = mean(v), sd = stats::sd(v), n = n)
  rsd <- rbind(statrow("Tahmin Edilen Değer", fv), statrow("Std. Tahmin Edilen Değer", zpred),
    statrow("Tahmin Edilen Değerin Std. Hatası", sg * sqrt(h)), statrow("Düzeltilmiş Tahmin Edilen Değer", y - e / (1 - h)),
    statrow("Artık", e), statrow("Std. Artık", zres), statrow("Student Artık", rs), statrow("Silinmiş Artık", e / (1 - h)),
    statrow("Student Silinmiş Artık", rt), statrow("Mahal. Uzaklığı", (n - 1) * (h - 1 / n)),
    statrow("Cook Uzaklığı", cook), statrow("Merkezi Kaldıraç Değeri", h - 1 / n))
  rsd_spec <- list(list("stat", "", "text"), list("min", "Minimum"), list("max", "Maksimum"), list("mean", "Ortalama"),
                   list("sd", "Std. Sapma"), list("n", "N", "integer"))

  # ---- Casewise -------------------------------------------------------------------
  if (casewise) {
    big <- which(abs(zres) > 3)
    if (length(big)) {
      cwd <- rders_b_df(case = cc$idx[big], z = zres[big], y = y[big], pred = fv[big], res = e[big])
      blocks[[length(blocks) + 1]] <- rders_b_tbl("casewise", "Uç Gözlem Tanılamaları", cwd,
        list(list("case", "Gözlem No", "integer"), list("z", "Std. Artık"), list("y", dv), list("pred", "Tahmin Edilen Değer"), list("res", "Artık")),
        footnotes = sprintf("a. Bağımlı Değişken: %s", dv))
    } else blocks[[length(blocks) + 1]] <- rders_block_text("Uç gözlem tanılamaları: standardize artığın mutlak değeri 3'ü aşan gözlem yok.", "note")
  }
  blocks[[length(blocks) + 1]] <- rders_b_tbl("residual_stats", "Artık İstatistikleri", rsd, rsd_spec,
    footnotes = sprintf("a. Bağımlı Değişken: %s", dv))

  # ---- varsayımlar -----------------------------------------------------------------
  if (assumptions) {
    assum <- list()
    if (n >= 3 && n <= 5000 && stats::sd(e) > 0) {
      sw <- tryCatch(stats::shapiro.test(e), error = function(err) NULL)
      if (!is.null(sw)) { ok <- sw$p.value > .05
        assum[[length(assum) + 1]] <- list(name = "Normallik (Shapiro-Wilk)", statistic = unname(sw$statistic), p = sw$p.value, passed = ok,
          message = sprintf("%s (W = %s, %s).", if (ok) "Artıklar normal dağılıyor" else "Artıkların normal dağılım varsayımı ihlal edilmiş olabilir",
                            rders_fmt(sw$statistic), rders_b_pp(sw$p.value))) }
    } else warnings[[length(warnings) + 1]] <- rders_warning("SHAPIRO_SKIPPED", "Shapiro-Wilk testi yalnızca 3–5000 gözlem için uygulanır; atlandı. Q-Q grafiğine bakın.")
    if (fin$k >= 2) { vv <- .rders_vif_own(fit); mv <- max(vv)
      assum[[length(assum) + 1]] <- list(name = "Çoklu doğrusal bağlantı (VIF)", statistic = mv, p = NA_real_, passed = mv < 10,
        message = sprintf("En büyük VIF = %s; %s.", rders_fmt(mv),
          if (mv < 5) "çoklu bağlantı sorunu yok" else if (mv < 10) "orta düzeyde çoklu bağlantı (dikkat)" else "ciddi çoklu bağlantı (VIF ≥ 10)")) }
    bp <- tryCatch(rders_bp(fit), error = function(err) NULL)
    if (!is.null(bp)) { ok <- bp$p > .05
      assum[[length(assum) + 1]] <- list(name = "Eşvaryanslılık (Breusch-Pagan)", statistic = bp$statistic, p = bp$p, passed = ok,
        message = sprintf("%s (BP = %s, sd = %d, %s).", if (ok) "Artıkların varyansı sabit" else "Değişen varyans (heteroskedastisite) olabilir",
                          rders_fmt(bp$statistic), as.integer(bp$df), rders_b_pp(bp$p))) }
    dw <- fin$dw; ok <- dw > 1.5 && dw < 2.5
    assum[[length(assum) + 1]] <- list(name = "Bağımsız hatalar (Durbin-Watson)", statistic = dw, p = NA_real_, passed = ok,
      message = sprintf("Durbin-Watson = %s; %s.", rders_fmt(dw), if (ok) "özilinti bulgusu yok (1.5–2.5 aralığında)" else "özilinti olabilir (1.5–2.5 aralığı dışında)"))
    blocks[[length(blocks) + 1]] <- rders_block_assumptions(assum)
  }

  # ---- grafikler -------------------------------------------------------------------
  if (plots) {
    lo <- floor(min(zres) * 2) / 2; hi <- ceiling(max(zres) * 2) / 2; if (lo == hi) hi <- lo + 0.5
    hd <- rders_b_hist(zres, breaks = seq(lo, hi, by = 0.5))
    hd$mean <- mean(zres); hd$sd <- stats::sd(zres)
    blocks[[length(blocks) + 1]] <- rders_block_plot("resid_hist", sprintf("Histogram (Bağımlı Değişken: %s)", dv), "histogram", hd,
                                                      xLabel = "Regresyon Standardize Artık", yLabel = "Frekans")
    zs <- sort(zres); obs <- (seq_len(n) - 3 / 8) / (n + 1 / 4); exp_ <- stats::pnorm((zs - mean(zs)) / stats::sd(zs))
    qi <- rders_b_thin(n)
    blocks[[length(blocks) + 1]] <- rders_block_plot("resid_pp", "Normal P-P Grafiği (Regresyon Standardize Artık)", "scatter",
      list(series = list(list(name = "Gözlenen", x = rders_b_arr(obs[qi]), y = rders_b_arr(exp_[qi]))),
           fit = list(x = rders_b_arr(c(0, 1)), y = rders_b_arr(c(0, 1)), label = "y = x")),
      xLabel = "Gözlenen Küm. Olasılık", yLabel = "Beklenen Küm. Olasılık")
    blocks[[length(blocks) + 1]] <- rders_block_plot("resid_qq", "Normal Q-Q Grafiği", "qq", rders_b_qq(zres),
      xLabel = "Kuramsal Kantiller", yLabel = "Std. Artık")
    si <- rders_b_thin(n)
    blocks[[length(blocks) + 1]] <- rders_block_plot("resid_scatter", sprintf("Saçılım Grafiği (Bağımlı Değişken: %s)", dv), "scatter",
      list(series = list(list(name = "Gözlemler", x = rders_b_arr(zpred[si]), y = rders_b_arr(zres[si]))), fit = NULL),
      xLabel = "Regresyon Standardize Tahmin Edilen Değer", yLabel = "Regresyon Standardize Artık")
  }

  # ---- kaydet ----------------------------------------------------------------------
  saved <- NULL
  if (length(save)) {
    full <- function(v) { o <- rep(NA_real_, cc$n_total); o[cc$idx] <- v; o }
    cols_ <- list()
    if ("pred" %in% save) cols_[[length(cols_) + 1]] <- rders_b_saved_col("PRE_1", "Tahmin edilen değer", full(fv))
    if ("resid" %in% save) cols_[[length(cols_) + 1]] <- rders_b_saved_col("RES_1", "Artık", full(e))
    if ("zresid" %in% save) cols_[[length(cols_) + 1]] <- rders_b_saved_col("ZRE_1", "Standardize artık", full(zres))
    if ("cook" %in% save) cols_[[length(cols_) + 1]] <- rders_b_saved_col("COO_1", "Cook uzaklığı", full(cook))
    if (length(cols_)) saved <- list(columns = cols_)
  }

  # ---- APA ve yorum -------------------------------------------------------------------
  Fp <- fin$pF
  sg_rows <- fin$s$coefficients[-1, , drop = FALSE]
  bt <- vapply(seq_along(fin$cols), function(i) {
    j <- fin$cols[i]; cf <- fin$s$coefficients[paste0("V", j), ]
    sprintf("%s (B = %s, β = %s, %s)", lab[j], rders_fmt_sig(cf[1]), rders_fmt_nolead(cf[1] * stats::sd(X[, j]) / sy), rders_b_pp(cf[4]))
  }, "")
  sigmask <- fin$s$coefficients[paste0("V", fin$cols), 4] < .05
  apa <- sprintf("Model %s, F(%d, %d) = %s, %s, R² = %s (düzeltilmiş R² = %s).",
    if (Fp < .05) "anlamlıydı" else "anlamlı değildi", as.integer(fin$df1), as.integer(fin$df2), rders_fmt(fin$F),
    rders_b_pp(Fp), rders_fmt_nolead(fin$r2), rders_fmt_nolead(fin$adj))
  if (any(sigmask)) apa <- paste0(apa, " Anlamlı yordayıcılar: ", paste(bt[sigmask], collapse = "; "), ".")
  else if (Fp < .05 || TRUE) apa <- paste0(apa, " Hiçbir yordayıcı tek başına anlamlı değildi.")
  if (method != "enter") apa <- paste0(apa, sprintf(" Değişkenler %s yöntemiyle seçildi (son model: %d değişken).", method, fin$k))
  bmax <- which.max(abs(vapply(fin$cols, function(j) fin$s$coefficients[paste0("V", j), 1] * stats::sd(X[, j]) / sy, 0)))
  interp <- sprintf("Regresyon modeli bağımlı değişken olan %s değişkenindeki farkın yaklaşık %%%s kadarını açıklıyor (R² = %s). Model bir bütün olarak %s (%s).",
    dv, rders_fmt(100 * fin$r2, 1), rders_fmt_nolead(fin$r2), if (Fp < .05) "istatistiksel olarak anlamlı" else "istatistiksel olarak anlamlı değil", rders_b_pp(Fp))
  if (fin$k >= 1) interp <- paste0(interp, sprintf(" Standardize katsayılara (Beta) göre bağımlı değişkeni en güçlü yordayan değişken %s.", lab[fin$cols[bmax]]))
  interp <- paste0(interp, " B katsayısı, diğer değişkenler sabitken ilgili yordayıcıdaki 1 birimlik artışın bağımlı değişkende yarattığı ortalama değişimi gösterir.")
  if (assumptions && fin$k >= 2) { mv <- max(.rders_vif_own(fit)); if (mv >= 10) interp <- paste0(interp, " Dikkat: VIF değeri 10 veya üzerinde; yordayıcılar arasında ciddi çoklu bağlantı var, katsayılar kararsız olabilir.") }
  if (assumptions) { if (n > 3 && stats::sd(e) > 0 && n <= 5000 && stats::shapiro.test(e)$p.value < .05) interp <- paste0(interp, " Artıkların normalliği Shapiro-Wilk testine göre sağlanmıyor; Q-Q ve histogram grafiklerine de bakın.") }
  if (method != "enter") interp <- paste0(interp, " Adımsal yöntemlerde değişken seçimi veriye bağlıdır; sonuçları yeni verilerle doğrulamanız önerilir.")

  rders_b_finish("linreg", "Doğrusal Regresyon", blocks,
    .rders_linreg_code(dv, ivs, method, ci, conf, assumptions, save, casewise), warnings, apa, interp, saved)
}
