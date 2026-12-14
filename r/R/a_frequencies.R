# Frekanslar (SPSS: Analyze > Descriptive Statistics > Frequencies)

.a_parse_pcts <- function(txt) {
  s <- trimws(unlist(strsplit(paste(unlist(txt), collapse = ","), "[,;[:space:]]+")))
  s <- s[nzchar(s)]
  if (!length(s)) return(numeric())
  v <- suppressWarnings(as.numeric(gsub(",", ".", s)))
  if (anyNA(v) || any(v < 0 | v > 100))
    rders_stop("BAD_OPTION", "Yüzdelikler 0 ile 100 arasında, virgülle ayrılmış sayılar olmalı (ör. 10, 90).", message = "bad percentiles")
  sort(unique(v))
}

rders_frequencies <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    vars <- .a_slot(data, opts, "vars", min = 1, max = 50, label = "Değişkenler")
    show_tab <- .a_bool(opts, "table", TRUE)
    allst <- c("n", "mean", "se_mean", "median", "mode", "sd", "var", "range", "min", "max", "sum", "quartiles", "skew", "kurt")
    st <- .a_multi(opts, "stats", c("n", "mean", "median", "mode", "sd"), allst)
    pcts <- .a_parse_pcts(rders_opt(opts, "percentiles", ""))
    chart <- .a_enum(opts, "chart", "none", c("none", "bar", "pie", "histogram"))
    ctx <- .a_ctx()
    .a_heading(ctx, "Frekanslar")

    ok <- character(); info <- list()
    for (v in vars) {
      x <- data[[v]]
      if (is.character(x) || is.logical(x)) x <- factor(x)
      nmiss <- sum(is.na(x)); n <- sum(!is.na(x))
      if (n == 0) { .a_warn(ctx, "ALL_NA", sprintf("'%s' değişkeninin tüm değerleri eksik; atlandı.", v)); next }
      .a_na_warn(ctx, nmiss, sprintf("'%s'", v))
      ok <- c(ok, v); info[[v]] <- list(x = x, n = n, miss = nmiss, num = is.numeric(x))
    }
    if (!length(ok)) rders_stop("ALL_NA", "Seçilen değişkenlerin hepsi tamamen eksik; analiz yapılamadı.", fix = "colSums(!is.na(data))")

    # ---- İstatistikler tablosu (SPSS FREQUENCIES: satır = istatistik, sütun = değişken) ----
    if (length(st) || length(pcts)) {
      vk <- paste0("v", seq_along(ok))                       # sütun anahtarları (değişken adı yalnızca etiket)
      cols <- c(list(.a_c("stat", "", "text")), lapply(seq_along(ok), function(i) .a_c(vk[i], ok[i], "number", 3)))
      multi_mode <- FALSE
      per <- lapply(ok, function(v) {                        # değişken başına tüm istatistikler
        I <- info[[v]]; x <- I$x; r <- list(n = I$n, miss = I$miss)
        md <- .a_mode(x); r$mode <- if (is.numeric(x)) format(md$value) else as.character(md$value)
        if (md$multiple) multi_mode <<- TRUE
        if (I$num) {
          s <- .a_desc_stats(x); for (k in c("mean", "se_mean", "median", "sd", "var", "skew", "se_skew", "kurt", "se_kurt", "range", "min", "max", "sum")) r[[k]] <- s[[k]]
        }
        r
      })
      rows <- list()
      add_row <- function(group, label, get, type = NULL, digits = NULL) {
        r <- list(stat = label)
        for (i in seq_along(ok)) { val <- get(i); r[[vk[i]]] <- if (is.null(val)) NA_real_ else val }
        r[["_group"]] <- group
        if (!is.null(type)) r[["_type"]] <- type
        if (!is.null(digits)) r[["_digits"]] <- digits
        rows[[length(rows) + 1L]] <<- r
      }
      one <- function(key, group, ...) add_row(group, "", function(i) per[[i]][[key]], ...)
      if ("n" %in% st) {
        add_row("N", "Geçerli", function(i) per[[i]]$n, type = "integer")
        add_row("N", "Eksik", function(i) per[[i]]$miss, type = "integer")
      }
      if ("mean" %in% st) one("mean", "Ortalama")
      if ("se_mean" %in% st) one("se_mean", "Ortalamanın std. hatası")
      if ("median" %in% st) one("median", "Medyan")
      if ("mode" %in% st) one("mode", "Mod")
      if ("sd" %in% st) one("sd", "Std. sapma")
      if ("var" %in% st) one("var", "Varyans")
      if ("skew" %in% st) { one("skew", "Çarpıklık"); one("se_skew", "Çarpıklığın std. hatası") }
      if ("kurt" %in% st) { one("kurt", "Basıklık"); one("se_kurt", "Basıklığın std. hatası") }
      if ("range" %in% st) one("range", "Ranj")
      if ("min" %in% st) one("min", "Minimum")
      if ("max" %in% st) one("max", "Maksimum")
      if ("sum" %in% st) one("sum", "Toplam")
      pq <- sort(unique(c(if ("quartiles" %in% st) c(25, 50, 75), pcts)))
      for (p in pq)
        add_row("Yüzdelikler", format(p), function(i) if (info[[ok[i]]]$num) .a_q6(info[[ok[i]]]$x, p / 100) else NULL)
      fn <- c(if (multi_mode && "mode" %in% st) "Birden fazla mod var; en küçük değer gösterilmiştir.",
              if (any(vapply(info, function(i) !i$num, TRUE))) "Sayısal olmayan (kategorik) değişkenler için yalnızca N ve mod hesaplanır; diğer hücreler boştur.",
              if (length(pq)) "Yüzdelikler SPSS'in 'ağırlıklı ortalama' tanımıyla (R: quantile type = 6) hesaplanmıştır.")
      .a_table(ctx, "freq_stats", "İstatistikler", rows, cols, footnotes = fn)
    }

    # ---- Frekans tabloları ----
    for (v in ok) {
      I <- info[[v]]; x <- I$x; N <- I$n + I$miss
      tab <- table(x); lev <- names(tab); cnt <- as.integer(tab)
      if (is.numeric(x)) { o <- order(as.numeric(lev)); lev <- lev[o]; cnt <- cnt[o] }
      if (show_tab) {
        if (length(lev) > 200) { .a_warn(ctx, "TABLE_TRUNCATED", sprintf("'%s' için %d farklı değer var; tabloda yalnızca ilk 200'ü gösterildi.", v, length(lev))); lev <- lev[1:200]; cnt <- cnt[1:200] }
        cols <- list(.a_c("level", v, "text"), .a_c("n", "Frekans", "integer"), .a_c("pct", "Yüzde", "percent", 1),
                     .a_c("vpct", "Geçerli yüzde", "percent", 1), .a_c("cum", "Kümülatif yüzde", "percent", 1))
        rows <- lapply(seq_along(lev), function(i) list(level = lev[i], n = cnt[i],
                       pct = 100 * cnt[i] / N, vpct = 100 * cnt[i] / I$n, cum = 100 * sum(cnt[1:i]) / I$n, `_group` = "Geçerli"))
        rows[[length(rows) + 1L]] <- list(level = "Toplam", n = I$n, pct = 100 * I$n / N, vpct = 100, cum = NA_real_, `_bold` = TRUE, `_group` = "Geçerli")
        if (I$miss > 0) {
          rows[[length(rows) + 1L]] <- list(level = "Sistem", n = I$miss, pct = 100 * I$miss / N, vpct = NA_real_, cum = NA_real_, `_group` = "Eksik")
          rows[[length(rows) + 1L]] <- list(level = "Toplam", n = N, pct = 100, vpct = NA_real_, cum = NA_real_, `_bold` = TRUE, `_group` = "")
        }
        .a_table(ctx, paste0("freq_", v), paste0("Frekans Tablosu: ", v), rows, cols)
      }
      if (chart == "bar" || chart == "pie") {
        if (chart == "bar") .a_plot(ctx, paste0("bar_", v), paste0("Çubuk Grafik: ", v), "bar",
            list(categories = I(lev), series = list(list(name = "Frekans", values = rders_arr(cnt)))), v, "Frekans")
        else .a_plot(ctx, paste0("pie_", v), paste0("Pasta Grafik: ", v), "pie", list(categories = I(lev), values = rders_arr(cnt)), v)
      } else if (chart == "histogram") {
        if (I$num) .a_plot(ctx, paste0("hist_", v), paste0("Histogram: ", v), "histogram", .a_hist(x, TRUE), v, "Frekans")
        else .a_warn(ctx, "CHART_SKIPPED", sprintf("'%s' sayısal olmadığı için histogram çizilmedi.", v))
      }
    }

    # ---- APA + yorum ----
    ap <- vapply(ok, function(v) { I <- info[[v]]
      if (I$num) { s <- .a_desc_stats(I$x); sprintf("%s için ortalama %s (SS = %s, n = %d)", v, .a_fmt(s$mean), .a_fmt(s$sd), s$n) }
      else { tb <- table(I$x); m <- which.max(tb); sprintf("%s değişkeninde en sık görülen kategori %s idi (n = %d, %%%s)", v, names(tb)[m], tb[m], .a_fmt(100 * tb[m] / I$n, 1)) } }, "")
    .a_text(ctx, "apa", paste0(paste(ap, collapse = "; "), "."))
    ip <- vapply(ok, function(v) { I <- info[[v]]
      if (I$num) { s <- .a_desc_stats(I$x); sprintf("%s: %d geçerli gözlemin ortalaması %s, ortancası (medyanı) %s. Ortalama ile medyan birbirinden çok farklıysa dağılım çarpık olabilir.", v, s$n, .a_fmt(s$mean), .a_fmt(s$median)) }
      else { tb <- table(I$x); sprintf("%s: %d kategori var; en kalabalık kategori %s (yaklaşık %%%s).", v, length(tb), names(tb)[which.max(tb)], .a_fmt(100 * max(tb) / I$n, 0)) } }, "")
    if (any(vapply(info, function(i) i$miss > 0, TRUE))) ip <- c(ip, "Eksik değerler frekans tablosunda ayrı satır olarak, yüzdeler ise 'Geçerli yüzde' sütununda eksikler hariç gösterilir.")
    .a_text(ctx, "interpretation", ip)

    ctx$code <- c("# Frekanslar (SPSS: Analiz > Betimsel İstatistikler > Frekanslar)",
      unlist(lapply(ok, function(v) c(sprintf("x <- %s", .a_dv(v)),
        if (show_tab) c("tab <- table(x)  # eksikler (NA) hariç",
          "data.frame(deger = names(tab), frekans = as.vector(tab),",
          "           gecerli_yuzde = round(100 * as.vector(tab) / sum(tab), 1),",
          "           kumulatif = round(cumsum(100 * as.vector(tab) / sum(tab)), 1))"),
        if (info[[v]]$num && length(st)) c("c(N = sum(!is.na(x)), Eksik = sum(is.na(x)), Ort = mean(x, na.rm = TRUE), Medyan = median(x, na.rm = TRUE),",
          "  SS = sd(x, na.rm = TRUE), Min = min(x, na.rm = TRUE), Maks = max(x, na.rm = TRUE))",
          "quantile(x, c(.25, .5, .75), type = 6, na.rm = TRUE)  # SPSS 'ağırlıklı ortalama' yüzdelik tanımı",
          if (length(pcts)) sprintf("quantile(x, c(%s) / 100, type = 6, na.rm = TRUE)", paste(format(pcts), collapse = ", "))),
        if (chart == "bar") "barplot(table(x))", if (chart == "pie") "pie(table(x))", if (chart == "histogram") "hist(x)"))))
    .a_done(ctx, "frequencies", "Frekanslar")
  })
}
