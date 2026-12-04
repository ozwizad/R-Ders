# Grafikler v0.3: Q-Q / P-P, Hata Çubuğu, Matris Saçılım. Yalnızca plot blokları (+ küçük tablo) döner; çizimi arayüz yapar.
# Plot sözleşmesi: docs/json-sozlesmesi.md (qq, errorbar, scattermatrix). Yardımcılar b_graphs.R içindedir (.gr_*).

# ---- Q-Q / P-P ---------------------------------------------------------------
.gr_ppos <- function(n, prop) {
  i <- seq_len(n)
  switch(prop,
    ppoints = stats::ppoints(n),
    blom = (i - 3/8) / (n + 1/4),
    rankit = (i - 1/2) / n,
    tukey = (i - 1/3) / (n + 1/3),
    vdw = i / (n + 1))
}
.gr_dist_label <- c(normal = "Normal", exponential = "Üstel", uniform = "Düzgün")
.gr_dist_q <- function(dist, p) switch(dist, normal = stats::qnorm(p), exponential = stats::qexp(p), uniform = stats::qunif(p))
# Uyum: veriden kestirilen parametrelerle kuramsal birikimli olasılık
.gr_dist_cdf <- function(dist, x) switch(dist,
  normal = stats::pnorm(x, mean(x), stats::sd(x)),
  exponential = stats::pexp(x, rate = 1 / mean(x)),
  uniform = stats::punif(x, min(x), max(x)))

.gr_qq_one <- function(x, dist, type, detrend, prop) {
  x <- sort(x); n <- length(x); p <- .gr_ppos(n, prop); qi <- rders_b_thin(n)
  if (type == "qq") {
    th <- .gr_dist_q(dist, p)
    qs <- stats::quantile(x, c(.25, .75), names = FALSE); tq <- .gr_dist_q(dist, c(.25, .75))
    sl <- (qs[2] - qs[1]) / (tq[2] - tq[1]); ic <- qs[1] - sl * tq[1]; rng <- range(th)
    if (!detrend) return(list(theoretical = rders_b_arr(th[qi]), sample = rders_b_arr(x[qi]),
      line = list(x = rders_b_arr(rng), y = rders_b_arr(ic + sl * rng))))
    return(list(theoretical = rders_b_arr(th[qi]), sample = rders_b_arr((x - (ic + sl * th))[qi]),
      line = list(x = rders_b_arr(rng), y = rders_b_arr(c(0, 0)))))
  }
  f <- .gr_dist_cdf(dist, x)
  if (!detrend) return(list(theoretical = rders_b_arr(p[qi]), sample = rders_b_arr(f[qi]), line = list(x = rders_b_arr(c(0, 1)), y = rders_b_arr(c(0, 1)))))
  list(theoretical = rders_b_arr(p[qi]), sample = rders_b_arr((p - f)[qi]), line = list(x = rders_b_arr(c(0, 1)), y = rders_b_arr(c(0, 0))))
}

rders_graph_qq <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vs <- rders_b_vars(opts, "vars")
  if (!length(vs)) rders_stop("UNKNOWN", "En az bir sayısal değişken seçin.")
  rders_check_vars(data, vs)
  dist <- rders_b_enum(opts, "dist", c("normal", "exponential", "uniform"))
  type <- rders_b_enum(opts, "type", c("qq", "pp"))
  prop <- rders_b_enum(opts, "prop", c("ppoints", "blom", "rankit", "tukey", "vdw"))
  detrend <- rders_b_bool(opts, "detrend", FALSE)
  warnings <- list(); blocks <- list(); notes <- character(); k <- 0
  tname <- if (type == "qq") "Q-Q" else "P-P"
  for (v in vs) {
    x <- rders_b_numeric(data[[v]], v, FALSE); nas <- sum(!is.finite(x)); x <- x[is.finite(x)]
    if (nas) warnings <- c(warnings, list(rders_warning("NA_REMOVED", sprintf("'%s' değişkeninde %d eksik değer çıkarıldı.", v, nas))))
    if (length(x) < 3) { warnings <- c(warnings, list(rders_warning("TOO_FEW_OBS", sprintf("'%s' için en az 3 geçerli gözlem gerekir; atlandı.", v)))); next }
    if (stats::sd(x) == 0) { warnings <- c(warnings, list(rders_warning("CONSTANT", sprintf("'%s' sabit bir değişken (tüm değerler aynı); atlandı.", v)))); next }
    if (dist == "exponential" && (any(x < 0) || mean(x) <= 0)) rders_stop("BAD_OPTION", sprintf("Üstel dağılım için '%s' değişkeninin değerleri negatif olmamalı.", v), fix = "Dağılım olarak Normal ya da Düzgün seçin.", message = "negative values for exponential")
    d <- .gr_qq_one(x, dist, type, detrend, prop); k <- k + 1
    ttl <- sprintf("%s%s %s Grafiği: %s", if (detrend) "Eğilimden Arındırılmış " else "", .gr_dist_label[[dist]], tname, v)
    xl <- if (type == "qq") sprintf("Beklenen %s değeri (kuramsal kuantil)", tolower(.gr_dist_label[[dist]])) else "Gözlenen birikimli olasılık"
    yl <- if (type == "qq") { if (detrend) "Sapma (gözlenen − referans çizgisi)" else "Gözlenen değer" } else { if (detrend) "Sapma (gözlenen − beklenen olasılık)" else "Beklenen birikimli olasılık" }
    blocks[[length(blocks) + 1]] <- rders_block_heading(ttl)
    blocks[[length(blocks) + 1]] <- rders_block_plot(paste0(type, "_", k), ttl, "qq", d, xLabel = xl, yLabel = yl)
    notes <- c(notes, sprintf("%s: N = %d.", v, length(x)))
  }
  if (!k) rders_stop("TOO_FEW_OBS", "Grafik için yeterli geçerli gözlem yok (her değişkende en az 3 değişken değerli gözlem gerekir).", message = "not enough observations")
  pn <- c(ppoints = "R ppoints (qqnorm)", blom = "Blom", rankit = "Rankit", tukey = "Tukey", vdw = "van der Waerden")[[prop]]
  note <- paste(c(notes, sprintf("Dağılım: %s; oran tahmini: %s. %s", .gr_dist_label[[dist]],  pn,
    if (type == "qq") "Noktalar referans çizgisine (1. ve 3. çeyrekten geçen) ne kadar yakınsa dağılım o kadar uygundur."
    else "Noktalar köşegene ne kadar yakınsa dağılım o kadar uygundur (parametreler veriden kestirildi).")), collapse = " ")
  qs <- rders_b_q(vs[1]); dq <- c(normal = "qnorm", exponential = "qexp", uniform = "qunif")[[dist]]
  pf <- c(normal = "pnorm(x, mean(x), sd(x))", exponential = "pexp(x, rate = 1 / mean(x))", uniform = "punif(x, min(x), max(x))")[[dist]]
  ppq <- switch(prop, ppoints = "ppoints(n)", blom = "(seq_len(n) - 3/8) / (n + 1/4)", rankit = "(seq_len(n) - 1/2) / n", tukey = "(seq_len(n) - 1/3) / (n + 1/3)", vdw = "seq_len(n) / (n + 1)")
  code <- c(sprintf("# %s%s %s grafiği (SPSS: Analiz > Tanımlayıcı İstatistikler > Q-Q / P-P Grafikleri)", if (detrend) "Eğilimden arındırılmış " else "", .gr_dist_label[[dist]], tname),
    sprintf("x <- sort(na.omit(data[[%s]])); n <- length(x)", qs), sprintf("p <- %s   # çizim konumları (oran tahmini: %s)", ppq, pn),
    if (type == "qq") c(sprintf("teo <- %s(p)", dq), sprintf("qs <- quantile(x, c(.25, .75)); tq <- %s(c(.25, .75))   # çeyrekler", dq),
        "sl <- diff(qs) / diff(tq); ic <- qs[1] - sl * tq[1]   # referans çizgisi",
        if (!detrend) "plot(teo, x, xlab = \"Kuramsal kuantil\", ylab = \"Gözlenen değer\"); abline(ic, sl)"
        else "plot(teo, x - (ic + sl * teo), xlab = \"Kuramsal kuantil\", ylab = \"Sapma\"); abline(h = 0)")
    else if (!detrend) c(sprintf("f <- %s", pf), "plot(p, f, xlab = \"Gözlenen birikimli olasılık\", ylab = \"Beklenen birikimli olasılık\"); abline(0, 1)")
    else c(sprintf("f <- %s", pf), "plot(p, p - f, xlab = \"Gözlenen birikimli olasılık\", ylab = \"Sapma\"); abline(h = 0)"),
    if (length(vs) > 1) "# Diğer değişkenler için aynı adımları tekrarlayın." else NULL)
  .gr_finish("graph_qq", sprintf("%s Grafiği", tname), blocks, code[!vapply(code, is.null, TRUE)], warnings, note)
}

# ---- Hata çubuğu --------------------------------------------------------------
rders_graph_errorbar <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  xv <- rders_b_vars(opts, "x"); yv <- rders_b_vars(opts, "y"); gv <- rders_b_vars(opts, "group")
  if (length(xv) != 1 || length(yv) != 1) rders_stop("UNKNOWN", "Kategori ekseni ve değer için birer değişken seçin.")
  rders_check_vars(data, c(xv, yv, gv))
  stat <- rders_b_enum(opts, "stat", c("ci", "se", "sd"))
  level <- rders_b_num(opts, "level", 95); mult <- rders_b_num(opts, "mult", 2)
  if (!(level > 0 && level < 100)) rders_stop("BAD_OPTION", "Güven düzeyi 0 ile 100 arasında olmalı (ör. 95).", message = "invalid level")
  if (!(mult > 0)) rders_stop("BAD_OPTION", "Çarpan pozitif bir sayı olmalı (ör. 2).", message = "invalid multiplier")
  d <- data[, unique(c(xv, yv, gv)), drop = FALSE]; d[[yv]] <- rders_b_numeric(d[[yv]], yv, FALSE)
  ok <- stats::complete.cases(d) & is.finite(d[[yv]]); warnings <- rders_b_na_warning(sum(!ok)); d <- d[ok, , drop = FALSE]
  if (!nrow(d)) rders_stop("ALL_NA", "Seçilen değişkenlerde geçerli gözlem yok.", message = "0 (non-NA) cases")
  xf <- .gr_cat(d[[xv]]); cats <- levels(xf)
  gf <- if (length(gv)) .gr_cat(d[[gv]]) else factor(rep(yv, nrow(d)))
  half <- function(sd, n) switch(stat, ci = stats::qt(1 - (1 - level / 100) / 2, n - 1) * sd / sqrt(n), se = mult * sd / sqrt(n), sd = mult * sd)
  series <- list(); rows <- list()
  for (g in levels(gf)) {
    m <- se <- sdv <- nn <- lo <- up <- rep(NA_real_, length(cats))
    for (i in seq_along(cats)) {
      y <- d[[yv]][xf == cats[i] & gf == g]; n <- length(y); nn[i] <- n
      if (n < 1) next
      m[i] <- mean(y); sdv[i] <- if (n > 1) stats::sd(y) else NA_real_; se[i] <- sdv[i] / sqrt(n)
      h <- if (n > 1) half(sdv[i], n) else NA_real_; lo[i] <- m[i] - h; up[i] <- m[i] + h
    }
    series[[length(series) + 1]] <- list(name = g, mean = rders_b_arr(m), lower = rders_b_arr(lo), upper = rders_b_arr(up))
    rows[[length(rows) + 1]] <- rders_b_df(seri = g, kategori = cats, n = nn, m = m, sd = sdv, se = se, alt = lo, ust = up)
  }
  lab <- switch(stat, ci = sprintf("%%%s GA", format(level)), se = sprintf("± %s SH", format(mult)), sd = sprintf("± %s SS", format(mult)))
  note_plot <- sprintf("Ortalama ve %s", lab)
  title <- sprintf("Hata Çubuğu: %s (%s)", yv, lab)
  plot <- rders_block_plot("errorbar_1", title, "errorbar", list(categories = rders_b_sarr(cats), series = series, note = note_plot), xLabel = xv, yLabel = sprintf("Ortalama: %s (%s)", yv, lab))
  df <- do.call(rbind, rows); if (!length(gv)) df$seri <- NULL
  spec <- c(if (length(gv)) list(c("seri", gv, "text")), list(c("kategori", xv, "text"), c("n", "n", "integer"), c("m", "M", "number", 2), c("sd", "SS", "number", 2), c("se", "SH", "number", 2),
    c("alt", if (stat == "ci") sprintf("Alt sınır (%%%s GA)", format(level)) else "Alt sınır", "number", 2), c("ust", if (stat == "ci") sprintf("Üst sınır (%%%s GA)", format(level)) else "Üst sınır", "number", 2)))
  tb <- rders_b_tbl("errorbar_stats", "Hata Çubuğu İstatistikleri", df, spec, note = sprintf("Not. Çubuklar: ortalama %s. n < 2 olan hücrelerde çubuk çizilmez.", lab))
  qy <- rders_b_q(yv); qx <- rders_b_q(xv)
  hf <- switch(stat, ci = sprintf("qt(1 - (1 - %s / 100) / 2, n - 1) * s / sqrt(n)", format(level)), se = sprintf("%s * s / sqrt(n)", format(mult)), sd = sprintf("%s * s", format(mult)))
  code <- c("# Hata çubuğu grafiği (SPSS: Grafikler > Grafik Oluşturucu > Hata Çubuğu)",
    sprintf("y <- data[[%s]]; g <- interaction(%s, drop = TRUE, sep = \" / \")", qy, paste(c(sprintf("data[[%s]]", qx), if (length(gv)) sprintf("data[[%s]]", rders_b_q(gv))), collapse = ", ")),
    "m <- tapply(y, g, mean, na.rm = TRUE); s <- tapply(y, g, sd, na.rm = TRUE); n <- tapply(y, g, function(v) sum(!is.na(v)))",
    sprintf("h <- %s   # çubuk yarı uzunluğu", hf),
    sprintf("plot(seq_along(m), m, ylim = range(m - h, m + h, na.rm = TRUE), xaxt = \"n\", xlab = %s, ylab = %s, pch = 16)", qx, rders_b_q(sprintf("Ortalama: %s (%s)", yv, lab))),
    "axis(1, seq_along(m), names(m)); arrows(seq_along(m), m - h, seq_along(m), m + h, angle = 90, code = 3, length = 0.05)")
  .gr_finish("graph_errorbar", "Hata Çubuğu", list(rders_block_heading(title), plot, tb), code, warnings, sprintf("%d kategori, N = %d gözlem. Çubuklar: ortalama %s.", length(cats), nrow(d), lab))
}

# ---- Matris saçılım -----------------------------------------------------------
rders_graph_scattermatrix <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vs <- rders_b_vars(opts, "vars")
  if (length(vs) < 2) rders_stop("UNKNOWN", "Matris saçılım için en az iki sayısal değişken seçin.")
  if (length(vs) > 6) rders_stop("UNKNOWN", "Matris saçılım en çok 6 değişkenle çizilir.")
  rders_check_vars(data, vs)
  cols <- lapply(vs, function(v) rders_b_numeric(data[[v]], v, FALSE))
  ok <- Reduce(`&`, lapply(cols, is.finite)); warnings <- rders_b_na_warning(sum(!ok))
  if (sum(ok) < 3) rders_stop("TOO_FEW_OBS", "Matris saçılım için en az 3 geçerli (tüm değişkenlerde değerli) gözlem gerekir.", message = "not enough observations")
  ii <- which(ok); t <- ii[rders_b_thin(length(ii))]
  title <- sprintf("Matris Saçılım Grafiği: %s", paste(vs, collapse = ", "))
  plot <- rders_block_plot("scattermatrix_1", title, "scattermatrix", list(vars = rders_b_sarr(vs), data = lapply(cols, function(x) rders_b_arr(x[t]))))
  cm <- stats::cor(do.call(cbind, lapply(cols, function(x) x[ii])))
  code <- c("# Matris saçılım grafiği (SPSS: Grafikler > Grafik Oluşturucu > Saçılım Matrisi)",
    sprintf("d <- na.omit(data[, %s])", rders_b_qv(vs)), "pairs(d, pch = 16, cex = 0.6)")
  .gr_finish("graph_scattermatrix", "Matris Saçılım", list(rders_block_heading(title), plot), code, warnings,
    sprintf("N = %d gözlem. En büyük mutlak Pearson r = %s.", length(ii), rders_fmt_nolead(max(abs(cm[upper.tri(cm)])))))
}
