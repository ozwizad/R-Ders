# R-Ders: A mühendisliği ortak yardımcıları (frekans, betimsel, keşfet, çapraz tablo, t testleri,
# ANOVA, GLM, tekrarlı ölçümler, korelasyon). Yalnızca base R + stats + graphics-siz.
# Değişken adları ASLA eval/parse edilmez; yalnızca data[[ad]] ile erişilir.

# ---- Çıktı bağlamı -----------------------------------------------------------
.a_ctx <- function() {
  e <- new.env(parent = emptyenv())
  e$blocks <- list(); e$warn <- list(); e$apa <- 0L; e$code <- character()
  e
}
.a_add <- function(ctx, b) { ctx$blocks[[length(ctx$blocks) + 1L]] <- b; invisible(b) }
.a_heading <- function(ctx, text) .a_add(ctx, rders_block_heading(text))
.a_text <- function(ctx, style, text) {
  text <- paste(text, collapse = " ")
  if (nzchar(trimws(text))) .a_add(ctx, rders_block_text(text, style))
}
.a_warn <- function(ctx, code, msg) {
  ctx$warn[[length(ctx$warn) + 1L]] <- rders_warning(code, msg); invisible(NULL)
}
.a_c <- function(key, label, type = "number", digits = 2, bounded = FALSE, italic = FALSE) {
  col <- list(key = key, label = label, type = type)
  if (type %in% c("number", "percent")) col$digits <- digits
  if (bounded) col$bounded <- TRUE
  if (italic) col$italic <- TRUE
  col
}
# rows: list of named lists. groups: list(list(label, span), ...) ya da NULL
.a_table <- function(ctx, id, title, rows, columns, groups = NULL, footnotes = NULL, note = NULL, apa = TRUE) {
  b <- list(type = "table", id = id, title = title, columns = columns, rows = rows)
  if (apa) { ctx$apa <- ctx$apa + 1L; b$apaNumber <- ctx$apa }
  if (!is.null(groups)) b$columnGroups <- lapply(groups, function(g) list(label = g[[1]], span = g[[2]]))
  if (length(footnotes)) b$footnotes <- I(as.character(footnotes))
  if (!is.null(note)) b$note <- note
  .a_add(ctx, b)
}
.a_plot <- function(ctx, id, title, kind, data, xLabel = NULL, yLabel = NULL)
  .a_add(ctx, rders_block_plot(id, title, kind, data, xLabel, yLabel))
.a_assump <- function(ctx, items) if (length(items)) .a_add(ctx, rders_block_assumptions(items))
.a_item <- function(name, statistic, p, passed, message)
  list(name = name, statistic = statistic, p = p, passed = passed, message = message)
.a_done <- function(ctx, analysis, title, saved = NULL)
  rders_result(analysis, title, ctx$blocks, paste(ctx$code, collapse = "\n"), ctx$warn, saved)

# ---- Seçenek / yuva okuyucuları ---------------------------------------------
.a_bool <- function(opts, name, default = FALSE) {
  v <- unlist(rders_opt(opts, name, default))[1]
  if (is.character(v)) v <- tolower(v) %in% c("true", "1", "yes", "evet")
  isTRUE(as.logical(v))
}
.a_num <- function(opts, name, default, lo = -Inf, hi = Inf) {
  v <- suppressWarnings(as.numeric(unlist(rders_opt(opts, name, default))[1]))
  if (is.na(v) || v < lo || v > hi)
    rders_stop("BAD_OPTION", sprintf("'%s' seçeneği geçersiz: %s ile %s arasında bir sayı girin.",
                                     name, format(lo), format(hi)), message = "bad option")
  v
}
.a_multi <- function(opts, name, default = character(), choices = NULL) {
  v <- as.character(unlist(rders_opt(opts, name, default)))
  v <- v[!is.na(v) & nzchar(v)]
  if (!is.null(choices) && length(bad <- setdiff(v, choices)))
    rders_stop("BAD_OPTION", sprintf("'%s' seçeneğinde geçersiz değer: %s. Geçerli değerler: %s.",
                                     name, paste(bad, collapse = ", "), paste(choices, collapse = ", ")),
               message = "bad option")
  v
}
.a_enum <- function(opts, name, default, choices) {
  v <- as.character(unlist(rders_opt(opts, name, default)))[1]
  if (!v %in% choices)
    rders_stop("BAD_OPTION", sprintf("'%s' seçeneği geçersiz: '%s'. Geçerli değerler: %s.",
                                     name, v, paste(choices, collapse = ", ")), message = "bad option")
  v
}
.a_slot <- function(data, opts, id, min = 1, max = Inf, numeric = FALSE, label = id) {
  v <- as.character(unlist(opts[[id]]))
  v <- v[!is.na(v) & nzchar(v)]
  if (length(v) < min)
    rders_stop("BAD_OPTION", sprintf("'%s' alanına en az %d değişken seçmelisiniz.", label, min),
               message = sprintf("slot %s needs >= %d variables", id, min))
  if (length(v) > max)
    rders_stop("BAD_OPTION", sprintf("'%s' alanına en çok %d değişken seçebilirsiniz.", label, max),
               message = sprintf("slot %s allows <= %d variables", id, max))
  rders_check_vars(data, v)
  if (numeric) for (nm in v) if (!is.numeric(data[[nm]]))
    rders_stop("NON_NUMERIC",
               sprintf("'%s' değişkeni sayısal değil; bu analiz sayısal (Scale) değişken gerektirir.", nm),
               fix = "Değişken Görünümü'nde bu değişkenin Ölçü sütununu 'Ölçek' yapın (yalnızca sayı içeriyorsa); metin ise analizde kategorik bir değişken kullanın.",
               message = "argument is not numeric")
  v
}
.a_slot_opt <- function(data, opts, id, ...) {
  v <- as.character(unlist(opts[[id]])); v <- v[!is.na(v) & nzchar(v)]
  if (!length(v)) character() else .a_slot(data, opts, id, ...)
}

# ---- Küçük yardımcılar ------------------------------------------------------
.a_q <- function(x) paste0('"', gsub('(["\\\\])', '\\\\\\1', x), '"')    # koda güvenli dizgi
.a_dv <- function(v) sprintf("data[[%s]]", .a_q(v))                       # kodda değişken erişimi
.a_vec <- function(v) paste0("c(", paste(.a_q(v), collapse = ", "), ")")
.a_fmt <- function(x, d = 2) ifelse(is.na(x), "NA", sprintf(paste0("%.", d, "f"), x))
.a_fmtb <- function(x, d = 2) sub("^(-?)0\\.", "\\1.", .a_fmt(x, d))      # baştaki sıfırsız (r, p, η²)
.a_p <- function(p) if (is.na(p)) "p = NA" else if (p < .001) "p < .001" else paste0("p = ", .a_fmtb(p, 3))
.a_pt <- function(p) if (is.na(p)) "= NA" else if (p < .001) "< .001" else paste0("= ", .a_fmtb(p, 3))
.a_factor <- function(x) {
  if (is.factor(x)) { f <- factor(as.character(x), levels = levels(x)); return(droplevels(f)) }
  droplevels(factor(x))
}
.a_cflag <- function(p) if (is.na(p)) "" else if (p < .01) "**" else if (p < .05) "*" else ""
.a_cell <- function(v, flag = "") if (nzchar(flag)) list(v = v, flag = flag) else v
.a_gm <- function(label, span) list(label, span)
.a_signif_word <- function(p, alpha = .05) if (!is.na(p) && p < alpha) "anlamlı" else "anlamlı olmayan"
.a_d_word <- function(d) {
  a <- abs(d)
  if (is.na(a)) "belirsiz" else if (a < .2) "ihmal edilebilir" else if (a < .5) "küçük" else if (a < .8) "orta" else "büyük"
}
.a_eta_word <- function(e) {
  if (is.na(e)) "belirsiz" else if (e < .01) "ihmal edilebilir" else if (e < .06) "küçük" else if (e < .14) "orta" else "büyük"
}
.a_r_word <- function(r) {
  a <- abs(r)
  if (is.na(a)) "belirsiz" else if (a < .1) "çok zayıf" else if (a < .3) "zayıf" else if (a < .5) "orta düzeyde" else "güçlü"
}
.a_thin <- function(n, max_n = 2000) rders_sample_idx(n, max_n)

# ---- Betimsel istatistik yardımcıları ---------------------------------------
.a_se_skew <- function(n) if (n < 3) NA_real_ else sqrt(6 * n * (n - 1) / ((n - 2) * (n + 1) * (n + 3)))
.a_se_kurt <- function(n) if (n < 4) NA_real_ else
  2 * .a_se_skew(n) * sqrt((n^2 - 1) / ((n - 3) * (n + 5)))
.a_q6 <- function(x, p) {
  x <- x[!is.na(x)]
  if (!length(x)) return(rep(NA_real_, length(p)))
  as.numeric(stats::quantile(x, p, type = 6, names = FALSE))
}
.a_mode <- function(x) {
  x <- x[!is.na(x)]; if (!length(x)) return(list(value = NA, multiple = FALSE))
  tb <- table(x); mx <- max(tb); m <- names(tb)[tb == mx]
  vals <- if (is.numeric(x)) sort(as.numeric(m)) else m
  list(value = vals[1], multiple = length(m) > 1)
}
# SPSS Explore %5 budanmış ortalama: her uçtan n*0.05 gözlem, kesirli kısım ağırlıkla
.a_trim5 <- function(x) {
  x <- sort(x[!is.na(x)]); n <- length(x)
  if (n < 3) return(mean(x))
  k <- 0.05 * n; fl <- floor(k + 1e-9); fr <- k - fl
  if (abs(fr) < 1e-9) fr <- 0
  w <- rep(1, n)
  if (fl > 0) w[c(seq_len(fl), n - seq_len(fl) + 1L)] <- 0
  if (fr > 0) { w[fl + 1L] <- 1 - fr; w[n - fl] <- 1 - fr }
  sum(w * x) / sum(w)
}
.a_hinges <- function(x) as.numeric(stats::fivenum(x))   # Tukey menteşeleri

# Histogram verisi (sözleşme: breaks, counts, normal, mean, sd, n)
.a_hist <- function(x, normal = TRUE) {
  x <- x[is.finite(x)]; n <- length(x)
  # graphics paketi gerekmez: hist(plot = FALSE) ile aynı (Sturges + pretty + sağdan kapalı aralıklar)
  nb <- ceiling(log2(n) + 1); br <- pretty(range(x), nb)
  dif <- 1e-7 * stats::median(diff(br)); fb <- br + c(-dif, rep(dif, length(br) - 1L))
  h <- list(breaks = br, counts = as.integer(table(cut(x, fb, right = TRUE, include.lowest = FALSE))))
  sdv <- if (n > 1) stats::sd(x) else NA_real_
  nm <- NULL
  if (normal && n > 1 && is.finite(sdv) && sdv > 0) {
    xs <- seq(min(h$breaks), max(h$breaks), length.out = 80)
    w <- diff(h$breaks)[1]
    nm <- list(x = rders_arr(xs), y = rders_arr(n * w * stats::dnorm(xs, mean(x), sdv)))
  }
  list(breaks = rders_arr(h$breaks), counts = rders_arr(h$counts), normal = nm,
       mean = mean(x), sd = sdv, n = n)
}
.a_qq <- function(x) {
  x <- sort(x[is.finite(x)]); n <- length(x)
  th <- stats::qnorm(stats::ppoints(n))
  qs <- stats::quantile(x, c(.25, .75), names = FALSE, type = 7); qt <- stats::qnorm(c(.25, .75))
  slope <- if (diff(qt) != 0) diff(qs) / diff(qt) else 0
  int <- qs[1] - slope * qt[1]
  idx <- .a_thin(n)
  list(theoretical = rders_arr(th[idx]), sample = rders_arr(x[idx]),
       line = list(x = rders_arr(range(th)), y = rders_arr(int + slope * range(th))))
}
# Kutu grafiği grubu: Tukey menteşeleri, 1.5×IQR bıyık, aykırılar (satır no ile)
.a_boxgrp <- function(x, rows, name) {
  ok <- is.finite(x); x <- x[ok]; rows <- rows[ok]
  if (!length(x)) return(list(name = name, min = NA, q1 = NA, median = NA, q3 = NA, max = NA, outliers = list()))
  f <- .a_hinges(x); iqr <- f[4] - f[2]
  lo <- f[2] - 1.5 * iqr; hi <- f[4] + 1.5 * iqr
  inside <- x[x >= lo & x <= hi]
  out <- which(x < lo | x > hi)
  list(name = name, min = min(inside), q1 = f[2], median = f[3], q3 = f[4], max = max(inside),
       outliers = lapply(out, function(i) list(value = x[i], row = rows[i])))
}

# ---- Levene ve varyans analizi ----------------------------------------------
# merkez: "mean" (SPSS varsayılanı), "median", "trimmed" ; z üzerinde tek yönlü ANOVA
.a_levene <- function(y, g, center = "mean") {
  g <- droplevels(factor(g)); ok <- !is.na(y) & !is.na(g); y <- y[ok]; g <- droplevels(g[ok])
  k <- nlevels(g); N <- length(y)
  if (k < 2 || N - k < 1) return(list(F = NA_real_, df1 = k - 1, df2 = N - k, p = NA_real_, df2adj = NA_real_, padj = NA_real_))
  cen <- switch(center, mean = stats::ave(y, g, FUN = mean), median = stats::ave(y, g, FUN = stats::median),
                trimmed = stats::ave(y, g, FUN = function(v) mean(v, trim = .05)))
  z <- abs(y - cen)
  zg <- stats::ave(z, g, FUN = mean); ng <- as.numeric(table(g))
  ssb <- sum((tapply(z, g, mean) - mean(z))^2 * ng); ssw <- sum((z - zg)^2)
  Fv <- (ssb / (k - 1)) / (ssw / (N - k))
  u <- tapply((z - zg)^2, g, sum)
  d2a <- sum(u)^2 / sum(u^2 / pmax(ng - 1, 1))
  list(F = Fv, df1 = k - 1, df2 = N - k, p = stats::pf(Fv, k - 1, N - k, lower.tail = FALSE),
       df2adj = d2a, padj = stats::pf(Fv, k - 1, d2a, lower.tail = FALSE))
}

# Tek yönlü ANOVA bileşenleri
.a_oneway <- function(y, g) {
  g <- droplevels(factor(g)); ok <- !is.na(y) & !is.na(g); y <- y[ok]; g <- droplevels(g[ok])
  k <- nlevels(g); N <- length(y); n <- as.numeric(table(g)); m <- as.numeric(tapply(y, g, mean))
  v <- as.numeric(tapply(y, g, stats::var)); gm <- mean(y)
  ssb <- sum(n * (m - gm)^2); ssw <- sum((n - 1) * ifelse(is.na(v), 0, v)); sst <- ssb + ssw
  dfb <- k - 1; dfw <- N - k
  msb <- ssb / dfb; msw <- ssw / dfw; Fv <- msb / msw
  list(k = k, N = N, n = n, m = m, v = v, lev = levels(g), gm = gm, ssb = ssb, ssw = ssw, sst = sst,
       dfb = dfb, dfw = dfw, msb = msb, msw = msw, F = Fv,
       p = stats::pf(Fv, dfb, dfw, lower.tail = FALSE))
}

# ---- Merkezi olmayan dağılımlarla güven aralıkları ---------------------------
# t için merkezi olmayan t: ncp'nin GA'sı
.a_nct_ncp_ci <- function(t, df, conf = 95) {
  a <- (1 - conf / 100) / 2
  f <- function(ncp, tgt) suppressWarnings(stats::pt(t, df, ncp)) - tgt
  rt <- function(tgt) tryCatch(stats::uniroot(f, c(t - 37, t + 37), tgt = tgt, tol = 1e-9)$root,
                               error = function(e) NA_real_)
  c(rt(1 - a), rt(a))
}
.a_ncf_eta_ci <- function(Fv, df1, df2, conf = 95) {
  a <- (1 - conf / 100) / 2; N <- df1 + df2 + 1
  f <- function(ncp, tgt) stats::pf(Fv, df1, df2, ncp) - tgt
  up <- max(200, 20 * Fv * df1)
  lo <- if (f(0, 1 - a) < 0) 0 else tryCatch(stats::uniroot(f, c(0, up), tgt = 1 - a, tol = 1e-9)$root, error = function(e) NA_real_)
  hi <- if (f(0, a) < 0) 0 else tryCatch(stats::uniroot(f, c(0, up), tgt = a, tol = 1e-9)$root, error = function(e) NA_real_)
  c(lo / (lo + N), hi / (hi + N))
}
.a_hedges_j <- function(df) 1 - 3 / (4 * df - 1)

# ---- Lilliefors (Dallal-Wilkinson yaklaşımı) --------------------------------
.a_lilliefors <- function(x) {
  x <- sort(x[is.finite(x)]); n <- length(x)
  if (n < 5 || stats::sd(x) == 0) return(list(D = NA_real_, p = NA_real_, n = n))
  p <- stats::pnorm((x - mean(x)) / stats::sd(x))
  Dp <- max(seq_len(n) / n - p); Dm <- max(p - (seq_len(n) - 1) / n)
  K <- max(Dp, Dm)
  if (n <= 100) { Kd <- K; nd <- n } else { Kd <- K * (n / 100)^0.49; nd <- 100 }
  pv <- exp(-7.01256 * Kd^2 * (nd + 2.78019) + 2.99587 * Kd * sqrt(nd + 2.78019) -
              0.122119 + 0.974598 / sqrt(nd) + 1.67997 / nd)
  if (pv > 0.1) {
    KK <- (sqrt(n) - 0.01 + 0.85 / sqrt(n)) * K
    pv <- if (KK <= 0.302) 1
    else if (KK <= 0.5) 2.76773 - 19.828315 * KK + 80.709644 * KK^2 - 138.55152 * KK^3 + 81.218052 * KK^4
    else if (KK <= 0.9) -4.901232 + 40.662806 * KK - 97.490286 * KK^2 + 94.029866 * KK^3 - 32.355711 * KK^4
    else if (KK <= 1.31) 6.198765 - 19.558097 * KK + 23.186922 * KK^2 - 12.234627 * KK^3 + 2.423045 * KK^4
    else 0
  }
  list(D = K, p = min(1, max(0, pv)), n = n)
}

# ---- Dunnett (çok değişkenli t) : kontrole karşı iki yönlü -------------------
# lam_i = sqrt(n_i/(n_i+n_0)); korelasyon yapısı rho_ij = lam_i*lam_j (tam, çarpım yapısı)
.a_dunnett_cdf <- function(cc, lam, nu, M = 700L, Z = 161L) {
  zg <- seq(-8, 8, length.out = Z); h <- zg[2] - zg[1]
  wz <- rep(c(2, 4), length.out = Z); wz[1] <- 1; wz[Z] <- 1; wz <- wz * h / 3 * stats::dnorm(zg)  # Simpson
  s <- sqrt(stats::qchisq((seq_len(M) - .5) / M, nu) / nu)
  sq <- sqrt(1 - lam^2)
  pr <- matrix(1, M, Z)
  for (i in seq_along(lam)) {
    up <- outer(cc * s, lam[i] * zg, "-") / sq[i]
    lo <- outer(-cc * s, lam[i] * zg, "-") / sq[i]
    pr <- pr * (stats::pnorm(up) - stats::pnorm(lo))
  }
  mean(pr %*% wz)
}
.a_dunnett_p <- function(tv, lam, nu) pmax(0, pmin(1, 1 - .a_dunnett_cdf(abs(tv), lam, nu)))
.a_dunnett_crit <- function(lam, nu, conf = .95) {
  stats::uniroot(function(cc) .a_dunnett_cdf(cc, lam, nu) - conf, c(.5, 12), tol = 1e-6)$root
}

# ---- Post hoc çoklu karşılaştırmalar ----------------------------------------
# m: ortalamalar, n: örneklem büyüklükleri, v: grup varyansları (Games-Howell için)
# döner: data.frame(i, j, diff, se, p, lo, hi) ; tüm sıralı çiftler (SPSS gibi)
.a_posthoc <- function(method, lev, m, n, mse, dfe, v = NULL, alpha = .05, control = 1L) {
  k <- length(m)
  pairs <- if (method == "dunnett") {
    do.call(rbind, lapply(setdiff(seq_len(k), control), function(i) c(i, control)))
  } else {
    do.call(rbind, lapply(seq_len(k), function(i) cbind(i, setdiff(seq_len(k), i))))
  }
  if (is.null(pairs)) return(NULL)
  npair <- k * (k - 1) / 2
  lam <- if (method == "dunnett") sqrt(n[-control] / (n[-control] + n[control])) else NULL
  crit_d <- if (method == "dunnett") .a_dunnett_crit(lam, dfe, 1 - alpha) else NA_real_
  res <- lapply(seq_len(nrow(pairs)), function(r) {
    i <- pairs[r, 1]; j <- pairs[r, 2]
    d <- m[i] - m[j]; se <- sqrt(mse * (1 / n[i] + 1 / n[j])); t <- d / se
    plsd <- 2 * stats::pt(-abs(t), dfe)
    switch(method,
      tukey = { sq <- sqrt(mse / 2 * (1 / n[i] + 1 / n[j])); q <- abs(d) / sq
        c(d, se, stats::ptukey(q, k, dfe, lower.tail = FALSE), d - stats::qtukey(1 - alpha, k, dfe) * sq,
          d + stats::qtukey(1 - alpha, k, dfe) * sq) },
      bonferroni = { cr <- stats::qt(1 - alpha / (2 * npair), dfe)
        c(d, se, min(1, plsd * npair), d - cr * se, d + cr * se) },
      sidak = { a2 <- 1 - (1 - alpha)^(1 / npair); cr <- stats::qt(1 - a2 / 2, dfe)
        c(d, se, 1 - (1 - plsd)^npair, d - cr * se, d + cr * se) },
      lsd = { cr <- stats::qt(1 - alpha / 2, dfe); c(d, se, plsd, d - cr * se, d + cr * se) },
      scheffe = { Fv <- t^2 / (k - 1); cr <- sqrt((k - 1) * stats::qf(1 - alpha, k - 1, dfe))
        c(d, se, stats::pf(Fv, k - 1, dfe, lower.tail = FALSE), d - cr * se, d + cr * se) },
      games_howell = { s2 <- v[i] / n[i] + v[j] / n[j]; se2 <- sqrt(s2)
        df <- s2^2 / ((v[i] / n[i])^2 / (n[i] - 1) + (v[j] / n[j])^2 / (n[j] - 1))
        q <- abs(d) / sqrt(s2 / 2); qc <- stats::qtukey(1 - alpha, k, df)
        c(d, se2, stats::ptukey(q, k, df, lower.tail = FALSE), d - qc * sqrt(s2 / 2), d + qc * sqrt(s2 / 2)) },
      dunnett = { lamr <- lam
        c(d, se, .a_dunnett_p(t, lamr, dfe), d - crit_d * se, d + crit_d * se) })
  })
  out <- as.data.frame(do.call(rbind, res)); names(out) <- c("diff", "se", "p", "lo", "hi")
  out$i <- lev[pairs[, 1]]; out$j <- lev[pairs[, 2]]
  out[, c("i", "j", "diff", "se", "p", "lo", "hi")]
}
.a_ph_label <- c(tukey = "Tukey HSD", bonferroni = "Bonferroni", scheffe = "Scheffé", lsd = "LSD (en küçük anlamlı fark)",
                 sidak = "Šidák", games_howell = "Games-Howell", dunnett = "Dunnett t (2 yönlü; kontrol: ilk grup)")
.a_ph_rows <- function(ph, alpha = .05) lapply(seq_len(nrow(ph)), function(r)
  list(i = ph$i[r], j = ph$j[r], diff = .a_cell(ph$diff[r], if (!is.na(ph$p[r]) && ph$p[r] < alpha) "*" else ""),
       se = ph$se[r], p = ph$p[r], lo = ph$lo[r], hi = ph$hi[r]))
.a_ph_table <- function(ctx, id, method, dvname, ph, alpha = .05, extra_note = NULL) {
  cols <- list(.a_c("i", "(I) Grup", "text"), .a_c("j", "(J) Grup", "text"),
               .a_c("diff", "Ortalama farkı (I−J)", "number", 3), .a_c("se", "Std. hata", "number", 3),
               .a_c("p", "p", "pvalue", bounded = TRUE), .a_c("lo", "Alt sınır", "number", 3), .a_c("hi", "Üst sınır", "number", 3))
  rows <- .a_ph_rows(ph, alpha); for (r in seq_along(rows)) rows[[r]][["_group"]] <- dvname
  fn <- c(sprintf("*. Ortalama farkı %s düzeyinde anlamlıdır.", .a_fmtb(alpha, 2)), extra_note)
  .a_table(ctx, id, paste0("Çoklu Karşılaştırmalar: ", .a_ph_label[[method]]), rows, cols,
           groups = list(.a_gm("", 5), .a_gm("%95 Güven Aralığı", 2)), footnotes = fn)
}
# Tukey homojen alt kümeler (harmonik ortalama n)
.a_tukey_subsets <- function(lev, m, n, mse, dfe, alpha = .05) {
  k <- length(m); o <- order(m); m <- m[o]; lev <- lev[o]; n <- n[o]
  nh <- k / sum(1 / n); crit <- stats::qtukey(1 - alpha, k, dfe) * sqrt(mse / nh)
  subs <- list(); i <- 1
  maxend <- vapply(seq_len(k), function(i) max(which(m - m[i] <= crit + 1e-12)), 1L)
  start <- 1L; sets <- list()
  for (i in seq_len(k)) { e <- maxend[i]; if (!length(sets) || e > max(sets[[length(sets)]])) sets[[length(sets) + 1L]] <- i:e }
  sig <- vapply(sets, function(s) if (length(s) < 2) 1 else
    stats::ptukey((max(m[s]) - min(m[s])) / sqrt(mse / nh), k, dfe, lower.tail = FALSE), 0)
  list(lev = lev, m = m, n = n, nh = nh, sets = sets, sig = sig)
}

# ---- Sütun ve satır oluşturucular -------------------------------------------
# Veri çerçevesini satır listesine çevirir; extra: adlandırılmış liste (_group, _bold ...)
.a_rows_df <- function(df) rders_df_rows(df)
.a_cc <- function(data, vars) stats::complete.cases(data[, vars, drop = FALSE])

.a_na_warn <- function(ctx, n_removed, what) {
  if (n_removed > 0)
    .a_warn(ctx, "NA_REMOVED", sprintf("%s: %d gözlem eksik değer nedeniyle analiz dışı bırakıldı.", what, n_removed))
}
.a_need_n <- function(n, min, what) {
  if (n < min) rders_stop("TOO_FEW_OBS", sprintf("%s için en az %d geçerli gözlem gerekir (şu an %d).", what, min, n),
                          fix = "colSums(!is.na(data))", message = "not enough observations")
}
.a_two_levels <- function(g, levels_opt, ctx, varname) {
  g <- .a_factor(g)
  lv <- trimws(unlist(strsplit(paste(unlist(levels_opt), collapse = ","), ",")))
  lv <- lv[nzchar(lv)]
  have <- levels(g)
  if (length(lv)) {
    if (length(lv) != 2 || !all(lv %in% have))
      rders_stop("NOT_TWO_LEVELS", sprintf("'%s' için belirtilen iki grup değeri bulunamadı. Veride: %s.", varname, paste(have, collapse = ", ")),
                 fix = sprintf("levels(factor(data[[%s]]))", .a_q(varname)), message = "groups not found")
    return(lv)
  }
  if (length(have) < 2)
    rders_stop("NOT_TWO_LEVELS", sprintf("'%s' değişkeninin en az iki grubu (düzeyi) olmalı; şu an %d düzey var.", varname, length(have)),
               fix = sprintf("table(data[[%s]])", .a_q(varname)), message = "grouping variable must have 2 levels")
  if (length(have) > 2) .a_warn(ctx, "GROUP_LEVELS_USED",
    sprintf("'%s' değişkeninin %d düzeyi var; ilk iki düzey (%s, %s) kullanıldı. Başka gruplar için 'Gruplar' seçeneğini kullanın.",
            varname, length(have), have[1], have[2]))
  have[1:2]
}
