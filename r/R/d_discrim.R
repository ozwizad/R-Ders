# Sınıflandır > Ayırma (Diskriminant) Analizi (SPSS DISCRIMINANT; doğrusal, eşit olmayan örneklem büyüklükleri için önsel olasılık seçeneği)

.d_ld_code <- function(gvar, vars, prior, box, loo, save) {
  c("# Doğrusal ayırma (diskriminant) analizi (SPSS: Analiz > Sınıflandır > Ayırma)",
    sprintf("grup <- %s; vars <- %s", .a_dv(gvar), .a_vec(vars)),
    "d <- na.omit(data.frame(grup = factor(grup), data[, vars]))",
    "g <- d$grup; X <- as.matrix(d[, vars]); N <- nrow(X); G <- nlevels(g); p <- ncol(X)",
    "m <- apply(X, 2, function(v) tapply(v, g, mean))      # grup ortalamaları (G x p)",
    "gm <- colMeans(X)                                     # genel ortalama",
    "W <- Reduce(`+`, lapply(levels(g), function(h) crossprod(scale(X[g == h, , drop = FALSE], scale = FALSE))))   # grup içi SSCP",
    "B <- crossprod(sqrt(as.numeric(table(g))) * sweep(m, 2, gm))   # gruplar arası SSCP",
    "Sp <- W / (N - G)                                     # birleştirilmiş grup içi kovaryans",
    "# Grup ortalamalarının eşitliği: Wilks lambda ve F (değişken başına)",
    "lam <- diag(W) / (diag(W) + diag(B)); Fv <- (1 - lam) / lam * (N - G) / (G - 1)",
    "cbind(lam, Fv, p = pf(Fv, G - 1, N - G, lower.tail = FALSE))",
    "# Kanonik ayırma fonksiyonları: W^-1 B özdeğer problemi",
    "R <- chol(W); K <- t(solve(R)) %*% B %*% solve(R); e <- eigen(K, symmetric = TRUE)",
    "nf <- min(G - 1, p); ozdeger <- e$values[1:nf]",
    "A <- solve(R, e$vectors[, 1:nf, drop = FALSE]) * sqrt(N - G)   # ham katsayılar (grup içi varyans = 1)",
    "kanonik_r <- sqrt(ozdeger / (1 + ozdeger))             # kanonik korelasyon",
    "std_kat <- A * sqrt(diag(Sp))                          # standartlaştırılmış katsayılar",
    "yapi <- (Sp %*% A) / sqrt(diag(Sp))                    # yapı matrisi (grup içi korelasyonlar)",
    "skor <- sweep(X, 2, gm) %*% A                          # ayırma skorları",
    "# Wilks lambda testi: fonksiyonlar 1..nf, 2..nf, ...",
    "L <- rev(cumprod(rev(1 / (1 + ozdeger)))); chi <- -(N - 1 - (p + G) / 2) * log(L)",
    "cbind(L, chi, sd = (p - 0:(nf - 1)) * (G - 1 - 0:(nf - 1)), p = pchisq(chi, (p - 0:(nf - 1)) * (G - 1 - 0:(nf - 1)), lower.tail = FALSE))",
    if (box) c("# Box M testi (kovaryans matrislerinin eşitliği)",
      "S <- lapply(levels(g), function(h) cov(X[g == h, , drop = FALSE])); ni <- as.numeric(table(g))",
      "M <- (N - G) * determinant(Sp)$modulus - sum((ni - 1) * sapply(S, function(s) determinant(s)$modulus))",
      "c1 <- (sum(1 / (ni - 1)) - 1 / (N - G)) * (2 * p^2 + 3 * p - 1) / (6 * (p + 1) * (G - 1))",
      "pchisq(M * (1 - c1), (G - 1) * p * (p + 1) / 2, lower.tail = FALSE)   # ki-kare yaklaşımı") else NULL,
    sprintf("onsel <- %s", if (prior == "equal") "rep(1 / G, G)                                   # eşit önsel olasılık" else "as.numeric(table(g)) / N                       # önsel olasılık = grup büyüklüğü oranı"),
    "# Fisher sınıflandırma fonksiyonları: katsayı = Sp^-1 m, sabit = -0.5 m' Sp^-1 m + ln(önsel)",
    "Ci <- solve(Sp, t(m)); sabit <- -0.5 * colSums(t(m) * Ci) + log(onsel)",
    "fs <- X %*% Ci + rep(sabit, each = N)                  # her grup için sınıflandırma skoru",
    "tahmin <- levels(g)[max.col(fs)]",
    "table(gercek = g, tahmin = factor(tahmin, levels(g)))   # sınıflandırma sonuçları",
    "mean(tahmin == g)                                      # doğru sınıflandırma oranı",
    if (loo) c("# Çapraz geçerlilik (leave-one-out): her gözlem kendisi dışlanarak türetilen fonksiyonla sınıflandırılır",
      "cv <- character(N)",
      "for (i in 1:N) { h <- as.integer(g[i]); ni <- as.numeric(table(g)); mi <- m; mi[h, ] <- (ni[h] * m[h, ] - X[i, ]) / (ni[h] - 1)",
      "  Wi <- W - ni[h] / (ni[h] - 1) * tcrossprod(X[i, ] - m[h, ]); Si <- Wi / (N - 1 - G); ni[h] <- ni[h] - 1",
      "  Cj <- solve(Si, t(mi)); sj <- -0.5 * colSums(t(mi) * Cj) + log(onsel)",
      "  cv[i] <- levels(g)[which.max(drop(X[i, ] %*% Cj) + sj)] }",
      "table(gercek = g, tahmin = factor(cv, levels(g))); mean(cv == g)") else NULL,
    if (length(save)) "# tahmin = öngörülen grup, skor = ayırma skorları (veriye eklemek için data$tahmin <- ...)" else NULL)
}

# Leave-one-out sınıflandırma (Fisher fonksiyonlarıyla)
.d_ld_loo <- function(X, gi, W, m, ni, N, G, prior) {
  cv <- integer(nrow(X))
  for (i in seq_len(nrow(X))) {
    h <- gi[i]; nn <- ni; mi <- m; mi[h, ] <- (ni[h] * m[h, ] - X[i, ]) / (ni[h] - 1)
    Wi <- W - ni[h] / (ni[h] - 1) * tcrossprod(X[i, ] - m[h, ]); Si <- Wi / (N - 1 - G)
    Cj <- tryCatch(solve(Si, t(mi)), error = function(e) NULL)
    if (is.null(Cj)) { cv[i] <- NA_integer_; next }
    sj <- -0.5 * colSums(t(mi) * Cj) + log(prior)
    cv[i] <- which.max(drop(X[i, ] %*% Cj) + sj)
  }
  cv
}

# Box M (SPSS biçimi: ki-kare yok, F yaklaşımı) ; dönüş: M, F, df1, df2, p
.d_boxm <- function(Slist, ni, Sp, N, G, p) {
  ld <- function(S) as.numeric(determinant(S, logarithm = TRUE)$modulus)
  M <- (N - G) * ld(Sp) - sum((ni - 1) * vapply(Slist, ld, 0))
  c1 <- (sum(1 / (ni - 1)) - 1 / (N - G)) * (2 * p^2 + 3 * p - 1) / (6 * (p + 1) * (G - 1))
  c2 <- (sum(1 / (ni - 1)^2) - 1 / (N - G)^2) * (p - 1) * (p + 2) / (6 * (G - 1))
  df1 <- (G - 1) * p * (p + 1) / 2; df2 <- (df1 + 2) / abs(c2 - c1^2)
  Fv <- if (c2 > c1^2) { a <- df1 / (1 - c1 - df1 / df2); M / a } else { b <- df2 / (1 - c1 + 2 / df2); df2 * M / (df1 * (b - M)) }
  list(M = M, F = Fv, df1 = df1, df2 = df2, p = .d_pf(Fv, df1, df2),
       chi = M * (1 - c1), chidf = df1, chip = .d_pchi(M * (1 - c1), df1))
}

rders_discrim <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    gv <- .a_slot(data, opts, "group", min = 1, max = 1, label = "Gruplama Değişkeni")
    vars <- .a_slot(data, opts, "vars", min = 1, max = 30, numeric = TRUE, label = "Bağımsız Değişkenler")
    if (gv %in% vars) rders_stop("BAD_OPTION", "Gruplama değişkeni aynı zamanda bağımsız değişken olamaz.", message = "duplicate variables")
    prior <- .a_enum(opts, "prior", "equal", c("equal", "size")); do_box <- .a_bool(opts, "box", TRUE)
    do_fisher <- .a_bool(opts, "fisher", TRUE); do_loo <- .a_bool(opts, "loo", TRUE); do_gs <- .a_bool(opts, "group_stats", TRUE)
    do_unstd <- .a_bool(opts, "unstd", TRUE); do_plot <- .a_bool(opts, "plot", TRUE)
    save <- .a_multi(opts, "save", character(), c("pred", "scores", "probs"))
    ctx <- .a_ctx()
    ok <- stats::complete.cases(data[, vars, drop = FALSE]) & !is.na(data[[gv]])
    .a_na_warn(ctx, sum(!ok), "Ayırma analizi")
    idx <- which(ok); X <- do.call(cbind, lapply(vars, function(v) as.numeric(data[[v]][idx]))); colnames(X) <- vars
    g <- .a_factor(data[[gv]][idx]); lev <- levels(g); G <- length(lev); N <- nrow(X); p <- length(vars)
    if (G < 2) rders_stop("TOO_FEW_OBS", "Ayırma analizi için gruplama değişkeninin en az 2 grubu olmalı.", fix = sprintf("table(%s)", .a_dv(gv)), message = "need two groups")
    ni <- as.numeric(table(g)); gi <- as.integer(g)
    if (any(ni < 2)) rders_stop("TOO_FEW_OBS", sprintf("Her grupta en az 2 gözlem gerekir; yetersiz grup: %s.", paste(lev[ni < 2], collapse = ", ")), message = "group with < 2 cases")
    if (N - G <= p) rders_stop("TOO_FEW_OBS", sprintf("Gözlem sayısı (%d) grup sayısı + değişken sayısından (%d) fazla olmalı.", N, G + p), message = "too few observations")
    m <- do.call(rbind, lapply(seq_len(G), function(j) colMeans(X[gi == j, , drop = FALSE]))); gm <- colMeans(X)
    W <- Reduce(`+`, lapply(seq_len(G), function(j) crossprod(sweep(X[gi == j, , drop = FALSE], 2, m[j, ]))))
    Bm <- crossprod(sqrt(ni) * sweep(m, 2, gm)); Tm <- W + Bm; Sp <- W / (N - G)
    csd <- vars[diag(W) < 1e-12]
    if (length(csd)) rders_stop("CONSTANT", sprintf("Grup içinde hiç değişmeyen değişken(ler): %s. Bunları çıkarın.", paste(csd, collapse = ", ")), message = "zero within-group variance")
    Rw <- tryCatch(chol(W), error = function(e) rders_stop("SINGULAR_FIT", "Grup içi kovaryans matrisi tekil: bazı değişkenler diğerlerinin doğrusal bileşimi. Birbirinin kopyası ya da toplamı olan değişkenleri çıkarın.", fix = "round(cor(data[vars], use = 'complete.obs'), 2)", message = "system is computationally singular"))
    Ri <- solve(Rw); e <- eigen(t(Ri) %*% Bm %*% Ri, symmetric = TRUE)
    nf <- min(G - 1, p); lam <- pmax(e$values[seq_len(nf)], 0)
    A <- Ri %*% e$vectors[, seq_len(nf), drop = FALSE] * sqrt(N - G)
    Sd <- sqrt(diag(Sp)); Std <- A * Sd
    for (j in seq_len(nf)) if (Std[which.max(abs(Std[, j])), j] < 0) { A[, j] <- -A[, j]; Std[, j] <- -Std[, j] }
    cons <- -colSums(A * gm); cr <- sqrt(lam / (1 + lam))
    Struct <- (Sp %*% A) / Sd
    Sc <- sweep(X, 2, gm) %*% A; cent <- sweep(m, 2, gm) %*% A
    pri <- if (prior == "equal") rep(1 / G, G) else ni / N
    Ci <- solve(Sp, t(m)); fcon <- -0.5 * colSums(t(m) * Ci) + log(pri)
    fs <- X %*% Ci + rep(fcon, each = N); pred <- max.col(fs, ties.method = "first")
    post <- exp(fs - apply(fs, 1, max)); post <- post / rowSums(post)
    cv <- if (do_loo) .d_ld_loo(X, gi, W, m, ni, N, G, pri) else NULL
    gn <- lev
    .a_heading(ctx, "Ayırma (Diskriminant) Analizi")
    .d_tab(ctx, "case_summary", "Analiz Durum İşleme Özeti", .d_df(a = c("Geçerli", "Dışlanan: eksik ya da kodsuz grup", "Toplam"), n = c(N, nrow(data) - N, nrow(data))),
           list(list("a", "", "text"), list("n", "N", "integer")), apa = FALSE)
    if (do_gs) {
      gdf <- do.call(rbind, lapply(c(seq_len(G), 0L), function(j) {
        sel <- if (j == 0L) rep(TRUE, N) else gi == j; Xs <- X[sel, , drop = FALSE]
        .d_df(`_group` = if (j == 0L) "Toplam" else gn[j], v = vars, mean = colMeans(Xs), sd = apply(Xs, 2, stats::sd), n = sum(sel), w = sum(sel)) }))
      .d_tab(ctx, "group_stats", "Grup İstatistikleri", gdf,
             list(list("v", "Değişken", "text"), list("mean", "Ortalama"), list("sd", "Std. Sapma"), list("n", "Geçerli N (listwise)", "integer"), list("w", "Ağırlıklı", "integer")), apa = FALSE)
    }
    wl <- diag(W) / diag(Tm); Fv <- (1 - wl) / wl * (N - G) / (G - 1)
    .d_tab(ctx, "equality", "Grup Ortalamalarının Eşitliğine İlişkin Testler", .d_df(v = vars, lam = wl, F = Fv, d1 = G - 1, d2 = N - G, p = .d_pf(Fv, G - 1, N - G)),
           list(list("v", "Değişken", "text"), list("lam", "Wilks Lambda", "number", 3), list("F", "F", "number", 3), list("d1", "sd1", "integer"), list("d2", "sd2", "integer"), list("p", "Anlamlılık", "pvalue")))
    bx <- NULL
    if (do_box) {
      Sl <- lapply(seq_len(G), function(j) stats::cov(X[gi == j, , drop = FALSE]))
      if (any(ni - 1 < p)) .a_warn(ctx, "BOXM_SKIPPED", "Box M testi için her grupta gözlem sayısı değişken sayısından fazla olmalı; test atlandı.")
      else {
        lds <- vapply(Sl, function(S) as.numeric(determinant(S, logarithm = TRUE)$modulus), 0)
        if (any(!is.finite(lds))) .a_warn(ctx, "BOXM_SKIPPED", "Bir grubun kovaryans matrisi tekil; Box M testi atlandı.")
        else {
          bx <- .d_boxm(Sl, ni, Sp, N, G, p)
          ldp <- as.numeric(determinant(Sp, logarithm = TRUE)$modulus)
          .d_tab(ctx, "logdet", "Log Determinantlar", .d_df(g = c(gn, "Birleştirilmiş grup içi"), r = c(rep(p, G), p), ld = c(lds, ldp)),
                 list(list("g", "Grup", "text"), list("r", "Kıdem (rank)", "integer"), list("ld", "Log Determinant", "number", 3)),
                 footnotes = "Üretilen kıdem ve log determinantlar grup kovaryans matrislerinin kıdemi ve doğal log determinantıdır.", apa = FALSE)
          .d_tab(ctx, "boxm", "Box M Testi Sonuçları", .d_df(m = bx$M, F = bx$F, d1 = bx$df1, d2 = bx$df2, p = bx$p),
                 list(list("m", "Box M", "number", 3), list("F", "F (yaklaşık)", "number", 3), list("d1", "sd1", "integer"), list("d2", "sd2", "number", 1), list("p", "Anlamlılık", "pvalue")),
                 footnotes = "Eşit nüfus kovaryans matrisleri boş hipotezini sınar.")
        }
      }
    }
    pc <- 100 * lam / sum(lam)
    .d_tab(ctx, "eigen", "Özdeğerler", .d_df(f = seq_len(nf), ev = lam, pct = pc, cum = cumsum(pc), cr = cr),
           list(list("f", "Fonksiyon", "integer"), list("ev", "Özdeğer", "number", 3), list("pct", "Varyansın %'si", "percent", 1), list("cum", "Kümülatif %", "percent", 1), list("cr", "Kanonik Korelasyon", "number", 3)),
           footnotes = sprintf("Analizde ilk %d kanonik ayırma fonksiyonu kullanıldı.", nf))
    Lw <- rev(cumprod(rev(1 / (1 + lam)))); dfw <- (p - (seq_len(nf) - 1)) * (G - seq_len(nf)); chi <- -(N - 1 - (p + G) / 2) * log(Lw)
    wt_lbl <- vapply(seq_len(nf), function(j) if (j == nf) as.character(j) else paste(j, "-", nf), "")
    .d_tab(ctx, "wilks", "Wilks Lambda", .d_df(t = paste(wt_lbl, "fonksiyon(lar)"), lam = Lw, chi = chi, df = dfw, p = .d_pchi(chi, dfw)),
           list(list("t", "Fonksiyon testi", "text"), list("lam", "Wilks Lambda", "number", 3), list("chi", "Ki-kare", "number", 3), list("df", "sd", "integer"), list("p", "Anlamlılık", "pvalue")))
    fcols <- function(pre) lapply(seq_len(nf), function(j) list(paste0("f", j), as.character(j), "number", 3))
    mkmat <- function(M, first = vars) { df <- .d_df(v = first); for (j in seq_len(nf)) df[[paste0("f", j)]] <- M[, j]; df }
    fgrp <- list(.a_gm("", 1), .a_gm("Fonksiyon", nf))
    .d_tab(ctx, "std_coef", "Standartlaştırılmış Kanonik Ayırma Fonksiyonu Katsayıları", mkmat(Std), c(list(list("v", "Değişken", "text")), fcols()), fgrp, apa = FALSE)
    so <- order(apply(abs(Struct), 1, which.max), -apply(abs(Struct), 1, max))
    .d_tab(ctx, "structure", "Yapı Matrisi", mkmat(Struct[so, , drop = FALSE], vars[so]), c(list(list("v", "Değişken", "text")), fcols()), fgrp,
           footnotes = "Birleştirilmiş grup içi korelasyonlar: değişkenler ile standartlaştırılmış kanonik ayırma fonksiyonları arasında. Değişkenler en büyük mutlak korelasyonun olduğu fonksiyona göre sıralanmıştır.", apa = FALSE)
    if (do_unstd) {
      uc <- mkmat(rbind(A, "(Sabit)" = cons), c(vars, "(Sabit)"))
      .d_tab(ctx, "unstd_coef", "Kanonik Ayırma Fonksiyonu Katsayıları (standartlaştırılmamış)", uc, c(list(list("v", "Değişken", "text")), fcols()), fgrp, apa = FALSE)
    }
    cdf <- .d_df(g = gn); for (j in seq_len(nf)) cdf[[paste0("f", j)]] <- cent[, j]
    .d_tab(ctx, "centroids", "Grup Ağırlık Merkezlerindeki Fonksiyonlar", cdf, c(list(list("g", "Grup", "text")), fcols()), fgrp,
           footnotes = "Grup ortalamalarında hesaplanan standartlaştırılmamış kanonik ayırma fonksiyonları.", apa = FALSE)
    .d_tab(ctx, "priors", "Grupların Önsel Olasılıkları", .d_df(g = c(gn, "Toplam"), pr = c(pri, 1), n = c(ni, N), w = c(ni, N)),
           list(list("g", "Grup", "text"), list("pr", "Önsel", "number", 3), list("n", "Analizde kullanılan gözlem: Ağırlıksız", "integer"), list("w", "Ağırlıklı", "integer")), apa = FALSE)
    if (do_fisher) {
      fd <- .d_df(v = c(vars, "(Sabit)")); for (j in seq_len(G)) fd[[paste0("g", j)]] <- c(Ci[, j], fcon[j])
      .d_tab(ctx, "fisher", "Sınıflandırma Fonksiyonu Katsayıları (Fisher)", fd,
             c(list(list("v", "Değişken", "text")), lapply(seq_len(G), function(j) list(paste0("g", j), gn[j], "number", 3))), list(.a_gm("", 1), .a_gm("Grup", G)),
             footnotes = "Fisher'ın doğrusal ayırma fonksiyonları. Sabit terim ln(önsel olasılık) içerir.", apa = FALSE)
    }
    # sınıflandırma sonuçları
    cls_rows <- function(pr, lab, valid = rep(TRUE, N)) {
      tb <- table(factor(gi[valid], 1:G), factor(pr[valid], 1:G)); tot <- rowSums(tb)
      cnt <- cbind(tb, Toplam = tot); pct <- 100 * cnt / tot
      mk <- function(M, grp) { df <- .d_df(`_group` = grp, g = gn); for (j in seq_len(G)) df[[paste0("p", j)]] <- M[, j]; df$tot <- M[, G + 1]; df }
      list(mk(cnt, paste(lab, "- Sayı")), mk(pct, paste(lab, "- %")), hit = sum(diag(tb)) / sum(tb))
    }
    c1 <- cls_rows(pred, "Orijinal"); hit <- c1$hit
    cdfall <- rbind(c1[[1]], c1[[2]]); hit_cv <- NA_real_; foot <- sprintf("a. Orijinal gruplanmış gözlemlerin %%%s'i doğru sınıflandırıldı.", rders_fmt(100 * hit, 1))
    if (do_loo) {
      okcv <- !is.na(cv); c2 <- cls_rows(cv, "Çapraz geçerlilik", okcv); hit_cv <- c2$hit
      cdfall <- rbind(cdfall, c2[[1]], c2[[2]])
      foot <- c(foot, "b. Çapraz geçerlilik yalnızca analizdeki gözlemler için yapılır. Çapraz geçerlilikte her gözlem, o gözlem dışındaki tüm gözlemlerden türetilen fonksiyonlarla sınıflandırılır.",
                sprintf("c. Çapraz geçerli gruplanmış gözlemlerin %%%s'i doğru sınıflandırıldı.", rders_fmt(100 * hit_cv, 1)))
    }
    rows <- rders_df_rows(cdfall)
    for (i in seq_along(rows)) if (grepl("- %$", rows[[i]]$`_group`)) rows[[i]]$`_digits` <- 1L
    cspecs <- c(list(list("g", "Gerçek Grup", "text")), lapply(seq_len(G), function(j) list(paste0("p", j), gn[j], "number", 0)), list(list("tot", "Toplam", "number", 0)))
    cols <- lapply(cspecs, function(s) .a_c(s[[1]], s[[2]], s[[3]], s[[4]]))
    .a_table(ctx, "classification", "Sınıflandırma Sonuçları", rows, cols, groups = list(.a_gm("", 1), .a_gm("Öngörülen Grup Üyeliği", G), .a_gm("", 1)), footnotes = foot)
    if (do_plot && nf >= 2) {
      ti <- .d_thin(N)
      ser <- lapply(seq_len(G), function(j) { w <- intersect(which(gi == j), ti); list(name = gn[j], x = rders_arr(Sc[w, 1]), y = rders_arr(Sc[w, 2])) })
      .a_plot(ctx, "scores_plot", "Kanonik Ayırma Fonksiyonları", "scatter", list(series = ser, fit = NULL), xLabel = "Fonksiyon 1", yLabel = "Fonksiyon 2")
    }
    chance <- sum(pri^2); wsig <- .d_pchi(chi[1], dfw[1])
    .a_text(ctx, "apa", sprintf("Doğrusal ayırma analizi, %s gruplarını %d değişkenle (%s) ayırmada %s bir model ortaya koymuştur, Wilks Λ = %s, χ²(%d, N = %d) = %s, %s. İlk fonksiyon varyansın %%%s'ini açıklamış (kanonik r = %s). Gözlemlerin %%%s'i doğru sınıflandırılmıştır%s.",
      gv, p, paste(vars, collapse = ", "), if (wsig < .05) "anlamlı" else "anlamlı olmayan", rders_fmt_nolead(Lw[1], 3), as.integer(dfw[1]), N, rders_fmt(chi[1]), .a_p(wsig),
      rders_fmt(pc[1], 1), rders_fmt_nolead(cr[1], 3), rders_fmt(100 * hit, 1),
      if (do_loo) sprintf(" (çapraz geçerlilikte %%%s)", rders_fmt(100 * hit_cv, 1)) else ""))
    best <- vars[which.max(abs(Std[, 1]))]
    .a_text(ctx, "interpretation", paste0(
      sprintf("Wilks Lambda testi grupların ortalama vektörlerinin farklı olup olmadığını sınar: p %s, yani %s. ", rders_fmt_p(wsig), if (wsig < .05) "gruplar ayırma fonksiyonlarıyla anlamlı biçimde ayrışıyor" else "gruplar bu değişkenlerle anlamlı biçimde ayrışmıyor"),
      sprintf("Birinci fonksiyonda en büyük standartlaştırılmış katsayı %s değişkenindedir: grupları ayırmaya en çok bu değişken katkı verir. ", best),
      sprintf("Sınıflandırmada doğru oranı %%%s; şans düzeyi (önsel olasılıkların kareleri toplamı) yaklaşık %%%s. ", rders_fmt(100 * hit, 1), rders_fmt(100 * chance, 1)),
      if (do_loo) sprintf("Çapraz geçerlilik oranı (%%%s) kendi verisine uydurulan orandan daha gerçekçidir. ", rders_fmt(100 * hit_cv, 1)) else "",
      if (!is.null(bx) && bx$p < .05) "Box M testi anlamlı: grupların kovaryans matrisleri eşit değil, doğrusal ayırma varsayımı ihlal edilmiş olabilir (özellikle gruplar eşit büyüklükte değilse). " else if (!is.null(bx)) "Box M testi anlamlı değil: kovaryans matrislerinin eşitliği varsayımı makul. " else ""))
    saved <- NULL
    if (length(save)) { cols_ <- list()
      if ("pred" %in% save) cols_[[length(cols_) + 1]] <- .d_saved("DIS_1", "Öngörülen grup (ayırma)", .d_full(idx, nrow(data), pred), "nominal")
      if ("scores" %in% save) for (j in seq_len(nf)) cols_[[length(cols_) + 1]] <- .d_saved(sprintf("DIS1_%d", j), sprintf("Ayırma skoru, fonksiyon %d", j), .d_full(idx, nrow(data), Sc[, j]))
      if ("probs" %in% save) for (j in seq_len(G)) cols_[[length(cols_) + 1]] <- .d_saved(sprintf("DIS_P%d", j), sprintf("Sonsal olasılık: %s", gn[j]), .d_full(idx, nrow(data), post[, j]))
      saved <- list(columns = cols_) }
    ctx$code <- .d_ld_code(gv, vars, prior, do_box, do_loo, save)
    .a_done(ctx, "discrim", "Ayırma (Diskriminant) Analizi", saved)
  })
}
