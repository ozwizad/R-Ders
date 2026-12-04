# Grafikler (SPSS: Grafikler menüsü). Yalnızca plot blokları döner (ham veri; çizimi arayüz yapar).

.gr_finish <- function(analysis, title, blocks, code, warnings, note = NULL) {
  if (!is.null(note) && nzchar(note)) blocks[[length(blocks) + 1]] <- rders_block_text(note, "note")
  rders_b_finish(analysis, title, blocks, code, warnings, NULL, NULL)
}
.gr_levels <- function(x) {
  if (is.factor(x)) levels(droplevels(x)) else if (is.numeric(x)) as.character(sort(unique(x))) else sort(unique(as.character(x)))
}
.gr_cat <- function(x) factor(as.character(x), levels = .gr_levels(x))

rders_graph_histogram <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  v <- rders_b_vars(opts, "var"); pv <- rders_b_vars(opts, "panel")
  if (length(v) != 1) rders_stop("UNKNOWN", "Bir sayısal değişken seçin.")
  rders_check_vars(data, c(v, pv))
  x <- rders_b_numeric(data[[v]], v, FALSE); normal <- rders_b_bool(opts, "normal", TRUE); bins <- as.integer(rders_b_num(opts, "bins", 0))
  warnings <- list(); ok <- is.finite(x)
  if (length(pv)) ok <- ok & !is.na(data[[pv]])
  if (sum(!ok)) warnings <- rders_b_na_warning(sum(!ok))
  if (!any(ok)) rders_stop("ALL_NA", "Seçilen değişkende geçerli değer yok.", message = "0 (non-NA) cases")
  xs <- x[ok]
  base <- rders_b_hist(xs, bins, FALSE); br <- as.numeric(base$breaks)
  blocks <- list(rders_block_heading(sprintf("Histogram: %s", v))); notes <- character()
  if (length(pv)) {
    g <- .gr_cat(data[[pv]][ok])
    for (l in levels(g)) { xi <- xs[g == l]; if (!length(xi)) next
      h <- rders_b_hist(xi, bins, normal, breaks = br)
      blocks[[length(blocks) + 1]] <- rders_block_plot(paste0("hist_", length(blocks)), sprintf("%s = %s", pv, l), "histogram", h, xLabel = v, yLabel = "Frekans")
      notes <- c(notes, sprintf("%s: Ort. = %s, SS = %s, N = %d.", l, rders_fmt(h$mean), rders_fmt(h$sd), h$n)) }
  } else {
    h <- rders_b_hist(xs, bins, normal)
    blocks[[length(blocks) + 1]] <- rders_block_plot("hist_1", sprintf("Histogram: %s", v), "histogram", h, xLabel = v, yLabel = "Frekans")
    notes <- sprintf("Ort. = %s, SS = %s, N = %d.", rders_fmt(h$mean), rders_fmt(h$sd), h$n)
  }
  code <- c("# Histogram (SPSS: Grafikler > Histogram)", sprintf("x <- na.omit(data[[%s]])", rders_b_q(v)),
    if (bins > 0) sprintf("hist(x, breaks = seq(min(x), max(x), length.out = %d), main = %s, xlab = %s)", bins + 1L, rders_b_q(v), rders_b_q(v)) else sprintf("hist(x, main = %s, xlab = %s)   # sütun sayısı Sturges kuralı ile", rders_b_q(v), rders_b_q(v)),
    if (normal) "# normal eğri: frekans ölçeğinde\ncurve(length(x) * diff(hist(x, plot = FALSE)$breaks)[1] * dnorm(x, mean(x), sd(x)), add = TRUE)" else NULL,
    if (length(pv)) sprintf("# panel: her %s düzeyi için ayrı histogram\nfor (l in levels(factor(data[[%s]]))) hist(data[[%s]][data[[%s]] %%in%% l], main = l)", pv, rders_b_q(pv), rders_b_q(v), rders_b_q(pv)) else NULL)
  .gr_finish("graph_histogram", "Histogram", blocks, code[!vapply(code, is.null, TRUE)], warnings, paste(notes, collapse = " "))
}

.gr_agg <- function(y, stat) switch(stat, mean = mean(y), median = stats::median(y), sum = sum(y))
rders_graph_bar <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  xv <- rders_b_vars(opts, "x"); yv <- rders_b_vars(opts, "y"); cv <- rders_b_vars(opts, "cluster")
  if (length(xv) != 1) rders_stop("UNKNOWN", "Kategori ekseni için bir değişken seçin.")
  rders_check_vars(data, c(xv, yv, cv)); stat <- rders_b_enum(opts, "stat", c("mean", "median", "sum")); eb <- rders_b_bool(opts, "errorbars", FALSE)
  d <- data[, unique(c(xv, yv, cv)), drop = FALSE]
  if (length(yv)) { d[[yv]] <- rders_b_numeric(d[[yv]], yv, FALSE) }
  ok <- stats::complete.cases(d); warnings <- rders_b_na_warning(sum(!ok)); d <- d[ok, , drop = FALSE]
  if (!nrow(d)) rders_stop("ALL_NA", "Seçilen değişkenlerde geçerli gözlem yok.", message = "0 (non-NA) cases")
  xf <- .gr_cat(d[[xv]]); cats <- levels(xf)
  slabel <- c(mean = "Ortalama", median = "Medyan", sum = "Toplam")[[stat]]
  series_for <- function(idx, name) {
    vals <- vapply(cats, function(cl) { sel <- idx & xf == cl
      if (!length(yv)) sum(sel) else if (any(sel)) .gr_agg(d[[yv]][sel], stat) else NA_real_ }, 0)
    s <- list(name = name, values = rders_b_arr(vals))
    if (eb && length(yv) && stat == "mean") {
      se <- vapply(cats, function(cl) { y <- d[[yv]][idx & xf == cl]; if (length(y) > 1) stats::sd(y) / sqrt(length(y)) else NA_real_ }, 0)
      nn <- vapply(cats, function(cl) sum(idx & xf == cl), 0); tc <- stats::qt(0.975, pmax(nn - 1, 1))
      s$lower <- rders_b_arr(vals - tc * se); s$upper <- rders_b_arr(vals + tc * se)
    }
    s
  }
  nm <- if (length(yv)) sprintf("%s: %s", slabel, yv) else "Frekans"
  if (length(cv)) { cf <- .gr_cat(d[[cv]]); series <- lapply(levels(cf), function(l) series_for(cf == l, l)) }
  else series <- list(series_for(rep(TRUE, nrow(d)), nm))
  if (eb && !(length(yv) && stat == "mean")) warnings <- c(warnings, list(rders_warning("ERRORBARS_SKIPPED", "Hata çubukları yalnızca ortalama grafiğinde çizilir; atlandı.")))
  plot <- rders_block_plot("bar_1", if (length(yv)) sprintf("%s (%s)", yv, slabel) else sprintf("%s frekansı", xv), "bar",
    list(categories = rders_b_sarr(cats), series = series), xLabel = xv, yLabel = if (length(yv)) paste(slabel, yv, sep = ": ") else "Frekans")
  fn <- c(mean = "mean", median = "median", sum = "sum")[[stat]]
  code <- c("# Çubuk grafik (SPSS: Grafikler > Çubuk)",
    if (!length(yv)) sprintf("barplot(table(data[[%s]]), xlab = %s, ylab = \"Frekans\")", rders_b_q(xv), rders_b_q(xv))
    else if (!length(cv)) c(sprintf("deger <- tapply(data[[%s]], data[[%s]], %s, na.rm = TRUE)", rders_b_q(yv), rders_b_q(xv), fn),
        sprintf("mp <- barplot(deger, xlab = %s, ylab = %s)", rders_b_q(xv), rders_b_q(paste(slabel, yv, sep = ": "))),
        if (eb && stat == "mean") c(sprintf("se <- tapply(data[[%s]], data[[%s]], function(y) sd(y, na.rm = TRUE) / sqrt(sum(!is.na(y))))", rders_b_q(yv), rders_b_q(xv)),
          "arrows(mp, deger - 1.96 * se, mp, deger + 1.96 * se, angle = 90, code = 3, length = 0.05)   # yaklaşık %95 GA") else NULL)
    else sprintf("barplot(tapply(data[[%s]], list(data[[%s]], data[[%s]]), %s, na.rm = TRUE), beside = TRUE, legend.text = TRUE)", rders_b_q(yv), rders_b_q(cv), rders_b_q(xv), fn))
  .gr_finish("graph_bar", "Çubuk Grafik", list(rders_block_heading(plot$title), plot), code[!vapply(code, is.null, TRUE)], warnings,
    sprintf("%d kategori, N = %d gözlem.", length(cats), nrow(d)))
}

.gr_box <- function(y, rows, name) {
  o <- !is.na(y); y <- y[o]; rows <- rows[o]
  if (!length(y)) return(NULL)
  q1 <- rders_b_q6(y, .25); q3 <- rders_b_q6(y, .75); md <- stats::median(y); iqr <- q3 - q1
  lo <- q1 - 1.5 * iqr; hi <- q3 + 1.5 * iqr
  inside <- y[y >= lo & y <= hi]
  out <- which(y < lo | y > hi); ext <- (y < q1 - 3 * iqr | y > q3 + 3 * iqr)
  list(name = name, min = min(inside), q1 = q1, median = md, q3 = q3, max = max(inside),
       outliers = lapply(out, function(i) list(value = y[i], row = rows[i], extreme = isTRUE(ext[i]))), n = length(y))
}
rders_graph_box <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vs <- rders_b_vars(opts, "vars"); gv <- rders_b_vars(opts, "group")
  if (!length(vs)) rders_stop("UNKNOWN", "En az bir sayısal değişken seçin.")
  rders_check_vars(data, c(vs, gv)); warnings <- list(); groups <- list(); rown <- seq_len(nrow(data))
  for (v in vs) {
    y <- rders_b_numeric(data[[v]], v, FALSE)
    if (length(gv)) { g <- .gr_cat(data[[gv]])
      for (l in levels(g)) { b <- .gr_box(y[!is.na(g) & g == l], rown[!is.na(g) & g == l], if (length(vs) > 1) sprintf("%s: %s", v, l) else l); if (!is.null(b)) groups[[length(groups) + 1]] <- b } }
    else { b <- .gr_box(y, rown, v); if (!is.null(b)) groups[[length(groups) + 1]] <- b }
    nas <- sum(is.na(y)); if (nas) warnings <- c(warnings, list(rders_warning("NA_REMOVED", sprintf("'%s' değişkeninde %d eksik değer çıkarıldı.", v, nas))))
  }
  if (!length(groups)) rders_stop("ALL_NA", "Seçilen değişkenlerde geçerli değer yok.", message = "0 (non-NA) cases")
  nout <- sum(vapply(groups, function(g) length(g$outliers), 0)); next_ <- sum(vapply(groups, function(g) sum(vapply(g$outliers, function(o) o$extreme, TRUE)), 0))
  title <- if (length(gv)) sprintf("Kutu Grafiği: %s (%s düzeylerine göre)", paste(vs, collapse = ", "), gv) else sprintf("Kutu Grafiği: %s", paste(vs, collapse = ", "))
  plot <- rders_block_plot("box_1", title, "box", list(groups = lapply(groups, function(g) { g$n <- NULL; g })), xLabel = if (length(gv)) gv else "", yLabel = if (length(vs) == 1) vs else "Değer")
  code <- c("# Kutu grafiği (SPSS: Grafikler > Kutu Grafiği); bıyıklar 1.5 x IQR, SPSS çeyrekleri (tip 6)",
    if (length(gv)) sprintf("boxplot(%s ~ %s, data = data)", rders_bt(vs[1]), rders_bt(gv)) else sprintf("boxplot(data[, %s])", rders_b_qv(vs)),
    "# çeyrekler SPSS ile: quantile(x, c(.25, .75), type = 6); aykırı: < Q1 - 1.5*IQR ya da > Q3 + 1.5*IQR; uç: 3*IQR")
  .gr_finish("graph_box", "Kutu Grafiği", list(rders_block_heading(title), plot), code, warnings,
    sprintf("%d aykırı değer (%d uç değer: Q ± 3 × IQR dışında) işaretlendi. Aykırı değerlerin yanında veri satır numarası verilir.", nout, next_))
}

rders_graph_scatter <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  xv <- rders_b_vars(opts, "x"); yv <- rders_b_vars(opts, "y"); gv <- rders_b_vars(opts, "group")
  if (length(xv) != 1 || length(yv) != 1) rders_stop("UNKNOWN", "X ve Y eksenleri için birer sayısal değişken seçin.")
  rders_check_vars(data, c(xv, yv, gv)); fitm <- rders_b_enum(opts, "fit", c("linear", "none", "loess"))
  x <- rders_b_numeric(data[[xv]], xv, FALSE); y <- rders_b_numeric(data[[yv]], yv, FALSE)
  ok <- is.finite(x) & is.finite(y); if (length(gv)) ok <- ok & !is.na(data[[gv]])
  warnings <- rders_b_na_warning(sum(!ok)); if (sum(ok) < 3) rders_stop("TOO_FEW_OBS", "Saçılım grafiği için en az 3 geçerli gözlem gerekir.", message = "not enough observations")
  x <- x[ok]; y <- y[ok]
  mk <- function(idx, name) { ii <- which(idx); t <- ii[rders_b_thin(length(ii))]; list(name = name, x = rders_b_arr(x[t]), y = rders_b_arr(y[t])) }
  series <- if (length(gv)) { g <- .gr_cat(data[[gv]][ok]); lapply(levels(g), function(l) mk(g == l, l)) } else list(mk(rep(TRUE, length(x)), paste(yv, "×", xv)))
  fit <- NULL; note <- sprintf("N = %d. Pearson r = %s.", length(x), rders_fmt_nolead(stats::cor(x, y)))
  if (fitm == "linear" && stats::sd(x) > 0) {
    m <- stats::lm(y ~ x); b <- stats::coef(m); r2 <- summary(m)$r.squared; xr <- range(x)
    fit <- list(x = rders_b_arr(xr), y = rders_b_arr(b[1] + b[2] * xr),
                label = sprintf("y = %s%sx %s %s, R² = %s", if (b[2] < 0) "-" else "", rders_fmt(abs(b[2])), if (b[1] < 0) "-" else "+", rders_fmt(abs(b[1])), rders_fmt_nolead(r2)))
    note <- paste(note, sprintf("Doğrusal uyum: %s.", fit$label))
  } else if (fitm == "loess") {
    lo <- tryCatch(stats::loess(y ~ x), error = function(e) NULL, warning = function(w) tryCatch(suppressWarnings(stats::loess(y ~ x)), error = function(e) NULL))
    if (!is.null(lo)) { gx <- seq(min(x), max(x), length.out = 60); fit <- list(x = rders_b_arr(gx), y = rders_b_arr(suppressWarnings(stats::predict(lo, data.frame(x = gx)))), label = "Loess") }
    else warnings <- c(warnings, list(rders_warning("LOESS_FAILED", "Loess eğrisi hesaplanamadı (gözlem sayısı yetersiz ya da x değerleri çok az farklı).")))
  }
  if (length(gv) && fitm != "none") note <- paste(note, "Uyum çizgisi tüm gözlemler için çizilmiştir (gruplara göre ayrı değil).")
  plot <- rders_block_plot("scatter_1", sprintf("Saçılım Grafiği: %s – %s", yv, xv), "scatter", list(series = series, fit = fit), xLabel = xv, yLabel = yv)
  code <- c("# Saçılım grafiği (SPSS: Grafikler > Saçılım)", sprintf("plot(data[[%s]], data[[%s]], xlab = %s, ylab = %s)", rders_b_q(xv), rders_b_q(yv), rders_b_q(xv), rders_b_q(yv)),
    if (fitm == "linear") sprintf("abline(lm(data[[%s]] ~ data[[%s]]))   # doğrusal uyum", rders_b_q(yv), rders_b_q(xv))
    else if (fitm == "loess") sprintf("d <- na.omit(data.frame(x = data[[%s]], y = data[[%s]])); lines(lowess(d$x, d$y))   # Loess benzeri (loess() için stats::loess)", rders_b_q(xv), rders_b_q(yv)) else NULL)
  .gr_finish("graph_scatter", "Saçılım Grafiği", list(rders_block_heading(plot$title), plot), code[!vapply(code, is.null, TRUE)], warnings, note)
}

rders_graph_line <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  xv <- rders_b_vars(opts, "x"); yv <- rders_b_vars(opts, "y"); gv <- rders_b_vars(opts, "group")
  if (length(xv) != 1 || length(yv) != 1) rders_stop("UNKNOWN", "Kategori ekseni ve değer için birer değişken seçin.")
  rders_check_vars(data, c(xv, yv, gv)); stat <- rders_b_enum(opts, "stat", c("mean", "median", "sum"))
  d <- data[, unique(c(xv, yv, gv)), drop = FALSE]; d[[yv]] <- rders_b_numeric(d[[yv]], yv, FALSE)
  ok <- stats::complete.cases(d); warnings <- rders_b_na_warning(sum(!ok)); d <- d[ok, , drop = FALSE]
  if (!nrow(d)) rders_stop("ALL_NA", "Seçilen değişkenlerde geçerli gözlem yok.", message = "0 (non-NA) cases")
  xf <- .gr_cat(d[[xv]]); cats <- levels(xf); slabel <- c(mean = "Ortalama", median = "Medyan", sum = "Toplam")[[stat]]
  ser <- function(idx, name) list(name = name, values = rders_b_arr(vapply(cats, function(cl) { s <- idx & xf == cl; if (any(s)) .gr_agg(d[[yv]][s], stat) else NA_real_ }, 0)))
  series <- if (length(gv)) { g <- .gr_cat(d[[gv]]); lapply(levels(g), function(l) ser(g == l, l)) } else list(ser(rep(TRUE, nrow(d)), paste(slabel, yv, sep = ": ")))
  plot <- rders_block_plot("line_1", sprintf("Çizgi Grafik: %s (%s)", yv, slabel), "line", list(categories = rders_b_sarr(cats), series = series), xLabel = xv, yLabel = paste(slabel, yv, sep = ": "))
  fn <- c(mean = "mean", median = "median", sum = "sum")[[stat]]
  code <- c("# Çizgi grafik (SPSS: Grafikler > Çizgi)",
    if (length(gv)) c(sprintf("m <- tapply(data[[%s]], list(data[[%s]], data[[%s]]), %s, na.rm = TRUE)", rders_b_q(yv), rders_b_q(xv), rders_b_q(gv), fn), "matplot(m, type = \"b\", pch = 1, xaxt = \"n\"); axis(1, seq_len(nrow(m)), rownames(m)); legend(\"topright\", colnames(m), lty = 1)")
    else c(sprintf("m <- tapply(data[[%s]], data[[%s]], %s, na.rm = TRUE)", rders_b_q(yv), rders_b_q(xv), fn), sprintf("plot(m, type = \"b\", xaxt = \"n\", xlab = %s, ylab = %s); axis(1, seq_along(m), names(m))", rders_b_q(xv), rders_b_q(paste(slabel, yv, sep = ": ")))))
  .gr_finish("graph_line", "Çizgi Grafik", list(rders_block_heading(plot$title), plot), code, warnings, sprintf("%d kategori, N = %d gözlem.", length(cats), nrow(d)))
}

rders_graph_pie <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  v <- rders_b_vars(opts, "var"); if (length(v) != 1) rders_stop("UNKNOWN", "Bir kategorik değişken seçin.")
  rders_check_vars(data, v); x <- data[[v]]; warnings <- rders_b_na_warning(sum(is.na(x))); x <- x[!is.na(x)]
  if (!length(x)) rders_stop("ALL_NA", "Seçilen değişkende geçerli değer yok.", message = "0 (non-NA) cases")
  f <- .gr_cat(x); tb <- table(f)
  plot <- rders_block_plot("pie_1", sprintf("Pasta Grafik: %s", v), "pie", list(categories = rders_b_sarr(names(tb)), values = I(as.integer(tb))), xLabel = v)
  code <- c("# Pasta grafik (SPSS: Grafikler > Pasta)", sprintf("pie(table(data[[%s]]), main = %s)", rders_b_q(v), rders_b_q(v)))
  .gr_finish("graph_pie", "Pasta Grafik", list(rders_block_heading(plot$title), plot), code, warnings,
    sprintf("N = %d. %s", length(x), paste(sprintf("%s: %%%s", names(tb), rders_fmt(100 * as.integer(tb) / sum(tb), 1)), collapse = "; ")))
}
