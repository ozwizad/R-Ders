# Tekrarlı Ölçümler ANOVA (SPSS: Analyze > General Linear Model > Repeated Measures)
# Ortonormal kontrastlar + çok değişkenli regresyon: tek (denek içi) faktör, isteğe bağlı denekler arası faktör.

# Çok değişkenli test istatistikleri: H, E matrisleri, hipotez sd (q), hata sd (v), p = ölçüm boyutu
.a_mv_stats <- function(H, E, q, v) {
  p <- ncol(E); s <- min(p, q)
  lam <- Re(eigen(solve(E, H), only.values = TRUE)$values); lam <- sort(pmax(lam, 0), decreasing = TRUE)[seq_len(s)]
  mm <- (abs(p - q) - 1) / 2; nn <- (v - p - 1) / 2
  pil <- sum(lam / (1 + lam)); wil <- prod(1 / (1 + lam)); hot <- sum(lam); roy <- lam[1]
  Fp <- (2 * nn + s + 1) / (2 * mm + s + 1) * pil / (s - pil); d1p <- s * (2 * mm + s + 1); d2p <- s * (2 * nn + s + 1)
  r <- v - (p - q + 1) / 2; u <- (p * q - 2) / 4; tt <- if (p^2 + q^2 - 5 > 0) sqrt((p^2 * q^2 - 4) / (p^2 + q^2 - 5)) else 1
  d1w <- p * q; d2w <- r * tt - 2 * u; w1 <- wil^(1 / tt); Fw <- (1 - w1) / w1 * d2w / d1w
  d2h <- 2 * (s * nn + 1); d1h <- s * (2 * mm + s + 1); Fh <- d2h * hot / (s^2 * (2 * mm + s + 1))
  d1r <- max(p, q); d2r <- v - d1r + q; Fr <- roy * d2r / d1r
  pf_ <- function(F, a, b) stats::pf(F, a, b, lower.tail = FALSE)
  list(pillai = c(pil, Fp, d1p, d2p, pf_(Fp, d1p, d2p), pil / s),
       wilks = c(wil, Fw, d1w, d2w, pf_(Fw, d1w, d2w), 1 - wil^(1 / s)),
       hotelling = c(hot, Fh, d1h, d2h, pf_(Fh, d1h, d2h), hot / (hot + s)),
       roy = c(roy, Fr, d1r, d2r, pf_(Fr, d1r, d2r), roy / (1 + roy)))
}

rders_anova_rm <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    wv <- .a_slot(data, opts, "within", min = 2, max = 20, numeric = TRUE, label = "Denek İçi Değişkenler")
    bv <- .a_slot_opt(data, opts, "between", min = 0, max = 1, label = "Denekler Arası Faktör")
    fname <- as.character(rders_opt(opts, "factor_name", "zaman"))[1]; if (is.na(fname) || !nzchar(trimws(fname))) fname <- "zaman"
    do_desc <- .a_bool(opts, "descriptives", TRUE); do_sph <- .a_bool(opts, "sphericity", TRUE); do_eff <- .a_bool(opts, "effect", TRUE)
    pw <- .a_enum(opts, "pairwise", "bonferroni", c("none", "lsd", "bonferroni", "sidak")); do_prof <- .a_bool(opts, "profile_plot", TRUE)
    if (anyDuplicated(c(wv, bv))) rders_stop("BAD_OPTION", "Denek içi değişkenler ve denekler arası faktör farklı olmalı.", message = "duplicate variables")
    ctx <- .a_ctx(); .a_heading(ctx, paste0("Tekrarlı Ölçümler ANOVA: ", fname))
    cc <- .a_cc(data, c(wv, bv)); .a_na_warn(ctx, sum(!cc), "Tekrarlı ölçümler (liste bazında dışlama)")
    d <- data[cc, , drop = FALSE]; n <- nrow(d); k <- length(wv); p <- k - 1
    Y <- as.matrix(d[, wv, drop = FALSE]); storage.mode(Y) <- "double"
    g <- if (length(bv)) .a_factor(d[[bv]]) else NULL; G <- if (length(bv)) nlevels(g) else 1
    if (length(bv) && G < 2) rders_stop("TOO_FEW_OBS", sprintf("'%s' faktörünün (eksik veri çıkarıldıktan sonra) en az 2 düzeyi olmalı.", bv), message = "need 2 levels")
    .a_need_n(n, G + 2, "Tekrarlı ölçümler ANOVA")
    X <- if (length(bv)) stats::model.matrix(~g, contrasts.arg = list(g = "contr.sum")) else matrix(1, n, 1)
    dfE <- n - ncol(X); XtXi <- solve(crossprod(X))
    C <- stats::contr.poly(k)                      # k x (k-1) ortonormal, sabitlere dik
    Z <- Y %*% C
    fitm <- function(M) { B <- XtXi %*% crossprod(X, M); R <- M - X %*% B; list(B = B, E = crossprod(R)) }
    fz <- fitm(Z); fy <- fitm(Y)
    hmat <- function(rows) { Lb <- fz$B[rows, , drop = FALSE]; Lm <- XtXi[rows, rows, drop = FALSE]; crossprod(Lb, solve(Lm, Lb)) }
    Hw <- hmat(1); Hi <- if (length(bv)) hmat(2:G) else NULL
    Ez <- fz$E; Sig <- Ez / dfE
    # epsilon
    trS <- sum(diag(Sig)); gg <- min(1, trS^2 / (p * sum(Sig * Sig))); lb <- 1 / p
    hf <- min(1, ((n - G + 1) * p * gg - 2) / (p * ((n - G) - p * gg))); if (!is.finite(hf)) hf <- NA_real_
    W <- NA_real_; mchi <- NA_real_; mdf <- NA_real_; mp <- NA_real_
    if (p >= 2) { W <- exp(as.numeric(determinant(Sig, logarithm = TRUE)$modulus) - p * log(trS / p))
      mchi <- -(dfE - (2 * p^2 + p + 2) / (6 * p)) * log(W); mdf <- p * (p + 1) / 2 - 1; mp <- stats::pchisq(mchi, mdf, lower.tail = FALSE) }
    # --- denek içi faktörler
    .a_table(ctx, "rm_within", "Denek İçi Faktörler", lapply(seq_len(k), function(i) list(level = i, variable = wv[i])),
             list(.a_c("level", fname, "integer"), .a_c("variable", "Bağımlı değişken", "text")))
    if (length(bv)) { tb <- table(g); .a_table(ctx, "rm_between", "Denekler Arası Faktörler",
      lapply(names(tb), function(l) list(factor = if (l == names(tb)[1]) bv else "", level = l, n = as.integer(tb[[l]]))),
      list(.a_c("factor", "Faktör", "text"), .a_c("level", "Düzey", "text"), .a_c("n", "N", "integer"))) }
    if (do_desc) {
      rows <- list()
      for (i in seq_len(k)) {
        if (length(bv)) { for (l in levels(g)) { x <- Y[g == l, i]; rows[[length(rows) + 1L]] <- list(var = wv[i], grp = l, mean = mean(x), sd = if (length(x) > 1) sd(x) else NA_real_, n = length(x)) }
          rows[[length(rows) + 1L]] <- list(var = wv[i], grp = "Toplam", mean = mean(Y[, i]), sd = sd(Y[, i]), n = n, `_bold` = TRUE)
        } else rows[[length(rows) + 1L]] <- list(var = wv[i], mean = mean(Y[, i]), sd = sd(Y[, i]), n = n)
      }
      .a_table(ctx, "rm_desc", "Betimsel İstatistikler", rows, c(list(.a_c("var", "Ölçüm", "text")), if (length(bv)) list(.a_c("grp", bv, "text")), list(.a_c("mean", "Ortalama"), .a_c("sd", "Std. sapma"), .a_c("n", "N", "integer"))))
    }
    # --- çok değişkenli testler
    effs <- list(list(name = fname, H = Hw, q = 1))
    if (length(bv)) effs[[2]] <- list(name = paste0(fname, " * ", bv), H = Hi, q = G - 1)
    mvrows <- list(); mvres <- list()
    tnames <- c(pillai = "Pillai izi", wilks = "Wilks lambda", hotelling = "Hotelling izi", roy = "Roy'un en büyük kökü")
    for (e in effs) { mv <- .a_mv_stats(e$H, Ez, e$q, dfE); mvres[[e$name]] <- mv
      for (tn in names(tnames)) mvrows[[length(mvrows) + 1L]] <- list(test = tnames[[tn]], value = mv[[tn]][1], f = mv[[tn]][2], df1 = mv[[tn]][3], df2 = mv[[tn]][4], p = mv[[tn]][5], peta = mv[[tn]][6], `_group` = e$name) }
    .a_table(ctx, "rm_mv", "Çok Değişkenli Testler (a)", mvrows,
      list(.a_c("test", "", "text"), .a_c("value", "Değer", "number", 3), .a_c("f", "F", "number", 3, italic = TRUE), .a_c("df1", "Hipotez sd", "number", 3), .a_c("df2", "Hata sd", "number", 3), .a_c("p", "Sig.", "pvalue", bounded = TRUE), .a_c("peta", "Kısmi eta kare", "number", 3, bounded = TRUE)),
      footnotes = c(paste0("a. Tasarım: Kesişim", if (length(bv)) paste0(" + ", bv) else "", "; denek içi tasarım: ", fname),
                    "Pillai, Wilks ve Hotelling için kesin F; Roy için F bir üst sınırdır (anlamlılık alt sınırdır)."))
    # --- küresellik
    items <- list()
    if (p >= 2 && do_sph) {
      .a_table(ctx, "rm_mauchly", "Mauchly Küresellik Testi (a)", list(list(effect = fname, w = W, chi = mchi, df = mdf, p = mp, gg = gg, hf = hf, lb = lb)),
        list(.a_c("effect", "Denek içi etki", "text"), .a_c("w", "Mauchly W", "number", 3), .a_c("chi", "Yaklaşık ki-kare", "number", 3), .a_c("df", "sd", "integer"), .a_c("p", "Sig.", "pvalue", bounded = TRUE),
             .a_c("gg", "Greenhouse-Geisser", "number", 3, bounded = TRUE), .a_c("hf", "Huynh-Feldt", "number", 3, bounded = TRUE), .a_c("lb", "Alt sınır", "number", 3, bounded = TRUE)),
        groups = list(.a_gm("", 5), .a_gm("Epsilon (b)", 3)),
        footnotes = c("a. Ortonormalleştirilmiş dönüştürülmüş bağımlı değişkenin hata kovaryans matrisinin birim matrisle orantılı olduğu boş hipotezini sınar.",
                      "b. Ortalamanın serbestlik derecelerini düzeltmek için kullanılabilir. Düzeltilmiş testler Denek İçi Etkilerin Testleri tablosunda verilir.",
                      "Huynh-Feldt epsilonu Lecoutre düzeltmesiyle hesaplanmıştır (SPSS gibi)."))
      items[[1]] <- .a_item(paste0("Küresellik (Mauchly): ", fname), W, mp, mp >= .05, if (mp >= .05) "Küresellik varsayımı reddedilmedi; 'Küresellik varsayıldı' satırı kullanılabilir." else sprintf("Küresellik ihlal edildi; Greenhouse-Geisser (ε = %s) düzeltmeli satırı kullanın.", .a_fmtb(gg, 3)))
    } else if (p < 2) .a_warn(ctx, "SPHERICITY_NA", "Yalnızca iki ölçüm olduğundan küresellik varsayımı geçerli değildir (Mauchly testi hesaplanmadı).")
    # --- denek içi etkilerin testleri
    sse <- sum(diag(Ez)); dferr <- dfE * p
    wrows <- list()
    add_eff <- function(name, ssh, dfh, errname) {
      corr <- if (p >= 2 && do_sph) list(c("Küresellik varsayıldı", 1), c("Greenhouse-Geisser", gg), c("Huynh-Feldt", hf), c("Alt sınır", lb)) else list(c("Küresellik varsayıldı", 1))
      for (cr in corr) { e_ <- as.numeric(cr[2]); d1 <- dfh * e_; d2 <- dferr * e_; Fv <- (ssh / d1) / (sse / d2)
        wrows[[length(wrows) + 1L]] <<- list(src = name, corr = cr[1], ss = ssh, df = d1, ms = ssh / d1, f = Fv, p = stats::pf(Fv, d1, d2, lower.tail = FALSE), peta = ssh / (ssh + sse), `_group` = name) }
      for (cr in corr) { e_ <- as.numeric(cr[2])
        wrows[[length(wrows) + 1L]] <<- list(src = errname, corr = cr[1], ss = sse, df = dferr * e_, ms = sse / (dferr * e_), f = NA_real_, p = NA_real_, peta = NA_real_, `_group` = errname) }
    }
    ssw <- sum(diag(Hw)); add_eff(fname, ssw, p, paste0("Hata(", fname, ")"))
    if (length(bv)) { ssi <- sum(diag(Hi)); ffm <- list(); 
      corr <- if (p >= 2 && do_sph) list(c("Küresellik varsayıldı", 1), c("Greenhouse-Geisser", gg), c("Huynh-Feldt", hf), c("Alt sınır", lb)) else list(c("Küresellik varsayıldı", 1))
      nm <- paste0(fname, " * ", bv); at <- length(wrows); ins <- list()
      for (cr in corr) { e_ <- as.numeric(cr[2]); d1 <- (G - 1) * p * e_; d2 <- dferr * e_; Fv <- (ssi / d1) / (sse / d2)
        ins[[length(ins) + 1L]] <- list(src = nm, corr = cr[1], ss = ssi, df = d1, ms = ssi / d1, f = Fv, p = stats::pf(Fv, d1, d2, lower.tail = FALSE), peta = ssi / (ssi + sse), `_group` = nm) }
      half <- length(corr); wrows <- c(wrows[seq_len(half)], ins, wrows[-seq_len(half)]) }
    wcols <- list(.a_c("src", "Kaynak", "text"), .a_c("corr", "", "text"), .a_c("ss", "Tip III kareler toplamı", "number", 3), .a_c("df", "sd", "number", 3), .a_c("ms", "Kareler ortalaması", "number", 3), .a_c("f", "F", "number", 3, italic = TRUE), .a_c("p", "Sig.", "pvalue", bounded = TRUE))
    if (do_eff) wcols <- c(wcols, list(.a_c("peta", "Kısmi eta kare", "number", 3, bounded = TRUE)))
    .a_table(ctx, "rm_within_tests", "Denek İçi Etkilerin Testleri", wrows, wcols)
    # --- denekler arası etkilerin testleri
    zz <- rowSums(Y) / sqrt(k); fzz <- stats::lm.fit(X, zz); sse_b <- sum(fzz$residuals^2)
    sb_int <- .a_rss(X, zz, seq_len(ncol(X))[-1])$rss - sse_b
    brows <- list(list(src = "Kesişim", ss = sb_int, df = 1, ms = sb_int, f = (sb_int) / (sse_b / dfE), p = stats::pf(sb_int / (sse_b / dfE), 1, dfE, lower.tail = FALSE), peta = sb_int / (sb_int + sse_b)))
    if (length(bv)) { sg <- .a_rss(X, zz, 1)$rss - sse_b; Fg <- (sg / (G - 1)) / (sse_b / dfE)
      brows[[2]] <- list(src = bv, ss = sg, df = G - 1, ms = sg / (G - 1), f = Fg, p = stats::pf(Fg, G - 1, dfE, lower.tail = FALSE), peta = sg / (sg + sse_b)) }
    brows[[length(brows) + 1L]] <- list(src = "Hata", ss = sse_b, df = dfE, ms = sse_b / dfE, f = NA_real_, p = NA_real_, peta = NA_real_)
    bcols <- list(.a_c("src", "Kaynak", "text"), .a_c("ss", "Tip III kareler toplamı", "number", 3), .a_c("df", "sd", "integer"), .a_c("ms", "Kareler ortalaması", "number", 3), .a_c("f", "F", "number", 3, italic = TRUE), .a_c("p", "Sig.", "pvalue", bounded = TRUE))
    if (do_eff) bcols <- c(bcols, list(.a_c("peta", "Kısmi eta kare", "number", 3, bounded = TRUE)))
    .a_table(ctx, "rm_between_tests", "Denekler Arası Etkilerin Testleri", brows, bcols, footnotes = "Dönüştürülmüş değişken: Ortalama (ölçümlerin toplamı / √k).")
    # --- marjinal ortalamalar ve ikili karşılaştırmalar
    mus <- fy$B[1, ]; Sy <- fy$E / dfE; cc11 <- XtXi[1, 1]
    se_m <- sqrt(diag(Sy) * cc11); tc <- stats::qt(.975, dfE)
    .a_table(ctx, "rm_emm", paste0("Kestirilmiş Marjinal Ortalamalar: ", fname),
      lapply(seq_len(k), function(i) list(level = wv[i], mean = mus[i], se = se_m[i], lo = mus[i] - tc * se_m[i], hi = mus[i] + tc * se_m[i])),
      list(.a_c("level", fname, "text"), .a_c("mean", "Ortalama", "number", 3), .a_c("se", "Std. Hata", "number", 3), .a_c("lo", "%95 GA alt", "number", 3), .a_c("hi", "%95 GA üst", "number", 3)))
    sigp <- character()
    if (pw != "none") {
      m <- k * (k - 1) / 2; rows <- list()
      alpha_c <- switch(pw, lsd = .05, bonferroni = .05 / m, sidak = 1 - (1 - .05)^(1 / m)); tcc <- stats::qt(1 - alpha_c / 2, dfE)
      for (i in seq_len(k)) for (j in seq_len(k)) if (i != j) {
        cv_ <- rep(0, k); cv_[i] <- 1; cv_[j] <- -1; dif <- sum(cv_ * mus); se <- sqrt(as.numeric(t(cv_) %*% Sy %*% cv_) * cc11)
        pr <- 2 * stats::pt(-abs(dif / se), dfE); pa <- switch(pw, lsd = pr, bonferroni = min(1, pr * m), sidak = 1 - (1 - pr)^m)
        rows[[length(rows) + 1L]] <- list(i = wv[i], j = wv[j], diff = .a_cell(dif, if (pa < .05) "*" else ""), se = se, p = pa, lo = dif - tcc * se, hi = dif + tcc * se)
        if (pa < .05 && i < j) sigp <- c(sigp, sprintf("%s – %s (p %s)", wv[i], wv[j], .a_pt(pa))) }
      .a_table(ctx, "rm_pairwise", "İkili Karşılaştırmalar", rows,
        list(.a_c("i", paste0("(I) ", fname), "text"), .a_c("j", paste0("(J) ", fname), "text"), .a_c("diff", "Ortalama Fark (I-J)", "number", 3), .a_c("se", "Std. Hata", "number", 3), .a_c("p", "Sig. (b)", "pvalue", bounded = TRUE), .a_c("lo", "Alt sınır (b)", "number", 3), .a_c("hi", "Üst sınır (b)", "number", 3)),
        groups = list(.a_gm("", 5), .a_gm("Fark için %95 GA (b)", 2)),
        footnotes = c("*. Ortalama farkı .05 düzeyinde anlamlıdır.", paste0("b. Çoklu karşılaştırma düzeltmesi: ", c(lsd = "Yok (LSD'ye eşdeğer)", bonferroni = "Bonferroni", sidak = "Šidák")[[pw]], ".")))
    }
    if (do_prof) {
      ser <- if (length(bv)) lapply(levels(g), function(l) list(name = l, values = rders_arr(colMeans(Y[g == l, , drop = FALSE])))) else list(list(name = "Ortalama", values = rders_arr(colMeans(Y))))
      .a_plot(ctx, "rm_profile", paste0("Profil Grafiği: ", fname), "line", list(categories = I(wv), series = ser), fname, "Ortalama")
    }
    .a_assump(ctx, items)
    # --- APA ve yorum
    useC <- p >= 2 && do_sph && !is.na(mp) && mp < .05
    pick <- function(name, ssh, dfh) { e_ <- if (useC) gg else 1; d1 <- dfh * e_; d2 <- dferr * e_; Fv <- (ssh / d1) / (sse / d2); list(F = Fv, d1 = d1, d2 = d2, p = stats::pf(Fv, d1, d2, lower.tail = FALSE), peta = ssh / (ssh + sse)) }
    r1 <- pick(fname, ssw, p)
    fmtdf <- function(x) if (abs(x - round(x)) < 1e-9) format(round(x)) else .a_fmt(x, 2)
    ap <- sprintf("Tekrarlı ölçümler ANOVA'sında %s ana etkisi %s%s, F(%s, %s) = %s, %s, ηp² = %s.", fname, if (r1$p < .05) "anlamlıydı" else "anlamlı değildi",
                  if (p >= 2 && do_sph) sprintf(" (Mauchly W = %s, %s; %s)", .a_fmtb(W, 3), .a_p(mp), if (useC) "küresellik ihlal edildiği için Greenhouse-Geisser düzeltmesi uygulandı" else "küresellik varsayımı karşılandı") else "",
                  fmtdf(r1$d1), fmtdf(r1$d2), .a_fmt(r1$F), .a_p(r1$p), .a_fmtb(r1$peta))
    if (length(bv)) { r2 <- pick("", ssi, (G - 1) * p); ap <- paste(ap, sprintf("%s * %s etkileşimi %s, F(%s, %s) = %s, %s, ηp² = %s.", fname, bv, if (r2$p < .05) "anlamlıydı" else "anlamlı değildi", fmtdf(r2$d1), fmtdf(r2$d2), .a_fmt(r2$F), .a_p(r2$p), .a_fmtb(r2$peta)))
      ap <- paste(ap, sprintf("Denekler arası %s etkisi %s, F(%d, %d) = %s, %s, ηp² = %s.", bv, if (brows[[2]]$p < .05) "anlamlıydı" else "anlamlı değildi", as.integer(G - 1), as.integer(dfE), .a_fmt(brows[[2]]$f), .a_p(brows[[2]]$p), .a_fmtb(brows[[2]]$peta))) }
    ip <- c(sprintf("%s boyunca ölçümlerin ortalamaları %s (%s). Fark %s (p %s); kısmi eta kare = %s (%s etki).", fname, paste(.a_fmt(mus), collapse = ", "), paste(wv, collapse = ", "), if (r1$p < .05) "istatistiksel olarak anlamlı" else "istatistiksel olarak anlamlı değil", .a_pt(r1$p), .a_fmtb(r1$peta), .a_eta_word(r1$peta)),
            if (p >= 2 && do_sph) (if (mp < .05) sprintf("Mauchly testi küreselliğin ihlal edildiğini gösteriyor (p %s); bu yüzden serbestlik dereceleri epsilon (Greenhouse-Geisser ε = %s) ile küçültüldü ve düzeltilmiş p değeri yorumlandı.", .a_pt(mp), .a_fmtb(gg, 3)) else sprintf("Mauchly testi küreselliğin ihlal edildiğini göstermiyor (p %s); düzeltmesiz sonuç kullanılabilir.", .a_pt(mp))),
            if (r1$p < .05 && length(sigp)) sprintf("İkili karşılaştırmalarda anlamlı farklar (%s düzeltmeli): %s.", pw, paste(sigp, collapse = "; ")) else if (r1$p < .05 && pw == "none") "Hangi ölçümlerin farklı olduğunu görmek için ikili karşılaştırma seçin.",
            if (length(bv)) "Denekler arası faktör varsa etkileşim, zaman içindeki değişimin gruplara göre farklılaşıp farklılaşmadığını gösterir; profil grafiğine bakın.")
    .a_text(ctx, "apa", ap); .a_text(ctx, "interpretation", ip)
    ctx$code <- c("# Tekrarlı ölçümler ANOVA (SPSS: Analiz > Genel Doğrusal Model > Tekrarlı Ölçümler)",
      sprintf("tam <- data[complete.cases(data[%s]), ]", .a_vec(c(wv, bv))),
      sprintf("Y <- as.matrix(tam[%s])   # satır = denek, sütun = ölçüm", .a_vec(wv)),
      if (length(bv)) sprintf("grup <- factor(tam[[%s]])", .a_q(bv)),
      if (length(bv)) "mlm <- lm(Y ~ grup)" else "mlm <- lm(Y ~ 1)",
      "mauchly.test(mlm, X = ~1)                 # Mauchly küresellik testi",
      sprintf("anova(mlm, X = ~1, test = \"Spherical\")  # küresellik düzeltmeli (GG/HF) testler%s", if (length(bv)) "  [grup etkileşimi için: anova(mlm, M = ~ 1, X = ~ 1, test = \"Spherical\")]" else ""),
      "# Uzun biçim + Error terimiyle klasik tekrarlı ölçümler ANOVA",
      "uzun <- data.frame(denek = factor(rep(seq_len(nrow(Y)), ncol(Y))), olcum = factor(rep(colnames(Y), each = nrow(Y)), levels = colnames(Y)), y = as.vector(Y))",
      if (length(bv)) "uzun$grup <- rep(grup, ncol(Y))",
      sprintf("summary(aov(y ~ olcum%s + Error(denek/olcum), data = uzun))", if (length(bv)) " * grup" else ""),
      "# Greenhouse-Geisser epsilon (hata kovaryans matrisi S, ortonormal kontrastlarla)",
      "C <- contr.poly(ncol(Y)); S <- crossprod(residuals(mlm) %*% C) / df.residual(mlm); sum(diag(S))^2 / ((ncol(Y) - 1) * sum(S * S))",
      if (pw != "none") sprintf("pairwise.t.test(as.vector(Y), rep(colnames(Y), each = nrow(Y)), paired = TRUE, p.adjust.method = \"%s\")   # ikili karşılaştırmalar", if (pw == "lsd") "none" else pw))
    .a_done(ctx, "anova_rm", "Tekrarlı Ölçümler ANOVA")
  })
}
