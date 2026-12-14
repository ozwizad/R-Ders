# Tek Yönlü ANOVA (SPSS: Analyze > Compare Means > One-Way ANOVA)

# Welch ve Brown-Forsythe sağlam testleri
.a_welch <- function(o) {
  k <- o$k; n <- o$n; m <- o$m; v <- o$v
  if (any(n < 2) || any(is.na(v)) || any(v == 0)) return(c(F = NA, df1 = k - 1, df2 = NA, p = NA))
  w <- n / v; sw <- sum(w); mw <- sum(w * m) / sw; lam <- sum((1 - w / sw)^2 / (n - 1))
  Fv <- (sum(w * (m - mw)^2) / (k - 1)) / (1 + 2 * (k - 2) / (k^2 - 1) * lam); df2 <- (k^2 - 1) / (3 * lam)
  c(F = Fv, df1 = k - 1, df2 = df2, p = stats::pf(Fv, k - 1, df2, lower.tail = FALSE))
}
.a_bf <- function(o) {
  k <- o$k; n <- o$n; m <- o$m; v <- o$v; N <- o$N
  if (any(n < 2) || any(is.na(v))) return(c(F = NA, df1 = k - 1, df2 = NA, p = NA))
  cj <- (1 - n / N) * v; Fv <- sum(n * (m - o$gm)^2) / sum(cj); df2 <- 1 / sum((cj / sum(cj))^2 / (n - 1))
  c(F = Fv, df1 = k - 1, df2 = df2, p = stats::pf(Fv, k - 1, df2, lower.tail = FALSE))
}

rders_anova_oneway <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    dvs <- .a_slot(data, opts, "dv", min = 1, max = 20, numeric = TRUE, label = "Bağımlı Liste")
    fv <- .a_slot(data, opts, "factor", min = 1, max = 1, label = "Faktör")
    do_desc <- .a_bool(opts, "descriptives", TRUE); do_hom <- .a_bool(opts, "homogeneity", TRUE)
    robust <- .a_multi(opts, "robust", character(), c("welch", "bf")); do_eff <- .a_bool(opts, "effect", TRUE)
    ph <- .a_multi(opts, "posthoc", character(), c("tukey", "snk", "bonferroni", "scheffe", "lsd", "sidak", "games_howell", "tamhane", "dunnett"))
    dun_ctl <- .a_enum(opts, "dunnett_control", "first", c("first", "last"))
    ctr_txt <- paste(as.character(unlist(rders_opt(opts, "contrasts", ""))), collapse = ";")
    do_plot <- .a_bool(opts, "means_plot", FALSE)
    if (fv %in% dvs) rders_stop("BAD_OPTION", "Bağımlı değişken ile faktör aynı değişken olamaz.", message = "duplicate variables")
    ctx <- .a_ctx(); .a_heading(ctx, "Tek Yönlü ANOVA")
    gfac <- .a_factor(data[[fv]])
    ap <- character(); ip <- character(); items <- list(); done <- 0
    for (v in dvs) {
      y <- data[[v]]; ok <- !is.na(y) & !is.na(gfac); .a_na_warn(ctx, sum(!ok), sprintf("'%s'", v))
      g <- droplevels(gfac[ok]); y <- y[ok]
      if (nlevels(g) < 2) { .a_warn(ctx, "NOT_TWO_LEVELS", sprintf("'%s' için faktörün en az 2 düzeyi olmalı; atlandı.", v)); next }
      o <- .a_oneway(y, g)
      if (o$dfw < 1) { .a_warn(ctx, "TOO_FEW_OBS", sprintf("'%s': grup içi serbestlik derecesi 0; atlandı.", v)); next }
      if (!is.finite(o$sst) || o$sst == 0 || !is.finite(o$msw) || o$msw == 0) { .a_warn(ctx, "ZERO_VARIANCE", sprintf("'%s': değişkenlik yok (toplam ya da grup içi varyans sıfır); F hesaplanamaz, atlandı.", v)); next }
      done <- done + 1; k <- o$k; lev <- o$lev
      if (length(dvs) > 1 || TRUE) .a_heading(ctx, v)
      if (do_desc) {
        rows <- lapply(seq_len(k), function(i) { se <- sqrt(o$v[i] / o$n[i]); tc <- if (o$n[i] > 1) qt(.975, o$n[i] - 1) else NA_real_; x <- y[g == lev[i]]
          list(level = lev[i], n = o$n[i], mean = o$m[i], sd = sqrt(o$v[i]), se = se, lo = o$m[i] - tc * se, hi = o$m[i] + tc * se, min = min(x), max = max(x)) })
        sd_all <- sd(y); se_all <- sd_all / sqrt(o$N); tc <- qt(.975, o$N - 1)
        rows[[k + 1L]] <- list(level = "Toplam", n = o$N, mean = o$gm, sd = sd_all, se = se_all, lo = o$gm - tc * se_all, hi = o$gm + tc * se_all, min = min(y), max = max(y), `_bold` = TRUE)
        .a_table(ctx, paste0("aw_desc_", v), paste0("Betimsel İstatistikler: ", v), rows,
          list(.a_c("level", fv, "text"), .a_c("n", "N", "integer"), .a_c("mean", "Ortalama"), .a_c("sd", "Std. sapma"), .a_c("se", "Std. Hata", "number", 3), .a_c("lo", "Alt sınır"), .a_c("hi", "Üst sınır"), .a_c("min", "Minimum"), .a_c("max", "Maksimum")),
          groups = list(.a_gm("", 5), .a_gm("Ortalama için %95 GA", 2), .a_gm("", 2)))
      }
      lv <- list(mean = .a_levene(y, g, "mean"), median = .a_levene(y, g, "median"), trimmed = .a_levene(y, g, "trimmed"))
      if (do_hom) {
        rows <- list(list(src = "Ortalamaya dayalı", f = lv$mean$F, df1 = lv$mean$df1, df2 = lv$mean$df2, p = lv$mean$p),
                     list(src = "Medyana dayalı", f = lv$median$F, df1 = lv$median$df1, df2 = lv$median$df2, p = lv$median$p),
                     list(src = "Medyana dayalı ve düzeltilmiş sd ile", f = lv$median$F, df1 = lv$median$df1, df2 = lv$median$df2adj, p = lv$median$padj),
                     list(src = "Budanmış ortalamaya dayalı", f = lv$trimmed$F, df1 = lv$trimmed$df1, df2 = lv$trimmed$df2, p = lv$trimmed$p))
        .a_table(ctx, paste0("aw_levene_", v), paste0("Varyansların Homojenliği Testi: ", v), rows,
          list(.a_c("src", "", "text"), .a_c("f", "Levene istatistiği", "number", 3, italic = TRUE), .a_c("df1", "sd1", "integer"), .a_c("df2", "sd2", "number", 3), .a_c("p", "Sig.", "pvalue", bounded = TRUE)))
      }
      items[[length(items) + 1L]] <- .a_item(paste0("Varyans homojenliği (Levene): ", v), lv$mean$F, lv$mean$p, lv$mean$p >= .05,
        if (lv$mean$p >= .05) "Varyanslar homojen; klasik ANOVA uygundur." else "Varyanslar homojen değil; Welch/Brown-Forsythe testini ve Games-Howell post hoc'unu tercih edin.")
      for (i in seq_len(k)) { xx <- y[g == lev[i]]
        if (length(xx) >= 3 && length(xx) <= 5000 && sd(xx) > 0) { sw <- shapiro.test(xx)
          items[[length(items) + 1L]] <- .a_item(sprintf("Normallik (Shapiro-Wilk): %s, %s", v, lev[i]), unname(sw$statistic), sw$p.value, sw$p.value >= .05,
            if (sw$p.value >= .05) "Normallik varsayımı reddedilmedi." else "Normallikten sapma var; Kruskal-Wallis testini de düşünün.") } }
      .a_table(ctx, paste0("aw_anova_", v), paste0("ANOVA: ", v),
        list(list(src = "Gruplar arası", ss = o$ssb, df = o$dfb, ms = o$msb, f = o$F, p = o$p), list(src = "Gruplar içi", ss = o$ssw, df = o$dfw, ms = o$msw, f = NA_real_, p = NA_real_),
             list(src = "Toplam", ss = o$sst, df = o$N - 1, ms = NA_real_, f = NA_real_, p = NA_real_, `_bold` = TRUE)),
        list(.a_c("src", "", "text"), .a_c("ss", "Kareler toplamı", "number", 3), .a_c("df", "sd", "integer"), .a_c("ms", "Kareler ortalaması", "number", 3), .a_c("f", "F", "number", 3, italic = TRUE), .a_c("p", "Sig.", "pvalue", bounded = TRUE)))
      wl <- .a_welch(o); bf <- .a_bf(o)
      if (length(robust)) {
        rrows <- c(if ("welch" %in% robust) list(list(test = "Welch", f = wl[["F"]], df1 = wl[["df1"]], df2 = wl[["df2"]], p = wl[["p"]])),
                   if ("bf" %in% robust) list(list(test = "Brown-Forsythe", f = bf[["F"]], df1 = bf[["df1"]], df2 = bf[["df2"]], p = bf[["p"]])))
        .a_table(ctx, paste0("aw_robust_", v), paste0("Ortalamaların Eşitliğinin Sağlam Testleri: ", v), rrows,
          list(.a_c("test", "", "text"), .a_c("f", "İstatistik (a)", "number", 3, italic = TRUE), .a_c("df1", "sd1", "integer"), .a_c("df2", "sd2", "number", 3), .a_c("p", "Sig.", "pvalue", bounded = TRUE)),
          footnotes = "a. Asimptotik olarak F dağılımlıdır.")
      }
      eta2 <- o$ssb / o$sst
      if (do_eff) {
        nbar <- o$N / k; ci <- .a_ncf_eta_ci(o$F, o$dfb, o$dfw, 95)
        erows <- list(list(kind = "Eta kare", est = eta2, lo = ci[1], hi = ci[2]),
                      list(kind = "Epsilon kare", est = (o$ssb - o$dfb * o$msw) / o$sst, lo = NA_real_, hi = NA_real_),
                      list(kind = "Omega kare (sabit etkili)", est = (o$ssb - o$dfb * o$msw) / (o$sst + o$msw), lo = NA_real_, hi = NA_real_),
                      list(kind = "Omega kare (rastgele etkili)", est = (o$msb - o$msw) / (o$msb + (nbar - 1) * o$msw), lo = NA_real_, hi = NA_real_))
        .a_table(ctx, paste0("aw_effect_", v), paste0("ANOVA Etki Büyüklükleri: ", v), erows,
          list(.a_c("kind", "", "text"), .a_c("est", "Nokta tahmini", "number", 3, bounded = TRUE), .a_c("lo", "%95 GA alt", "number", 3, bounded = TRUE), .a_c("hi", "%95 GA üst", "number", 3, bounded = TRUE)),
          footnotes = c("Eta kare için güven aralığı merkezi olmayan F dağılımına dayanır; diğer ölçüler için güven aralığı hesaplanmamıştır.",
                        "Rastgele etkili omega kare, dengeli düzen varsayımıyla (n = N/k) hesaplanmıştır."))
      }
      sigpairs <- character()
      ctr <- .a_parse_contrasts(ctr_txt, k, ctx)
      for (m in ph) {
        if (m == "dunnett" && k < 2) next
        # ptukey/qtukey en az 2 serbestlik derecesi ister (sd = 1'de NaN üretir): Tukey ve S-N-K atlanır
        if (m %in% c("tukey", "snk") && o$dfw < 2) {
          .a_warn(ctx, "TOO_FEW_OBS", sprintf("'%s': grup içi serbestlik derecesi %d; Tukey/S-N-K için en az 2 gerekir, atlandı.", v, as.integer(o$dfw))); next
        }
        if (m == "snk") { .a_subsets_table(ctx, paste0("aw_subsets_snk_", v), .a_subsets("snk", lev, o$m, o$n, o$msw, o$dfw), fv, v, o$msw); next }
        cidx <- if (dun_ctl == "last") k else 1L
        p_ <- .a_posthoc(m, lev, o$m, o$n, o$msw, o$dfw, o$v, control = cidx)
        .a_ph_table(ctx, paste0("aw_ph_", m, "_", v), m, v, p_,
                    extra_note = if (m == "dunnett") "Dunnett t testleri bir grubu kontrol olarak alır ve diğer tüm grupları onunla karşılaştırır; p değerleri çok değişkenli t dağılımının sayısal integralidir (hata < 1e-8)." else if (m == "tamhane") "Tamhane T2: Welch serbestlik dereceli, Šidák düzeltmeli ikili t testleri (varyanslar eşit varsayılmaz)." else NULL,
                    label = if (m == "dunnett") sprintf("Dunnett t (2 yönlü; kontrol: %s)", lev[cidx]) else NULL)
        if (m == "tukey") .a_subsets_table(ctx, paste0("aw_subsets_", v), .a_subsets("tukey", lev, o$m, o$n, o$msw, o$dfw), fv, v, o$msw)
        if (is.null(sigpairs) || !length(sigpairs)) { sp <- p_[p_$p < .05 & match(p_$i, lev) < match(p_$j, lev), , drop = FALSE]
          if (m == "dunnett") sp <- p_[p_$p < .05, , drop = FALSE]
          sigpairs <- if (nrow(sp)) sprintf("%s – %s (p %s)", sp$i, sp$j, vapply(sp$p, .a_pt, "")) else "(anlamlı çift yok)"; attr(sigpairs, "m") <- m }
      }
      if (!is.null(ctr)) .a_contrast_tables(ctx, v, fv, lev, o, ctr)
      if (do_plot) .a_plot(ctx, paste0("aw_plot_", v), paste0("Ortalamalar Grafiği: ", v), "line", list(categories = I(lev), series = list(list(name = v, values = rders_arr(o$m)))), fv, paste0(v, " ortalaması"))
      useW <- lv$mean$p < .05 && !is.na(wl[["F"]])
      stat_txt <- if (useW) sprintf("varyans homojenliği varsayımı ihlal edildiği için (Levene %s) Welch testi kullanıldı: F(%s, %s) = %s, %s", .a_p(lv$mean$p), format(wl[["df1"]]), .a_fmt(wl[["df2"]]), .a_fmt(wl[["F"]]), .a_p(wl[["p"]]))
                 else sprintf("F(%d, %d) = %s, %s", o$dfb, o$dfw, .a_fmt(o$F), .a_p(o$p))
      psig <- if (useW) wl[["p"]] else o$p
      ap <- c(ap, sprintf("%s için gruplar arasında %s (%s), η² = %s.", v, if (psig < .05) "anlamlı bir fark bulundu" else "anlamlı bir fark bulunmadı", stat_txt, .a_fmtb(eta2)))
      ip <- c(ip, sprintf("%s: %s. Eta kare = %s: %s düzeyde bir etki (varyansın yaklaşık %%%s'i faktörle açıklanıyor). %s%s", v,
        if (o$p < .05) sprintf("Grup ortalamaları arasındaki fark istatistiksel olarak anlamlı (F = %s, p %s)", .a_fmt(o$F), .a_pt(o$p)) else sprintf("Grup ortalamaları arasında istatistiksel olarak anlamlı fark yok (F = %s, p %s)", .a_fmt(o$F), .a_pt(o$p)),
        .a_fmtb(eta2), .a_eta_word(eta2), .a_fmt(100 * eta2, 1),
        if (lv$mean$p < .05) sprintf("Uyarı: Levene testi varyansların eşit olmadığını gösteriyor (p %s); Welch testi (F = %s, p %s) ve Games-Howell post hoc'u daha güvenilirdir. ", .a_pt(lv$mean$p), .a_fmt(wl[["F"]]), .a_pt(wl[["p"]])) else "Varyans homojenliği varsayımı karşılanıyor. ",
        if (length(sigpairs) && o$p < .05) sprintf("Post hoc (%s) anlamlı çiftler: %s.", .a_ph_label[[attr(sigpairs, "m")]], paste(sigpairs, collapse = "; ")) else if (o$p < .05 && !length(ph)) "Hangi grupların farklı olduğunu görmek için post hoc test seçin." else ""))
    }
    if (!done) rders_stop("TOO_FEW_OBS", "Hiçbir bağımlı değişken için ANOVA hesaplanamadı.", message = "no results")
    .a_assump(ctx, items); .a_text(ctx, "apa", ap); .a_text(ctx, "interpretation", ip)
    ctx$code <- c("# Tek yönlü ANOVA (SPSS: Analiz > Ortalamaları Karşılaştır > Tek Yönlü ANOVA)",
      sprintf("g <- factor(%s)", .a_dv(fv)),
      unlist(lapply(dvs, function(v) c(sprintf("y <- %s", .a_dv(v)), "fit <- aov(y ~ g)", "summary(fit)                         # ANOVA tablosu",
        "tapply(y, g, function(x) c(N = length(x), Ort = mean(x), SS = sd(x)))   # betimsel",
        "# Levene (ortalamaya dayalı) = mutlak sapmalar üzerinde ANOVA", "z <- abs(y - ave(y, g, FUN = function(x) mean(x, na.rm = TRUE))); anova(lm(z ~ g))",
        if (length(robust)) c("oneway.test(y ~ g, var.equal = FALSE)    # Welch"),
        if (do_eff) c("ss <- summary(fit)[[1]][[\"Sum Sq\"]]; df <- summary(fit)[[1]][[\"Df\"]]; msw <- ss[2] / df[2]",
                      "eta2 <- ss[1] / sum(ss); omega2 <- (ss[1] - df[1] * msw) / (sum(ss) + msw); c(eta2 = eta2, omega2 = omega2)"),
        if ("tukey" %in% ph) "TukeyHSD(fit)",
        if ("bonferroni" %in% ph) "pairwise.t.test(y, g, p.adjust.method = \"bonferroni\")  # (SPSS havuzlanmış SS kullanır)",
        if ("lsd" %in% ph) "pairwise.t.test(y, g, p.adjust.method = \"none\")",
        if ("sidak" %in% ph) "p_lsd <- pairwise.t.test(y, g, p.adjust.method = \"none\")$p.value; 1 - (1 - p_lsd)^choose(nlevels(g), 2)  # Šidák",
        if ("scheffe" %in% ph) c("# Scheffé: F = (fark^2 / (MSE*(1/ni+1/nj))) / (k-1), p = pf(F, k-1, df_hata, lower.tail = FALSE)"),
        if ("games_howell" %in% ph) "# Games-Howell: q = |fark| / sqrt((v_i/n_i + v_j/n_j)/2); p = ptukey(q, k, df_welch, lower.tail = FALSE)",
        if ("dunnett" %in% ph) sprintf("# Dunnett (kontrol = %s grup): çok değişkenli t dağılımı gerekir (paket: multcomp::glht(fit, multcomp::mcp(g = \"Dunnett\"))); R-Ders iki boyutlu sayısal integral kullanır", if (dun_ctl == "last") "son" else "ilk"),
        if ("tamhane" %in% ph) "# Tamhane T2: Welch t (df Welch-Satterthwaite) ve Šidák düzeltmesi: p = 1 - (1 - p_welch)^choose(k, 2)",
        if ("snk" %in% ph) c("# S-N-K: ortalamalar sıralanır; r ortalamayı kapsayan aralık için q = (maks - min) / sqrt(MSE / n_h), p = ptukey(q, r, df_hata, lower.tail = FALSE)",
                            "# Aralıklar büyükten küçüğe sınanır; anlamlı olmayan bir aralığın içindeki aralıklar da anlamlı sayılmaz (homojen alt küme)"),
        if (!is.null(ctr)) c("# Kontrastlar: değer = sum(c * ortalama); SH = sqrt(MSE * sum(c^2 / n)); t = değer / SH; sd = N - k",
                            "# (varyanslar eşit değilse: SH = sqrt(sum(c^2 * s^2 / n)), sd Welch-Satterthwaite)"),
        if (do_plot) "plot(tapply(y, g, mean), type = \"b\", xaxt = \"n\"); axis(1, 1:nlevels(g), levels(g))"))))
    .a_done(ctx, "anova_oneway", "Tek Yönlü ANOVA")
  })
}
