# İki Değişkenli ve Kısmi Korelasyon (SPSS: Analyze > Correlate > Bivariate / Partial)

.a_numvar <- function(data, v) {
  x <- data[[v]]
  if (is.numeric(x)) return(x)
  if (is.ordered(x)) return(as.numeric(x))
  rders_stop("NON_NUMERIC", sprintf("'%s' değişkeni sayısal ya da sıralı (ordinal) değil; korelasyon için uygun değil.", v),
             fix = "Değişken Görünümü'nde bu değişkenin Ölçü sütununu 'Ölçek' yapın (yalnızca sayı içeriyorsa); metin ise analizde kategorik bir değişken kullanın.", message = "argument is not numeric")
}

# bir çift için r, p (2 yönlü), n
.a_cor_pair <- function(x, y, method) {
  ok <- !is.na(x) & !is.na(y); x <- x[ok]; y <- y[ok]; n <- length(x)
  if (n < 3 || stats::sd(x) == 0 || stats::sd(y) == 0) return(c(r = if (n >= 1 && stats::sd(x) > 0 && stats::sd(y) > 0) NA_real_ else NA_real_, p = NA_real_, n = n))
  if (method == "kendall") {
    r <- stats::cor(x, y, method = "kendall")
    p <- tryCatch(suppressWarnings(stats::cor.test(x, y, method = "kendall", exact = FALSE, continuity = FALSE)$p.value), error = function(e) NA_real_)
  } else {
    r <- if (method == "spearman") stats::cor(rank(x), rank(y)) else stats::cor(x, y)
    t <- r * sqrt((n - 2) / (1 - r^2)); p <- if (abs(r) >= 1) 0 else 2 * stats::pt(-abs(t), n - 2)
  }
  c(r = r, p = p, n = n)
}

rders_correlation <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    vars <- .a_slot(data, opts, "vars", min = 2, max = 30, label = "Değişkenler")
    meth <- .a_multi(opts, "methods", "pearson", c("pearson", "spearman", "kendall")); if (!length(meth)) meth <- "pearson"
    tails <- .a_enum(opts, "tails", "two", c("two", "one")); flag <- .a_bool(opts, "flag", TRUE)
    miss <- .a_enum(opts, "missing", "pairwise", c("pairwise", "listwise")); do_desc <- .a_bool(opts, "descriptives", FALSE); do_sc <- .a_bool(opts, "matrix_plot", FALSE)
    ctx <- .a_ctx(); .a_heading(ctx, "Korelasyonlar")
    X <- lapply(vars, function(v) .a_numvar(data, v)); names(X) <- vars
    if (miss == "listwise") { ok <- Reduce(`&`, lapply(X, function(x) !is.na(x))); .a_na_warn(ctx, sum(!ok), "Korelasyon (liste bazında)"); X <- lapply(X, function(x) { x[!ok] <- NA; x }) }
    else { nm <- vapply(X, function(x) sum(is.na(x)), 0); if (any(nm > 0)) .a_warn(ctx, "NA_PAIRWISE", sprintf("Eksik değerler çiftler bazında dışlandı (eksik sayıları: %s); N hücreden hücreye değişebilir.", paste(sprintf("%s = %d", vars[nm > 0], nm[nm > 0]), collapse = ", "))) }
    for (v in vars) if (all(is.na(X[[v]]))) rders_stop("ALL_NA", sprintf("'%s' değişkeninin tüm değerleri eksik.", v), fix = "colSums(!is.na(data))")
    k <- length(vars); lbl <- c(pearson = "Pearson Korelasyonu", spearman = "Korelasyon Katsayısı", kendall = "Korelasyon Katsayısı")   # SPSS: "Pearson Correlation" / "Correlation Coefficient"
    ttl <- c(pearson = "Korelasyonlar", spearman = "Spearman Korelasyonları", kendall = "Kendall tau-b Korelasyonları")
    sidew <- if (tails == "two") "2 yönlü" else "1 yönlü"; res <- list()
    for (m in meth) {
      R <- P <- Nn <- matrix(NA_real_, k, k)
      for (i in seq_len(k)) for (j in seq_len(k)) { if (i == j) { R[i, i] <- 1; Nn[i, i] <- sum(!is.na(X[[i]])); next }
        if (j < i) { R[i, j] <- R[j, i]; P[i, j] <- P[j, i]; Nn[i, j] <- Nn[j, i]; next }
        o <- .a_cor_pair(X[[i]], X[[j]], m); R[i, j] <- o[["r"]]; P[i, j] <- if (tails == "one") o[["p"]] / 2 else o[["p"]]; Nn[i, j] <- o[["n"]] }
      res[[m]] <- list(R = R, P = P, N = Nn)
      rows <- list()
      for (i in seq_len(k)) {
        r1 <- list(stat = lbl[[m]]); r2 <- list(stat = paste0("Sig. (", sidew, ")")); r3 <- list(stat = "N")
        for (j in seq_len(k)) { key <- paste0("v", j)
          r1[[key]] <- if (i == j || is.na(R[i, j])) R[i, j] else .a_cell(R[i, j], if (flag) (if (tails == "two") .a_cflag(P[i, j]) else .a_cflag(P[i, j])) else "")
          r2[[key]] <- P[i, j]; r3[[key]] <- Nn[i, j] }
        r1[["_group"]] <- vars[i]; r2[["_group"]] <- vars[i]; r3[["_group"]] <- vars[i]; r3[["_digits"]] <- 0; r2[["_type"]] <- "pvalue"
        rows <- c(rows, list(r1, r2, r3)) }
      fns <- if (flag) c(sprintf("**. Korelasyon 0.01 düzeyinde anlamlıdır (%s).", sidew), sprintf("*. Korelasyon 0.05 düzeyinde anlamlıdır (%s).", sidew)) else NULL
      .a_table(ctx, paste0("cor_", m), ttl[[m]], rows, c(list(.a_c("stat", "", "text")), lapply(seq_len(k), function(j) .a_c(paste0("v", j), vars[j], "number", 3, bounded = TRUE))),
               footnotes = c(fns, if (m == "spearman") "Spearman anlamlılığı SPSS gibi t yaklaşımıyla hesaplanmıştır.", if (m == "kendall") "Kendall tau-b: bağlar (eşit değerler) için düzeltilmiştir; p değeri normal yaklaşımıyla hesaplanmıştır."))
    }
    if (do_desc) {
      .a_table(ctx, "cor_desc", "Betimsel İstatistikler", lapply(seq_len(k), function(i) { x <- X[[i]]; list(variable = vars[i], mean = mean(x, na.rm = TRUE), sd = stats::sd(x, na.rm = TRUE), n = sum(!is.na(x))) }),
               list(.a_c("variable", "", "text"), .a_c("mean", "Ortalama"), .a_c("sd", "Std. sapma"), .a_c("n", "N", "integer")))
    }
    if (do_sc) {
      ok <- !is.na(X[[1]]) & !is.na(X[[2]]); xx <- X[[1]][ok]; yy <- X[[2]][ok]; idx <- .a_thin(length(xx))
      fit <- if (length(xx) > 2 && stats::sd(xx) > 0) stats::lm(yy ~ xx) else NULL
      fitd <- if (is.null(fit)) NULL else list(x = rders_arr(range(xx)), y = rders_arr(stats::coef(fit)[1] + stats::coef(fit)[2] * range(xx)),
        label = sprintf("y = %sx %s %s, R² = %s", .a_fmt(stats::coef(fit)[2]), if (stats::coef(fit)[1] < 0) "−" else "+", .a_fmt(abs(stats::coef(fit)[1])), .a_fmtb(summary(fit)$r.squared)))
      .a_plot(ctx, "cor_scatter", sprintf("Saçılım Grafiği: %s – %s", vars[1], vars[2]), "scatter", list(series = list(list(name = "Gözlemler", x = rders_arr(xx[idx]), y = rders_arr(yy[idx]))), fit = fitd), vars[1], vars[2])
    }
    # APA + yorum (ilk yöntem)
    m1 <- meth[1]; Rm <- res[[m1]]; ap <- character(); ip <- character(); cnt <- 0
    sym <- c(pearson = "r", spearman = "r_s", kendall = "τ_b")[[m1]]
    for (i in seq_len(k - 1)) for (j in (i + 1):k) { cnt <- cnt + 1; if (cnt > 10) break
      r <- Rm$R[i, j]; p <- Rm$P[i, j]; n <- Rm$N[i, j]
      if (is.na(r)) { ap <- c(ap, sprintf("%s ile %s arasındaki korelasyon hesaplanamadı (yetersiz gözlem ya da sabit değişken).", vars[i], vars[j])); next }
      sig <- p < .05
      ap <- c(ap, sprintf("%s ile %s arasında %s bir korelasyon %s, %s%s = %s, %s.", vars[i], vars[j], if (sig) paste(.a_r_word(r), if (r > 0) "pozitif ve anlamlı" else "negatif ve anlamlı") else "anlamlı olmayan", if (sig) "bulundu" else "bulundu",
                          sym, if (m1 == "kendall") sprintf(" (N = %d)", as.integer(n)) else sprintf("(%d)", as.integer(n - 2)), .a_fmtb(r), .a_p(p)))
      ip <- c(ip, sprintf("%s – %s: %s ilişki (%s = %s, p %s)%s.", vars[i], vars[j], if (sig) paste0(.a_r_word(r), if (r > 0) " pozitif" else " negatif") else "istatistiksel olarak anlamlı olmayan", sym, .a_fmtb(r), .a_pt(p),
                          if (sig) sprintf("; birinin artması diğerinin %s ilişkilidir (belirleme katsayısı %s = %s)", if (r > 0) "artmasıyla" else "azalmasıyla", if (m1 == "pearson") "r²" else "ρ²", .a_fmtb(r^2)) else ""))
    }
    if (k * (k - 1) / 2 > 10) ip <- c(ip, sprintf("Not: %d çift korelasyon var; yalnızca ilk 10'u yazıldı. Çok sayıda test yapıldığında tesadüfen anlamlı çıkanlar olabilir (çoklu karşılaştırma sorunu).", k * (k - 1) / 2))
    ip <- c(ip, "Korelasyon nedensellik göstermez; yalnızca birlikte değişimi gösterir. Aykırı değerler ve doğrusal olmayan ilişkiler katsayıyı yanıltabilir, saçılım grafiğine bakın.")
    .a_text(ctx, "apa", ap); .a_text(ctx, "interpretation", ip)
    ctx$code <- c("# Korelasyon (SPSS: Analiz > Korelasyon > İki Değişkenli)",
      sprintf("degiskenler <- %s", .a_vec(vars)),
      "X <- sapply(degiskenler, function(v) as.numeric(data[[v]]))",
      sprintf("use <- \"%s\"   # eksik değer işleme: çiftler bazında / liste bazında", if (miss == "pairwise") "pairwise.complete.obs" else "complete.obs"),
      if ("pearson" %in% meth) c("cor(X, use = use, method = \"pearson\")", "# Tek bir çift için anlamlılık: cor.test(X[, 1], X[, 2])"),
      if ("spearman" %in% meth) c("cor(X, use = use, method = \"spearman\")", "# SPSS Spearman p değeri t yaklaşımıdır: t <- r*sqrt((n-2)/(1-r^2)); 2*pt(-abs(t), n-2)"),
      if ("kendall" %in% meth) c("cor(X, use = use, method = \"kendall\")   # tau-b", "# cor.test(X[, 1], X[, 2], method = \"kendall\", exact = FALSE)"),
      if (tails == "one") "# Tek yönlü p = iki yönlü p / 2 (ilişkinin yönü önceden belirlenmişse)",
      if (do_desc) "t(sapply(as.data.frame(X), function(x) c(Ort = mean(x, na.rm = TRUE), SS = sd(x, na.rm = TRUE), N = sum(!is.na(x)))))",
      if (do_sc) "plot(X[, 1], X[, 2]); abline(lm(X[, 2] ~ X[, 1]))")
    .a_done(ctx, "correlation", "İki Değişkenli Korelasyon")
  })
}

rders_partial_cor <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    meth <- .a_enum(opts, "method", "pearson", c("pearson", "spearman", "kendall"))
    # Sıra tabanlı yöntemlerde sıralı (Ordinal) değişkenler düzey koduyla kullanılabilir
    if (meth != "pearson") for (nm in intersect(names(data), as.character(unlist(c(opts[["vars"]], opts[["controls"]])))))
      if (is.ordered(data[[nm]])) data[[nm]] <- as.numeric(as.integer(data[[nm]]))
    vars <- .a_slot(data, opts, "vars", min = 2, max = 20, numeric = TRUE, label = "Değişkenler")
    ctl <- .a_slot(data, opts, "controls", min = 1, max = 10, numeric = TRUE, label = "Kontrol Değişkenleri")
    tails <- .a_enum(opts, "tails", "two", c("two", "one")); zo <- .a_bool(opts, "zero_order", FALSE)
    if (length(intersect(vars, ctl))) rders_stop("BAD_OPTION", "Bir değişken hem analiz hem kontrol listesinde olamaz.", message = "duplicate variables")
    ctx <- .a_ctx(); .a_heading(ctx, "Kısmi Korelasyonlar")
    all_v <- c(vars, ctl); cc <- .a_cc(data, all_v); .a_na_warn(ctx, sum(!cc), "Kısmi korelasyon (liste bazında dışlama)")
    d <- data[cc, , drop = FALSE]; n <- nrow(d); kc <- length(ctl); df <- n - 2 - kc
    if (df < 1) rders_stop("TOO_FEW_OBS", sprintf("Kısmi korelasyon için en az %d geçerli gözlem gerekir (şu an %d).", kc + 3, n), fix = "nrow(na.omit(data))", message = "not enough observations")
    if (meth == "spearman") d[all_v] <- lapply(d[all_v], rank)   # Spearman kısmi = sıralara Pearson kısmi
    kc <- length(ctl)
    for (v in all_v) if (stats::sd(d[[v]]) == 0) rders_stop("CONSTANT", sprintf("'%s' değişkeni sabit (tüm değerleri aynı); kısmi korelasyon hesaplanamaz.", v), message = "zero variance")
    Cm <- cbind(1, as.matrix(d[, ctl, drop = FALSE]))
    if (qr(Cm)$rank < ncol(Cm)) rders_stop("SINGULAR_FIT", "Kontrol değişkenleri arasında tam doğrusal bağımlılık var; kısmi korelasyon hesaplanamıyor.", fix = "cor(data[sapply(data, is.numeric)], use = 'complete.obs')", message = "singular fit")
    res <- vapply(vars, function(v) stats::resid(stats::lm.fit(Cm, d[[v]])), numeric(n))
    R <- stats::cor(res); k <- length(vars)
    if (meth == "kendall") {   # ppcor::pcor.test(method = "kendall"): tau matrisinin tersinden kısmi tau
      R <- diag(k)
      for (i in seq_len(k)) for (j in seq_len(k)) if (i < j) {
        M <- stats::cor(d[, c(vars[i], vars[j], ctl), drop = FALSE], method = "kendall"); Pm <- tryCatch(solve(M), error = function(e) NULL)
        if (is.null(Pm)) rders_stop("SINGULAR_FIT", "Kendall tau matrisi tekil; kısmi tau hesaplanamıyor.", message = "singular tau matrix")
        R[i, j] <- R[j, i] <- -Pm[1, 2] / sqrt(Pm[1, 1] * Pm[2, 2]) }
    }
    pf_ <- function(r, df, gp = kc) {
      if (meth == "kendall") { nn <- n - gp; st <- r / sqrt(2 * (2 * nn + 5) / (9 * nn * (nn - 1))); p <- 2 * stats::pnorm(-abs(st)); return(if (tails == "one") p / 2 else p) }
      t <- r * sqrt(df / (1 - r^2)); p <- ifelse(abs(r) >= 1, 0, 2 * stats::pt(-abs(t), df)); if (tails == "one") p / 2 else p }
    df_lab <- if (meth == "kendall") "N" else "sd"
    sidew <- if (tails == "two") "2 yönlü" else "1 yönlü"
    mat_rows <- function(R, P, df_, labs, grp) { out <- list()
      for (i in seq_along(labs)) { r1 <- list(stat = "Korelasyon"); r2 <- list(stat = paste0("Anlamlılık (", sidew, ")")); r3 <- list(stat = df_lab)
        for (j in seq_along(labs)) { key <- paste0("v", j); r1[[key]] <- R[i, j]; r2[[key]] <- if (i == j) NA_real_ else P[i, j]; r3[[key]] <- if (meth == "kendall") n else if (i == j) 0 else df_ }
        for (r in list(r1, r2, r3)) { r[["_group"]] <- paste0(grp, labs[i]); if (identical(r$stat, df_lab)) r[["_digits"]] <- 0; if (startsWith(r$stat, "Anlaml")) r[["_type"]] <- "pvalue"; out[[length(out) + 1L]] <- r } }
      out }
    if (zo) { Z <- stats::cor(d[, all_v, drop = FALSE], method = if (meth == "kendall") "kendall" else "pearson"); PZ <- pf_(Z, n - 2, 0); diag(PZ) <- NA
      .a_table(ctx, "pc_zero", "Sıfırıncı Derece Korelasyonlar (kontrol değişkeni yok)", mat_rows(Z, PZ, if (meth == "kendall") n else n - 2, all_v, ""),
               c(list(.a_c("stat", "", "text")), lapply(seq_along(all_v), function(j) .a_c(paste0("v", j), all_v[j], "number", 3, bounded = TRUE))),
               footnotes = sprintf("Hücreler sıfırıncı derece (%s) korelasyonlarını içerir.", c(pearson = "Pearson", spearman = "Spearman", kendall = "Kendall tau-b")[[meth]])) }
    P <- pf_(R, df); diag(P) <- NA
    .a_table(ctx, "pc_partial", paste0("Kısmi Korelasyonlar (kontrol: ", paste(ctl, collapse = ", "), ")"), mat_rows(R, P, df, vars, ""),
             c(list(.a_c("stat", "", "text")), lapply(seq_len(k), function(j) .a_c(paste0("v", j), vars[j], "number", 3, bounded = TRUE))),
             footnotes = c(sprintf("Kontrol değişkenleri: %s. Serbestlik derecesi = N − 2 − kontrol sayısı = %d.", paste(ctl, collapse = ", "), df),
               if (meth == "spearman") "Spearman kısmi korelasyon: değişkenler sıralara çevrilip Pearson kısmi korelasyon hesaplanmıştır." else NULL,
               if (meth == "kendall") "Kendall kısmi tau (ppcor::pcor.test ile aynı): τ matrisinin tersinden; Z = τ / √(2(2(N−g)+5) / (9(N−g)(N−g−1))) (g = kontrol sayısı), p normal dağılımdan." else NULL))
    ap <- character(); ip <- character()
    for (i in seq_len(k - 1)) for (j in (i + 1):k) { r <- R[i, j]; p <- P[i, j]; sig <- p < .05
      r0 <- stats::cor(d[[vars[i]]], d[[vars[j]]], method = if (meth == "kendall") "kendall" else "pearson")
      ap <- c(ap, sprintf("%s kontrol edildiğinde %s ile %s arasında %s kısmi korelasyon bulundu, %s = %s, %s.", paste(ctl, collapse = " ve "), vars[i], vars[j], if (sig) paste(.a_r_word(r), if (r > 0) "pozitif ve anlamlı" else "negatif ve anlamlı") else "anlamlı olmayan",
        switch(meth, pearson = sprintf("r(%d)", as.integer(df)), spearman = sprintf("r_s(%d)", as.integer(df)), kendall = sprintf("τ(N = %d)", as.integer(n))), .a_fmtb(r), .a_p(p)))
      ip <- c(ip, sprintf("%s – %s: sıfırıncı derece korelasyon r = %s iken %s kontrol edildiğinde kısmi korelasyon %s oldu (p %s). %s", vars[i], vars[j], .a_fmtb(r0), paste(ctl, collapse = ", "), .a_fmtb(r), .a_pt(p),
        if (abs(r) < abs(r0) - .05) "Kontrol değişkenleri ilişkinin bir kısmını açıklıyor (ilişki zayıfladı)." else if (abs(r) > abs(r0) + .05) "Kontrol değişkenleri ilişkiyi güçlendirdi (baskılayıcı etki)." else "Kontrol değişkenlerinin ilişkiyi belirgin değiştirmediği görülüyor.")) }
    ip <- c(ip, "Kısmi korelasyon, kontrol değişkenlerinin her iki değişken üzerindeki doğrusal etkisi çıkarıldıktan sonra kalan ilişkiyi ölçer.")
    .a_text(ctx, "apa", ap); .a_text(ctx, "interpretation", ip)
    ctx$code <- c("# Kısmi korelasyon (SPSS: Analiz > Korelasyon > Kısmi)",
      sprintf("degiskenler <- %s; kontrol <- %s", .a_vec(vars), .a_vec(ctl)),
      "tam <- data[complete.cases(data[c(degiskenler, kontrol)]), ]    # liste bazında dışlama",
      if (meth == "spearman") "tam[c(degiskenler, kontrol)] <- lapply(tam[c(degiskenler, kontrol)], rank)   # Spearman: sıralara Pearson kısmi",
      if (meth == "kendall") c("# Kendall kısmi tau (ppcor::pcor.test(method = \"kendall\") ile aynı): tau matrisinin tersinden",
        "ciftler <- combn(degiskenler, 2, simplify = FALSE); n <- nrow(tam); g <- length(kontrol)",
        "for (cf in ciftler) { P <- solve(cor(tam[c(cf, kontrol)], method = \"kendall\")); r <- -P[1, 2] / sqrt(P[1, 1] * P[2, 2])",
        "  z <- r / sqrt(2 * (2 * (n - g) + 5) / (9 * (n - g) * (n - 1 - g))); print(c(tau = r, z = z, p = 2 * pnorm(-abs(z)))) }"),
      if (meth != "kendall") c("# Her değişkeni kontrol değişkenlerine regresle, artıkların korelasyonunu al",
      "artik <- sapply(degiskenler, function(v) resid(lm(tam[[v]] ~ as.matrix(tam[kontrol]))))",
      "R <- cor(artik); R                                          # kısmi korelasyon matrisi",
      "df <- nrow(tam) - 2 - length(kontrol)                       # serbestlik derecesi",
      "t <- R * sqrt(df / (1 - R^2)); 2 * pt(-abs(t), df)          # iki yönlü p (köşegen anlamsız)"),
      if (zo) "cor(tam[c(degiskenler, kontrol)])                   # sıfırıncı derece korelasyonlar")
    .a_done(ctx, "partial_cor", "Kısmi Korelasyon")
  })
}
