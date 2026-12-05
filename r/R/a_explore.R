# Keşfet (SPSS: Analyze > Descriptive Statistics > Explore)

rders_explore <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    dvs <- .a_slot(data, opts, "dv", min = 1, max = 20, numeric = TRUE, label = "Bağımlı Liste")
    fac <- .a_slot_opt(data, opts, "factor", min = 0, max = 1, label = "Faktör Listesi")
    conf <- .a_num(opts, "conf", 95, 50, 99.9)
    do_pct <- .a_bool(opts, "percentiles", FALSE); do_out <- .a_bool(opts, "outliers", TRUE)
    do_norm <- .a_bool(opts, "normality", TRUE); do_box <- .a_bool(opts, "boxplot", TRUE); do_hist <- .a_bool(opts, "histogram", FALSE)
    ctx <- .a_ctx()
    nr <- nrow(data); rowid <- seq_len(nr)
    cc <- .a_cc(data, c(dvs, fac))
    gf <- if (length(fac)) .a_factor(data[[fac]]) else NULL
    ntot_all <- nr
    if (sum(cc) == 0) rders_stop("ALL_NA", "Seçilen değişkenlerde eksiksiz hiç gözlem yok.", fix = "colSums(!is.na(data))")
    .a_na_warn(ctx, sum(!cc), "Keşfet (liste bazında dışlama)")
    use <- cc
    grp_levels <- if (length(fac)) levels(droplevels(gf[use])) else "Tümü"
    gl <- function(g) if (length(fac)) paste0(dvs_cur, ": ", g) else dvs_cur
    .a_heading(ctx, "Keşfet")

    combos <- list()
    for (v in dvs) for (g in grp_levels) {
      idx <- if (length(fac)) which(use & !is.na(gf) & gf == g) else which(use)
      combos[[length(combos) + 1L]] <- list(dv = v, g = g, idx = idx, x = data[[v]][idx],
                                            label = if (length(fac)) paste0(v, " — ", fac, " = ", g) else v)
    }
    # 1) Durum işleme özeti
    rows <- lapply(combos, function(cb) {
      tot <- if (length(fac)) sum(!is.na(gf) & gf == cb$g) else ntot_all
      valid <- length(cb$idx)
      list(label = cb$label, nv = valid, pv = 100 * valid / tot, nm = tot - valid, pm = 100 * (tot - valid) / tot, nt = tot, pt = 100)
    })
    .a_table(ctx, "case_summary", "Durum İşleme Özeti", rows,
      list(.a_c("label", "Bağımlı değişken", "text"), .a_c("nv", "N", "integer"), .a_c("pv", "Yüzde", "percent", 1),
           .a_c("nm", "N", "integer"), .a_c("pm", "Yüzde", "percent", 1), .a_c("nt", "N", "integer"), .a_c("pt", "Yüzde", "percent", 1)),
      groups = list(.a_gm("", 1), .a_gm("Geçerli", 2), .a_gm("Eksik", 2), .a_gm("Toplam", 2)))

    # 2) Tanımlayıcılar
    cil <- paste0("Ortalama için %", format(conf), " güven aralığı")
    rows <- list(); sums <- list()
    for (cb in combos) {
      x <- cb$x; n <- length(x)
      if (n < 2) { .a_warn(ctx, "TOO_FEW_OBS", sprintf("%s: yalnızca %d gözlem var; çoğu istatistik hesaplanamadı.", cb$label, n)) }
      m <- if (n) mean(x) else NA; s <- if (n > 1) sd(x) else NA; se <- s / sqrt(n)
      tc <- if (n > 1) stats::qt(1 - (1 - conf / 100) / 2, n - 1) else NA
      q <- .a_q6(x, c(.25, .75)); skew <- rders_skew(x); kurt <- rders_kurt(x)
      st <- list(n = n, mean = m, sd = s, se = se, lo = m - tc * se, hi = m + tc * se, trim = if (n) .a_trim5(x) else NA,
                 median = if (n) median(x) else NA, var = s^2, min = if (n) min(x) else NA, max = if (n) max(x) else NA,
                 iqr = q[2] - q[1], skew = skew, se_skew = .a_se_skew(n), kurt = kurt, se_kurt = .a_se_kurt(n))
      sums[[length(sums) + 1L]] <- c(list(label = cb$label, dv = cb$dv, g = cb$g), st)
      mk <- function(lab, val, sev = NA_real_) list(stat = lab, value = val, se = sev, `_group` = cb$label)
      rows <- c(rows, list(mk("Ortalama", m, se), mk(paste0(cil, " — alt sınır"), st$lo), mk(paste0(cil, " — üst sınır"), st$hi),
        mk("%5 budanmış ortalama", st$trim), mk("Medyan", st$median), mk("Varyans", st$var), mk("Std. sapma", s),
        mk("Minimum", st$min), mk("Maksimum", st$max), mk("Ranj", st$max - st$min), mk("Çeyrekler arası ranj", st$iqr),
        mk("Çarpıklık", skew, st$se_skew), mk("Basıklık", kurt, st$se_kurt)))
    }
    .a_table(ctx, "explore_desc", "Tanımlayıcı İstatistikler", rows,
      list(.a_c("stat", "", "text"), .a_c("value", "İstatistik", "number", 3), .a_c("se", "Std. Hata", "number", 3)),
      footnotes = c("Çeyrekler arası ranj, SPSS 'ağırlıklı ortalama' yüzdelikleriyle (R: quantile type = 6) hesaplanmıştır.",
                    "%5 budanmış ortalama: her uçtan gözlemlerin %5'i atılarak (kesirli kısım ağırlıklı) hesaplanır."))

    # 3) Yüzdelikler
    if (do_pct) {
      pp <- c(5, 10, 25, 50, 75, 90, 95); rows <- list()
      for (cb in combos) {
        v <- .a_q6(cb$x, pp / 100); r1 <- as.list(setNames(v, paste0("p", pp))); r1$method <- "Ağırlıklı ortalama (Tanım 1)"; r1[["_group"]] <- cb$label
        h <- if (length(cb$x)) .a_hinges(cb$x) else rep(NA_real_, 5)
        r2 <- as.list(setNames(rep(NA_real_, 7), paste0("p", pp))); r2$p25 <- h[2]; r2$p50 <- h[3]; r2$p75 <- h[4]
        r2$method <- "Tukey menteşeleri"; r2[["_group"]] <- cb$label
        rows <- c(rows, list(r1[c("method", paste0("p", pp), "_group")], r2[c("method", paste0("p", pp), "_group")]))
      }
      .a_table(ctx, "explore_pct", "Yüzdelikler", rows,
        c(list(.a_c("method", "", "text")), lapply(pp, function(p) .a_c(paste0("p", p), as.character(p), "number", 3))),
        groups = list(.a_gm("", 1), .a_gm("Yüzdelikler", 7)))
    }

    # 4) Normallik testleri
    nitems <- list()
    if (do_norm) {
      rows <- list(); anyast <- FALSE
      for (cb in combos) {
        x <- cb$x; n <- length(x)
        lil <- if (n >= 3) .a_lilliefors(x) else list(D = NA_real_, p = NA_real_)
        sw <- if (n >= 3 && n <= 5000 && sd(x) > 0) tryCatch(stats::shapiro.test(x), error = function(e) NULL) else NULL
        kp <- if (is.na(lil$p)) NA_real_ else if (lil$p >= .2) .a_cell(.2, "*") else lil$p
        if (!is.na(lil$p) && lil$p >= .2) anyast <- TRUE
        rows[[length(rows) + 1L]] <- list(label = cb$label, ks = lil$D, ksdf = n, ksp = kp,
          sw = if (is.null(sw)) NA_real_ else unname(sw$statistic), swdf = n, swp = if (is.null(sw)) NA_real_ else sw$p.value)
        if (is.null(sw) && n > 5000) .a_warn(ctx, "TOO_FEW_OBS", sprintf("%s: Shapiro-Wilk 5000 gözlemden fazlasında hesaplanamaz.", cb$label))
        if (!is.null(sw)) nitems[[length(nitems) + 1L]] <- .a_item(paste0("Normallik (Shapiro-Wilk): ", cb$label), unname(sw$statistic), sw$p.value, sw$p.value >= .05,
            if (sw$p.value >= .05) "Normallik varsayımı reddedilmedi." else "Dağılım normalden anlamlı sapıyor; parametrik testlerde dikkatli olun.")
        cb$sw <- sw
      }
      fn <- c("a. Lilliefors anlamlılık düzeltmesi", if (anyast) "*. Bu, gerçek anlamlılığın alt sınırıdır.")
      .a_table(ctx, "explore_norm", "Normallik Testleri", rows,
        list(.a_c("label", "", "text"), .a_c("ks", "İstatistik", "number", 3), .a_c("ksdf", "sd", "integer"), .a_c("ksp", "Sig.", "pvalue", bounded = TRUE),
             .a_c("sw", "İstatistik", "number", 3), .a_c("swdf", "sd", "integer"), .a_c("swp", "Sig.", "pvalue", bounded = TRUE)),
        groups = list(.a_gm("", 1), .a_gm("Kolmogorov-Smirnov (a)", 3), .a_gm("Shapiro-Wilk", 3)), footnotes = fn)
      .a_assump(ctx, nitems)
    }

    # 5) Uç değerler
    if (do_out) {
      rows <- list()
      for (cb in combos) {
        x <- cb$x; ids <- cb$idx; n <- length(x)
        if (!n) next
        oh <- order(-x, ids); ol <- order(x, ids); k <- min(5, n)
        for (i in seq_len(k)) rows[[length(rows) + 1L]] <- list(kind = if (i == 1) "En yüksek" else "", order = i, case = ids[oh[i]], value = x[oh[i]], `_group` = cb$label)
        for (i in seq_len(k)) rows[[length(rows) + 1L]] <- list(kind = if (i == 1) "En düşük" else "", order = i, case = ids[ol[i]], value = x[ol[i]], `_group` = cb$label)
      }
      .a_table(ctx, "explore_extreme", "Uç Değerler", rows,
        list(.a_c("kind", "", "text"), .a_c("order", "", "integer"), .a_c("case", "Gözlem numarası", "integer"), .a_c("value", "Değer", "number", 2)),
        footnotes = "Gözlem numarası, veri dosyasındaki satır sırasıdır.")
    }

    # 6) Grafikler
    for (v in dvs) {
      cbs <- Filter(function(cb) cb$dv == v, combos)
      if (do_hist) for (cb in cbs) if (length(cb$x) > 1) .a_plot(ctx, paste0("hist_", v, "_", cb$g), paste0("Histogram: ", cb$label), "histogram", .a_hist(cb$x, TRUE), v, "Frekans")
      if (do_norm) for (cb in cbs) if (length(cb$x) > 2) .a_plot(ctx, paste0("qq_", v, "_", cb$g), paste0("Normal Q-Q Grafiği: ", cb$label), "qq", .a_qq(cb$x), "Beklenen normal değer", "Gözlenen değer")
      if (do_box) .a_plot(ctx, paste0("box_", v), paste0("Kutu Grafiği: ", v), "box",
          list(groups = lapply(cbs, function(cb) .a_boxgrp(cb$x, cb$idx, if (length(fac)) cb$g else v))), if (length(fac)) fac else "", v)
    }

    # APA + yorum
    ap <- character(); ip <- character()
    for (s in sums) {
      cb <- Filter(function(cb) cb$label == s$label, combos)[[1]]
      sw <- if (length(cb$x) >= 3 && length(cb$x) <= 5000 && sd(cb$x) > 0) stats::shapiro.test(cb$x) else NULL
      ap <- c(ap, sprintf("%s (n = %d): M = %s, SS = %s, %%%s GA [%s, %s]%s", s$label, s$n, .a_fmt(s$mean), .a_fmt(s$sd), format(conf), .a_fmt(s$lo), .a_fmt(s$hi),
        if (do_norm && !is.null(sw)) sprintf("; Shapiro-Wilk W = %s, %s", .a_fmtb(sw$statistic, 3), .a_p(sw$p.value)) else ""))
      nrm <- if (is.null(sw)) "" else if (sw$p.value >= .05) "Shapiro-Wilk testi normallikten anlamlı sapma göstermiyor (p ≥ .05)." else "Shapiro-Wilk testi normallikten anlamlı sapma gösteriyor (p < .05); Q-Q grafiğine ve çarpıklığa bakın, gerekirse parametrik olmayan test düşünün."
      bx <- .a_boxgrp(cb$x, cb$idx, ""); no <- length(bx$outliers)
      ip <- c(ip, sprintf("%s: ortalama %s, ortanca %s. %s%s", s$label, .a_fmt(s$mean), .a_fmt(s$median), nrm,
                          if (no > 0) sprintf(" Kutu grafiğine göre %d aykırı değer var (satır no: %s).", no, paste(vapply(bx$outliers, function(o) as.character(o$row), ""), collapse = ", ")) else ""))
    }
    .a_text(ctx, "apa", paste0(paste(ap, collapse = ". "), "."))
    .a_text(ctx, "interpretation", c(ip, "Not: Büyük örneklemlerde normallik testleri küçük sapmaları bile anlamlı bulur; küçük örneklemlerde ise gücü düşüktür. Testi her zaman Q-Q grafiği ve çarpıklık/basıklıkla birlikte değerlendirin."))

    ctx$code <- c("# Keşfet (SPSS: Analiz > Betimsel İstatistikler > Keşfet)",
      "# Liste bazında dışlama (SPSS varsayılanı)",
      sprintf("tam <- data[complete.cases(data[%s]), ]", .a_vec(c(dvs, fac))),
      unlist(lapply(dvs, function(v) c(sprintf("# --- %s ---", v),
        if (length(fac)) c(sprintf("gruplar <- split(tam[[%s]], tam[[%s]])", .a_q(v), .a_q(fac))) else sprintf("gruplar <- list(Tümü = tam[[%s]])", .a_q(v)),
        "for (ad in names(gruplar)) { x <- gruplar[[ad]]; n <- length(x); cat('\\n', ad, '\\n')",
        sprintf("  ci <- mean(x) + c(-1, 1) * qt(1 - (1 - %s/100)/2, n - 1) * sd(x)/sqrt(n)", format(conf)),
        "  print(c(Ortalama = mean(x), SH = sd(x)/sqrt(n), GA_alt = ci[1], GA_ust = ci[2],",
        "          Budanmis_5 = mean(x, trim = 0.05), Medyan = median(x), Varyans = var(x), SS = sd(x),",
        "          Min = min(x), Maks = max(x), IQR = IQR(x, type = 6)))",
        "  print(shapiro.test(x))                 # Shapiro-Wilk",
        "  # Lilliefors düzeltmeli Kolmogorov-Smirnov istatistiği (p değeri için nortest::lillie.test(x))",
        "  z <- pnorm((sort(x) - mean(x))/sd(x)); D <- max(c(seq_len(n)/n - z, z - (seq_len(n) - 1)/n)); print(c(D = D))",
        if (do_out) "  print(head(sort(x, decreasing = TRUE), 5)); print(head(sort(x), 5))   # uç değerler",
        "}",
        if (do_box) sprintf("boxplot(%s)", if (length(fac)) sprintf("tam[[%s]] ~ tam[[%s]]", .a_q(v), .a_q(fac)) else sprintf("tam[[%s]]", .a_q(v))),
        if (do_norm) "qqnorm(tam[[1]]); qqline(tam[[1]])  # Q-Q grafiği (ilk değişken için)",
        if (do_hist) sprintf("hist(tam[[%s]])", .a_q(v))))))
    .a_done(ctx, "explore", "Keşfet")
  })
}
