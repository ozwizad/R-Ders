# Parametrik olmayan testler (SPSS Legacy Dialogs): iki/K bağımsız örneklem, iki/K ilişkili örneklem.

# grup düzeyleri: faktör sırası (boş düzeyler atılır)
.np_groups <- function(g, min_levels = 2, name = "grup") {
  g <- if (is.factor(g)) droplevels(factor(g, ordered = FALSE)) else factor(g)
  if (nlevels(g) < min_levels) rders_stop("NOT_TWO_LEVELS", sprintf("'%s' değişkeninin en az %d düzeyi olmalı.", name, min_levels), message = "grouping variable needs more levels")
  g
}

# Wald-Wolfowitz tam dağılım P(R <= r)
.np_runs_cdf <- function(r, n1, n2) {
  N <- n1 + n2; tot <- choose(N, n1); s <- 0
  for (R in 2:r) {
    if (R %% 2 == 0) { k <- R / 2; pr <- 2 * choose(n1 - 1, k - 1) * choose(n2 - 1, k - 1) }
    else { k <- (R - 1) / 2; pr <- choose(n1 - 1, k) * choose(n2 - 1, k - 1) + choose(n1 - 1, k - 1) * choose(n2 - 1, k) }
    s <- s + pr
  }
  s / tot
}
# eşit değerli bloklarda en az / en çok seri sayısı (DP)
.np_ww_runs <- function(xs, gs) {
  ux <- sort(unique(xs)); best <- list(min = c(Inf, Inf), max = c(-Inf, -Inf))  # durum = son grup (1/2)
  first <- TRUE
  for (u in ux) {
    a <- sum(xs == u & gs == 1); b <- sum(xs == u & gs == 2)
    opts_ <- list()
    for (r in seq_len(a + b)) for (s in 1:2) {
      r1 <- if (s == 1) ceiling(r / 2) else floor(r / 2); r2 <- r - r1
      e <- if (r %% 2 == 1) s else 3 - s
      if (r1 >= 1 && r1 <= a || (a == 0 && r1 == 0)) if (r2 >= 1 && r2 <= b || (b == 0 && r2 == 0)) {
        if ((a == 0 && s == 1) || (b == 0 && s == 2)) next
        opts_[[length(opts_) + 1]] <- c(r, s, e)
      }
    }
    nmin <- c(Inf, Inf); nmax <- c(-Inf, -Inf)
    for (o in opts_) {
      r <- o[1]; s <- o[2]; e <- o[3]
      if (first) { nmin[e] <- min(nmin[e], r); nmax[e] <- max(nmax[e], r) }
      else for (prev in 1:2) {
        if (is.finite(best$min[prev])) nmin[e] <- min(nmin[e], best$min[prev] + r - (prev == s))
        if (is.finite(best$max[prev])) nmax[e] <- max(nmax[e], best$max[prev] + r - (prev == s))
      }
    }
    best <- list(min = nmin, max = nmax); first <- FALSE
  }
  c(min = min(best$min), max = max(best$max))
}
.np_ww_p <- function(R, n1, n2) {
  N <- n1 + n2; mu <- 2 * n1 * n2 / N + 1; sg <- sqrt(2 * n1 * n2 * (2 * n1 * n2 - N) / (N^2 * (N - 1)))
  d <- R - mu; z <- (d + if (d < -0.5) 0.5 else if (d > 0.5) -0.5 else -d) / sg
  list(z = z, asym = stats::pnorm(z), exact = .np_runs_cdf(R, n1, n2))
}
# Moses: tek yönlü p = P(S <= s)
.np_moses_p <- function(s, nc, ne, h) {
  N <- nc + ne; k <- nc - 2 * h
  if (k < 2) return(NA_real_)
  tot <- choose(N, nc); pr <- 0
  for (g in k:min(N, floor(s + 1e-9))) {
    a <- seq_len(N - g + 1)
    pr <- pr + sum(choose(g - 2, k - 2) * choose(a - 1, h) * choose(N - a - g + 1, h))
  }
  min(1, pr / tot)
}

rders_np_two_independent <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  dvs <- rders_b_vars(opts, "dv"); gv <- rders_b_vars(opts, "group")
  if (!length(dvs) || length(gv) != 1) rders_stop("UNKNOWN", "En az bir test değişkeni ve bir gruplama değişkeni seçin.")
  rders_check_vars(data, c(dvs, gv))
  tests <- rders_b_multi(opts, "tests", "mw"); if (!length(tests)) tests <- "mw"
  exact_opt <- rders_b_bool(opts, "exact", FALSE); eff <- rders_b_bool(opts, "effect", TRUE)
  alt <- rders_b_enum(opts, "alternative", .np_alts, "two"); rstyle <- rders_b_bool(opts, "rstyle", FALSE)
  adj_med <- rders_b_bool(opts, "adjust_median", FALSE)
  g_all <- rders_b_two_groups(data[[gv]], rders_b_str(opts, "levels", ""), gv); lv <- levels(g_all)
  blocks <- list(rders_block_heading("İki Bağımsız Örneklem Testleri")); warnings <- list()
  rk <- list(); mwr <- list(); ksr <- list(); wwr <- list(); mor <- list(); mwR <- list(); ksR <- list(); str_ <- list(); mdr <- list(); apa <- character(); interp <- character()
  code <- c("# İki bağımsız örneklem testleri (SPSS: Parametrik Olmayan Testler > 2 Bağımsız Örneklem)")
  for (dv in dvs) {
    x0 <- rders_b_numeric(data[[dv]], dv); ok <- !is.na(x0) & !is.na(g_all)
    if (sum(!ok)) warnings <- c(warnings, list(rders_warning("NA_REMOVED", sprintf("'%s' için %d gözlem eksik ya da grup dışı olduğundan çıkarıldı.", dv, sum(!ok)))))
    x <- x0[ok]; g <- g_all[ok]; n1 <- sum(g == lv[1]); n2 <- sum(g == lv[2]); N <- n1 + n2
    if (n1 < 1 || n2 < 1) rders_stop("TOO_FEW_OBS", sprintf("'%s' için her grupta en az bir gözlem gerekir.", dv), message = "not enough observations")
    r <- rank(x); R1 <- sum(r[g == lv[1]]); R2 <- sum(r[g == lv[2]])
    code <- c(code, sprintf("x <- data[[%s]]; g <- factor(data[[%s]], levels = %s)", rders_b_q(dv), rders_b_q(gv), rders_b_qv(lv)))
    if ("mw" %in% tests) {
      U1 <- R1 - n1 * (n1 + 1) / 2; U <- min(U1, n1 * n2 - U1); W <- if (n1 <= n2) R1 else R2
      tt <- rders_b_ties(x); sg <- sqrt(n1 * n2 / 12 * ((N + 1) - sum(tt^3 - tt) / (N * (N - 1))))
      z <- (U - n1 * n2 / 2) / sg; pa <- 2 * stats::pnorm(-abs(z))
      pe <- NA_real_
      if ((exact_opt || N <= 40) && n1 * n2 <= 1e6) pe <- min(1, 2 * stats::pwilcox(U, n1, n2))
      xg1 <- x[g == lv[1]]; xg2 <- x[g == lv[2]]
      if (alt != "two") {   # tek yönlü: 1. grup (x) yönüne göre işaretli Z; kesin p wilcox.test ile aynı
        zR <- (R1 - n1 * (N + 1) / 2) / sg; U1 <- R1 - n1 * (n1 + 1) / 2
        z <- zR; pa <- if (alt == "greater") stats::pnorm(zR, lower.tail = FALSE) else stats::pnorm(zR)
        if (!is.na(pe)) pe <- if (alt == "greater") stats::pwilcox(U1 - 1, n1, n2, lower.tail = FALSE) else stats::pwilcox(U1, n1, n2)
      }
      if (rstyle) { w_ <- .np_wmw(xg1, xg2, alt, if (exact_opt) TRUE else NULL, TRUE); mwR[[length(mwR) + 1]] <- rders_b_df(v = dv, W = w_$W, p = w_$p, meth = w_$method) }
      rk[[length(rk) + 1]] <- rders_b_df(g = c(lv, "Toplam"), n = c(n1, n2, N), mr = c(R1 / n1, R2 / n2, NA), sr = c(R1, R2, NA), `_group` = dv)
      mwr[[length(mwr) + 1]] <- rders_b_df(v = dv, U = U, W = W, z = z, p = pa, pe = pe, r = abs(z) / sqrt(N))
      code <- c(code, "wilcox.test(x ~ g, exact = FALSE, correct = FALSE)   # Mann-Whitney U (Z, tie düzeltmeli asimptotik p)",
        if (alt != "two" || rstyle) sprintf("wilcox.test(x[g == levels(g)[1]], x[g == levels(g)[2]], alternative = %s, exact = %s, correct = TRUE)   # R: W (1. grup) ve p; \"greater\": 1. > 2.", rders_b_q(.np_alt_r(alt)), if (anyDuplicated(x)) "FALSE" else if (exact_opt) "TRUE" else "NULL"),
        "r <- rank(x); n1 <- sum(g == levels(g)[1]); U1 <- sum(r[g == levels(g)[1]]) - n1 * (n1 + 1) / 2; min(U1, n1 * sum(g == levels(g)[2]) - U1)   # U")
      m1 <- R1 / n1; m2 <- R2 / n2; hi <- if (m1 >= m2) lv[1] else lv[2]; lo <- setdiff(lv, hi)
      apa <- c(apa, if (pa < .05) sprintf("%s için Mann-Whitney U testi, %s grubunun sıra ortalamasının (MR = %s) %s grubundan (MR = %s) anlamlı olarak yüksek olduğunu gösterdi, U = %s, Z = %s, %s%s.", dv, hi, rders_fmt(max(m1, m2)), lo, rders_fmt(min(m1, m2)), rders_fmt(U, 1), rders_fmt(z), rders_b_pp(pa), if (eff) sprintf(", r = %s", rders_fmt_nolead(abs(z) / sqrt(N))) else "")
        else sprintf("%s için Mann-Whitney U testi, %s grubunun (MR = %s) ile %s grubunun (MR = %s) sıra ortalamaları arasında anlamlı bir fark olmadığını gösterdi, U = %s, Z = %s, %s%s.", dv, hi, rders_fmt(max(m1, m2)), lo, rders_fmt(min(m1, m2)), rders_fmt(U, 1), rders_fmt(z), rders_b_pp(pa), if (eff) sprintf(", r = %s", rders_fmt_nolead(abs(z) / sqrt(N))) else ""))
      rr <- abs(z) / sqrt(N); mag <- if (rr < .1) "ihmal edilebilir" else if (rr < .3) "küçük" else if (rr < .5) "orta" else "büyük"
      interp <- c(interp, sprintf("%s: iki grubun sıra ortalamaları %s (%s: %s, %s: %s). Fark %s (p %s)%s.", dv, if (pa < .05) "birbirinden farklı" else "birbirine yakın", lv[1], rders_fmt(m1), lv[2], rders_fmt(m2),
        if (pa < .05) "istatistiksel olarak anlamlı" else "anlamlı değil", rders_fmt_p(pa), if (eff) sprintf("; etki büyüklüğü r = %s (%s)", rders_fmt_nolead(rr), mag) else ""))
    } else rk[[length(rk) + 1]] <- rders_b_df(g = c(lv, "Toplam"), n = c(n1, n2, N), `_group` = dv)
    if ("ks" %in% tests) {
      ux <- sort(unique(x)); F1 <- vapply(ux, function(u) mean(x[g == lv[1]] <= u), 0); F2 <- vapply(ux, function(u) mean(x[g == lv[2]] <= u), 0)
      d <- F1 - F2; Dp <- max(d, 0); Dn <- min(d, 0); D <- max(abs(d)); z <- D * sqrt(n1 * n2 / N)
      pks <- rders_b_pkolm(z)
      if (alt != "two" || exact_opt || rstyle) {
        kr <- suppressWarnings(stats::ks.test(x[g == lv[1]], x[g == lv[2]], alternative = .np_alt_r(alt), exact = if (exact_opt) TRUE else NULL))
        if (alt != "two" || exact_opt) pks <- kr$p.value
        if (rstyle) ksR[[length(ksR) + 1]] <- rders_b_df(v = dv, D = unname(kr$statistic), p = kr$p.value, meth = sub("^Exact |^Asymptotic ", "", sub(" two-sample.*| test.*", "", kr$method)))
      }
      ksr[[length(ksr) + 1]] <- rders_b_df(v = dv, abs = D, pos = Dp, neg = Dn, z = z, p = pks)
      code <- c(code, sprintf("ks.test(x[g == levels(g)[1]], x[g == levels(g)[2]], alternative = %s)   # iki örneklem K-S (D istatistiği); \"greater\": F1 > F2", rders_b_q(.np_alt_r(alt))))
      apa <- c(apa, sprintf("%s için iki örneklem Kolmogorov-Smirnov testi %s, D = %s, Z = %s, %s.", dv, if (pks < .05) "grupların dağılımlarının farklı olduğunu gösterdi" else "grupların dağılımları arasında anlamlı fark bulmadı", rders_fmt_nolead(D), rders_fmt(z), rders_b_pp(pks)))
      interp <- c(interp, sprintf("%s: iki grubun birikimli dağılımları arasındaki en büyük fark D = %s (p %s); %s.", dv, rders_fmt_nolead(D), rders_fmt_p(pks), if (pks < .05) "dağılımlar (konum, yayılım ya da biçim) farklı" else "dağılımların farklı olduğuna dair kanıt yok"))
    }
    if ("ww" %in% tests) {
      o <- order(x); xs <- x[o]; gs <- as.integer(g[o] == lv[2]) + 1L
      Ract <- 1 + sum(gs[-1] != gs[-N]); mm <- .np_ww_runs(xs, gs)
      inter_ties <- sum(vapply(unique(xs), function(u) as.numeric(any(xs == u & gs == 1) && any(xs == u & gs == 2)), 0))
      pairs_ <- if (inter_ties > 0) list(c("En Az Olası", mm[["min"]]), c("En Çok Olası", mm[["max"]])) else list(c("Seri Sayısı", Ract))
      for (pp in pairs_) { R <- as.numeric(pp[2]); pw <- .np_ww_p(R, n1, n2)
        wwr[[length(wwr) + 1]] <- rders_b_df(v = dv, lab = pp[1], runs = R, z = pw$z, pa = pw$asym, pe = if (inter_ties == 0) pw$exact else NA_real_, ties = inter_ties, `_group` = dv) }
      pw <- .np_ww_p(if (inter_ties > 0) mm[["max"]] else Ract, n1, n2)
      apa <- c(apa, sprintf("%s için Wald-Wolfowitz seriler testi %s, R = %d, Z = %s, %s (tek yönlü).", dv, if (pw$asym < .05) "grupların dağılımlarının farklı olduğunu gösterdi" else "grupların dağılımlarının farklı olduğuna dair kanıt bulmadı", as.integer(if (inter_ties > 0) mm[["max"]] else Ract), rders_fmt(pw$z), rders_b_pp(pw$asym)))
      interp <- c(interp, sprintf("%s: değerler sıralandığında iki grubun üyeleri %d seri oluşturdu. Az sayıda seri, grupların birbirinden ayrıştığını gösterir (p %s, tek yönlü).", dv, as.integer(Ract), rders_fmt_p(pw$asym)))
      code <- c(code, "o <- order(x); gs <- g[o]; R <- 1 + sum(gs[-1] != gs[-length(gs)])   # Wald-Wolfowitz seri sayısı",
        "n1 <- sum(g == levels(g)[1]); n2 <- sum(g == levels(g)[2]); N <- n1 + n2; mu <- 2 * n1 * n2 / N + 1",
        "s <- sqrt(2 * n1 * n2 * (2 * n1 * n2 - N) / (N^2 * (N - 1))); pnorm((R - mu + 0.5) / s)   # tek yönlü asimptotik p")
    }
    if ("siegel" %in% tests) {
      st <- .np_siegel(x[g == lv[1]], x[g == lv[2]], alt, adj_med, if (exact_opt) TRUE else NULL)
      str_[[length(str_) + 1]] <- rders_b_df(v = dv, Rx = st$Rx, Ry = st$Ry, ST = st$ST, p = st$p, meth = st$method)
      apa <- c(apa, sprintf("%s için Siegel-Tukey testi (%s), ST = %s, %s; %s.", dv, .np_alt_word(alt, "tek yönlü", "tek yönlü"), rders_fmt(st$ST, 1), rders_b_pp(st$p), if (st$p < .05) "grupların yayılımı (değişkenliği) farklı bulundu" else "grupların yayılımı arasında anlamlı fark bulunamadı"))
      interp <- c(interp, sprintf("%s: Siegel-Tukey testi iki grubun yayılımını (ölçek) karşılaştırır; uçlara düşük, ortaya yüksek sıra verilir. %s sıra toplamı %s, %s sıra toplamı %s. p %s. Test, grupların ortancalarının eşit olduğunu varsayar (gerekirse 'Ortancayı düzelt' seçeneğini kullanın).", dv, lv[1], rders_fmt(st$Rx, 1), lv[2], rders_fmt(st$Ry, 1), rders_fmt_p(st$p)))
      code <- c(code, "# Siegel-Tukey (yayılım): DescTools::SiegelTukeyTest ile aynı sonucu verir",
        "# 1) birleşik örneklemi sırala; uçlardan içe doğru sıra ver: en küçük = 1, en büyük iki = 2, 3, sonraki iki küçük = 4, 5 ...; eşit değerlere ortalama sıra",
        "xs <- x[which(g == levels(g)[1] & is.finite(x))]; ys <- x[which(g == levels(g)[2] & is.finite(x))]",
        if (adj_med) "xs <- xs - median(xs); ys <- ys - median(ys)",
        "z <- c(xs, ys); N <- length(z); o <- order(z)",
        "sira <- numeric(N); lo <- 1; hi <- N; r <- 1; sira[lo] <- r; lo <- lo + 1; r <- r + 1; taraf <- \"hi\"",
        "while (lo <= hi) { for (j in 1:2) { if (lo > hi) break; if (taraf == \"hi\") { sira[hi] <- r; hi <- hi - 1 } else { sira[lo] <- r; lo <- lo + 1 }; r <- r + 1 }; taraf <- if (taraf == \"hi\") \"lo\" else \"hi\" }",
        "st <- numeric(N); st[o] <- ave(sira, match(z[o], unique(z[o])))   # ST sıraları",
        sprintf("wilcox.test(st[seq_along(xs)], st[-seq_along(xs)], alternative = %s, exact = %s)   # ST istatistiği = W", rders_b_q(.np_alt_r(alt)), if (st$exact) "TRUE" else "FALSE"))
    }
    if ("mood" %in% tests) {
      mt <- stats::mood.test(x[g == lv[1]], x[g == lv[2]], alternative = .np_alt_r(alt))
      mdr[[length(mdr) + 1]] <- rders_b_df(v = dv, z = unname(mt$statistic), p = mt$p.value)
      apa <- c(apa, sprintf("%s için Mood testi (%s), Z = %s, %s; %s.", dv, .np_alt_word(alt, "tek yönlü", "tek yönlü"), rders_fmt(unname(mt$statistic)), rders_b_pp(mt$p.value), if (mt$p.value < .05) "grupların yayılımı farklı bulundu" else "grupların yayılımı arasında anlamlı fark bulunamadı"))
      interp <- c(interp, sprintf("%s: Mood testi iki grubun yayılımını (ölçek) sıralara dayanarak karşılaştırır (Z = %s, p %s). Test, konumların (ortancaların) eşit olduğunu varsayar.", dv, rders_fmt(unname(mt$statistic)), rders_fmt_p(mt$p.value)))
      code <- c(code, sprintf("mood.test(x[g == levels(g)[1]], x[g == levels(g)[2]], alternative = %s)   # Mood yayılım testi (1. grup: x)", rders_b_q(.np_alt_r(alt))))
    }
    if ("moses" %in% tests) {
      xc <- x[g == lv[1]]; nc <- n1; ne <- n2; rr_ <- rank(x); rc <- sort(rr_[g == lv[1]])
      h <- floor(0.05 * nc); span0 <- max(rc) - min(rc) + 1
      rt <- if (h > 0) rc[(h + 1):(nc - h)] else rc; span_h <- if (length(rt) >= 1) max(rt) - min(rt) + 1 else NA
      mor[[length(mor) + 1]] <- rders_b_df(v = dv, span0 = span0, p0 = .np_moses_p(span0, nc, ne, 0), spanh = span_h, ph = .np_moses_p(span_h, nc, ne, h), h = h)
      apa <- c(apa, sprintf("%s için Moses uç tepkiler testi (kontrol grubu: %s) %s, kırpılmış açıklık = %s, %s (tek yönlü).", dv, lv[1], if (!is.na(.np_moses_p(span_h, nc, ne, h)) && .np_moses_p(span_h, nc, ne, h) < .05) "anlamlıydı" else "anlamlı değildi", rders_fmt(span_h, 0), rders_b_pp(.np_moses_p(span_h, nc, ne, h))))
      interp <- c(interp, sprintf("%s: kontrol grubunun (%s) sıra açıklığı %s; her uçtan %d gözlem kırpıldığında %s. Küçük açıklık, deney grubunun uç tepkiler verdiğine işaret eder.", dv, lv[1], rders_fmt(span0, 0), h, rders_fmt(span_h, 0)))
      code <- c(code, "# Moses testi base R'da hazır değil: kontrol grubunun sıra açıklığı (kırpılmış), hipergeometrik dağılımla",
        "rr <- rank(x); rc <- sort(rr[g == levels(g)[1]]); max(rc) - min(rc) + 1   # gözlenen kontrol grubu açıklığı")
    }
  }
  # tablolar
  rkdf <- do.call(rbind, rk)
  if ("mw" %in% tests) blocks[[length(blocks) + 1]] <- rders_b_tbl("ranks", "Sıralar", rkdf,
    list(list("g", gv, "text"), list("n", "N", "integer"), list("mr", "Sıra Ortalaması", "number", 2), list("sr", "Sıra Toplamı", "number", 2)))
  else blocks[[length(blocks) + 1]] <- rders_b_tbl("frequencies", "Frekanslar", rkdf[, c("g", "n", "_group")], list(list("g", gv, "text"), list("n", "N", "integer")))
  if (length(mwr)) {
    d <- do.call(rbind, mwr); sp <- list(list("v", "Değişken", "text"), list("U", "Mann-Whitney U", "number", 3), list("W", "Wilcoxon W", "number", 3), list("z", "Z"), list("p", paste0("Asimp. Sig. (", .np_sidew(alt), ")"), "pvalue"))
    if (any(!is.na(d$pe))) sp <- c(sp, list(list("pe", if (alt == "two") "Kesin Sig. [2*(1 yönlü Sig.)]" else "Kesin Sig. (1 yönlü)", "pvalue")))
    if (eff) sp <- c(sp, list(list("r", "Etki büyüklüğü r")))
    d <- d[, vapply(sp, `[[`, "", 1), drop = FALSE]
    blocks[[length(blocks) + 1]] <- rders_b_tbl("test_mw", "Test İstatistikleri (Mann-Whitney)", d, sp,
      footnotes = c(sprintf("a. Gruplama Değişkeni: %s", gv), if ("pe" %in% names(d)) "b. Eşit değerler için düzeltilmemiş kesin p değeri." else NULL, if (eff) "Not. r = |Z| / √N (N = toplam gözlem sayısı)." else NULL), vertical = TRUE)
  }
  if (length(ksr)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_ks", "Test İstatistikleri (İki Örneklem Kolmogorov-Smirnov)", do.call(rbind, ksr),
    list(list("v", "Değişken", "text"), list("abs", "Mutlak"), list("pos", "Pozitif"), list("neg", "Negatif"), list("z", "Kolmogorov-Smirnov Z"),
         list("p", if (alt != "two" || exact_opt) paste0("Sig. (R ks.test, ", .np_sidew(alt), ")") else "Asimp. Sig. (2 yönlü)", "pvalue")),
    vertical = TRUE, vgroups = list(abs = "En Uç Farklar", pos = "En Uç Farklar", neg = "En Uç Farklar"),
    footnotes = c(sprintf("a. Gruplama Değişkeni: %s", gv), if (alt != "two") "b. Tek yönlü: \"1. > 2.\" için F1(x) > F2(x) (R ks.test alternative = \"greater\"); D istatistiği R'daki D+ / D- değeridir." else NULL))
  if (length(ksR)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_ks_r", "R Çıktısı (ks.test)", do.call(rbind, ksR),
    list(list("v", "Değişken", "text"), list("D", "D", "number", 4), list("p", "p", "pvalue"), list("meth", "Yöntem", "text")), footnotes = "R: ks.test(x, y, alternative =, exact = ). Küçük örneklemde ve bağ yoksa kesin p.")
  if (length(mwR)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_mw_r", "R Çıktısı (wilcox.test)", do.call(rbind, mwR),
    list(list("v", "Değişken", "text"), list("W", "W (1. grup)", "number", 1), list("p", "p", "pvalue"), list("meth", "Yöntem", "text")),
    footnotes = "R: wilcox.test(x, y, alternative =, exact = , correct = TRUE). W = 1. grubun sıra toplamı - n1(n1+1)/2. Kesin p yalnızca n < 50 ve bağ yoksa; aksi halde süreklilik düzeltmeli normal yaklaşım.")
  if (length(str_)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_siegel", "Siegel-Tukey Testi (Yayılım)", do.call(rbind, str_),
    list(list("v", "Değişken", "text"), list("Rx", paste0("ST Sıra Toplamı (", lv[1], ")"), "number", 1), list("Ry", paste0("ST Sıra Toplamı (", lv[2], ")"), "number", 1), list("ST", "ST (W)", "number", 1), list("p", "Sig.", "pvalue"), list("meth", "Yöntem", "text")),
    footnotes = c(sprintf("a. 1. grup (x) = %s. ST = Siegel-Tukey sıraları üzerinden wilcox.test W istatistiği (DescTools::SiegelTukeyTest).", lv[1]),
                  if (alt != "two") "b. Tek yönlü \"greater\": 1. grubun ST sıraları büyük (yani 1. grup daha az yayılımlı)." else NULL,
                  if (adj_med) "c. Her grup kendi ortancasına göre ortalanmıştır." else NULL))
  if (length(mdr)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_mood", "Mood Testi (Yayılım)", do.call(rbind, mdr),
    list(list("v", "Değişken", "text"), list("z", "Z"), list("p", "Sig.", "pvalue")), footnotes = sprintf("a. stats::mood.test; 1. grup (x) = %s. Eşit değerler için düzeltme uygulanmıştır.", lv[1]))
  if (length(wwr)) { d <- do.call(rbind, wwr)
    blocks[[length(blocks) + 1]] <- rders_b_tbl("test_ww", "Test İstatistikleri (Wald-Wolfowitz Seriler)", d[, c("lab", "runs", "z", "pe", "pa", "_group")],
      list(list("lab", "", "text"), list("runs", "Seri Sayısı", "integer"), list("z", "Z"), list("pe", "Kesin Sig. (1 yönlü)", "pvalue"), list("pa", "Asimp. Sig. (1 yönlü)", "pvalue")),
      footnotes = c(sprintf("a. Wald-Wolfowitz Testi. Gruplama Değişkeni: %s", gv), sprintf("b. Gruplar arası eşit değer sayısı: %s.", paste(unique(d$ties), collapse = "/")))) }
  if (length(mor)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_moses", "Test İstatistikleri (Moses Uç Tepkiler)", do.call(rbind, mor),
    list(list("v", "Değişken", "text"), list("span0", "Gözlenen Kontrol Grubu Açıklığı", "number", 1), list("p0", "Sig. (1 yönlü)", "pvalue"),
         list("spanh", "Kırpılmış Kontrol Grubu Açıklığı", "number", 1), list("ph", "Sig. (1 yönlü)", "pvalue"), list("h", "Her Uçtan Kırpılan", "integer")),
    footnotes = c(sprintf("a. Moses Testi. Kontrol grubu: %s (ilk düzey).", lv[1]), "b. Eşit değerler için sıra ortalamaları kullanılmıştır (yaklaşık)."))
  rders_b_finish("np_two_independent", "İki Bağımsız Örneklem Testleri", blocks, code, warnings, paste(apa, collapse = " "), paste(interp, collapse = " "))
}

# ---- K bağımsız örneklem ---------------------------------------------------------------------
.np_jt <- function(x, g) {
  lv <- levels(g); k <- length(lv); N <- length(x); J <- 0; nk <- as.numeric(table(g))
  for (i in 1:(k - 1)) for (j in (i + 1):k) {
    xi <- x[g == lv[i]]; xj <- x[g == lv[j]]
    J <- J + sum(outer(xi, xj, function(a, b) (a < b) + 0.5 * (a == b)))
  }
  tt <- rders_b_ties(x)
  mu <- (N^2 - sum(nk^2)) / 4
  v1 <- (N * (N - 1) * (2 * N + 5) - sum(nk * (nk - 1) * (2 * nk + 5)) - sum(tt * (tt - 1) * (2 * tt + 5))) / 72
  v2 <- if (N > 2) sum(nk * (nk - 1) * (nk - 2)) * sum(tt * (tt - 1) * (tt - 2)) / (36 * N * (N - 1) * (N - 2)) else 0
  v3 <- if (N > 1) sum(nk * (nk - 1)) * sum(tt * (tt - 1)) / (8 * N * (N - 1)) else 0
  sd <- sqrt(v1 + v2 + v3); z <- (J - mu) / sd
  # her grupta 1 gözlem / tüm değerler eşit gibi durumlarda varyans 0 -> z tanımsız (NA); çağıran uyarı verir
  if (!is.finite(sd) || sd <= 0 || !is.finite(z)) return(list(J = J, mu = mu, sd = NA_real_, z = NA_real_, p = NA_real_))
  list(J = J, mu = mu, sd = sd, z = z, p = 2 * stats::pnorm(-abs(z)))
}

rders_np_k_independent <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  dvs <- rders_b_vars(opts, "dv"); gv <- rders_b_vars(opts, "group")
  if (!length(dvs) || length(gv) != 1) rders_stop("UNKNOWN", "En az bir test değişkeni ve bir gruplama değişkeni seçin.")
  rders_check_vars(data, c(dvs, gv))
  tests <- rders_b_multi(opts, "tests", "kw"); if (!length(tests)) tests <- "kw"
  post <- rders_b_bool(opts, "posthoc", FALSE); pmeth <- rders_b_enum(opts, "posthoc_method", c("dunn", "nemenyi"), "dunn")
  g_all <- .np_groups(data[[gv]], 2, gv); nm_ <- list(); mp_ <- list()
  blocks <- list(rders_block_heading("K Bağımsız Örneklem Testleri")); warnings <- list()
  rk <- list(); kw <- list(); me <- list(); mf <- list(); jt <- list(); dn <- list(); apa <- character(); interp <- character()
  code <- c("# K bağımsız örneklem testleri (SPSS: Parametrik Olmayan Testler > K Bağımsız Örneklem)")
  for (dv in dvs) {
    x0 <- rders_b_numeric(data[[dv]], dv); ok <- !is.na(x0) & !is.na(g_all)
    if (sum(!ok)) warnings <- c(warnings, list(rders_warning("NA_REMOVED", sprintf("'%s' için %d gözlem eksik olduğundan çıkarıldı.", dv, sum(!ok)))))
    x <- x0[ok]; g <- droplevels(g_all[ok]); lv <- levels(g); k <- length(lv); N <- length(x); nk <- as.numeric(table(g))
    if (k < 2) rders_stop("TOO_FEW_OBS", sprintf("'%s' için en az iki dolu grup gerekir.", dv), message = "need two groups")
    r <- rank(x); Rk <- vapply(lv, function(l) sum(r[g == l]), 0); mr <- Rk / nk
    rk[[length(rk) + 1]] <- rders_b_df(g = c(lv, "Toplam"), n = c(nk, N), mr = c(mr, NA), `_group` = dv)
    code <- c(code, sprintf("x <- data[[%s]]; g <- factor(data[[%s]])", rders_b_q(dv), rders_b_q(gv)))
    if ("kw" %in% tests) {
      tt <- rders_b_ties(x); H <- (12 / (N * (N + 1)) * sum(Rk^2 / nk) - 3 * (N + 1)) / (1 - sum(tt^3 - tt) / (N^3 - N))
      p <- stats::pchisq(H, k - 1, lower.tail = FALSE)
      kw[[length(kw) + 1]] <- rders_b_df(v = dv, H = H, df = k - 1, p = p)
      code <- c(code, "kruskal.test(x ~ g)   # Kruskal-Wallis H (tie düzeltmeli)")
      eps <- H / (N - 1)
      apa <- c(apa, sprintf("%s için Kruskal-Wallis testi grupların sıra ortalamaları arasında %s, H(%d) = %s, %s%s.", dv, if (p < .05) "anlamlı fark bulmuştur" else "anlamlı fark bulmamıştır", k - 1, rders_fmt(H), rders_b_pp(p), sprintf(", ε² = %s", rders_fmt_nolead(eps))))
      interp <- c(interp, sprintf("%s: gruplar arasında sıra ortalamaları bakımından fark %s (H = %s, p %s). Sıra ortalamaları: %s.%s", dv, if (p < .05) "anlamlı" else "anlamlı değil", rders_fmt(H), rders_fmt_p(p), paste(sprintf("%s = %s", lv, rders_fmt(mr, 1)), collapse = ", "),
        if (p < .05 && k > 2) " Hangi grupların farklı olduğunu görmek için ikili karşılaştırmalara (Dunn) bakın." else ""))
    }
    if ("median" %in% tests) {
      md <- stats::median(x); above <- vapply(lv, function(l) sum(x[g == l] > md), 0); below <- nk - above
      tab <- rbind(above, below); E <- outer(rowSums(tab), colSums(tab)) / N
      chi <- sum((tab - E)^2 / E); p <- stats::pchisq(chi, k - 1, lower.tail = FALSE)
      mf[[length(mf) + 1]] <- rders_b_df(g = c(lv, ""), a = c(above, NA), b = c(below, NA), `_group` = dv)
      me[[length(me) + 1]] <- rders_b_df(v = dv, n = N, med = md, chi = chi, df = k - 1, p = p, nlow = sum(E < 5), minE = min(E), cells = length(E))
      code <- c(code, "md <- median(x); tab <- table(g, x > md); chisq.test(tab, correct = FALSE)   # medyan testi")
      apa <- c(apa, sprintf("%s için medyan testi %s, χ²(%d, N = %d) = %s, %s.", dv, if (p < .05) "grupların medyanlarının farklı olduğunu gösterdi" else "grupların medyanları arasında anlamlı fark bulmadı", k - 1, N, rders_fmt(chi), rders_b_pp(p)))
      interp <- c(interp, sprintf("%s: genel medyan (%s) üstünde ve altında kalan gözlem oranları gruplar arasında %s (p %s).", dv, rders_fmt(md), if (is.na(p)) "hesaplanamadı" else if (p < .05) "farklı" else "benzer", rders_fmt_p(p)))
    }
    if ("jt" %in% tests) {
      j <- .np_jt(x, g)
      code <- c(code, "# Jonckheere-Terpstra: tüm grup çiftlerinde (a < b) + 0.5 * (a == b) sayımı toplanır; ortalama (N^2 - sum(n^2)) / 4",
        "J <- sum(sapply(combn(levels(g), 2, simplify = FALSE), function(p) sum(outer(x[g == p[1]], x[g == p[2]], function(a, b) (a < b) + 0.5 * (a == b)))))")
      if (!is.finite(j$z) || !is.finite(j$p)) {
        warnings <- c(warnings, list(rders_warning("TOO_FEW_OBS", sprintf("'%s' için Jonckheere-Terpstra hesaplanamadı: her grupta yeterli (ve birbirinden farklı) gözlem yok (varyans sıfır). Atlandı.", dv))))
      } else {
        jt[[length(jt) + 1]] <- rders_b_df(v = dv, k = k, n = N, J = j$J, mu = j$mu, sd = j$sd, z = j$z, p = j$p)
        apa <- c(apa, sprintf("%s için Jonckheere-Terpstra testi grup sırasıyla %s bir eğilim %s, J = %s, Z = %s, %s.", dv, if (j$z >= 0) "artan" else "azalan", if (j$p < .05) "gösterdi" else "göstermedi", rders_fmt(j$J, 1), rders_fmt(j$z), rders_b_pp(j$p)))
        interp <- c(interp, sprintf("%s: Jonckheere-Terpstra testi, grupların sırasıyla birlikte değerlerin sistematik arttığını ya da azaldığını sınar (sıralı gruplar için). Standart istatistik Z = %s (%s) → %s eğilim.", dv, rders_fmt(j$z), rders_b_pp(j$p), if (j$p < .05) (if (j$z > 0) "anlamlı artan" else "anlamlı azalan") else "anlamlı olmayan"))
      }
    }
    if (post && k > 2 && "median" %in% tests) {
      mpd <- .np_median_pairs(x, g); mpd[["_group"]] <- dv; mp_[[length(mp_) + 1]] <- mpd
      code <- c(code, "# İkili medyan testleri (SPSS): her çift kendi ortancasıyla; ki-kare (düzeltmesiz), Bonferroni: p * karşılaştırma sayısı",
        "for (cift in combn(levels(g), 2, simplify = FALSE)) { s <- g %in% cift; xs <- x[s]; print(chisq.test(table(droplevels(g[s]), xs > median(xs)), correct = FALSE)$p.value) }")
    }
    if (post && k > 2 && pmeth == "nemenyi") {
      nd <- .np_nemenyi_kw(x, g); nd[["_group"]] <- dv; nm_[[length(nm_) + 1]] <- nd
      code <- c(code, "# Nemenyi (ki-kare yaklaşımı): PMCMRplus::kwAllPairsNemenyiTest(x, g, dist = \"Chisquare\") ile aynı",
        "# istatistik = (R1 - R2)^2 / ((N(N+1)/12) * (1/n1 + 1/n2)) / C;  C = 1 - sum(t^3 - t) / (N^3 - N);  p = pchisq(istatistik, k - 1, lower.tail = FALSE)")
    }
    if (post && k > 2 && pmeth == "dunn") {
      tt <- rders_b_ties(x); var0 <- N * (N + 1) / 12 - sum(tt^3 - tt) / (12 * (N - 1)); cmp <- utils::combn(k, 2); m <- ncol(cmp); rows <- list()
      for (c_ in seq_len(m)) { i <- cmp[1, c_]; j <- cmp[2, c_]; se <- sqrt(var0 * (1 / nk[i] + 1 / nk[j])); diffr <- mr[i] - mr[j]; z <- diffr / se; p <- 2 * stats::pnorm(-abs(z))
        rows[[c_]] <- rders_b_df(cmp_ = paste(lv[i], lv[j], sep = " - "), ts = diffr, se = se, z = z, p = p, padj = min(1, p * m), `_group` = dv) }
      dn[[length(dn) + 1]] <- do.call(rbind, rows)
      code <- c(code, "# Dunn testi (Bonferroni düzeltmeli): z = (R1 - R2) / sqrt((N(N+1)/12 - sum(t^3 - t) / (12(N-1))) * (1/n1 + 1/n2))",
        "# pairwise.wilcox.test(x, g, p.adjust.method = \"bonferroni\") benzer (ama Dunn değil) bir alternatiftir")
    }
  }
  rkdf <- do.call(rbind, rk)
  blocks[[length(blocks) + 1]] <- rders_b_tbl("ranks", "Sıralar", rkdf, c(list(list("g", gv, "text"), list("n", "N", "integer")), if ("kw" %in% tests || TRUE) list(list("mr", "Sıra Ortalaması", "number", 2))))
  if (length(kw)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_kw", "Test İstatistikleri (Kruskal-Wallis)", do.call(rbind, kw),
    list(list("v", "Değişken", "text"), list("H", "Kruskal-Wallis H"), list("df", "sd", "integer"), list("p", "Asimp. Sig.", "pvalue")), footnotes = sprintf("a. Kruskal-Wallis Testi. Gruplama Değişkeni: %s", gv), vertical = TRUE)
  if (length(mf)) { d <- do.call(rbind, mf); d <- d[d$g != "", ]
    blocks[[length(blocks) + 1]] <- rders_b_tbl("median_freq", "Frekanslar (Medyan Testi)", d, list(list("g", gv, "text"), list("a", "> Medyan", "integer"), list("b", "<= Medyan", "integer"))) 
    me_d <- do.call(rbind, me)
    blocks[[length(blocks) + 1]] <- rders_b_tbl("test_median", "Test İstatistikleri (Medyan Testi)", me_d[, c("v", "n", "med", "chi", "df", "p")],
      list(list("v", "Değişken", "text"), list("n", "N", "integer"), list("med", "Medyan"), list("chi", "Ki-kare"), list("df", "sd", "integer"), list("p", "Asimp. Sig.", "pvalue")),
      footnotes = sprintf("a. %s: %d hücrenin (%%%s) beklenen frekansı 5'ten küçük. En küçük beklenen hücre frekansı %s.", me_d$v, me_d$nlow, rders_fmt(100 * me_d$nlow / me_d$cells, 1), rders_fmt(me_d$minE, 1)), vertical = TRUE) }
  if (length(jt)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_jt", "Jonckheere-Terpstra Testi", do.call(rbind, jt),
    list(list("v", "Değişken", "text"), list("k", "Gruplama Değişkenindeki Düzey Sayısı", "integer"), list("n", "N", "integer"), list("J", "Gözlenen J-T İstatistiği", "number", 1),
         list("mu", "Ortalama J-T", "number", 1), list("sd", "J-T Std. Sapması"), list("z", "Standart J-T İstatistiği"), list("p", "Asimp. Sig. (2 yönlü)", "pvalue")),
    footnotes = sprintf("a. Gruplama Değişkeni: %s (düzey sırası artan sıra olarak alınmıştır).", gv), vertical = TRUE)
  if (length(nm_)) blocks[[length(blocks) + 1]] <- rders_b_tbl("posthoc_nemenyi", "İkili Karşılaştırmalar (Nemenyi, ki-kare yaklaşımı)", do.call(rbind, nm_),
    list(list("cmp_", "Örneklem 1 - Örneklem 2", "text"), list("ts", "Sıra Ort. Farkı", "number", 3), list("chi", "Ki-kare (bağ düzeltmeli)"), list("p", "Sig.", "pvalue")),
    footnotes = "PMCMRplus::kwAllPairsNemenyiTest(method = \"Chisq\") ile aynı: (R̄i − R̄j)² / ((N(N+1)/12)(1/ni + 1/nj)), bağ düzeltmesi C ile bölünür; p = ki-kare(k − 1) üst kuyruğu. Ek çoklu karşılaştırma düzeltmesi yoktur.")
  if (length(mp_)) blocks[[length(blocks) + 1]] <- rders_b_tbl("posthoc_median", "İkili Karşılaştırmalar (Medyan Testi, Bonferroni)", do.call(rbind, mp_),
    list(list("cmp_", "Örneklem 1 - Örneklem 2", "text"), list("med", "Çiftin Ortancası"), list("chi", "Ki-kare"), list("p", "Sig.", "pvalue"), list("padj", "Düzeltilmiş Sig.", "pvalue")),
    footnotes = "Her çift kendi ortancasına göre (> ortanca / ≤ ortanca) ki-kare ile sınanır (SPSS); düzeltilmiş anlamlılık Bonferroni yöntemiyle hesaplanmıştır.")
  if (length(dn)) blocks[[length(blocks) + 1]] <- rders_b_tbl("posthoc_dunn", "İkili Karşılaştırmalar (Dunn, Bonferroni)", do.call(rbind, dn),
    list(list("cmp_", "Örneklem 1 - Örneklem 2", "text"), list("ts", "Test İstatistiği", "number", 3), list("se", "Std. Hata"), list("z", "Std. Test İstatistiği"), list("p", "Sig.", "pvalue"), list("padj", "Düzeltilmiş Sig.", "pvalue")),
    footnotes = "Her satır, Örneklem 1 ile Örneklem 2 dağılımının aynı olduğunu sınar. Düzeltilmiş anlamlılık Bonferroni yöntemiyle hesaplanmıştır.")
  rders_b_finish("np_k_independent", "K Bağımsız Örneklem Testleri", blocks, code, warnings, paste(apa, collapse = " "), paste(interp, collapse = " "))
}

# ---- İki ilişkili örneklem ---------------------------------------------------------------------
rders_np_two_related <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vars <- rders_b_vars(opts, "pairs")
  if (length(vars) < 2 || length(vars) %% 2 != 0) rders_stop("UNKNOWN", "Test çifti için değişkenler 2'şerli (1. ve 2. ölçüm) seçilmeli; çift sayıda değişken gerekir.", message = "pairs must be even")
  rders_check_vars(data, vars)
  tests <- rders_b_multi(opts, "tests", "wilcoxon"); if (!length(tests)) tests <- "wilcoxon"
  eff <- rders_b_bool(opts, "effect", TRUE)
  alt <- rders_b_enum(opts, "alternative", .np_alts, "two"); exact <- rders_b_bool(opts, "exact", FALSE); rstyle <- rders_b_bool(opts, "rstyle", FALSE)
  conf <- rders_b_num(opts, "conf", 0.95)
  if (!is.finite(conf) || conf < 0.5 || conf > 0.999) rders_stop("BAD_OPTION", "Güven düzeyi 0.5 ile 0.999 arasında olmalı (ör. 0.95).", message = "invalid confidence level")
  wR <- list(); sR <- list(); mcR <- list()
  prs <- split(vars, ceiling(seq_along(vars) / 2))
  blocks <- list(rders_block_heading("İki İlişkili Örneklem Testleri")); warnings <- list()
  wr <- list(); wt <- list(); sr <- list(); st <- list(); ct <- list(); mt <- list(); mh <- list(); apa <- character(); interp <- character()
  code <- c("# İki ilişkili örneklem testleri (SPSS: Parametrik Olmayan Testler > 2 İlişkili Örneklem)")
  for (pr in prs) {
    a <- pr[1]; b <- pr[2]; lab <- paste(b, "-", a)
    code <- c(code, sprintf("x1 <- data[[%s]]; x2 <- data[[%s]]", rders_b_q(a), rders_b_q(b)))
    num_ok <- all(vapply(c(a, b), function(v) is.numeric(data[[v]]) || is.ordered(data[[v]]) || is.logical(data[[v]]), TRUE))
    if (any(c("wilcoxon", "sign") %in% tests) && !num_ok) warnings <- c(warnings, list(rders_warning("PAIR_SKIPPED",
      sprintf("%s: Wilcoxon/İşaret testi için değişkenler sayısal ya da sıralı olmalı; bu çift için atlandı.", lab))))
    if (any(c("wilcoxon", "sign") %in% tests) && num_ok) {
      x1 <- rders_b_numeric(data[[a]], a); x2 <- rders_b_numeric(data[[b]], b); ok <- !is.na(x1) & !is.na(x2)
      if (sum(!ok)) warnings <- c(warnings, list(rders_warning("NA_REMOVED", sprintf("%s: %d çift eksik değer nedeniyle çıkarıldı.", lab, sum(!ok)))))
      d <- (x2 - x1)[ok]; npair <- length(d); nneg <- sum(d < 0); npos <- sum(d > 0); nties <- sum(d == 0)
      if ("wilcoxon" %in% tests) {
        nz <- d[d != 0]; m <- length(nz); r <- rank(abs(nz)); Sn <- sum(r[nz < 0]); Sp <- sum(r[nz > 0])
        wr[[length(wr) + 1]] <- rders_b_df(row = c("Negatif Sıralar", "Pozitif Sıralar", "Eşitlikler", "Toplam"), n = c(nneg, npos, nties, npair),
          mr = c(if (nneg) Sn / nneg else NA, if (npos) Sp / npos else NA, NA, NA), sr = c(if (nneg) Sn else NA, if (npos) Sp else NA, NA, NA), `_group` = lab)
        tt <- rders_b_ties(abs(nz)); sg <- sqrt((m * (m + 1) * (2 * m + 1) - 0.5 * sum(tt^3 - tt)) / 24)
        Wst <- min(Sn, Sp); basis <- if (Sp > Sn) "negatif sıralara" else "pozitif sıralara"
        z <- if (m > 0) (Wst - m * (m + 1) / 4) / sg else NA_real_; p <- 2 * stats::pnorm(-abs(z))
        d1 <- -d   # yön: 1. ölçüm - 2. ölçüm (R: wilcox.test(x, y, paired = TRUE))
        meth_w <- "Asimptotik"
        if (alt != "two") { spp <- .np_wsr_spss(d1, alt); z <- spp$zv; p <- spp$p }
        if (exact) { rw0 <- .np_wsr(d1, alt, TRUE); if (rw0$exact) { p <- rw0$p; meth_w <- "Kesin" } }
        if (rstyle) { rw1 <- .np_wsr(d1, alt, if (exact) TRUE else NULL, TRUE); wR[[length(wR) + 1]] <- rders_b_df(v = lab, V = rw1$V, n = rw1$n, p = rw1$p, meth = rw1$method) }
        wt[[length(wt) + 1]] <- rders_b_df(v = lab, z = z, p = p, r = abs(z) / sqrt(2 * npair), meth = meth_w, basis = basis)
        code <- c(code, "wilcox.test(x2, x1, paired = TRUE, exact = FALSE, correct = FALSE)   # Wilcoxon işaretli sıralar (Z tabanlı asimptotik p)",
          if (alt != "two" || exact || rstyle) sprintf("wilcox.test(x1, x2, paired = TRUE, alternative = %s, exact = %s)   # R: V ve p; \"greater\": 1. ölçüm > 2. ölçüm", rders_b_q(.np_alt_r(alt)), if (nties || anyDuplicated(abs(d))) "FALSE" else if (exact) "TRUE" else "NULL"))
        mdn <- stats::median(d)
        apa <- c(apa, sprintf("%s ile %s ölçümleri arasındaki fark Wilcoxon işaretli sıralar testiyle incelenmiştir; %s, Z = %s, %s%s.", a, b, if (is.finite(p) && p < .05) "ölçümler arasında anlamlı fark bulunmuştur" else "ölçümler arasında anlamlı fark bulunmamıştır", rders_fmt(z), rders_b_pp(p), if (eff) sprintf(", r = %s", rders_fmt_nolead(abs(z) / sqrt(2 * npair))) else ""))
        interp <- c(interp, sprintf("%s: %d kişide ikinci ölçüm daha yüksek, %d kişide daha düşük, %d kişide aynı. Fark %s (p %s)%s.", lab, npos, nneg, nties, if (is.finite(p) && p < .05) "istatistiksel olarak anlamlı" else "anlamlı değil", rders_fmt_p(p),
          if (eff) sprintf("; etki büyüklüğü r = %s", rders_fmt_nolead(abs(z) / sqrt(2 * npair))) else ""))
      }
      if ("sign" %in% tests) {
        n <- nneg + npos; mn <- min(nneg, npos)
        if (n <= 25) { p <- min(1, 2 * stats::pbinom(mn, n, 0.5)); z <- NA_real_; meth <- "Kesin (binom)" }
        else { z <- (mn + 0.5 - n / 2) / (sqrt(n) / 2); p <- 2 * stats::pnorm(-abs(z)); meth <- "Asimptotik (Z)" }
        if (alt != "two" || exact) { s_ <- .np_sign_test(-d, 0, alt, conf); p <- s_$p; z <- NA_real_; meth <- if (alt == "two") "Kesin (binom)" else "Kesin (binom, tek yönlü)" }
        if (rstyle) { s_ <- .np_sign_test(-d, 0, alt, conf); sR[[length(sR) + 1]] <- rders_b_df(v = lab, S = s_$S, n = s_$n, p = s_$p, est = s_$est, ci = .np_ci_txt(s_$lo, s_$hi), lev = 100 * s_$level) }
        sr[[length(sr) + 1]] <- rders_b_df(row = c("Negatif Farklar", "Pozitif Farklar", "Eşitlikler", "Toplam"), n = c(nneg, npos, nties, npair), `_group` = lab)
        st[[length(st) + 1]] <- rders_b_df(v = lab, z = z, p = p, meth = meth)
        code <- c(code, "n_neg <- sum(x2 < x1); n_pos <- sum(x2 > x1); binom.test(min(n_neg, n_pos), n_neg + n_pos, 0.5)   # işaret testi (kesin)",
          if (alt != "two" || exact || rstyle) c("# DescTools::SignTest(x1, x2, paired = TRUE) ile aynı sonucu verir: S = sum(x1 > x2), fark sayısı = sum(x1 != x2)",
            sprintf("binom.test(sum(x1 > x2), sum(x1 != x2), 0.5, alternative = %s)   # \"greater\": 1. ölçüm > 2. ölçüm", rders_b_q(.np_alt_r(alt)))))
        apa <- c(apa, sprintf("İşaret testi, %s ile %s arasında %s, %s (%s).", a, b, if (p < .05) "anlamlı fark gösterdi" else "anlamlı fark göstermedi", rders_b_pp(p), meth))
        interp <- c(interp, sprintf("%s (işaret testi): %d pozitif, %d negatif fark; p %s.", lab, npos, nneg, rders_fmt_p(p)))
      }
    }
    if (any(c("mcnemar", "mh") %in% tests) && !(num_ok && length(unique(c(data[[a]], data[[b]]))) > 10)) {
      f1 <- data[[a]]; f2 <- data[[b]]; ok <- !is.na(f1) & !is.na(f2)
      lvs <- if (is.factor(f1) && is.factor(f2)) union(levels(droplevels(f1[ok])), levels(droplevels(f2[ok]))) else as.character(sort(unique(c(f1[ok], f2[ok]))))
      tab <- table(factor(as.character(f1[ok]), levels = lvs), factor(as.character(f2[ok]), levels = lvs)); kk <- length(lvs)
      if ("mcnemar" %in% tests && kk != 2) warnings <- c(warnings, list(rders_warning("PAIR_SKIPPED",
        sprintf("%s: McNemar testi iki düzeyli değişkenler gerektirir (birlikte %d değer var); bu çift için atlandı.", lab, kk))))
      if ("mcnemar" %in% tests && kk == 2) {
        bb <- tab[1, 2]; cc <- tab[2, 1]; nd <- bb + cc
        p <- if (nd == 0) 1 else min(1, 2 * stats::pbinom(min(bb, cc), nd, 0.5)); chi <- if (nd > 25) (abs(bb - cc) - 1)^2 / nd else NA_real_
        pcs <- if (nd > 25) stats::pchisq(chi, 1, lower.tail = FALSE) else p
        if (rstyle && nd > 0) { chi0 <- (bb - cc)^2 / nd; chi1 <- (abs(bb - cc) - 1)^2 / nd
          mcR[[length(mcR) + 1]] <- rders_b_df(v = lab, b = bb, c = cc, chi0 = chi0, p0 = stats::pchisq(chi0, 1, lower.tail = FALSE), chi1 = chi1, p1 = stats::pchisq(chi1, 1, lower.tail = FALSE), pb = p) }
        ct[[length(ct) + 1]] <- rders_b_df(r = lvs, c1 = as.numeric(tab[, 1]), c2 = as.numeric(tab[, 2]), `_group` = a)
        mt[[length(mt) + 1]] <- rders_b_df(v = lab, n = sum(tab), chi = chi, p = pcs, meth = if (nd > 25) "Ki-kare (süreklilik düzeltmeli)" else "Kesin (binom)")
        code <- c(code, "tab <- table(x1, x2); mcnemar.test(tab)   # ki-kare (süreklilik düzeltmeli)",
          "binom.test(min(tab[1, 2], tab[2, 1]), tab[1, 2] + tab[2, 1], 0.5)   # SPSS: ≤25 uyumsuz çiftte kesin binom p",
          "mcnemar.test(tab, correct = FALSE)   # süreklilik düzeltmesiz: (b - c)^2 / (b + c)")
        apa <- c(apa, sprintf("McNemar testi, %s ile %s arasındaki değişimin %s olduğunu gösterdi (N = %d, %s).", a, b, if (pcs < .05) "anlamlı" else "anlamlı olmadığını", sum(tab), rders_b_pp(pcs)))
        interp <- c(interp, sprintf("%s: değişen çiftlerin sayısı %d (%s→%s: %d, %s→%s: %d). Değişim oranı iki yönde %s (p %s).", lab, nd, lvs[1], lvs[2], bb, lvs[2], lvs[1], cc, if (pcs < .05) "eşit değil" else "eşit sayılabilir", rders_fmt_p(pcs)))
      }
      if ("mh" %in% tests && kk >= 2) {
        d_ <- (rowSums(tab) - colSums(tab))[-kk]; S <- -(tab + t(tab)); diag(S) <- rowSums(tab) + colSums(tab) - 2 * diag(tab); S <- S[-kk, -kk, drop = FALSE]
        chi <- tryCatch(as.numeric(t(d_) %*% solve(S, d_)), error = function(e) NA_real_); p <- stats::pchisq(chi, kk - 1, lower.tail = FALSE)
        mh[[length(mh) + 1]] <- rders_b_df(v = lab, k = kk, off = sum(tab) - sum(diag(tab)), chi = chi, df = kk - 1, p = p)
        code <- c(code, "# Stuart-Maxwell marjinal homojenlik: d' S^-1 d  (d = satır - sütun toplamları farkı, S = kovaryans)",
          "tab <- table(x1, x2); k <- nrow(tab); d <- (rowSums(tab) - colSums(tab))[-k]",
          "S <- -(tab + t(tab)); diag(S) <- rowSums(tab) + colSums(tab) - 2 * diag(tab); S <- S[-k, -k]",
          "chi <- drop(t(d) %*% solve(S, d)); pchisq(chi, k - 1, lower.tail = FALSE)")
        apa <- c(apa, sprintf("Marjinal homojenlik testi (Stuart-Maxwell), %s ve %s dağılımlarının %s, χ²(%d) = %s, %s.", a, b, if (is.na(p)) "hesaplanamadı (kovaryans matrisi tekil)" else if (p < .05) "farklı olduğunu gösterdi" else "farklı olmadığını gösterdi", kk - 1, rders_fmt(chi), rders_b_pp(p)))
        interp <- c(interp, sprintf("%s: iki ölçümün kategori dağılımları %s (p %s).", lab, if (is.na(p)) "hesaplanamadı" else if (p < .05) "farklı" else "benzer", rders_fmt_p(p)))
      }
    }
  }
  if (!(length(wr) + length(sr) + length(ct) + length(mh))) rders_stop("BAD_OPTION",
    "Seçilen testler bu değişken çiftlerine uygulanamadı (Wilcoxon/İşaret: sayısal ya da sıralı; McNemar: iki düzeyli değişken gerekir).", message = "no applicable pairs")
  if (length(wr)) { blocks[[length(blocks) + 1]] <- rders_b_tbl("ranks_wilcoxon", "Sıralar (Wilcoxon)", do.call(rbind, wr),
      list(list("row", "", "text"), list("n", "N", "integer"), list("mr", "Sıra Ortalaması", "number", 2), list("sr", "Sıra Toplamı", "number", 2)),
      footnotes = c("a. İkinci ölçüm < birinci ölçüm", "b. İkinci ölçüm > birinci ölçüm", "c. İkinci ölçüm = birinci ölçüm"))
    d <- do.call(rbind, wt); sp <- list(list("v", "Çift", "text"), list("z", "Z"), list("p", if (alt == "two") "Asimp. Sig. (2 yönlü)" else "Sig. (1 yönlü)", "pvalue")); if (eff) sp <- c(sp, list(list("r", "Etki büyüklüğü r")))
    if (alt != "two" || exact) sp <- c(sp, list(list("meth", "Yöntem", "text")))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("test_wilcoxon", "Test İstatistikleri (Wilcoxon)", d[, c(vapply(sp, `[[`, "", 1), "basis")][, vapply(sp, `[[`, "", 1)], sp,
      footnotes = c(paste0("a. Wilcoxon İşaretli Sıralar Testi. Z, ", paste(unique(d$basis), collapse = " / "), " dayanır."), if (eff) "Not. r = |Z| / √N (N = toplam gözlem sayısı = 2 × çift sayısı)." else NULL), vertical = TRUE) }
  if (length(sr)) { blocks[[length(blocks) + 1]] <- rders_b_tbl("freq_sign", "Frekanslar (İşaret Testi)", do.call(rbind, sr), list(list("row", "", "text"), list("n", "N", "integer")),
      footnotes = c("a. İkinci ölçüm < birinci ölçüm", "b. İkinci ölçüm > birinci ölçüm", "c. İkinci ölçüm = birinci ölçüm"))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("test_sign", "Test İstatistikleri (İşaret Testi)", do.call(rbind, st), list(list("v", "Çift", "text"), list("z", "Z"), list("p", paste0("Sig. (", .np_sidew(alt), ")"), "pvalue"), list("meth", "Yöntem", "text")),
      footnotes = "a. İşaret testi. Kesin (binom) yöntemi ≤ 25 gözlemde, Z yaklaşımı daha büyük örneklemde kullanılır.", vertical = TRUE) }
  if (length(wR)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_wilcoxon_r", "R Çıktısı (wilcox.test, eşli)", do.call(rbind, wR),
    list(list("v", "Çift", "text"), list("V", "V", "number", 1), list("n", "N (sıfır fark hariç)", "integer"), list("p", "p", "pvalue"), list("meth", "Yöntem", "text")),
    footnotes = "R: wilcox.test(x1, x2, paired = TRUE, alternative =, exact =, correct = TRUE). V = (1. ölçüm - 2. ölçüm) farklarından pozitiflerin sıra toplamı. Kesin p yalnızca n < 50, bağ ve sıfır fark yoksa.")
  if (length(sR)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_sign_r", "R Çıktısı (SignTest, eşli)", do.call(rbind, sR),
    list(list("v", "Çift", "text"), list("S", "S (1. > 2. sayısı)", "integer"), list("n", "Fark Sayısı", "integer"), list("p", "p (kesin binom)", "pvalue"), list("est", "Medyan Fark"),
         list("ci", paste0("Medyan fark için ", rders_fmt(100 * conf, 1), "% GA"), "text"), list("lev", "Ulaşılan Güven Düzeyi (%)", "number", 1)),
    footnotes = "DescTools::SignTest(x1, x2, paired = TRUE) ile aynı: binom.test(S, n, 0.5); GA sıra istatistiklerinden (ulaşılan gerçek güven düzeyi ile).")
  if (length(ct)) { blocks[[length(blocks) + 1]] <- rders_b_tbl("crosstab_mcnemar", "Çapraz Tablo (McNemar)", do.call(rbind, ct), list(list("r", "Birinci ölçüm", "text"), list("c1", "İkinci ölçüm: 1. düzey", "integer"), list("c2", "İkinci ölçüm: 2. düzey", "integer")))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("test_mcnemar", "Test İstatistikleri (McNemar)", do.call(rbind, mt), list(list("v", "Çift", "text"), list("n", "N", "integer"), list("chi", "Ki-kare"), list("p", "Sig.", "pvalue"), list("meth", "Yöntem", "text")),
      footnotes = "a. McNemar testi. ≤ 25 uyumsuz çiftte iki terimli (binom) dağılımla kesin p kullanılmıştır.", vertical = TRUE) }
  if (length(mcR)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_mcnemar_r", "R Çıktısı (mcnemar.test)", do.call(rbind, mcR),
    list(list("v", "Çift", "text"), list("b", "b (1→2)", "integer"), list("c", "c (2→1)", "integer"), list("chi0", "Ki-kare (düzeltmesiz)"), list("p0", "p", "pvalue"),
         list("chi1", "Ki-kare (süreklilik düzeltmeli)"), list("p1", "p", "pvalue"), list("pb", "Kesin binom p", "pvalue")),
    footnotes = "R: mcnemar.test(tab, correct = FALSE / TRUE). Düzeltmesiz ki-kare = (b − c)² / (b + c).")
  if (length(mh)) blocks[[length(blocks) + 1]] <- rders_b_tbl("test_mh", "Marjinal Homojenlik Testi", do.call(rbind, mh),
    list(list("v", "Çift", "text"), list("k", "Farklı Değer Sayısı", "integer"), list("off", "Köşegen Dışı Olgular", "integer"), list("chi", "Ki-kare (Stuart-Maxwell)"), list("df", "sd", "integer"), list("p", "Asimp. Sig.", "pvalue")),
    footnotes = "Not. SPSS'in sıralı MH istatistiği yerine Stuart-Maxwell ki-karesi hesaplanmıştır.")
  rders_b_finish("np_two_related", "İki İlişkili Örneklem Testleri", blocks, code, warnings, paste(apa, collapse = " "), paste(interp, collapse = " "))
}

# ---- K ilişkili örneklem -----------------------------------------------------------------------
rders_np_k_related <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vars <- rders_b_vars(opts, "vars")
  if (length(vars) < 3) rders_stop("TOO_FEW_OBS", "K ilişkili örneklem testleri için en az 3 değişken seçin.", message = "need three variables")
  rders_check_vars(data, vars)
  tests <- rders_b_multi(opts, "tests", "friedman"); if (!length(tests)) tests <- "friedman"
  k <- length(vars)
  post <- rders_b_bool(opts, "posthoc", FALSE); pmeth <- rders_b_enum(opts, "posthoc_method", c("dunn", "nemenyi"), "dunn")
  need_cc <- any(c("friedman", "kendall_w", "cochran") %in% tests)
  cc <- rders_b_cc(data, vars); n <- cc$n
  if (need_cc && n < 2) rders_stop("TOO_FEW_OBS", "Eksiksiz yanıtlı gözlem sayısı yetersiz.", message = "not enough observations")
  warnings <- if (need_cc) rders_b_na_warning(cc$removed) else list()
  blocks <- list(rders_block_heading("K İlişkili Örneklem Testleri")); apa <- character(); interp <- character()
  code <- c("# K ilişkili örneklem testleri (SPSS: Parametrik Olmayan Testler > K İlişkili Örneklem)",
    sprintf("x <- na.omit(data[, %s])", rders_b_qv(vars)))
  if (any(c("friedman", "kendall_w") %in% tests)) {
    M <- vapply(vars, function(v) rders_b_numeric(cc$d[[v]], v), numeric(n)); M <- matrix(M, n)
    r <- t(apply(M, 1, rank)); r <- matrix(r, n, k); Rj <- colSums(r); mr <- Rj / n
    tsum <- sum(apply(M, 1, function(u) { tb <- table(u); sum(tb^3 - tb) }))
    chi <- 12 * sum((Rj - n * (k + 1) / 2)^2) / (n * k * (k + 1) - tsum / (k - 1)); p <- stats::pchisq(chi, k - 1, lower.tail = FALSE)
    W <- chi / (n * (k - 1))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("ranks", "Sıralar", rders_b_df(v = vars, mr = mr), list(list("v", "Değişken", "text"), list("mr", "Sıra Ortalaması", "number", 2)))
    if ("friedman" %in% tests) {
      blocks[[length(blocks) + 1]] <- rders_b_tbl("test_friedman", "Test İstatistikleri (Friedman)", rders_b_df(n = n, chi = chi, df = k - 1, p = p),
        list(list("n", "N", "integer"), list("chi", "Ki-kare"), list("df", "sd", "integer"), list("p", "Asimp. Sig.", "pvalue")), footnotes = "a. Friedman Testi", vertical = TRUE)
      code <- c(code, "friedman.test(as.matrix(x))   # Friedman ki-kare (tie düzeltmeli)")
      apa <- c(apa, sprintf("Friedman testi, %d ölçüm arasında %s, χ²(%d, N = %d) = %s, %s, Kendall W = %s.", k, if (p < .05) "anlamlı fark gösterdi" else "anlamlı fark göstermedi", k - 1, n, rders_fmt(chi), rders_b_pp(p), rders_fmt_nolead(W)))
      interp <- c(interp, sprintf("Sıra ortalamaları: %s. Ölçümler arasındaki fark %s (χ² = %s, p %s).%s", paste(sprintf("%s = %s", vars, rders_fmt(mr, 2)), collapse = ", "), if (p < .05) "anlamlı" else "anlamlı değil", rders_fmt(chi), rders_fmt_p(p),
        if (p < .05) " Hangi ölçümlerin farklı olduğunu görmek için ikili Wilcoxon testleri (Bonferroni düzeltmeli) yapılabilir." else ""))
    }
    if (post && "friedman" %in% tests) {
      pp <- .np_frd_pairs(mr, n, vars, pmeth)
      if (pmeth == "nemenyi") {
        blocks[[length(blocks) + 1]] <- rders_b_tbl("posthoc_nemenyi", "İkili Karşılaştırmalar (Nemenyi)", pp[, c("cmp_", "ts", "z", "p")],
          list(list("cmp_", "Örneklem 1 - Örneklem 2", "text"), list("ts", "Sıra Ort. Farkı", "number", 3), list("z", "q (Studentized aralık)"), list("p", "Sig.", "pvalue")),
          footnotes = "PMCMRplus::frdAllPairsNemenyiTest ile aynı: q = |R̄i − R̄j| / √(k(k+1)/(6n)) × √2; p = ptukey(q, k, ∞) üst kuyruğu (tek adımda düzeltilmiş).")
        code <- c(code, "# Nemenyi: q <- abs(Rort_i - Rort_j) / sqrt(k * (k + 1) / (6 * n)) * sqrt(2); p <- ptukey(q, k, Inf, lower.tail = FALSE)   # PMCMRplus::frdAllPairsNemenyiTest ile aynı",
          "Rort <- colMeans(t(apply(as.matrix(x), 1, rank))); k <- ncol(x); n <- nrow(x)",
          "ptukey(abs(outer(Rort, Rort, \"-\")) / sqrt(k * (k + 1) / (6 * n)) * sqrt(2), k, Inf, lower.tail = FALSE)   # ikili p matrisi")
      } else {
        blocks[[length(blocks) + 1]] <- rders_b_tbl("posthoc_dunn", "İkili Karşılaştırmalar (Dunn-Bonferroni)", pp,
          list(list("cmp_", "Örneklem 1 - Örneklem 2", "text"), list("ts", "Test İstatistiği", "number", 3), list("se", "Std. Hata"), list("z", "Std. Test İstatistiği"), list("p", "Sig.", "pvalue"), list("padj", "Düzeltilmiş Sig.", "pvalue")),
          footnotes = "SPSS ikili karşılaştırma: z = (R̄i − R̄j) / √(k(k+1)/(6n)); iki yönlü p; düzeltilmiş anlamlılık Bonferroni yöntemiyle hesaplanmıştır.")
        code <- c(code, "# Dunn-Bonferroni (SPSS): z <- (Rort_i - Rort_j) / sqrt(k * (k + 1) / (6 * n)); p <- 2 * pnorm(-abs(z)); düzeltilmiş p = min(1, p * choose(k, 2))",
          "Rort <- colMeans(t(apply(as.matrix(x), 1, rank))); k <- ncol(x); n <- nrow(x)",
          "2 * pnorm(-abs(outer(Rort, Rort, \"-\") / sqrt(k * (k + 1) / (6 * n))))   # ikili iki yönlü p (Bonferroni için choose(k, 2) ile çarpın)")
      }
    }
    if ("kendall_w" %in% tests) {
      blocks[[length(blocks) + 1]] <- rders_b_tbl("test_kendall", "Kendall W Testi", rders_b_df(n = n, w = W, chi = chi, df = k - 1, p = p),
        list(list("n", "N", "integer"), list("w", "Kendall W"), list("chi", "Ki-kare"), list("df", "sd", "integer"), list("p", "Asimp. Sig.", "pvalue")), footnotes = "a. Kendall Uyum Katsayısı", vertical = TRUE)
      code <- c(code, "chi <- friedman.test(as.matrix(x))$statistic; chi / (nrow(x) * (ncol(x) - 1))   # Kendall W")
      if (!"friedman" %in% tests) apa <- c(apa, sprintf("Kendall uyum katsayısı W = %s, χ²(%d, N = %d) = %s, %s.", rders_fmt_nolead(W), k - 1, n, rders_fmt(chi), rders_b_pp(p)))
      interp <- c(interp, sprintf("Kendall W = %s: değerlendirmeler arasındaki uyum %s (0 = uyum yok, 1 = tam uyum).", rders_fmt_nolead(W), if (W < .3) "zayıf" else if (W < .6) "orta" else "güçlü"))
    }
  }
  if ("cochran" %in% tests) {
    lvs <- sort(unique(unlist(lapply(vars, function(v) as.character(cc$d[[v]])))))
    if (is.factor(cc$d[[vars[1]]])) lvs <- unique(unlist(lapply(vars, function(v) levels(droplevels(cc$d[[v]])))))
    if (length(lvs) != 2) rders_stop("NOT_TWO_LEVELS", sprintf("Cochran Q testi için tüm değişkenler aynı iki değeri almalı; %d farklı değer bulundu.", length(lvs)), message = "Cochran Q needs dichotomies")
    B <- vapply(vars, function(v) as.numeric(as.character(cc$d[[v]]) == lvs[2]), numeric(n)); B <- matrix(B, n)
    Cj <- colSums(B); Ri <- rowSums(B); Tt <- sum(B)
    Q <- (k - 1) * (k * sum(Cj^2) - Tt^2) / (k * Tt - sum(Ri^2)); p <- stats::pchisq(Q, k - 1, lower.tail = FALSE)
    fr <- rders_b_df(v = vars, v0 = n - Cj, v1 = Cj)
    blocks[[length(blocks) + 1]] <- rders_b_tbl("freq_cochran", "Frekanslar (Cochran Q)", fr, list(list("v", "Değişken", "text"), list("v0", paste0("Değer: ", lvs[1]), "integer"), list("v1", paste0("Değer: ", lvs[2]), "integer")),
      footnotes = sprintf("Cochran Q testi %s değerini başarı (1) olarak ele alır.", lvs[2]))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("test_cochran", "Test İstatistikleri (Cochran Q)", rders_b_df(n = n, q = Q, df = k - 1, p = p),
      list(list("n", "N", "integer"), list("q", "Cochran Q"), list("df", "sd", "integer"), list("p", "Asimp. Sig.", "pvalue")), vertical = TRUE)
    code <- c(code, "# Cochran Q: ikili (0/1) veriler için",
      sprintf("B <- sapply(x, function(v) as.numeric(as.character(v) == %s)); k <- ncol(B); Cj <- colSums(B); Ri <- rowSums(B); Tt <- sum(B)", rders_b_q(lvs[2])),
      "Q <- (k - 1) * (k * sum(Cj^2) - Tt^2) / (k * Tt - sum(Ri^2)); pchisq(Q, k - 1, lower.tail = FALSE)")
    apa <- c(apa, sprintf("Cochran Q testi, %d ölçüm arasında başarı oranlarının %s, Q(%d, N = %d) = %s, %s.", k, if (p < .05) "anlamlı olarak farklı olduğunu gösterdi" else "anlamlı olarak farklı olmadığını gösterdi", k - 1, n, rders_fmt(Q), rders_b_pp(p)))
    interp <- c(interp, sprintf("Cochran Q: ölçümler arasında %s oranı %s (Q = %s, p %s).", lvs[2], if (p < .05) "anlamlı değişiyor" else "anlamlı değişmiyor", rders_fmt(Q), rders_fmt_p(p)))
  }
  if ("durbin" %in% tests) {
    Mraw <- vapply(vars, function(v) rders_b_numeric(data[[v]], v), numeric(nrow(data))); Mraw <- matrix(Mraw, nrow(data)); colnames(Mraw) <- vars
    Mraw <- Mraw[rowSums(!is.na(Mraw)) > 0, , drop = FALSE]
    du <- .np_durbin(Mraw)
    if (!du$balanced) warnings <- c(warnings, list(rders_warning("UNBALANCED", "İki tedavinin birlikte göründüğü blok sayısı her çift için eşit değil; tasarım dengeli tamamlanmamış blok (BIBD) değil, sonuçlar yaklaşıktır.")))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("durbin_design", "Durbin Tasarımı", rders_b_df(t = du$t, k = du$k, b = du$b, r = du$r, lam = du$lambda),
      list(list("t", "Tedavi (t)", "integer"), list("k", "Blok Başına Ölçüm (k)", "integer"), list("b", "Blok (b)", "integer"), list("r", "Tedavi Başına Tekrar (r)", "integer"), list("lam", "λ = r(k−1)/(t−1)", "number", 2)))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("ranks_durbin", "Sıra Toplamları (Durbin)", rders_b_df(v = vars, rs = unname(du$Rj), mr = unname(du$Rj) / du$r), list(list("v", "Tedavi", "text"), list("rs", "Sıra Toplamı", "number", 2), list("mr", "Ortalama Sıra", "number", 2)),
      footnotes = "Sıralar yalnızca her bloktaki dolu hücreler arasında verilmiştir (eşit değerlerde ortalama sıra).")
    blocks[[length(blocks) + 1]] <- rders_b_tbl("test_durbin", "Test İstatistikleri (Durbin)", rders_b_df(chi = du$T1, df = du$df1, p = du$p, F = du$F, df2 = du$df2, pF = du$pF),
      list(list("chi", "Durbin T (ki-kare)"), list("df", "sd", "integer"), list("p", "Asimp. Sig.", "pvalue"), list("F", "F yaklaşımı (Conover)"), list("df2", "sd2", "integer"), list("pF", "F için Sig.", "pvalue")),
      footnotes = "a. agricolae::durbin.test ile aynı T ve p. F yaklaşımı: Conover (1999).")
    if (post) {
      cmp <- utils::combn(du$t, 2); pr <- lapply(seq_len(ncol(cmp)), function(c_) { i <- cmp[1, c_]; j <- cmp[2, c_]; dif <- du$Rj[i] - du$Rj[j]; tv <- dif / du$sdif
        rders_b_df(cmp_ = paste(vars[i], vars[j], sep = " - "), dif = unname(dif), tv = unname(tv), p = 2 * stats::pt(-abs(tv), du$df2)) })
      blocks[[length(blocks) + 1]] <- rders_b_tbl("posthoc_durbin", "İkili Karşılaştırmalar (Durbin / Conover)", do.call(rbind, pr),
        list(list("cmp_", "Tedavi 1 - Tedavi 2", "text"), list("dif", "Sıra Toplamı Farkı", "number", 2), list("tv", "t"), list("p", "Sig. (düzeltmesiz)", "pvalue")),
        footnotes = sprintf("t = fark / √(2r(A − C)(1 − T/(b(k−1)))/sd2), sd2 = %d (agricolae::durbin.test). Çoklu karşılaştırma düzeltmesi uygulanmamıştır.", as.integer(du$df2)))
    }
    apa <- c(apa, sprintf("Durbin testi (dengeli tamamlanmamış blok), %d tedavi arasında %s, T(%d) = %s, %s.", du$t, if (is.finite(du$p) && du$p < .05) "anlamlı fark gösterdi" else "anlamlı fark göstermedi", du$df1, rders_fmt(du$T1), rders_b_pp(du$p)))
    interp <- c(interp, sprintf("Durbin: her blokta %d tedaviden yalnızca %d tanesi ölçüldü (b = %d blok, r = %d). T = %s (p %s); F yaklaşımı F(%d, %d) = %s (p %s).", du$t, du$k, du$b, du$r, rders_fmt(du$T1), rders_fmt_p(du$p), du$df1, du$df2, rders_fmt(du$F), rders_fmt_p(du$pF)))
    code <- c(code, "# Durbin testi (agricolae::durbin.test ile aynı T ve p): eksik hücre = o blokta o tedavi yok",
      sprintf("M <- as.matrix(data[, %s])   # satır = blok, sütun = tedavi", rders_b_qv(vars)),
      "R <- t(apply(M, 1, function(u) { o <- rep(NA, length(u)); o[!is.na(u)] <- rank(u[!is.na(u)]); o }))   # blok içi sıralar",
      "t <- ncol(M); b <- nrow(M); k <- sum(!is.na(M[1, ])); r <- sum(!is.na(M[, 1])); Rj <- colSums(R, na.rm = TRUE)",
      "A <- sum(R^2, na.rm = TRUE); C <- b * k * (k + 1)^2 / 4",
      "T1 <- (t - 1) * sum((Rj - r * (k + 1) / 2)^2) / (A - C); pchisq(T1, t - 1, lower.tail = FALSE)")
  }
  rders_b_finish("np_k_related", "K İlişkili Örneklem Testleri", blocks, code, warnings, paste(apa, collapse = " "), paste(interp, collapse = " "))
}
