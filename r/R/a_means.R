# Ortalamalar (SPSS: Analyze > Compare Means > Means)

rders_means <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    dvs <- .a_slot(data, opts, "dv", min = 1, max = 20, numeric = TRUE, label = "Bağımlı Liste")
    gv <- .a_slot(data, opts, "group", min = 1, max = 2, label = "Bağımsız Liste")
    allst <- c("mean", "n", "sd", "se_mean", "median", "min", "max", "var")
    st <- .a_multi(opts, "stats", c("mean", "n", "sd"), allst); if (!length(st)) st <- c("mean", "n", "sd")
    st <- intersect(allst, st)
    do_eta <- .a_bool(opts, "eta", FALSE)
    if (any(dvs %in% gv)) rders_stop("BAD_OPTION", "Bağımlı ve bağımsız listede aynı değişken olamaz.", message = "duplicate variables")
    ctx <- .a_ctx(); .a_heading(ctx, "Ortalamalar")
    lab <- c(mean = "Ortalama", n = "N", sd = "Std. sapma", se_mean = "Std. Hata Ortalaması", median = "Medyan", min = "Minimum", max = "Maksimum", var = "Varyans")
    cs <- function(x) { n <- length(x); list(mean = mean(x), n = n, sd = if (n > 1) sd(x) else NA_real_, se_mean = if (n > 1) sd(x) / sqrt(n) else NA_real_,
                                             median = median(x), min = min(x), max = max(x), var = if (n > 1) var(x) else NA_real_) }
    case_rows <- list(); apa <- character(); ip <- character()
    tabs <- list()
    for (v in dvs) {
      cc <- .a_cc(data, c(v, gv)); d <- data[cc, , drop = FALSE]
      case_rows[[length(case_rows) + 1L]] <- list(label = paste0(v, " * ", paste(gv, collapse = " * ")), nv = sum(cc), pv = 100 * mean(cc), nm = sum(!cc), pm = 100 * mean(!cc), nt = nrow(data), pt = 100)
      tabs[[v]] <- d
    }
    .a_table(ctx, "means_case", "Durum İşleme Özeti", case_rows,
             list(.a_c("label", "", "text"), .a_c("nv", "N", "integer"), .a_c("pv", "Yüzde", "percent", 1), .a_c("nm", "N", "integer"), .a_c("pm", "Yüzde", "percent", 1), .a_c("nt", "N", "integer"), .a_c("pt", "Yüzde", "percent", 1)),
             groups = list(.a_gm("", 1), .a_gm("Dahil", 2), .a_gm("Dışlanan", 2), .a_gm("Toplam", 2)))
    for (v in dvs) {
      d <- tabs[[v]]
      if (nrow(d) < 2) { .a_warn(ctx, "TOO_FEW_OBS", sprintf("'%s' için yeterli geçerli gözlem yok; atlandı.", v)); next }
      .a_na_warn(ctx, nrow(data) - nrow(d), sprintf("'%s'", v))
      y <- d[[v]]; g1 <- .a_factor(d[[gv[1]]]); g2 <- if (length(gv) > 1) .a_factor(d[[gv[2]]]) else NULL
      cols <- c(list(.a_c("g1", gv[1], "text")), if (length(gv) > 1) list(.a_c("g2", gv[2], "text")),
                lapply(st, function(k) .a_c(k, lab[[k]], if (k == "n") "integer" else "number", 3)))
      mk <- function(a, b, x, bold = FALSE) { r <- c(list(g1 = a), if (length(gv) > 1) list(g2 = b), cs(x)[st]); if (bold) r[["_bold"]] <- TRUE; r[["_group"]] <- v; r }
      rows <- list()
      for (a in levels(g1)) {
        if (length(gv) > 1) {
          for (b in levels(g2)) { xx <- y[g1 == a & g2 == b]; if (length(xx)) rows[[length(rows) + 1L]] <- mk(a, b, xx) }
          rows[[length(rows) + 1L]] <- mk(a, "Toplam", y[g1 == a], TRUE)
        } else rows[[length(rows) + 1L]] <- mk(a, NULL, y[g1 == a])
      }
      rows[[length(rows) + 1L]] <- mk("Toplam", if (length(gv) > 1) "" else NULL, y, TRUE)
      .a_table(ctx, paste0("means_", v), paste0("Rapor: ", v), rows, cols)
      one <- .a_oneway(y, g1)
      eta_ok <- do_eta && one$k >= 2 && one$dfw >= 1 && is.finite(one$sst) && one$sst > 0 && is.finite(one$p)
      if (do_eta) {
        if (one$k >= 2 && one$dfw >= 1 && is.finite(one$sst) && one$sst == 0) { .a_warn(ctx, "CONSTANT", sprintf("'%s' değişkeni sabit (tüm değerler aynı); ANOVA ve eta hesaplanamadı. Ortalama tablosu yine de verildi.", v)) }
        else if (one$k < 2 || one$dfw < 1 || !eta_ok) { .a_warn(ctx, "TOO_FEW_OBS", sprintf("'%s': ANOVA için yeterli grup/gözlem yok (ör. her grupta yalnızca 1 gözlem).", v)) }
        else {
          arows <- list(list(src = "Gruplar arası (Birleşik)", ss = one$ssb, df = one$dfb, ms = one$msb, f = one$F, p = one$p, `_group` = v),
                        list(src = "Gruplar içi", ss = one$ssw, df = one$dfw, ms = one$msw, f = NA_real_, p = NA_real_, `_group` = v),
                        list(src = "Toplam", ss = one$sst, df = one$N - 1, ms = NA_real_, f = NA_real_, p = NA_real_, `_group` = v, `_bold` = TRUE))
          .a_table(ctx, paste0("means_anova_", v), paste0("ANOVA Tablosu: ", v), arows,
                   list(.a_c("src", "", "text"), .a_c("ss", "Kareler toplamı", "number", 3), .a_c("df", "sd", "integer"), .a_c("ms", "Kareler ortalaması", "number", 3), .a_c("f", "F", "number", 3, italic = TRUE), .a_c("p", "Sig.", "pvalue", bounded = TRUE)),
                   footnotes = if (length(gv) > 1) "ANOVA ve eta yalnızca ilk bağımsız değişken (katman 1) için hesaplanmıştır." else NULL)
          eta2 <- one$ssb / one$sst
          .a_table(ctx, paste0("means_eta_", v), paste0("İlişki Ölçüleri: ", v), list(list(src = paste0(v, " * ", gv[1]), eta = sqrt(eta2), eta2 = eta2)),
                   list(.a_c("src", "", "text"), .a_c("eta", "Eta", "number", 3, bounded = TRUE), .a_c("eta2", "Eta kare", "number", 3, bounded = TRUE)))
          apa <- c(apa, sprintf("%s için gruplar arası fark %s, F(%d, %d) = %s, %s, η² = %s", v, if (one$p < .05) "anlamlıydı" else "anlamlı değildi", one$dfb, one$dfw, .a_fmt(one$F), .a_p(one$p), .a_fmtb(eta2)))
        }
      }
      mm <- paste(sprintf("%s (M = %s, SS = %s)", one$lev, .a_fmt(one$m), .a_fmt(sqrt(one$v))), collapse = ", ")
      if (!eta_ok) apa <- c(apa, sprintf("%s ortalamaları %s", v, mm))
      ip <- c(ip, sprintf("%s: grup ortalamaları — %s. %s", v, mm,
        if (eta_ok) sprintf("ANOVA'ya göre ortalamalar arasındaki fark %s (p %s); eta kare = %s, yani %s'in değişkenliğinin yaklaşık %%%s'i gruplarla açıklanıyor.", if (one$p < .05) "istatistiksel olarak anlamlı" else "anlamlı değil", .a_pt(one$p), .a_fmtb(one$ssb / one$sst), v, .a_fmt(100 * one$ssb / one$sst, 1))
        else "Ortalamaların farkının anlamlı olup olmadığını görmek için 'ANOVA tablosu ve eta' seçeneğini ya da t testi/ANOVA'yı kullanın."))
    }
    .a_text(ctx, "apa", paste0(paste(apa, collapse = "; "), "."))
    .a_text(ctx, "interpretation", ip)
    ctx$code <- c("# Ortalamalar (SPSS: Analiz > Ortalamaları Karşılaştır > Ortalamalar)",
      unlist(lapply(dvs, function(v) c(sprintf("tam <- data[complete.cases(data[%s]), ]", .a_vec(c(v, gv))),
        sprintf("aggregate(tam[[%s]], by = list(%s), FUN = function(x) c(Ort = mean(x), N = length(x), SS = sd(x)))", .a_q(v),
                paste(sprintf("%s = tam[[%s]]", rders_bt(gv), .a_q(gv)), collapse = ", ")),
        if (do_eta) c(sprintf("fit <- aov(tam[[%s]] ~ factor(tam[[%s]]))", .a_q(v), .a_q(gv[1])), "summary(fit)   # ANOVA tablosu",
                      "ss <- summary(fit)[[1]][[\"Sum Sq\"]]; c(Eta = sqrt(ss[1]/sum(ss)), Eta_kare = ss[1]/sum(ss))")))))
    .a_done(ctx, "means", "Ortalamalar")
  })
}
