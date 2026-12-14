# Kalite Kontrol > Kontrol Kartları (X̄-R, X̄-S, I-MR, p, np, c, u). Sabitler (d2, d3, c4) tablo değil FORMÜLLE hesaplanır.

.d_qc_env <- new.env(parent = emptyenv())
# Normal örneklemde aralığın beklenen değeri d2(n) ve standart sapması d3(n)
.d_d2d3 <- function(n) {
  key <- as.character(n)
  if (!is.null(.d_qc_env[[key]])) return(.d_qc_env[[key]])
  if (n < 2) return(c(d2 = NA_real_, d3 = NA_real_))
  Fw <- function(w) vapply(w, function(wi) n * stats::integrate(function(x) stats::dnorm(x) * (stats::pnorm(x + wi) - stats::pnorm(x))^(n - 1), -9, 9, rel.tol = 1e-10)$value, 0)
  d2 <- stats::integrate(function(x) 1 - stats::pnorm(x)^n - (1 - stats::pnorm(x))^n, -Inf, Inf, rel.tol = 1e-10)$value
  ew2 <- stats::integrate(function(w) 2 * w * (1 - Fw(w)), 0, 12, rel.tol = 1e-8, subdivisions = 200L)$value
  v <- c(d2 = d2, d3 = sqrt(max(ew2 - d2^2, 0)))
  .d_qc_env[[key]] <- v; v
}
.d_c4 <- function(n) sqrt(2 / (n - 1)) * exp(lgamma(n / 2) - lgamma((n - 1) / 2))

# Western Electric kuralları. Kural 1: kontrol sınırları dışı. (isteğe bağlı) Kural 2: ardışık 3 noktadan 2'si aynı yönde 2 sigma dışında;
# Kural 3: ardışık 5'ten 4'ü aynı yönde 1 sigma dışında; Kural 4: ardışık 8 nokta MK'nin aynı yanında. Sigma bölgesi = (ÜKS - MK) / k.
# Dönüş: her nokta için ihlal edilen kuralların etiketi ("" = ihlal yok).
.d_we_rules <- function(v, cl, ucl, lcl, k, extra = FALSE) {
  m <- length(v); lab <- rep("", m)
  add <- function(i, s) lab[i] <<- if (nzchar(lab[i])) paste(lab[i], s, sep = ", ") else s
  for (i in which(v > ucl | v < lcl)) add(i, "Kural 1")
  if (extra && m >= 3) {
    z <- (v - cl) / ((ucl - cl) / k)
    for (i in 3:m) { w <- z[(i - 2):i]; if ((sum(w > 2) >= 2 && z[i] > 2) || (sum(w < -2) >= 2 && z[i] < -2)) add(i, "Kural 2") }
    if (m >= 5) for (i in 5:m) { w <- z[(i - 4):i]; if ((sum(w > 1) >= 4 && z[i] > 1) || (sum(w < -1) >= 4 && z[i] < -1)) add(i, "Kural 3") }
    if (m >= 8) for (i in 8:m) { w <- z[(i - 7):i]; if (all(w > 0) || all(w < 0)) add(i, "Kural 4") }
  }
  lab
}

.d_qc_code <- function(type, var, subg, size, k, fixed_n) {
  q <- .a_q(var)
  head <- c("# Kontrol kartları (SPSS: Analiz > Kalite Kontrol > Kontrol Kartları)", sprintf("k <- %s                                  # sigma: kontrol sınırı genişliği", format(k)))
  cst <- c("# Sabitler formülle: d2/d3 normal örneklemde aralığın beklenen değeri ve std. sapması, c4 std. sapma düzeltmesi",
    "d2 <- function(n) integrate(function(x) 1 - pnorm(x)^n - (1 - pnorm(x))^n, -Inf, Inf)$value",
    "d3 <- function(n) { Fw <- function(w) sapply(w, function(a) n * integrate(function(x) dnorm(x) * (pnorm(x + a) - pnorm(x))^(n - 1), -9, 9)$value)",
    "  sqrt(integrate(function(w) 2 * w * (1 - Fw(w)), 0, 12)$value - d2(n)^2) }",
    "c4 <- function(n) sqrt(2 / (n - 1)) * gamma(n / 2) / gamma((n - 1) / 2)")
  grp <- if (nzchar(subg)) sprintf("g <- factor(%s, levels = unique(%s))", .a_dv(subg), .a_dv(subg))
         else sprintf("g <- ceiling(seq_along(%s) / %d)                    # sabit alt grup büyüklüğü", .a_dv(var), fixed_n)
  switch(type,
    xbar_r = c(head, cst, sprintf("x <- %s", .a_dv(var)), grp, "n <- tapply(x, g, length); xb <- tapply(x, g, mean); R <- tapply(x, g, function(v) diff(range(v)))",
      "sigma <- mean(R / sapply(n, function(i) d2(i)))     # sigma tahmini = ortalama R / d2",
      "xx <- weighted.mean(xb, n)                           # genel ortalama",
      "ucl <- xx + k * sigma / sqrt(n); lcl <- xx - k * sigma / sqrt(n)        # X-bar kartı sınırları",
      "cbind(xb, lcl, xx, ucl)[xb > ucl | xb < lcl, , drop = FALSE]            # kontrol dışı (Kural 1)",
      "d2n <- sapply(n, d2); d3n <- sapply(n, d3)",
      "rcl <- d2n * sigma; rucl <- rcl + k * d3n * sigma; rlcl <- pmax(0, rcl - k * d3n * sigma)   # R kartı (= D3 R-bar, D4 R-bar)",
      "plot(xb, type = 'b'); lines(ucl, lty = 2); lines(lcl, lty = 2); abline(h = xx)"),
    xbar_s = c(head, cst, sprintf("x <- %s", .a_dv(var)), grp, "n <- tapply(x, g, length); xb <- tapply(x, g, mean); s <- tapply(x, g, sd)",
      "sigma <- mean(s / c4(n))                              # sigma tahmini = ortalama s / c4",
      "xx <- weighted.mean(xb, n)",
      "ucl <- xx + k * sigma / sqrt(n); lcl <- xx - k * sigma / sqrt(n)        # X-bar kartı sınırları",
      "cbind(xb, lcl, xx, ucl)[xb > ucl | xb < lcl, , drop = FALSE]            # kontrol dışı (Kural 1)",
      "c5 <- sqrt(1 - c4(n)^2); scl <- c4(n) * sigma; sucl <- scl + k * c5 * sigma; slcl <- pmax(0, scl - k * c5 * sigma)   # S kartı (= B3 s-bar, B4 s-bar)",
      "plot(xb, type = 'b'); lines(ucl, lty = 2); lines(lcl, lty = 2); abline(h = xx)"),
    imr = c(head, cst, sprintf("x <- na.omit(%s)", .a_dv(var)), "mr <- abs(diff(x))                                    # hareketli aralık (ardışık fark)",
      "sigma <- mean(mr) / d2(2)                             # sigma tahmini = MR-bar / d2(2)  (d2(2) = 1.128)",
      "ucl <- mean(x) + k * sigma; lcl <- mean(x) - k * sigma; c(lcl, mean(x), ucl)     # bireysel değerler kartı",
      "mr_ucl <- mean(mr) + k * d3(2) * sigma; mr_lcl <- max(0, mean(mr) - k * d3(2) * sigma)   # MR kartı (= D4 MR-bar)",
      "x[x > ucl | x < lcl]                                  # kontrol dışı noktalar"),
    p = c(head, sprintf("x <- %s", .a_dv(var)), if (nzchar(size)) sprintf("n <- %s", .a_dv(size)) else sprintf("n <- rep(%d, length(x))", fixed_n),
      "pbar <- sum(x) / sum(n)                               # genel kusurlu oranı",
      "ucl <- pmin(1, pbar + k * sqrt(pbar * (1 - pbar) / n)); lcl <- pmax(0, pbar - k * sqrt(pbar * (1 - pbar) / n))",
      "oran <- x / n; which(oran > ucl | oran < lcl)         # kontrol dışı alt gruplar"),
    np = c(head, sprintf("x <- %s", .a_dv(var)), if (nzchar(size)) sprintf("n <- %s[1]                                        # sabit alt grup büyüklüğü", .a_dv(size)) else sprintf("n <- %d", fixed_n),
      "pbar <- sum(x) / (n * length(x))",
      "cl <- n * pbar; ucl <- cl + k * sqrt(n * pbar * (1 - pbar)); lcl <- max(0, cl - k * sqrt(n * pbar * (1 - pbar)))",
      "which(x > ucl | x < lcl)                              # kontrol dışı alt gruplar"),
    c = c(head, sprintf("x <- %s", .a_dv(var)), "cbar <- mean(x)                                       # birim başına ortalama kusur sayısı",
      "ucl <- cbar + k * sqrt(cbar); lcl <- max(0, cbar - k * sqrt(cbar))", "which(x > ucl | x < lcl)                              # kontrol dışı birimler"),
    u = c(head, sprintf("x <- %s", .a_dv(var)), if (nzchar(size)) sprintf("n <- %s                                          # inceleme birimi sayısı", .a_dv(size)) else sprintf("n <- rep(%d, length(x))", fixed_n),
      "ubar <- sum(x) / sum(n)", "ucl <- ubar + k * sqrt(ubar / n); lcl <- pmax(0, ubar - k * sqrt(ubar / n))",
      "u <- x / n; which(u > ucl | u < lcl)                  # kontrol dışı alt gruplar"))
}

rders_qc_charts <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    type <- .a_enum(opts, "type", "xbar_r", c("xbar_r", "xbar_s", "imr", "p", "np", "c", "u"))
    var <- .a_slot(data, opts, "var", min = 1, max = 1, numeric = TRUE, label = "Değişken")
    sg <- .a_slot_opt(data, opts, "subgroup", min = 0, max = 1, label = "Alt grup değişkeni")
    sz <- .a_slot_opt(data, opts, "size", min = 0, max = 1, numeric = TRUE, label = "Alt grup büyüklüğü değişkeni")
    k <- .a_num(opts, "sigma", 3, 0.5, 6); fixed_n <- as.integer(.a_num(opts, "subgroup_size", 5, 1, 1000))
    do_we <- .a_bool(opts, "we_rules", FALSE); do_tab <- .a_bool(opts, "points_table", TRUE)
    ctx <- .a_ctx()
    sgv <- if (length(sg)) sg else ""; szv <- if (length(sz)) sz else ""
    charts <- list(); labels <- NULL
    mk <- function(id, title, ylab, stat, cl, ucl, lcl, n, extra = NULL, ucl_clip = NULL) {
      m <- length(stat); rep_ <- function(v) if (length(v) == 1) rep(v, m) else v
      list(id = id, title = title, ylab = ylab, stat = stat, cl = rep_(cl), ucl = rep_(ucl), lcl = rep_(lcl), n = rep_(n), extra = extra)
    }
    notes <- character(); consts <- NULL; sigma_hat <- NA_real_
    if (type %in% c("xbar_r", "xbar_s")) {
      ok <- !is.na(data[[var]]); .a_na_warn(ctx, sum(!ok), "Kontrol kartı")
      x <- as.numeric(data[[var]][ok])
      g <- if (nzchar(sgv)) { gg <- data[[sgv]][ok]; keep <- !is.na(gg); x <- x[keep]; factor(as.character(gg[keep]), levels = unique(as.character(gg[keep]))) }
           else factor(ceiling(seq_along(x) / fixed_n))
      ni <- as.numeric(table(g)); if (any(ni < 2)) { .a_warn(ctx, "SUBGROUP_DROPPED", sprintf("%d alt grupta tek gözlem olduğu için bu alt gruplar kartlardan çıkarıldı.", sum(ni < 2)))
        keepg <- levels(g)[ni >= 2]; sel <- g %in% keepg; x <- x[sel]; g <- droplevels(g[sel]); ni <- as.numeric(table(g)) }
      if (length(ni) < 2) rders_stop("TOO_FEW_OBS", "Kontrol kartı için en az 2 alt grup gerekir.", message = "need at least 2 subgroups")
      labels <- levels(g); xb <- as.numeric(tapply(x, g, mean))
      xx <- sum(ni * xb) / sum(ni)
      if (type == "xbar_r") {
        Rr <- as.numeric(tapply(x, g, function(v) diff(range(v)))); dd <- t(vapply(ni, .d_d2d3, c(0, 0))); sigma_hat <- mean(Rr / dd[, 1])
        charts[[1]] <- mk("xbar", "X̄ Kartı", paste("Alt grup ortalaması:", var), xb, xx, xx + k * sigma_hat / sqrt(ni), xx - k * sigma_hat / sqrt(ni), ni)
        rcl <- dd[, 1] * sigma_hat; charts[[2]] <- mk("range", "R Kartı", "Alt grup aralığı (R)", Rr, rcl, rcl + k * dd[, 2] * sigma_hat, pmax(0, rcl - k * dd[, 2] * sigma_hat), ni)
        if (length(unique(ni)) == 1) { n1 <- ni[1]; d2v <- dd[1, 1]; d3v <- dd[1, 2]
          consts <- .d_df(n = n1, d2 = d2v, d3 = d3v, A2 = k / (d2v * sqrt(n1)), D3 = max(0, 1 - k * d3v / d2v), D4 = 1 + k * d3v / d2v) }
      } else {
        Ss <- as.numeric(tapply(x, g, stats::sd)); c4 <- .d_c4(ni); sigma_hat <- mean(Ss / c4); c5 <- sqrt(1 - c4^2)
        charts[[1]] <- mk("xbar", "X̄ Kartı", paste("Alt grup ortalaması:", var), xb, xx, xx + k * sigma_hat / sqrt(ni), xx - k * sigma_hat / sqrt(ni), ni)
        charts[[2]] <- mk("sd", "S Kartı", "Alt grup std. sapması (s)", Ss, c4 * sigma_hat, c4 * sigma_hat + k * c5 * sigma_hat, pmax(0, c4 * sigma_hat - k * c5 * sigma_hat), ni)
        if (length(unique(ni)) == 1) { n1 <- ni[1]; c4v <- c4[1]; c5v <- c5[1]
          consts <- .d_df(n = n1, c4 = c4v, A3 = k / (c4v * sqrt(n1)), B3 = max(0, 1 - k * c5v / c4v), B4 = 1 + k * c5v / c4v) }
      }
      if (length(unique(ni)) > 1) notes <- c(notes, "Alt grup büyüklükleri eşit olmadığı için sınırlar alt gruba göre değişir.")
    } else if (type == "imr") {
      ok <- !is.na(data[[var]]); .a_na_warn(ctx, sum(!ok), "Kontrol kartı"); x <- as.numeric(data[[var]][ok])
      if (length(x) < 3) rders_stop("TOO_FEW_OBS", "I-MR kartı için en az 3 gözlem gerekir.", message = "need >= 3 observations")
      mr <- abs(diff(x)); dd <- .d_d2d3(2); sigma_hat <- mean(mr) / dd[1]; xx <- mean(x)
      charts[[1]] <- mk("individual", "Bireysel Değerler (I) Kartı", paste("Değer:", var), x, xx, xx + k * sigma_hat, xx - k * sigma_hat, 1)
      charts[[2]] <- mk("mr", "Hareketli Aralık (MR) Kartı", "Hareketli aralık (n = 2)", mr, mean(mr), mean(mr) + k * dd[2] * sigma_hat, max(0, mean(mr) - k * dd[2] * sigma_hat), 2)
      consts <- .d_df(n = 2, d2 = dd[1], d3 = dd[2], D3 = max(0, 1 - k * dd[2] / dd[1]), D4 = 1 + k * dd[2] / dd[1])
      labels <- as.character(seq_along(x))
    } else {
      ok <- !is.na(data[[var]]) & (if (nzchar(szv)) !is.na(data[[szv]]) else TRUE); .a_na_warn(ctx, sum(!ok), "Kontrol kartı")
      x <- as.numeric(data[[var]][ok]); nn <- if (nzchar(szv)) as.numeric(data[[szv]][ok]) else rep(fixed_n, length(x))
      if (length(x) < 2) rders_stop("TOO_FEW_OBS", "Kontrol kartı için en az 2 alt grup (satır) gerekir.", message = "need at least 2 subgroups")
      if (any(x < 0)) rders_stop("BAD_OPTION", "Sayım değerleri negatif olamaz.", message = "negative counts")
      if (any(nn <= 0)) rders_stop("BAD_OPTION", "Alt grup büyüklükleri pozitif olmalı.", message = "non-positive sizes")
      if (type %in% c("p", "np") && any(x > nn)) rders_stop("BAD_OPTION", "Kusurlu sayısı alt grup büyüklüğünden büyük olamaz. 'Alt grup büyüklüğü' değişkenini ya da sabit büyüklüğü kontrol edin.", message = "defectives exceed subgroup size")
      labels <- as.character(seq_along(x))
      if (type == "p") { pb <- sum(x) / sum(nn); se <- sqrt(pb * (1 - pb) / nn)
        charts[[1]] <- mk("p", "p Kartı (kusurlu oranı)", "Kusurlu oranı", x / nn, pb, pmin(1, pb + k * se), pmax(0, pb - k * se), nn); sigma_hat <- NA_real_
      } else if (type == "np") {
        if (length(unique(nn)) > 1) rders_stop("BAD_OPTION", "np kartı için alt grup büyüklüğü sabit olmalı; değişkense p kartını kullanın.", message = "np needs constant n")
        n1 <- nn[1]; pb <- sum(x) / (n1 * length(x)); se <- sqrt(n1 * pb * (1 - pb))
        charts[[1]] <- mk("np", "np Kartı (kusurlu sayısı)", "Kusurlu sayısı", x, n1 * pb, n1 * pb + k * se, max(0, n1 * pb - k * se), n1)
      } else if (type == "c") { cb <- mean(x)
        charts[[1]] <- mk("c", "c Kartı (birim başına kusur sayısı)", "Kusur sayısı", x, cb, cb + k * sqrt(cb), max(0, cb - k * sqrt(cb)), 1)
      } else { ub <- sum(x) / sum(nn); se <- sqrt(ub / nn)
        charts[[1]] <- mk("u", "u Kartı (birim başına kusur oranı)", "Birim başına kusur", x / nn, ub, ub + k * se, pmax(0, ub - k * se), nn) }
      if (length(unique(nn)) > 1 && type %in% c("p", "u")) notes <- c(notes, "Alt grup büyüklükleri değiştiği için sınırlar alt gruba göre değişir.")
    }
    tname <- c(xbar_r = "X̄-R", xbar_s = "X̄-S", imr = "I-MR", p = "p", np = "np", c = "c", u = "u")[[type]]
    .a_heading(ctx, sprintf("Kontrol Kartları (%s)", tname))
    # sınırlar tablosu
    lim <- do.call(rbind, lapply(charts, function(ch) .d_df(ch = ch$title, cl = mean(ch$cl), ucl = mean(ch$ucl), lcl = mean(ch$lcl), m = length(ch$stat), nout = NA_integer_)))
    allv <- lapply(charts, function(ch) .d_we_rules(ch$stat, ch$cl, ch$ucl, ch$lcl, k, extra = do_we))
    lim$nout <- vapply(allv, function(l) sum(nzchar(l)), 0L)
    var_lim <- any(vapply(charts, function(ch) length(unique(round(ch$ucl, 12))) > 1 || length(unique(round(ch$lcl, 12))) > 1, TRUE))
    .d_tab(ctx, "limits", "Kontrol Sınırları", lim,
           list(list("ch", "Kart", "text"), list("cl", "Merkez Çizgisi (MK)", "number", 4), list("ucl", "Üst Kontrol Sınırı (ÜKS)", "number", 4), list("lcl", "Alt Kontrol Sınırı (AKS)", "number", 4), list("m", "Alt grup / nokta sayısı", "integer"), list("nout", "Kontrol dışı nokta", "integer")),
           footnotes = c(sprintf("Sınırlar MK ± %s sigma.", format(k)), if (!is.na(sigma_hat)) sprintf("Tahmin edilen süreç sigması (σ̂) = %s.", rders_fmt(sigma_hat, 4)) else NULL,
                         if (var_lim) "Alt grup büyüklüğü değiştiğinden tabloda ortalama sınırlar gösterilir." else NULL, notes))
    if (!is.null(consts)) .d_tab(ctx, "constants", "Kullanılan Kontrol Kartı Sabitleri (formülle hesaplandı)", consts,
           lapply(names(consts), function(nm) list(nm, nm, if (nm == "n") "integer" else "number", 4)), apa = FALSE,
           footnotes = "d2, d3: normal dağılımda n gözlemlik örneklemde aralığın beklenen değeri ve std. sapması; c4: std. sapma düzeltme sabiti. A2, D3, D4, A3, B3, B4 bunlardan türetilir.")
    # kontrol dışı noktalar
    oo <- NULL
    for (ci in seq_along(charts)) { ch <- charts[[ci]]; w <- which(nzchar(allv[[ci]]))
      if (length(w)) oo <- rbind(oo, .d_df(ch = ch$title, pt = if (length(labels) == length(ch$stat)) labels[w] else as.character(w + (if (type == "imr" && ci == 2) 1 else 0)), v = ch$stat[w],
        side = ifelse(ch$stat[w] > ch$ucl[w], "Üst sınırın üstünde", ifelse(ch$stat[w] < ch$lcl[w], "Alt sınırın altında", "Bölge kuralı")), rule = allv[[ci]][w])) }
    if (is.null(oo)) .a_text(ctx, "note", "Hiçbir nokta kontrol sınırlarının dışında değil (Western Electric Kural 1 ihlali yok).")
    else .d_tab(ctx, "out_of_control", "Kontrol Dışı Noktalar (Western Electric kuralları)", oo,
           list(list("ch", "Kart", "text"), list("pt", "Alt grup / sıra", "text"), list("v", "Değer", "number", 4), list("side", "Durum", "text"), list("rule", "İhlal edilen kural", "text")),
           footnotes = c("Kural 1: bir nokta kontrol sınırlarının dışında.", if (do_we) "Kural 2: ardışık 3 noktadan 2'si aynı yönde 2σ dışında; Kural 3: ardışık 5 noktadan 4'ü aynı yönde 1σ dışında; Kural 4: ardışık 8 nokta merkez çizgisinin aynı yanında." else NULL), apa = FALSE)
    if (do_tab) for (ci in seq_along(charts)) { ch <- charts[[ci]]; m <- length(ch$stat)
      if (m <= 60) { lb <- if (length(labels) == m) labels else as.character(seq_len(m) + (if (type == "imr" && ci == 2) 1L else 0L))
        .d_tab(ctx, paste0("points_", ch$id), sprintf("%s: Alt Grup Değerleri", ch$title), .d_df(a = lb, n = ch$n, v = ch$stat, lcl = ch$lcl, cl = ch$cl, ucl = ch$ucl, st = ifelse(nzchar(allv[[ci]]), allv[[ci]], "")),
               list(list("a", "Alt grup", "text"), list("n", "n", "integer"), list("v", "Değer", "number", 4), list("lcl", "AKS", "number", 4), list("cl", "MK", "number", 4), list("ucl", "ÜKS", "number", 4), list("st", "Kural ihlali", "text")), apa = FALSE) } }
    # grafikler
    for (ci in seq_along(charts)) { ch <- charts[[ci]]; m <- length(ch$stat); xs <- seq_len(m) + (if (type == "imr" && ci == 2) 1L else 0L)
      constant <- length(unique(round(ch$ucl, 12))) == 1 && length(unique(round(ch$lcl, 12))) == 1
      ser <- list(list(name = ch$title, x = rders_arr(xs), y = rders_arr(ch$stat), mode = "linepoints"))
      w <- which(nzchar(allv[[ci]]))
      hl <- list(list(y = ch$cl[1], label = sprintf("MK = %s", rders_fmt(ch$cl[1], 3))))
      if (constant) { hl <- c(list(list(y = ch$ucl[1], label = sprintf("ÜKS = %s", rders_fmt(ch$ucl[1], 3)), dash = TRUE)), hl, list(list(y = ch$lcl[1], label = sprintf("AKS = %s", rders_fmt(ch$lcl[1], 3)), dash = TRUE))) }
      else { ser[[2]] <- list(name = "ÜKS", x = rders_arr(xs), y = rders_arr(ch$ucl), mode = "step", dash = TRUE); ser[[3]] <- list(name = "AKS", x = rders_arr(xs), y = rders_arr(ch$lcl), mode = "step", dash = TRUE) }
      if (length(w)) ser[[length(ser) + 1]] <- list(name = "Kontrol dışı", x = rders_arr(xs[w]), y = rders_arr(ch$stat[w]), mode = "points")
      dat <- list(series = ser, hlines = hl); if (!is.null(labels) && length(labels) == m && m <= 60 && nzchar(sgv)) dat$xCategories <- I(as.character(labels))
      .a_plot(ctx, paste0("chart_", ch$id), ch$title, "xy", dat, xLabel = if (nzchar(sgv) && type %in% c("xbar_r", "xbar_s")) sgv else "Alt grup / gözlem sırası", yLabel = ch$ylab) }
    nout <- sum(lim$nout); tot <- sum(lim$m)
    .a_text(ctx, "apa", sprintf("%s kontrol kartları (%s sigma sınırları) %s alt grup/gözleme uygulanmıştır; %s.", tname, format(k), paste(unique(lim$m), collapse = " / "),
      if (nout == 0) "tüm noktalar kontrol sınırları içinde kalmıştır, süreç istatistiksel olarak kontrol altındadır" else sprintf("%d nokta kontrol dışındadır, süreç istatistiksel olarak kontrol altında değildir", nout)))
    .a_text(ctx, "interpretation", paste0(
      if (nout == 0) "Hiçbir nokta sınırların dışına çıkmadı ve belirgin bir bölge kuralı ihlali yok: süreç değişkenliği yalnızca ortak (rastgele) nedenlerden geliyor görünüyor. " else sprintf("Kontrol dışı %d nokta var: bu noktalarda özel (atanabilir) bir neden aranmalıdır. Kontrol dışı noktalar sınırları şişirmişse, nedeni bulunup giderildikten sonra o noktalar çıkarılarak sınırlar yeniden hesaplanmalıdır (Faz I). ", nout),
      if (type %in% c("xbar_r", "xbar_s", "imr")) "Önce değişkenlik kartına (R, S ya da MR) bakın: değişkenlik kontrol dışıysa ortalama kartının sınırları güvenilir değildir. " else "",
      if (type == "p" || type == "np" || type == "c" || type == "u") "Alt sınır sıfıra çekildiyse (negatif olamaz), sınırın altında nokta görülmesi mümkün değildir; küçük değerler iyileşme olabilir ama nedeni araştırılmalıdır. " else "",
      "Kontrol sınırları süreç performansını (spesifikasyonu) değil, süreç değişkenliğini gösterir."))
    ctx$code <- .d_qc_code(type, var, sgv, szv, k, fixed_n)
    .a_done(ctx, "qc_charts", sprintf("Kontrol Kartları (%s)", tname))
  })
}
