# Genel Doğrusal Model > Çok Değişkenli (MANOVA) ve Korelasyon > Kanonik Korelasyon

# H ve E matrislerinden dört çok değişkenli test (SPSS Multivariate Tests). p = bağımlı sayısı, q = hipotez sd, ve = hata sd.
.d_mv_tests <- function(H, E, q, ve) {
  p <- nrow(E)
  Ri <- solve(chol(E)); lam <- pmax(eigen(t(Ri) %*% H %*% Ri, symmetric = TRUE, only.values = TRUE)$values, 0)
  s <- min(p, q); m <- (abs(p - q) - 1) / 2; n <- (ve - p - 1) / 2
  V <- sum(lam / (1 + lam)); Lw <- prod(1 / (1 + lam)); T <- sum(lam); th <- max(lam)
  # Pillai
  df1 <- s * (2 * m + s + 1); df2 <- s * (2 * n + s + 1); Fp <- (2 * n + s + 1) / (2 * m + s + 1) * V / (s - V)
  # Wilks
  r <- ve - (p - q + 1) / 2; u <- (p * q - 2) / 4
  tt <- if (p^2 + q^2 - 5 > 0) sqrt((p^2 * q^2 - 4) / (p^2 + q^2 - 5)) else 1
  df1w <- p * q; df2w <- r * tt - 2 * u; Lt <- Lw^(1 / tt); Fw <- (1 - Lt) / Lt * df2w / df1w
  # Hotelling-Lawley
  df2h <- 2 * (s * n + 1); Fh <- df2h * T / (s^2 * (2 * m + s + 1)); df1h <- s * (2 * m + s + 1)
  # Roy
  d1r <- max(p, q); d2r <- ve - d1r + q; Fr <- th * d2r / d1r
  data.frame(stat = c("Pillai izi", "Wilks Lambda", "Hotelling izi", "Roy en büyük kökü"),
    value = c(V, Lw, T, th), F = c(Fp, Fw, Fh, Fr), df1 = c(df1, df1w, df1h, d1r), df2 = c(df2, df2w, df2h, d2r),
    eta = c(V / s, 1 - Lw^(1 / s), T / (T + s), th / (1 + th)), stringsAsFactors = FALSE)
}

.d_manova_code <- function(dvs, factors, covs, inter) {
    kv <- if (length(covs)) paste0("kov", seq_along(covs)) else character()
  fv <- paste0("f", seq_along(factors))
  fml <- paste(c(kv, if (inter && length(fv) > 1) paste(fv, collapse = " * ") else fv), collapse = " + ")
  c("# Çok değişkenli varyans analizi (SPSS: Analiz > Genel Doğrusal Model > Çok Değişkenli)",
    sprintf("dvs <- %s; faktorler <- %s%s", .a_vec(dvs), .a_vec(factors), if (length(covs)) sprintf("; kovaryatlar <- %s", .a_vec(covs)) else ""),
    sprintf("d <- na.omit(data[, c(dvs, faktorler%s)])", if (length(covs)) ", kovaryatlar" else ""),
    sprintf("for (j in seq_along(faktorler)) d[[paste0(\"f\", j)]] <- factor(d[[faktorler[j]]])"),
    if (length(covs)) "for (j in seq_along(kovaryatlar)) d[[paste0(\"kov\", j)]] <- d[[kovaryatlar[j]]]" else NULL,
    "Y <- as.matrix(d[, dvs])",
    "# Tip III için toplamı sıfır (contr.sum) kodlaması; summary.manova ise sıralı (Tip I) test yapar, dengeli tasarımda ikisi aynıdır",
    sprintf("fit <- manova(Y ~ %s, data = d, contrasts = setNames(rep(list(\"contr.sum\"), %d), paste0(\"f\", 1:%d)))", fml, length(factors), length(factors)),
    "summary(fit, test = \"Pillai\"); summary(fit, test = \"Wilks\")",
    "summary(fit, test = \"Hotelling-Lawley\"); summary(fit, test = \"Roy\")   # not: summary.manova Tip I (sıralı) kareler toplamı kullanır",
    "summary.aov(fit)                         # bağımlı değişken başına tek değişkenli ANOVA",
    "# Box M testi: her hücrenin kovaryans matrisi eşit mi? (hücre sayısı az ve hücre n > bağımlı sayısı olmalı)",
    "hucre <- interaction(d[paste0(\"f\", seq_along(faktorler))])",
    "S <- lapply(split(as.data.frame(Y), hucre), cov); ni <- as.numeric(table(hucre)); N <- sum(ni); G <- length(ni)",
    "Sp <- Reduce(`+`, Map(function(s, n) (n - 1) * s, S, ni)) / (N - G)",
    "M <- (N - G) * determinant(Sp)$modulus - sum((ni - 1) * sapply(S, function(s) determinant(s)$modulus)); M",
    "# Levene (ortalamaya göre): |y - hücre ortalaması| üzerinde tek yönlü ANOVA",
    "for (v in dvs) print(anova(lm(abs(d[[v]] - ave(d[[v]], hucre)) ~ hucre)))")
}

rders_manova <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    dvs <- .a_slot(data, opts, "dvs", min = 2, max = 20, numeric = TRUE, label = "Bağımlı Değişkenler")
    fs <- .a_slot(data, opts, "factors", min = 1, max = 4, label = "Sabit Faktör(ler)")
    cv <- .a_slot_opt(data, opts, "covariates", min = 0, max = 5, numeric = TRUE, label = "Ortak Değişken(ler)")
    if (anyDuplicated(c(dvs, fs, cv))) rders_stop("BAD_OPTION", "Bir değişken yalnızca bir alana konabilir.", message = "duplicate variables")
    inter <- .a_bool(opts, "interactions", TRUE); do_desc <- .a_bool(opts, "descriptives", TRUE); do_eff <- .a_bool(opts, "effect", TRUE)
    do_hom <- .a_bool(opts, "homogeneity", TRUE); rep_stat <- .a_enum(opts, "report", "wilks", c("pillai", "wilks", "hotelling", "roy"))
    ctx <- .a_ctx()
    cc <- .a_cc(data, c(dvs, fs, cv)); .a_na_warn(ctx, sum(!cc), "MANOVA (liste bazında dışlama)")
    d <- data[cc, , drop = FALSE]; N <- nrow(d); q <- length(dvs); nf <- length(fs); nc <- length(cv)
    Y <- do.call(cbind, lapply(dvs, function(v) as.numeric(d[[v]]))); colnames(Y) <- dvs
    wd <- data.frame(row.names = seq_len(N)); flev <- list()
    for (i in seq_len(nf)) { f <- .a_factor(d[[fs[i]]]); wd[[paste0("f", i)]] <- f; flev[[i]] <- levels(f)
      if (nlevels(f) < 2) rders_stop("TOO_FEW_OBS", sprintf("'%s' faktörünün en az 2 düzeyi olmalı.", fs[i]), fix = sprintf("table(%s)", .a_dv(fs[i])), message = "factor needs 2 levels") }
    for (j in seq_len(nc)) wd[[paste0("c", j)]] <- as.numeric(d[[cv[j]]])
    fn <- paste0("f", seq_len(nf)); cn <- if (nc) paste0("c", seq_len(nc)) else character()
    tf <- fn; if (inter && nf >= 2) for (mm in 2:nf) tf <- c(tf, apply(utils::combn(fn, mm), 2, paste, collapse = ":"))
    tl <- c(cn, tf)
    disp <- function(t) { parts <- strsplit(t, ":")[[1]]; paste(vapply(parts, function(pp) if (substr(pp, 1, 1) == "f") fs[as.integer(substring(pp, 2))] else cv[as.integer(substring(pp, 2))], ""), collapse = " * ") }
    carg <- stats::setNames(rep(list("contr.sum"), nf), fn)
    X <- stats::model.matrix(stats::reformulate(tl), wd, contrasts.arg = carg); asg <- attr(X, "assign")
    rssc <- function(cols) { if (!length(cols)) return(list(S = crossprod(Y), rank = 0L))
      f <- stats::lm.fit(X[, cols, drop = FALSE], Y); list(S = crossprod(f$residuals), rank = f$rank) }
    colsOf <- function(idx) which(asg %in% idx)
    full <- rssc(seq_len(ncol(X))); E <- full$S; rk <- full$rank; dfe <- N - rk
    if (dfe < q + 1) rders_stop("TOO_FEW_OBS", sprintf("Hata serbestlik derecesi (%d) bağımlı değişken sayısından (%d) büyük olmalı; model gözlem sayısına göre çok karmaşık ya da bağımlı değişken çok.", dfe, q), message = "error df too small")
    if (any(diag(E) < 1e-12)) rders_stop("CONSTANT", "Modelden sonra hiç değişmeyen (artığı sıfır) bağımlı değişken var; çıkarın.", message = "zero residual variance")
    cholE <- tryCatch(chol(E), error = function(e) rders_stop("SINGULAR_FIT", "Hata SSCP matrisi tekil: bağımlı değişkenler birbirinin tam doğrusal bileşimi. Birbirinin kopyası ya da toplamı olan değişkenleri çıkarın.", fix = "round(cor(data[dvs], use = 'complete.obs'), 2)", message = "system is computationally singular"))
    nterm <- length(tl); res <- list()
    Hint <- rssc(colsOf(seq_len(nterm)))$S - E
    res[["(Kesişim)"]] <- list(H = Hint, df = 1L)
    for (t in seq_len(nterm)) { w <- rssc(colsOf(setdiff(c(0, seq_len(nterm)), t))); res[[disp(tl[t])]] <- list(H = w$S - E, df = rk - w$rank) }
    cellf <- if (nf == 1) wd$f1 else interaction(wd[fn], drop = TRUE)
    ncell <- nlevels(cellf)
    .a_heading(ctx, "Çok Değişkenli Varyans Analizi (MANOVA)")
    bf <- do.call(rbind, lapply(seq_len(nf), function(i) .d_df(`_group` = fs[i], lv = flev[[i]], n = as.numeric(table(wd[[fn[i]]])))))
    .d_tab(ctx, "between_factors", "Denekler Arası Faktörler", bf, list(list("lv", "Düzey", "text"), list("n", "N", "integer")), apa = FALSE)
    if (do_desc && ncell <= 60) {
      dd <- do.call(rbind, lapply(seq_len(q), function(j) .d_df(`_group` = dvs[j], cell = levels(cellf), mean = as.numeric(tapply(Y[, j], cellf, mean)), sd = as.numeric(tapply(Y[, j], cellf, stats::sd)), n = as.numeric(table(cellf)))))
      .d_tab(ctx, "descriptives", "Betimsel İstatistikler", dd, list(list("cell", if (nf > 1) "Hücre (faktör düzeyleri)" else "Düzey", "text"), list("mean", "Ortalama"), list("sd", "Std. Sapma"), list("n", "N", "integer")))
    } else if (do_desc) .a_warn(ctx, "DESC_SKIPPED", "Hücre sayısı 60'tan fazla olduğundan betimsel tablo gösterilmedi.")
    bx <- NULL
    if (do_hom) {
      ni <- as.numeric(table(cellf))
      if (any(ni - 1 < q)) .a_warn(ctx, "BOXM_SKIPPED", "Box M testi için her hücrede gözlem sayısı bağımlı değişken sayısından fazla olmalı; test atlandı.")
      else if (ncell < 2) NULL
      else {
        Sl <- lapply(levels(cellf), function(l) stats::cov(Y[cellf == l, , drop = FALSE])); Sp <- Reduce(`+`, Map(function(s, n) (n - 1) * s, Sl, ni)) / (N - ncell)
        if (any(!is.finite(vapply(Sl, function(S) as.numeric(determinant(S, logarithm = TRUE)$modulus), 0)))) .a_warn(ctx, "BOXM_SKIPPED", "Bir hücrenin kovaryans matrisi tekil; Box M atlandı.")
        else { bx <- .d_boxm(Sl, ni, Sp, N, ncell, q)
          .d_tab(ctx, "boxm", "Kovaryans Matrislerinin Eşitliği İçin Box Testi", .d_df(m = bx$M, F = bx$F, d1 = bx$df1, d2 = bx$df2, p = bx$p),
                 list(list("m", "Box M", "number", 3), list("F", "F", "number", 3), list("d1", "sd1", "integer"), list("d2", "sd2", "number", 1), list("p", "Anlamlılık", "pvalue")),
                 footnotes = "Bağımlı değişkenlerin gözlenen kovaryans matrislerinin gruplar arasında eşit olduğu boş hipotezini sınar.") }
      }
    }
    mrows <- list(); eff <- list()
    for (nm in names(res)) { tt <- .d_mv_tests(res[[nm]]$H, E, res[[nm]]$df, dfe); tt$effect <- nm; tt$qdf <- res[[nm]]$df; eff[[nm]] <- tt
      mrows[[length(mrows) + 1]] <- data.frame(`_group` = nm, test = tt$stat, v = tt$value, F = tt$F, h = tt$df1, e = tt$df2, p = .d_pf(tt$F, tt$df1, tt$df2), eta = tt$eta, check.names = FALSE, stringsAsFactors = FALSE) }
    mdf <- do.call(rbind, mrows)
    mspec <- list(list("test", "Test", "text"), list("v", "Değer", "number", 3), list("F", "F", "number", 3), list("h", "Hipotez sd", "number", 2), list("e", "Hata sd", "number", 2), list("p", "Anlamlılık", "pvalue"))
    if (do_eff) mspec <- c(mspec, list(list("eta", "Kısmi Eta Kare", "number", 3)))
    .d_tab(ctx, "multivariate", "Çok Değişkenli Testler", mdf, mspec,
           footnotes = "Pillai, Wilks ve Hotelling için F yaklaşıktır; Roy için F üst sınırdır.", apa = TRUE)
    if (do_hom) {
      lv <- lapply(seq_len(q), function(j) .a_levene(Y[, j], cellf, "mean"))
      .d_tab(ctx, "levene", "Hata Varyanslarının Eşitliği İçin Levene Testi", .d_df(v = dvs, F = vapply(lv, `[[`, 0, "F"), d1 = vapply(lv, `[[`, 0, "df1"), d2 = vapply(lv, `[[`, 0, "df2"), p = vapply(lv, `[[`, 0, "p")),
             list(list("v", "Bağımlı Değişken", "text"), list("F", "F", "number", 3), list("d1", "sd1", "integer"), list("d2", "sd2", "integer"), list("p", "Anlamlılık", "pvalue")),
             footnotes = "Bağımlı değişkenin hata varyansının gruplar arasında eşit olduğu boş hipotezini sınar (ortalamaya göre).", apa = FALSE)
    }
    # Denekler arası etkiler
    ybar <- colMeans(Y); sst_c <- colSums(sweep(Y, 2, ybar)^2); sse <- diag(E); sst_u <- colSums(Y^2)
    bdf <- list()
    for (j in seq_len(q)) {
      ssm <- sst_c[j] - sse[j]; mse <- sse[j] / dfe
      rowsj <- data.frame(src = "Düzeltilmiş Model", ss = ssm, df = rk - 1, stringsAsFactors = FALSE)
      rowsj <- rbind(rowsj, data.frame(src = "Kesişim", ss = res[[1]]$H[j, j], df = 1, stringsAsFactors = FALSE))
      for (nm in names(res)[-1]) rowsj <- rbind(rowsj, data.frame(src = nm, ss = res[[nm]]$H[j, j], df = res[[nm]]$df, stringsAsFactors = FALSE))
      rowsj <- rbind(rowsj, data.frame(src = c("Hata", "Toplam", "Düzeltilmiş Toplam"), ss = c(sse[j], sst_u[j], sst_c[j]), df = c(dfe, N, N - 1), stringsAsFactors = FALSE))
      rowsj$ms <- rowsj$ss / rowsj$df; isE <- rowsj$src %in% c("Hata", "Toplam", "Düzeltilmiş Toplam")
      rowsj$F <- ifelse(isE, NA, rowsj$ms / mse); rowsj$p <- ifelse(isE, NA, .d_pf(rowsj$F, rowsj$df, dfe))
      rowsj$eta <- ifelse(isE, NA, rowsj$ss / (rowsj$ss + sse[j])); rowsj$`_group` <- dvs[j]
      bdf[[j]] <- rowsj
    }
    bd <- do.call(rbind, bdf)
    bspec <- list(list("src", "Kaynak", "text"), list("ss", "Tip III Kareler Toplamı"), list("df", "sd", "integer"), list("ms", "Ortalama Kare"), list("F", "F", "number", 3), list("p", "Anlamlılık", "pvalue"))
    if (do_eff) bspec <- c(bspec, list(list("eta", "Kısmi Eta Kare", "number", 3)))
    r2 <- 1 - sse / sst_c
    .d_tab(ctx, "between_effects", "Denekler Arası Etkilerin Testleri", bd, bspec,
           footnotes = sprintf("R Kare: %s.", paste(sprintf("%s = %s", dvs, rders_fmt_nolead(r2, 3)), collapse = "; ")))
    # APA + yorum
    skey <- switch(rep_stat, pillai = 1, wilks = 2, hotelling = 3, roy = 4)
    sname <- c("Pillai izi", "Wilks Λ", "Hotelling izi", "Roy en büyük kökü")[skey]
    fx <- names(res)[-1]; apa_parts <- character(); sig <- character()
    for (nm in fx) { tt <- eff[[nm]][skey, ]; pv <- .d_pf(tt$F, tt$df1, tt$df2)
      if (is.na(pv) || !is.finite(tt$F) || !(tt$df1 >= 1)) {   # eksik hücre / sıra eksikliği: istatistik tanımsız
        apa_parts <- c(apa_parts, sprintf("%s için çok değişkenli etki hesaplanamadı (hücreler boş ya da gözlem yetersiz)", nm)); next }
      apa_parts <- c(apa_parts, sprintf("%s için çok değişkenli etki %s, %s = %s, F(%s, %s) = %s, %s, ηp² = %s", nm, if (is.na(pv)) "hesaplanamadı" else if (isTRUE(pv < .05)) "anlamlıdır" else "anlamlı değildir", sname, rders_fmt_nolead(tt$value, 3),
        format(round(tt$df1, 2)), format(round(tt$df2, 2)), rders_fmt(tt$F), .a_p(pv), rders_fmt_nolead(tt$eta, 3)))
      if (isTRUE(pv < .05)) sig <- c(sig, nm) }
    .a_text(ctx, "apa", sprintf("%d bağımlı değişken (%s) üzerinde MANOVA yapılmıştır. %s.", q, paste(dvs, collapse = ", "), paste(apa_parts, collapse = "; ")))
    .a_text(ctx, "interpretation", paste0(
      "Çok değişkenli testler, gruplar arasında bağımlı değişkenlerin ortak (birleşik) ortalama vektörlerinin farklı olup olmadığını sınar. Dört test genelde aynı sonucu verir; farklılaşırlarsa Pillai izi varsayım ihlallerine en dayanıklı olandır. ",
      if (length(sig)) sprintf("Anlamlı çok değişkenli etki: %s. Bu etkilerde hangi bağımlı değişkenlerin farklılaştığını 'Denekler Arası Etkilerin Testleri' tablosundan izleyin; çoklu karşılaştırma nedeniyle anlamlılık düzeyini %d bağımlı değişken için Bonferroni ile α/%d = %s almak güvenlidir. ", paste(sig, collapse = ", "), q, q, rders_fmt_nolead(.05 / q, 4))
      else "Hiçbir etki çok değişkenli düzeyde anlamlı değil; tek değişkenli testlere bakmak gerekmez. ",
      if (!is.null(bx) && bx$p < .001) "Box M testi (p < .001) kovaryans matrislerinin eşit olmadığını gösteriyor; Box M çok duyarlı bir testtir, hücre büyüklükleri eşitse sonuçlar yine de güvenilir sayılır, değilse Pillai izine güvenin. " else "",
      "Levene testi anlamlıysa ilgili bağımlı değişkenin hata varyansı gruplarda eşit değildir."))
    ctx$code <- .d_manova_code(dvs, fs, cv, inter)
    .a_done(ctx, "manova", "Çok Değişkenli Varyans Analizi (MANOVA)")
  })
}

# ---- Kanonik korelasyon -------------------------------------------------------
.d_cc_code <- function(set1, set2, save) {
  c("# Kanonik korelasyon analizi (SPSS: Analiz > Korelasyon > Kanonik Korelasyon)",
    sprintf("set1 <- %s; set2 <- %s", .a_vec(set1), .a_vec(set2)),
    "d <- na.omit(data[, c(set1, set2)]); x <- as.matrix(d[, set1]); y <- as.matrix(d[, set2])",
    "N <- nrow(x); p <- ncol(x); q <- ncol(y); m <- min(p, q)",
    "Rxx <- cor(x); Ryy <- cor(y); Rxy <- cor(x, y)",
    "Ux <- chol(Rxx); Uy <- chol(Ryy)",
    "sv <- svd(solve(t(Ux), Rxy) %*% solve(Uy))             # tekil değer ayrışımı: d = kanonik korelasyonlar",
    "r <- sv$d[1:m]; r                                      # kanonik korelasyonlar",
    "A <- solve(Ux, sv$u[, 1:m, drop = FALSE])             # 1. set standartlaştırılmış katsayılar",
    "B <- solve(Uy, sv$v[, 1:m, drop = FALSE])             # 2. set standartlaştırılmış katsayılar",
    "A; B",
    "A / apply(x, 2, sd); B / apply(y, 2, sd)               # ham katsayılar = standartlaştırılmış / sd",
    "yuk1 <- Rxx %*% A; yuk2 <- Ryy %*% B                  # kanonik yükler (değişken - kendi seti değişkeni korelasyonu)",
    "# Wilks lambda ve Bartlett ki-kare: 1..m, 2..m, ... fonksiyonlar anlamlı mı?",
    "L <- rev(cumprod(rev(1 - r^2))); chi <- -(N - 1 - (p + q + 1) / 2) * log(L); df <- (p - 0:(m - 1)) * (q - 0:(m - 1))",
    "cbind(L, chi, df, p = pchisq(chi, df, lower.tail = FALSE))",
    "# Artıklık: kendi setindeki varyansın kanonik değişkence açıklanan oranı x r^2",
    "pv1 <- colMeans(yuk1^2); pv2 <- colMeans(yuk2^2); rbind(pv1, pv1 * r^2, pv2, pv2 * r^2)",
    "u <- scale(x) %*% A; v <- scale(y) %*% B                # kanonik değişken skorları",
    "cor(u[, 1], v[, 1])                                    # = 1. kanonik korelasyon",
    "# Karşılaştırma için: cancor(x, y)$cor                  # stats::cancor aynı korelasyonları verir")
}

rders_cancor <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    s1 <- .a_slot(data, opts, "set1", min = 1, max = 15, numeric = TRUE, label = "1. Küme")
    s2 <- .a_slot(data, opts, "set2", min = 1, max = 15, numeric = TRUE, label = "2. Küme")
    if (length(intersect(s1, s2))) rders_stop("BAD_OPTION", "Bir değişken iki kümede birden yer alamaz.", message = "duplicate variables")
    do_save <- .a_bool(opts, "save", FALSE); do_plot <- .a_bool(opts, "plot", TRUE)
    ctx <- .a_ctx()
    m_ <- .d_matrix(data, c(s1, s2), ctx, "Kanonik korelasyon", min_n = length(s1) + length(s2) + 2)
    X <- m_$X[, s1, drop = FALSE]; Y <- m_$X[, s2, drop = FALSE]; N <- nrow(X); p <- length(s1); q <- length(s2); m <- min(p, q)
    Rxx <- stats::cor(X); Ryy <- stats::cor(Y); Rxy <- stats::cor(X, Y)
    Ux <- tryCatch(chol(Rxx), error = function(e) NULL); Uy <- tryCatch(chol(Ryy), error = function(e) NULL)
    if (is.null(Ux) || is.null(Uy)) rders_stop("SINGULAR_FIT", "Bir kümedeki değişkenler birbirinin tam doğrusal bileşimi (korelasyon matrisi tekil). Birbirinin kopyası ya da toplamı olan değişkenleri çıkarın.", fix = "round(cor(data[vars], use = 'complete.obs'), 2)", message = "system is computationally singular")
    sv <- svd(solve(t(Ux), Rxy) %*% solve(Uy)); r <- pmin(sv$d[seq_len(m)], 1)
    A <- solve(Ux, sv$u[, seq_len(m), drop = FALSE]); B <- solve(Uy, sv$v[, seq_len(m), drop = FALSE])
    for (k in seq_len(m)) { sg <- if (sum(Rxx %*% A[, k]) < 0) -1 else 1; A[, k] <- sg * A[, k]; B[, k] <- sg * B[, k]
      if (sum(Ryy %*% B[, k]) < 0 && sum(Rxx %*% A[, k]) >= 0) { A[, k] <- -A[, k]; B[, k] <- -B[, k] } }
    sdx <- apply(X, 2, stats::sd); sdy <- apply(Y, 2, stats::sd)
    Araw <- A / sdx; Braw <- B / sdy
    Lx <- Rxx %*% A; Ly <- Ryy %*% B
    Lw <- rev(cumprod(rev(1 - r^2))); k_ <- seq_len(m); p_ <- p - k_ + 1; q_ <- q - k_ + 1
    chi <- -(N - 1 - (p + q + 1) / 2) * log(Lw); dfk <- p_ * q_; pk <- .d_pchi(chi, dfk)
    rr <- N - 1 - (p + q + 1) / 2
    tt <- ifelse(p_^2 + q_^2 - 5 > 0, sqrt(pmax(p_^2 * q_^2 - 4, 0) / pmax(p_^2 + q_^2 - 5, 1e-12)), 1); uu <- (p_ * q_ - 2) / 4
    df2 <- rr * tt - 2 * uu; Lt <- Lw^(1 / tt); Fr <- (1 - Lt) / Lt * df2 / dfk; pF <- .d_pf(Fr, dfk, df2)
    ev <- r^2 / (1 - r^2)
    .a_heading(ctx, "Kanonik Korelasyon Analizi")
    .d_tab(ctx, "canonical_cor", "Kanonik Korelasyonlar ve Anlamlılık Testleri", .d_df(k = k_, r = r, r2 = r^2, ev = ev, lam = Lw, chi = chi, df = dfk, p = pk, F = Fr, d2 = df2, pf = pF),
           list(list("k", "Fonksiyon", "integer"), list("r", "Kanonik Korelasyon", "number", 3), list("r2", "Kanonik R²", "number", 3), list("ev", "Özdeğer", "number", 3), list("lam", "Wilks Lambda", "number", 3),
                list("chi", "Ki-kare (Bartlett)", "number", 3), list("df", "sd", "integer"), list("p", "Anlamlılık", "pvalue"), list("F", "F (Rao)", "number", 3), list("d2", "sd2", "number", 2), list("pf", "Anlamlılık", "pvalue")),
           list(.a_gm("", 5), .a_gm("Bartlett ki-kare yaklaşımı", 3), .a_gm("Rao F yaklaşımı", 3)),
           footnotes = c("Her satır, o fonksiyon ve sonrakilerin birlikte sıfır korelasyonlu olduğu hipotezini sınar (boyut indirgeme).", sprintf("N = %d.", N)))
    mkc <- function(M, vars) { df <- .d_df(v = vars); for (k in k_) df[[paste0("f", k)]] <- M[, k]; df }
    cc <- c(list(list("v", "Değişken", "text")), lapply(k_, function(k) list(paste0("f", k), as.character(k), "number", 3))); cg <- list(.a_gm("", 1), .a_gm("Kanonik Değişken", m))
    .d_tab(ctx, "std1", "1. Küme Standartlaştırılmış Kanonik Katsayılar", mkc(A, s1), cc, cg, apa = FALSE)
    .d_tab(ctx, "std2", "2. Küme Standartlaştırılmış Kanonik Katsayılar", mkc(B, s2), cc, cg, apa = FALSE)
    .d_tab(ctx, "raw1", "1. Küme Ham (Standartlaştırılmamış) Kanonik Katsayılar", mkc(Araw, s1), cc, cg, apa = FALSE)
    .d_tab(ctx, "raw2", "2. Küme Ham (Standartlaştırılmamış) Kanonik Katsayılar", mkc(Braw, s2), cc, cg, apa = FALSE)
    .d_tab(ctx, "load1", "1. Küme Kanonik Yükler (kendi kanonik değişkenleriyle korelasyon)", mkc(Lx, s1), cc, cg, apa = FALSE)
    .d_tab(ctx, "load2", "2. Küme Kanonik Yükler (kendi kanonik değişkenleriyle korelasyon)", mkc(Ly, s2), cc, cg, apa = FALSE)
    cl1 <- sweep(Lx[, k_, drop = FALSE], 2, r[k_], "*"); cl2 <- sweep(Ly[, k_, drop = FALSE], 2, r[k_], "*")
    .d_tab(ctx, "cross1", "1. Küme Değişkenlerinin 2. Kümenin Kanonik Değişkenleriyle Çapraz Yükleri", mkc(cl1, s1), cc, cg, apa = FALSE)
    .d_tab(ctx, "cross2", "2. Küme Değişkenlerinin 1. Kümenin Kanonik Değişkenleriyle Çapraz Yükleri", mkc(cl2, s2), cc, cg, apa = FALSE)
    pv1 <- colMeans(Lx^2); pv2 <- colMeans(Ly^2)
    rd <- rbind(.d_df(`_group` = "1. Küme", k = k_, pv = pv1, cum = cumsum(pv1), rd = pv1 * r^2, rcum = cumsum(pv1 * r^2)),
                .d_df(`_group` = "2. Küme", k = k_, pv = pv2, cum = cumsum(pv2), rd = pv2 * r^2, rcum = cumsum(pv2 * r^2)))
    .d_tab(ctx, "redundancy", "Artıklık (Redundancy) İndeksleri", rd,
           list(list("k", "Kanonik değişken", "integer"), list("pv", "Kendi kümesinin varyansı: oran", "number", 3), list("cum", "Birikimli", "number", 3), list("rd", "Artıklık (karşı kümece açıklanan)", "number", 3), list("rcum", "Birikimli", "number", 3)),
           footnotes = "Artıklık = kendi kümesinin varyansının kanonik değişkence açıklanan oranı × kanonik R².", apa = FALSE)
    if (do_plot) { U <- scale(X) %*% A[, 1]; V <- scale(Y) %*% B[, 1]; ti <- .d_thin(N)
      .a_plot(ctx, "cv_plot", "1. Kanonik Değişken Çifti", "scatter", list(series = list(list(name = "Gözlemler", x = rders_arr(U[ti]), y = rders_arr(V[ti]))), fit = NULL), xLabel = "1. küme: kanonik değişken 1", yLabel = "2. küme: kanonik değişken 1") }
    nsig <- sum(pk < .05); top1 <- s1[which.max(abs(Lx[, 1]))]; top2 <- s2[which.max(abs(Ly[, 1]))]
    .a_text(ctx, "apa", sprintf("Kanonik korelasyon analizi, %s kümesi ile %s kümesi arasında %d kanonik fonksiyon üretmiştir. Tüm fonksiyonların birlikte testi %s, Wilks Λ = %s, χ²(%d) = %s, %s; birinci kanonik korelasyon Rc = %s (Rc² = %s).",
      paste(s1, collapse = ", "), paste(s2, collapse = ", "), m, if (pk[1] < .05) "anlamlıdır" else "anlamlı değildir", rders_fmt_nolead(Lw[1], 3), as.integer(dfk[1]), rders_fmt(chi[1]), .a_p(pk[1]), rders_fmt_nolead(r[1], 3), rders_fmt_nolead(r[1]^2, 3)))
    .a_text(ctx, "interpretation", paste0(
      sprintf("%d kanonik fonksiyondan %d tanesi %%5 düzeyinde anlamlıdır. ", m, nsig),
      sprintf("Birinci çiftte 1. kümede en yüksek yüklü değişken %s (yük = %s), 2. kümede %s (yük = %s) olduğundan iki küme esas olarak bu değişkenler üzerinden ilişkilidir. ", top1, rders_fmt_nolead(Lx[which.max(abs(Lx[, 1])), 1], 2), top2, rders_fmt_nolead(Ly[which.max(abs(Ly[, 1])), 1], 2)),
      "Kanonik korelasyon, bir kümenin doğrusal bileşiminin diğer kümenin doğrusal bileşimiyle en yüksek korelasyonudur; yükler hangi değişkenlerin bu bileşimleri belirlediğini, artıklık ise bir kümenin diğer kümenin varyansının ne kadarını açıkladığını gösterir. ",
      if (N < 10 * (p + q)) "Gözlem sayısı değişken sayısına göre az (kabaca değişken başına 10 gözlem önerilir); katsayılar kararsız olabilir." else ""))
    saved <- NULL
    if (do_save) { cl <- list(); U <- scale(X) %*% A; V <- scale(Y) %*% B
      for (k in k_) { cl[[length(cl) + 1]] <- .d_saved(sprintf("CV1_%d", k), sprintf("1. küme kanonik değişken %d", k), .d_full(m_$idx, m_$nt, U[, k]))
        cl[[length(cl) + 1]] <- .d_saved(sprintf("CV2_%d", k), sprintf("2. küme kanonik değişken %d", k), .d_full(m_$idx, m_$nt, V[, k])) }
      saved <- list(columns = cl) }
    ctx$code <- .d_cc_code(s1, s2, do_save)
    .a_done(ctx, "cancor", "Kanonik Korelasyon", saved)
  })
}
