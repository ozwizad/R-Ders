# t testleri (SPSS: Analyze > Compare Means > One-Sample / Independent-Samples / Paired-Samples T Test)

.a_tt_cl <- function(conf) sprintf("%%%s GA", format(conf))
.a_tt_ci_label <- function(conf) sprintf("Farkın %%%s Güven Aralığı", format(conf))

# Etki büyüklüğü: d, Hedges g, GA (merkezi olmayan t). tval: ilgili t; df: serbestlik; k: ncp = d*k
.a_tt_effect <- function(d, tval, df, k, conf) {
  ci <- .a_nct_ncp_ci(tval, df, conf) / k; J <- .a_hedges_j(df)
  list(d = d, d_lo = ci[1], d_hi = ci[2], g = d * J, g_lo = ci[1] * J, g_hi = ci[2] * J, J = J)
}
.a_tt_eff_table <- function(ctx, id, title, rows, conf, std_note) {
  .a_table(ctx, id, title, rows,
    list(.a_c("label", "", "text"), .a_c("kind", "", "text"), .a_c("std", "Standartlaştırıcı (a)", "number", 3), .a_c("est", "Nokta tahmini", "number", 3), .a_c("lo", "Alt sınır", "number", 3), .a_c("hi", "Üst sınır", "number", 3)),
    groups = list(.a_gm("", 2), .a_gm("", 2), .a_gm(sprintf("%%%s Güven Aralığı", format(conf)), 2)),
    footnotes = c(std_note, "Cohen d ve Hedges düzeltmesi için güven aralıkları merkezi olmayan t dağılımına dayanır."))
}

# ---------------------------------------------------------------- tek örneklem
rders_ttest_one <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    vars <- .a_slot(data, opts, "vars", min = 1, max = 20, numeric = TRUE, label = "Test Değişkenleri")
    mu <- .a_num(opts, "mu", 0); conf <- .a_num(opts, "conf", 95, 50, 99.9); do_eff <- .a_bool(opts, "effect", TRUE)
    ctx <- .a_ctx(); .a_heading(ctx, "Tek Örneklem t Testi")
    srows <- list(); trows <- list(); erows <- list(); ap <- character(); ip <- character(); items <- list()
    for (v in vars) {
      x <- data[[v]]; x <- x[!is.na(x)]; n <- length(x)
      .a_na_warn(ctx, sum(is.na(data[[v]])), sprintf("'%s'", v))
      .a_need_n(n, 2, sprintf("'%s' için tek örneklem t testi", v))
      m <- mean(x); s <- sd(x); se <- s / sqrt(n); df <- n - 1
      if (s == 0) { .a_warn(ctx, "ZERO_VARIANCE", sprintf("'%s' değişkeninin varyansı sıfır; t hesaplanamadı.", v)); next }
      tv <- (m - mu) / se; p2 <- 2 * pt(-abs(tv), df); tc <- qt(1 - (1 - conf / 100) / 2, df); diff <- m - mu
      srows[[length(srows) + 1L]] <- list(variable = v, n = n, mean = m, sd = s, se = se)
      trows[[length(trows) + 1L]] <- list(variable = v, t = tv, df = df, p1 = p2 / 2, p2 = p2, diff = diff, lo = diff - tc * se, hi = diff + tc * se)
      d <- diff / s; e <- .a_tt_effect(d, tv, df, sqrt(n), conf)
      erows <- c(erows, list(list(label = v, kind = "Cohen d", std = s, est = e$d, lo = e$d_lo, hi = e$d_hi),
                             list(label = "", kind = "Hedges düzeltmesi", std = s / e$J, est = e$g, lo = e$g_lo, hi = e$g_hi)))
      sw <- if (n >= 3 && n <= 5000) tryCatch(shapiro.test(x), error = function(e) NULL) else NULL
      if (!is.null(sw)) items[[length(items) + 1L]] <- .a_item(paste0("Normallik (Shapiro-Wilk): ", v), unname(sw$statistic), sw$p.value, sw$p.value >= .05,
        if (sw$p.value >= .05) "Normallik varsayımı reddedilmedi." else "Dağılım normalden anlamlı sapıyor; küçük örneklemde Wilcoxon işaretli sıralar testini düşünün.")
      sig <- p2 < .05
      ap <- c(ap, sprintf("%s ortalaması (M = %s, SS = %s), test değeri (μ = %s) ile karşılaştırıldığında %s, t(%d) = %s, %s%s.", v, .a_fmt(m), .a_fmt(s), format(mu), if (sig) "anlamlı olarak farklıydı" else "anlamlı olarak farklı değildi", df, .a_fmt(tv), .a_p(p2), if (do_eff) sprintf(", d = %s", .a_fmt(d)) else ""))
      ip <- c(ip, sprintf("%s: örneklem ortalaması %s, test değeri %s. Fark %s (p %s)%s.%s", v, .a_fmt(m), format(mu), if (sig) "istatistiksel olarak anlamlı" else "istatistiksel olarak anlamlı değil", .a_pt(p2),
                          if (do_eff) sprintf("; etki büyüklüğü d = %s (%s)", .a_fmt(d), .a_d_word(d)) else "",
                          if (!is.null(sw) && sw$p.value < .05 && n < 30) " Uyarı: Shapiro-Wilk normallikten sapma gösteriyor ve örneklem küçük; sonuçlara temkinli yaklaşın." else ""))
    }
    if (!length(srows)) rders_stop("TOO_FEW_OBS", "Hiçbir değişken için t testi hesaplanamadı.", message = "no results")
    .a_table(ctx, "t1_stats", "Tek Örneklem İstatistikleri", srows,
      list(.a_c("variable", "", "text"), .a_c("n", "N", "integer"), .a_c("mean", "Ortalama"), .a_c("sd", "Std. sapma"), .a_c("se", "Std. Hata Ortalaması", "number", 3)))
    .a_table(ctx, "t1_test", "Tek Örneklem Testi", trows,
      list(.a_c("variable", "", "text"), .a_c("t", "t", "number", 3, italic = TRUE), .a_c("df", "sd", "integer"), .a_c("p1", "Sig. (1 yönlü)", "pvalue", bounded = TRUE), .a_c("p2", "Sig. (2 yönlü)", "pvalue", bounded = TRUE),
           .a_c("diff", "Ortalama Fark", "number", 3), .a_c("lo", "Alt", "number", 3), .a_c("hi", "Üst", "number", 3)),
      groups2 = list(.a_gm("", 1), .a_gm(paste0("Test Değeri = ", format(mu)), 7)),
      groups = list(.a_gm("", 1), .a_gm("", 5), .a_gm(.a_tt_ci_label(conf), 2)),
      footnotes = "Ortalama Fark = örneklem ortalaması − test değeri; güven aralığı farkın aralığıdır.")
    if (do_eff) .a_tt_eff_table(ctx, "t1_effect", "Tek Örneklem Etki Büyüklükleri", erows, conf, "a. Standartlaştırıcı: örneklem standart sapması (Hedges için SS / J).")
    .a_assump(ctx, items); .a_text(ctx, "apa", ap); .a_text(ctx, "interpretation", ip)
    ctx$code <- c("# Tek örneklem t testi (SPSS: Analiz > Ortalamaları Karşılaştır > Tek Örneklem t Testi)",
      sprintf("mu <- %s   # test değeri", format(mu)),
      unlist(lapply(vars, function(v) c(sprintf("x <- %s", .a_dv(v)), sprintf("t.test(x, mu = mu, conf.level = %s)  # eksikler otomatik atlanır", format(conf / 100)),
        if (do_eff) c("d <- (mean(x, na.rm = TRUE) - mu) / sd(x, na.rm = TRUE)  # Cohen d (standartlaştırıcı: örneklem SS)", "n <- sum(!is.na(x)); d * (1 - 3 / (4 * (n - 1) - 1))  # Hedges g")))))
    .a_done(ctx, "ttest_one", "Tek Örneklem t Testi")
  })
}

# ------------------------------------------------------------ bağımsız örneklem
.a_tt_ind <- function(x1, x2, conf) {
  n1 <- length(x1); n2 <- length(x2); m1 <- mean(x1); m2 <- mean(x2); v1 <- var(x1); v2 <- var(x2); diff <- m1 - m2
  dfp <- n1 + n2 - 2; sp2 <- ((n1 - 1) * v1 + (n2 - 1) * v2) / dfp; sep <- sqrt(sp2 * (1 / n1 + 1 / n2))
  s2 <- v1 / n1 + v2 / n2; sew <- sqrt(s2); dfw <- s2^2 / ((v1 / n1)^2 / (n1 - 1) + (v2 / n2)^2 / (n2 - 1))
  a <- (1 - conf / 100) / 2
  mk <- function(se, df) { t <- diff / se; p <- 2 * pt(-abs(t), df); tc <- qt(1 - a, df)
    list(t = t, df = df, p1 = p / 2, p2 = p, diff = diff, se = se, lo = diff - tc * se, hi = diff + tc * se) }
  list(n = c(n1, n2), m = c(m1, m2), v = c(v1, v2), eq = mk(sep, dfp), uneq = mk(sew, dfw), sp = sqrt(sp2), dfp = dfp, diff = diff)
}

rders_ttest_ind <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    dvs <- .a_slot(data, opts, "dv", min = 1, max = 20, numeric = TRUE, label = "Test Değişkenleri")
    gv <- .a_slot(data, opts, "group", min = 1, max = 1, label = "Gruplama Değişkeni")
    conf <- .a_num(opts, "conf", 95, 50, 99.9); do_eff <- .a_bool(opts, "effect", TRUE)
    ctx <- .a_ctx(); .a_heading(ctx, "Bağımsız Örneklemler t Testi")
    gfac <- .a_factor(data[[gv]])
    lv <- .a_two_levels(data[[gv]], rders_opt(opts, "levels", ""), ctx, gv)
    gs <- list(); tt <- list(); ef <- list(); items <- list(); ap <- character(); ip <- character(); res <- list()
    for (v in dvs) {
      y <- data[[v]]; keep <- !is.na(y) & !is.na(gfac) & gfac %in% lv
      .a_na_warn(ctx, sum(is.na(y) | is.na(gfac)), sprintf("'%s'", v))
      x1 <- y[keep & gfac == lv[1]]; x2 <- y[keep & gfac == lv[2]]
      if (length(x1) < 2 || length(x2) < 2) { .a_warn(ctx, "TOO_FEW_OBS", sprintf("'%s': her grupta en az 2 gözlem gerekir; atlandı.", v)); next }
      if (var(x1) == 0 && var(x2) == 0) { .a_warn(ctx, "ZERO_VARIANCE", sprintf("'%s': iki grupta da varyans sıfır; atlandı.", v)); next }
      r <- .a_tt_ind(x1, x2, conf); res[[v]] <- r
      lev <- .a_levene(c(x1, x2), factor(rep(lv, c(length(x1), length(x2))), levels = lv))
      for (i in 1:2) gs[[length(gs) + 1L]] <- list(group = lv[i], n = r$n[i], mean = r$m[i], sd = sqrt(r$v[i]), se = sqrt(r$v[i] / r$n[i]), `_group` = v)
      tt[[length(tt) + 1L]] <- c(list(term = "Eşit varyanslar varsayıldı", lf = lev$F, lp = lev$p), r$eq, list(`_group` = v))
      tt[[length(tt) + 1L]] <- c(list(term = "Eşit varyanslar varsayılmadı", lf = NA_real_, lp = NA_real_), r$uneq, list(`_group` = v))
      d <- r$diff / r$sp; e <- .a_tt_effect(d, r$eq$t, r$dfp, sqrt(prod(r$n) / sum(r$n)), conf)
      reference_sd <- sqrt(r$v[2])
      glass <- if (reference_sd > 0) r$diff / reference_sd else NA_real_
      ef <- c(ef, list(list(label = v, kind = "Cohen d", std = r$sp, est = e$d, lo = e$d_lo, hi = e$d_hi, `_group` = v),
                       list(label = "", kind = "Hedges düzeltmesi", std = r$sp / e$J, est = e$g, lo = e$g_lo, hi = e$g_hi, `_group` = v),
                       list(label = "", kind = "Glass delta", std = reference_sd, est = glass, lo = NA_real_, hi = NA_real_, `_group` = v)))
      items[[length(items) + 1L]] <- .a_item(paste0("Varyans homojenliği (Levene): ", v), lev$F, lev$p, lev$p >= .05,
        if (lev$p >= .05) "Varyanslar eşit varsayılabilir; 'Eşit varyanslar varsayıldı' satırını kullanın." else "Varyanslar eşit değil; 'Eşit varyanslar varsayılmadı' (Welch) satırını kullanın.")
      for (i in 1:2) { xx <- if (i == 1) x1 else x2
        sw <- if (length(xx) >= 3 && length(xx) <= 5000 && sd(xx) > 0) tryCatch(shapiro.test(xx), error = function(e) NULL) else NULL
        if (!is.null(sw)) items[[length(items) + 1L]] <- .a_item(sprintf("Normallik (Shapiro-Wilk): %s, %s", v, lv[i]), unname(sw$statistic), sw$p.value, sw$p.value >= .05,
          if (sw$p.value >= .05) "Normallik varsayımı reddedilmedi." else "Normallikten sapma var; Mann-Whitney U testini de düşünün.") }
      use <- if (lev$p >= .05) r$eq else r$uneq; sig <- use$p2 < .05
      hi <- r$m[1] > r$m[2]
      ap <- c(ap, sprintf("%s için %s grubunun ortalaması (M = %s, SS = %s) %s grubununkinden (M = %s, SS = %s) %s, %s(%s) = %s, %s%s.", v, lv[1], .a_fmt(r$m[1]), .a_fmt(sqrt(r$v[1])), lv[2], .a_fmt(r$m[2]), .a_fmt(sqrt(r$v[2])),
                          if (sig) sprintf("anlamlı olarak %s", if (hi) "yüksekti" else "düşüktü") else "anlamlı olarak farklı değildi", if (lev$p >= .05) "t" else "t (Welch)",
                          if (lev$p >= .05) format(use$df) else .a_fmt(use$df), .a_fmt(use$t), .a_p(use$p2), if (do_eff) sprintf(", d = %s", .a_fmt(d)) else ""))
      ip <- c(ip, sprintf("%s: Levene testi varyansların %s (p %s), bu yüzden %s satırı yorumlanır. İki grubun ortalamaları arasındaki fark %s (t = %s, p %s); ortalama farkı %s (%s). %s", v,
                          if (lev$p >= .05) "eşit olduğunu gösteriyor" else "eşit olmadığını gösteriyor", .a_pt(lev$p), if (lev$p >= .05) "'Eşit varyanslar varsayıldı'" else "'Eşit varyanslar varsayılmadı' (Welch)",
                          if (sig) "istatistiksel olarak anlamlı" else "istatistiksel olarak anlamlı değil", .a_fmt(use$t), .a_pt(use$p2), .a_fmt(r$diff, 2), sprintf("%s − %s", lv[1], lv[2]),
                          if (do_eff) sprintf("Etki büyüklüğü d = %s, yani %s düzeyde bir fark.", .a_fmt(d), .a_d_word(d)) else ""))
    }
    if (!length(gs)) rders_stop("TOO_FEW_OBS", "Hiçbir bağımlı değişken için test hesaplanamadı.", message = "no results")
    .a_table(ctx, "t2_group", "Grup İstatistikleri", gs,
      list(.a_c("group", gv, "text"), .a_c("n", "N", "integer"), .a_c("mean", "Ortalama"), .a_c("sd", "Std. sapma"), .a_c("se", "Std. Hata Ortalaması", "number", 3)))
    .a_table(ctx, "t2_test", "Bağımsız Örneklemler Testi", tt,
      list(.a_c("term", "", "text"), .a_c("lf", "F", "number", 3, italic = TRUE), .a_c("lp", "Sig.", "pvalue", bounded = TRUE),
           .a_c("t", "t", "number", 3, italic = TRUE), .a_c("df", "sd", "number", 3), .a_c("p1", "Sig. (1 yönlü)", "pvalue", bounded = TRUE), .a_c("p2", "Sig. (2 yönlü)", "pvalue", bounded = TRUE),
           .a_c("diff", "Ortalama Fark", "number", 3), .a_c("se", "Std. Hata Farkı", "number", 3), .a_c("lo", "Alt", "number", 3), .a_c("hi", "Üst", "number", 3)),
      groups2 = list(.a_gm("", 1), .a_gm("Varyansların Eşitliği için Levene Testi", 2), .a_gm("Ortalamaların Eşitliği için t Testi", 8)),
      groups = list(.a_gm("", 1), .a_gm("", 2), .a_gm("", 6), .a_gm(.a_tt_ci_label(conf), 2)),
      footnotes = sprintf("Ortalama Fark = %s − %s. Levene testi ortalamaya dayalıdır (SPSS varsayılanı).", lv[1], lv[2]))
    if (do_eff) .a_tt_eff_table(ctx, "t2_effect", "Bağımsız Örneklemler Etki Büyüklükleri", ef, conf,
      c("a. Cohen d için havuzlanmış standart sapma, Hedges için SS / J kullanılır.",
        sprintf("Glass delta için referans ikinci gruptur (%s). Standart sapması sıfırsa tahmin boş bırakılır. Glass delta için güven aralığı hesaplanmaz.", lv[2])))
    .a_assump(ctx, items); .a_text(ctx, "apa", ap); .a_text(ctx, "interpretation", ip)
    ctx$code <- c("# Bağımsız örneklemler t testi (SPSS: Analiz > Ortalamaları Karşılaştır > Bağımsız Örneklemler t Testi)",
      sprintf("g <- factor(%s)", .a_dv(gv)),
      sprintf("gruplar <- c(%s, %s)   # karşılaştırılan iki grup (fark = 1. grup − 2. grup)", .a_q(lv[1]), .a_q(lv[2])),
      "library(stats)",
      unlist(lapply(dvs, function(v) c(sprintf("y <- %s", .a_dv(v)),
        "x1 <- y[g == gruplar[1]]; x2 <- y[g == gruplar[2]]; x1 <- x1[!is.na(x1)]; x2 <- x2[!is.na(x2)]",
        "# Levene (ortalamaya dayalı): mutlak sapmalar üzerinde tek yönlü ANOVA",
        "z <- c(abs(x1 - mean(x1)), abs(x2 - mean(x2))); gg <- factor(rep(1:2, c(length(x1), length(x2)))); anova(lm(z ~ gg))",
        sprintf("t.test(x1, x2, var.equal = TRUE, conf.level = %s)   # eşit varyanslar varsayıldı", format(conf / 100)),
        sprintf("t.test(x1, x2, var.equal = FALSE, conf.level = %s)  # Welch (eşit varyanslar varsayılmadı)", format(conf / 100)),
        if (do_eff) c("sp <- sqrt(((length(x1)-1)*var(x1) + (length(x2)-1)*var(x2)) / (length(x1)+length(x2)-2))",
          "d <- (mean(x1) - mean(x2)) / sp   # Cohen d (havuzlanmış SS)", "d * (1 - 3 / (4 * (length(x1) + length(x2) - 2) - 1))  # Hedges g",
          "if (sd(x2) > 0) (mean(x1) - mean(x2)) / sd(x2) else NA_real_  # Glass delta (referans: 2. grup)")))))
    .a_done(ctx, "ttest_ind", "Bağımsız Örneklemler t Testi")
  })
}

# ------------------------------------------------------------ eşleştirilmiş
rders_ttest_paired <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    pr <- .a_slot(data, opts, "pairs", min = 2, max = 40, numeric = TRUE, label = "Eşleştirilmiş Değişkenler")
    if (length(pr) %% 2 != 0) rders_stop("BAD_OPTION", "Eşleştirilmiş değişkenler çift sayıda olmalı (her çift için 1. ve 2. ölçüm).", message = "need an even number of variables")
    conf <- .a_num(opts, "conf", 95, 50, 99.9); do_eff <- .a_bool(opts, "effect", TRUE)
    ctx <- .a_ctx(); .a_heading(ctx, "Eşleştirilmiş Örneklemler t Testi")
    ss <- list(); cr <- list(); tt <- list(); ef <- list(); items <- list(); ap <- character(); ip <- character()
    for (k in seq_len(length(pr) / 2)) {
      a <- pr[2 * k - 1]; b <- pr[2 * k]; ok <- !is.na(data[[a]]) & !is.na(data[[b]]); n <- sum(ok)
      .a_na_warn(ctx, sum(!ok), sprintf("Çift %d (%s - %s)", k, a, b))
      .a_need_n(n, 2, sprintf("Çift %d için eşleştirilmiş t testi", k))
      x <- data[[a]][ok]; y <- data[[b]][ok]; dd <- x - y; md <- mean(dd); sdd <- sd(dd); se <- sdd / sqrt(n); df <- n - 1
      if (sdd == 0) { .a_warn(ctx, "ZERO_VARIANCE", sprintf("Çift %d: farkların varyansı sıfır; atlandı.", k)); next }
      tv <- md / se; p2 <- 2 * pt(-abs(tv), df); tc <- qt(1 - (1 - conf / 100) / 2, df)
      lab <- sprintf("Çift %d", k)
      ss <- c(ss, list(list(pair = lab, variable = a, mean = mean(x), n = n, sd = sd(x), se = sd(x) / sqrt(n), `_group` = lab),
                       list(pair = "", variable = b, mean = mean(y), n = n, sd = sd(y), se = sd(y) / sqrt(n), `_group` = lab)))
      r <- if (sd(x) > 0 && sd(y) > 0) cor(x, y) else NA_real_
      rp <- if (is.na(r) || n < 3) NA_real_ else 2 * pt(-abs(r * sqrt((n - 2) / (1 - r^2))), n - 2)
      cr[[length(cr) + 1L]] <- list(pair = paste0(lab, ": ", a, " & ", b), n = n, r = r, p1 = rp / 2, p2 = rp)
      tt[[length(tt) + 1L]] <- list(pair = paste0(lab, ": ", a, " − ", b), mean = md, sd = sdd, se = se, lo = md - tc * se, hi = md + tc * se, t = tv, df = df, p1 = p2 / 2, p2 = p2)
      d <- md / sdd; e <- .a_tt_effect(d, tv, df, sqrt(n), conf)
      ef <- c(ef, list(list(label = paste0(lab, ": ", a, " − ", b), kind = "Cohen d", std = sdd, est = e$d, lo = e$d_lo, hi = e$d_hi),
                       list(label = "", kind = "Hedges düzeltmesi", std = sdd / e$J, est = e$g, lo = e$g_lo, hi = e$g_hi)))
      sw <- if (n >= 3 && n <= 5000) tryCatch(shapiro.test(dd), error = function(e) NULL) else NULL
      if (!is.null(sw)) items[[length(items) + 1L]] <- .a_item(sprintf("Farkların normalliği (Shapiro-Wilk): %s − %s", a, b), unname(sw$statistic), sw$p.value, sw$p.value >= .05,
        if (sw$p.value >= .05) "Normallik varsayımı reddedilmedi." else "Farklar normal dağılmıyor; Wilcoxon işaretli sıralar testini düşünün.")
      sig <- p2 < .05
      ap <- c(ap, sprintf("%s ölçümü (M = %s, SS = %s) ile %s ölçümü (M = %s, SS = %s) arasındaki fark %s, t(%d) = %s, %s%s.", a, .a_fmt(mean(x)), .a_fmt(sd(x)), b, .a_fmt(mean(y)), .a_fmt(sd(y)),
                          if (sig) "anlamlıydı" else "anlamlı değildi", df, .a_fmt(tv), .a_p(p2), if (do_eff) sprintf(", d = %s", .a_fmt(d)) else ""))
      ip <- c(ip, sprintf("%s − %s: ortalama fark %s (%s ölçümü %s). Fark %s (t = %s, p %s)%s. İki ölçüm arasındaki korelasyon r = %s.%s", a, b, .a_fmt(md), a, if (md > 0) "daha yüksek" else "daha düşük",
                          if (sig) "istatistiksel olarak anlamlı" else "istatistiksel olarak anlamlı değil", .a_fmt(tv), .a_pt(p2),
                          if (do_eff) sprintf("; etki büyüklüğü d = %s (%s)", .a_fmt(d), .a_d_word(d)) else "", .a_fmtb(r),
                          if (!is.null(sw) && sw$p.value < .05) " Uyarı: farkların dağılımı normalden sapıyor." else ""))
    }
    if (!length(tt)) rders_stop("TOO_FEW_OBS", "Hiçbir çift için test hesaplanamadı.", message = "no results")
    .a_table(ctx, "tp_stats", "Eşleştirilmiş Örneklem İstatistikleri", ss,
      list(.a_c("pair", "", "text"), .a_c("variable", "Değişken", "text"), .a_c("mean", "Ortalama"), .a_c("n", "N", "integer"), .a_c("sd", "Std. sapma"), .a_c("se", "Std. Hata Ortalaması", "number", 3)))
    .a_table(ctx, "tp_corr", "Eşleştirilmiş Örneklem Korelasyonları", cr,
      list(.a_c("pair", "", "text"), .a_c("n", "N", "integer"), .a_c("r", "Korelasyon", "number", 3, bounded = TRUE), .a_c("p1", "Sig. (1 yönlü)", "pvalue", bounded = TRUE), .a_c("p2", "Sig. (2 yönlü)", "pvalue", bounded = TRUE)))
    .a_table(ctx, "tp_test", "Eşleştirilmiş Örneklem Testi", tt,
      list(.a_c("pair", "", "text"), .a_c("mean", "Ortalama", "number", 3), .a_c("sd", "Std. sapma", "number", 3), .a_c("se", "Std. Hata Ortalaması", "number", 3), .a_c("lo", "Alt", "number", 3), .a_c("hi", "Üst", "number", 3),
           .a_c("t", "t", "number", 3, italic = TRUE), .a_c("df", "sd", "integer"), .a_c("p1", "Sig. (1 yönlü)", "pvalue", bounded = TRUE), .a_c("p2", "Sig. (2 yönlü)", "pvalue", bounded = TRUE)),
      groups2 = list(.a_gm("", 1), .a_gm("Eşleştirilmiş Farklar", 5), .a_gm("", 4)),
      groups = list(.a_gm("", 1), .a_gm("", 3), .a_gm(.a_tt_ci_label(conf), 2), .a_gm("", 4)), footnotes = "Fark = 1. ölçüm − 2. ölçüm.")
    if (do_eff) .a_tt_eff_table(ctx, "tp_effect", "Eşleştirilmiş Örneklem Etki Büyüklükleri", ef, conf, "a. Standartlaştırıcı: farkların standart sapması (Hedges için SS / J).")
    .a_assump(ctx, items); .a_text(ctx, "apa", ap); .a_text(ctx, "interpretation", ip)
    ctx$code <- c("# Eşleştirilmiş örneklemler t testi (SPSS: Analiz > Ortalamaları Karşılaştır > Eşleştirilmiş Örneklemler t Testi)",
      unlist(lapply(seq_len(length(pr) / 2), function(k) c(sprintf("x <- %s; y <- %s", .a_dv(pr[2 * k - 1]), .a_dv(pr[2 * k])),
        sprintf("t.test(x, y, paired = TRUE, conf.level = %s)  # fark = x − y; eksik çiftler atlanır", format(conf / 100)),
        "cor.test(x, y)                                         # eşleştirilmiş örneklem korelasyonu",
        if (do_eff) c("dd <- (x - y)[complete.cases(x, y)]", "d <- mean(dd) / sd(dd)   # Cohen d (standartlaştırıcı: farkların SS)", "d * (1 - 3 / (4 * (length(dd) - 1) - 1))  # Hedges g")))))
    .a_done(ctx, "ttest_paired", "Eşleştirilmiş Örneklemler t Testi")
  })
}
