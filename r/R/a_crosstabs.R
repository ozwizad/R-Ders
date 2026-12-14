# Çapraz Tablolar (SPSS: Analyze > Descriptive Statistics > Crosstabs)

# ---- İlişki ölçüsü hesapları (matris N: satır × sütun sayıları) -------------
# Eş/uyumsuz çift sayıları: A_ij (eş), D_ij (uyumsuz) hücre başına gözlem sayısı
.a_xt_AD <- function(N) {
  r <- nrow(N); cc <- ncol(N); A <- D <- matrix(0, r, cc)
  for (i in seq_len(r)) for (j in seq_len(cc)) {
    A[i, j] <- (if (i > 1 && j > 1) sum(N[1:(i - 1), 1:(j - 1)]) else 0) + (if (i < r && j < cc) sum(N[(i + 1):r, (j + 1):cc]) else 0)
    D[i, j] <- (if (i > 1 && j < cc) sum(N[1:(i - 1), (j + 1):cc]) else 0) + (if (i < r && j > 1) sum(N[(i + 1):r, 1:(j - 1)]) else 0)
  }
  list(A = A, D = D)
}
.a_xt_ordinal <- function(N) {
  n <- sum(N); AD <- .a_xt_AD(N); A <- AD$A; D <- AD$D
  P <- sum(N * A); Q <- sum(N * D); d <- A - D
  wr <- n^2 - sum(rowSums(N)^2); wc <- n^2 - sum(colSums(N)^2); w <- sqrt(wr * wc)
  m <- min(dim(N))
  null_core <- sqrt(max(0, sum(N * d^2) - (P - Q)^2 / n))
  out <- list()
  # gamma
  g <- (P - Q) / (P + Q)
  ase1 <- 4 / (P + Q)^2 * sqrt(sum(N * (Q * A - P * D)^2)); ase0 <- 2 / (P + Q) * null_core
  out$gamma <- c(value = g, ase = ase1, t = g / ase0)
  # tau-b
  tb <- (P - Q) / w
  vij <- outer(rowSums(N), rep(wc, ncol(N))) + outer(rep(wr, nrow(N)), colSums(N))   # n_i. * wc + n_.j * wr
  aseb <- 1 / w^2 * sqrt(max(0, sum(N * (2 * w * d + tb * vij)^2) - n^3 * tb^2 * (wr + wc)^2))
  out$tau_b <- c(value = tb, ase = aseb, t = tb / (2 * null_core / w))
  # tau-c
  tc <- m * (P - Q) / (n^2 * (m - 1)); asec <- 2 * m / ((m - 1) * n^2) * null_core
  out$tau_c <- c(value = tc, ase = asec, t = tc / asec)
  out
}
# Satır ve sütun bağımlı yönleri ayrı raporlanır. Aynı fonksiyon, üretilen
# bağımsız R koduna da eklenir. Boş kategoriler katman içinde oluşabilir.
.a_xt_direction <- function(tab, somers, gk_tau) {
  tab <- tab[rowSums(tab) > 0, colSums(tab) > 0, drop = FALSE]
  if (any(dim(tab) < 2)) return(NULL)
  n <- sum(tab)
  estimates <- list()
  if (somers) {
    # Her satırı önceki satırlarla karşılaştır. Aynı sütundaki çiftler bağlıdır.
    previous <- numeric(ncol(tab))
    balance <- 0
    for (i in seq_len(nrow(tab))) {
      through <- cumsum(previous)
      smaller <- through - previous
      larger <- sum(previous) - through
      balance <- balance + sum(tab[i, ] * (smaller - larger))
      previous <- previous + tab[i, ]
    }
    eligible <- n^2 - c(sum(colSums(tab)^2), sum(rowSums(tab)^2))
    estimates[["Somers d"]] <- 2 * balance / eligible
  }
  if (gk_tau) {
    tau <- function(counts) {
      marginal <- colSums(counts) / n
      conditional <- counts / rowSums(counts)
      improvement <- sum(rowSums(counts) * rowSums(sweep(conditional, 2, marginal)^2)) / n
      improvement / (1 - sum(marginal^2))
    }
    estimates[["Goodman-Kruskal tau"]] <- c(tau(t(tab)), tau(tab))
  }
  result <- do.call(rbind, estimates)
  colnames(result) <- c("Satır bağımlı", "Sütun bağımlı")
  result
}
.a_lambda_dep <- function(N) {   # satırlar yordayıcı, sütun bağımlı: lambda(sütun | satır)
  n <- sum(N); mi <- apply(N, 1, max); r <- max(colSums(N)); jstar <- which.max(colSums(N))
  modal <- apply(N, 1, which.max)
  lam <- (sum(mi) - r) / (n - r)
  ase <- sqrt(max(0, (n - sum(mi)) * (sum(mi) + r - 2 * sum(mi[modal == jstar])) / (n - r)^3))
  c(value = lam, ase = ase)
}
.a_lambda_sym_val <- function(N) {
  n <- sum(N); (sum(apply(N, 1, max)) + sum(apply(N, 2, max)) - max(colSums(N)) - max(rowSums(N))) / (2 * n - max(colSums(N)) - max(rowSums(N)))
}
# Çok terimli oranlarda delta yöntemi (parçalı doğrusal ölçüler için sayısal gradyan)
.a_delta_ase <- function(fun, N) {
  n <- sum(N); p <- N / n; g <- matrix(0, nrow(N), ncol(N)); h <- 1e-6 * n
  for (i in seq_len(nrow(N))) for (j in seq_len(ncol(N))) {
    N2 <- N; N2[i, j] <- N2[i, j] + h; N3 <- N; N3[i, j] <- N3[i, j] - h
    g[i, j] <- (fun(N2 / sum(N2)) - fun(N3 / sum(N3))) / (2 * h / n)
  }
  sqrt(max(0, (sum(p * g^2) - sum(p * g)^2) / n))
}
.a_kappa <- function(N) {
  n <- sum(N); p <- N / n; pr <- rowSums(p); pc <- colSums(p)
  po <- sum(diag(p)); pe <- sum(pr * pc); k <- (po - pe) / (1 - pe)
  A <- sum(diag(p) * (1 - (pr + pc) * (1 - k))^2)
  B <- (1 - k)^2 * sum(sapply(seq_len(nrow(N)), function(i) sum(sapply(seq_len(ncol(N)), function(j) if (i != j) p[i, j] * (pc[i] + pr[j])^2 else 0))))
  C <- (k - pe * (1 - k))^2
  ase1 <- sqrt(max(0, (A + B - C) / ((1 - pe)^2 * n)))
  ase0 <- sqrt(max(0, (pe + pe^2 - sum(pr * pc * (pr + pc))) / (n * (1 - pe)^2)))
  c(value = k, ase = ase1, t = k / ase0)
}
.a_scores <- function(f, lev) {
  if (is.numeric(f)) { v <- suppressWarnings(as.numeric(lev)); if (!anyNA(v)) return(v) }
  seq_along(lev)
}
.a_lbl <- function(N, xs, ys) {
  n <- sum(N); w <- N / n
  mx <- sum(rowSums(w) * xs); my <- sum(colSums(w) * ys)
  vx <- sum(rowSums(w) * (xs - mx)^2); vy <- sum(colSums(w) * (ys - my)^2)
  if (vx <= 0 || vy <= 0) return(c(r = NA_real_, stat = NA_real_, p = NA_real_))
  cxy <- sum(w * outer(xs - mx, ys - my))
  r <- cxy / sqrt(vx * vy); st <- (n - 1) * r^2
  c(r = r, stat = st, p = stats::pchisq(st, 1, lower.tail = FALSE))
}

.a_xt_fmt <- function(kind, v) {
  if (is.na(v)) return("")
  switch(kind, count = sprintf("%d", as.integer(round(v))), expected = sprintf("%.1f", v),
         pct = sprintf("%.1f%%", v), resid = sprintf("%.1f", v))
}

rders_crosstabs <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    rv <- .a_slot(data, opts, "row", min = 1, max = 1, label = "Satır")
    cv <- .a_slot(data, opts, "col", min = 1, max = 1, label = "Sütun")
    lv <- .a_slot_opt(data, opts, "layer", min = 0, max = 1, label = "Katman")
    cells <- .a_multi(opts, "cells", c("observed", "row_pct"), c("observed", "expected", "row_pct", "col_pct", "total_pct", "std_resid", "adj_resid"))
    if (!length(cells)) cells <- "observed"
    do_chi <- .a_bool(opts, "chisq", TRUE)
    meas <- .a_multi(opts, "measures", "phi_v", c("phi_v", "cc", "lambda", "gamma", "tau", "kappa", "mcnemar", "risk", "somers", "gk_tau"))
    somers <- "somers" %in% meas
    gk_tau <- "gk_tau" %in% meas
    coefficients <- list()
    do_chart <- .a_bool(opts, "chart", FALSE)
    ctx <- .a_ctx()
    vars <- c(rv, cv, lv)
    if (anyDuplicated(vars)) rders_stop("BAD_OPTION", "Satır, sütun ve katman için farklı değişkenler seçin.", message = "duplicate variables")
    cc <- .a_cc(data, vars); nall <- nrow(data)
    .a_na_warn(ctx, sum(!cc), "Çapraz tablo")
    if (sum(cc) < 2) rders_stop("TOO_FEW_OBS", "Çapraz tablo için yeterli geçerli gözlem yok.", fix = "colSums(!is.na(data))")
    dd <- data[cc, , drop = FALSE]
    fr <- .a_factor(dd[[rv]]); fc <- .a_factor(dd[[cv]])
    if (nlevels(fr) < 2 || nlevels(fc) < 2)
      rders_stop("TOO_FEW_OBS", "Çapraz tablo için satır ve sütun değişkenlerinin her birinde en az 2 farklı kategori olmalı.", fix = sprintf("table(data[[%s]], data[[%s]])", .a_q(rv), .a_q(cv)), message = "need 2 levels")
    fl <- if (length(lv)) .a_factor(dd[[lv]]) else NULL
    rl <- levels(fr); cl <- levels(fc)
    sx <- .a_scores(dd[[rv]], rl); sy <- .a_scores(dd[[cv]], cl)
    subsets <- list()
    if (length(lv)) { for (g in levels(fl)) subsets[[length(subsets) + 1L]] <- list(name = paste0(lv, " = ", g), idx = which(fl == g))
      subsets[[length(subsets) + 1L]] <- list(name = "Toplam", idx = seq_len(nrow(dd)))
    } else subsets[[1]] <- list(name = "", idx = seq_len(nrow(dd)))
    for (s in seq_along(subsets)) { ii <- subsets[[s]]$idx
      subsets[[s]]$N <- unclass(table(factor(fr[ii], levels = rl), factor(fc[ii], levels = cl)))
      subsets[[s]]$N <- matrix(as.numeric(subsets[[s]]$N), length(rl), length(cl)) }
    grp <- function(s, row) { if (length(lv)) row[["_group"]] <- s$name; row }
    .a_heading(ctx, paste0(rv, " * ", cv, if (length(lv)) paste0(" * ", lv) else ""))

    # --- Durum işleme özeti
    .a_table(ctx, "xt_case", "Durum İşleme Özeti",
      list(list(label = paste(vars, collapse = " * "), nv = sum(cc), pv = 100 * mean(cc), nm = sum(!cc), pm = 100 * mean(!cc), nt = nall, pt = 100)),
      list(.a_c("label", "", "text"), .a_c("nv", "N", "integer"), .a_c("pv", "Yüzde", "percent", 1), .a_c("nm", "N", "integer"), .a_c("pm", "Yüzde", "percent", 1), .a_c("nt", "N", "integer"), .a_c("pt", "Yüzde", "percent", 1)),
      groups = list(.a_gm("", 1), .a_gm("Geçerli", 2), .a_gm("Eksik", 2), .a_gm("Toplam", 2)))

    # --- Çapraz tablo
    stl <- c(observed = "Sayı", expected = "Beklenen Sayı", row_pct = paste0(rv, " içinde %"), col_pct = paste0(cv, " içinde %"),
             total_pct = "Toplam %", std_resid = "Standartlaştırılmış Artık", adj_resid = "Düzeltilmiş Artık")
    cells <- intersect(names(stl), cells)
    xcols <- c(list(.a_c("rowlab", rv, "text"), .a_c("stat", "", "text")), lapply(seq_along(cl), function(j) .a_c(paste0("c", j), cl[j], "text")), list(.a_c("total", "Toplam", "text")))
    xrows <- list()
    for (s in subsets) {
      N <- s$N; n <- sum(N); rs <- rowSums(N); csum <- colSums(N); E <- outer(rs, csum) / n
      SR <- (N - E) / sqrt(E); AR <- (N - E) / sqrt(E * outer(1 - rs / n, 1 - csum / n))
      one <- function(lab, i, j) {   # i,j: indeks ya da NA (toplam)
        out <- list()
        for (k in cells) {
          v <- if (is.na(i) && is.na(j)) switch(k, observed = n, expected = n, row_pct = 100, col_pct = 100, total_pct = 100, NA)
          else if (is.na(i)) switch(k, observed = csum[j], expected = csum[j], row_pct = 100 * csum[j] / n, col_pct = 100, total_pct = 100 * csum[j] / n, NA)
          else if (is.na(j)) switch(k, observed = rs[i], expected = rs[i], row_pct = 100, col_pct = 100 * rs[i] / n, total_pct = 100 * rs[i] / n, NA)
          else switch(k, observed = N[i, j], expected = E[i, j], row_pct = 100 * N[i, j] / rs[i], col_pct = 100 * N[i, j] / csum[j],
                      total_pct = 100 * N[i, j] / n, std_resid = SR[i, j], adj_resid = AR[i, j])
          kind <- switch(k, observed = "count", expected = "expected", std_resid = , adj_resid = "resid", "pct")
          out[[k]] <- .a_xt_fmt(kind, v)
        }
        out
      }
      for (i in c(seq_along(rl), NA)) {
        vals <- lapply(c(seq_along(cl), NA), function(j) one("", i, j))
        for (kk in seq_along(cells)) {
          row <- list(rowlab = if (kk == 1) (if (is.na(i)) "Toplam" else rl[i]) else "", stat = stl[[cells[kk]]])
          for (j in seq_along(cl)) row[[paste0("c", j)]] <- vals[[j]][[cells[kk]]]
          row$total <- vals[[length(cl) + 1L]][[cells[kk]]]
          if (is.na(i)) row[["_bold"]] <- TRUE
          xrows[[length(xrows) + 1L]] <- grp(s, row)
        }
      }
    }
    .a_table(ctx, "xt_table", paste0(rv, " * ", cv, " Çapraz Tablosu"), xrows, xcols,
             groups = c(list(.a_gm("", 2), .a_gm(cv, length(cl))), list(.a_gm("", 1))))

    # --- İstatistikler
    chi_rows <- list(); sym_rows <- list(); dir_rows <- list(); risk_rows <- list()
    fn_chi <- character(); need_ast <- FALSE; sums <- list()
    for (s in subsets) {
      N0 <- s$N; keep_r <- rowSums(N0) > 0; keep_c <- colSums(N0) > 0; N <- N0[keep_r, keep_c, drop = FALSE]
      r <- nrow(N); cn <- ncol(N); n <- sum(N)
      if (r < 2 || cn < 2) { .a_warn(ctx, "TOO_FEW_OBS", sprintf("%s: tabloda 2'den az dolu satır/sütun var; testler hesaplanamadı.", if (nzchar(s$name)) s$name else "Tablo")); next }
      E <- outer(rowSums(N), colSums(N)) / n
      pearson <- sum((N - E)^2 / E); df <- (r - 1) * (cn - 1); pp <- stats::pchisq(pearson, df, lower.tail = FALSE)
      lr <- 2 * sum(ifelse(N > 0, N * log(N / E), 0)); lrp <- stats::pchisq(lr, df, lower.tail = FALSE)
      n5 <- sum(E < 5); pct5 <- 100 * n5 / length(E); minE <- min(E)
      is22 <- r == 2 && cn == 2
      V <- sqrt(pearson / (n * min(r - 1, cn - 1))); CC <- sqrt(pearson / (pearson + n))
      phi <- if (is22) (N[1, 1] * N[2, 2] - N[1, 2] * N[2, 1]) / sqrt(prod(rowSums(N)) * prod(colSums(N))) else sqrt(pearson / n)
      sums[[length(sums) + 1L]] <- list(name = s$name, chi = pearson, df = df, p = pp, n = n, V = V, phi = phi, pct5 = pct5, n5 = n5, minE = minE, is22 = is22, N = N, r = r, cn = cn)
      lab <- if (nzchar(s$name)) s$name else NULL
      add <- function(lst, row) { if (!is.null(lab)) row[["_group"]] <- lab; c(lst, list(row)) }
      sfx <- if (nzchar(s$name)) paste0(" (", s$name, ")") else ""
      fn_chi <- c(fn_chi, sprintf("a. %d hücrenin (%%%s) beklenen sayısı 5'ten küçük. En küçük beklenen sayı %s.%s", n5, .a_fmt(pct5, 1), .a_fmt(minE, 2), sfx))
      if (do_chi) {
        chi_rows <- add(chi_rows, list(test = "Pearson ki-kare", value = pearson, df = df, p_asym = pp, p_ex2 = NA_real_, p_ex1 = NA_real_))
        if (is22) { yates <- sum((abs(N - E) - 0.5)^2 / E)
          chi_rows <- add(chi_rows, list(test = "Süreklilik düzeltmesi (b)", value = yates, df = 1, p_asym = stats::pchisq(yates, 1, lower.tail = FALSE), p_ex2 = NA_real_, p_ex1 = NA_real_)) }
        chi_rows <- add(chi_rows, list(test = "Olabilirlik oranı", value = lr, df = df, p_asym = lrp, p_ex2 = NA_real_, p_ex1 = NA_real_))
        fe <- tryCatch(stats::fisher.test(N)$p.value, error = function(e) NA_real_)
        if (is22) { a <- N[1, 1]; p1 <- min(stats::phyper(a, sum(N[1, ]), sum(N[2, ]), sum(N[, 1])), stats::phyper(a - 1, sum(N[1, ]), sum(N[2, ]), sum(N[, 1]), lower.tail = FALSE)) }
        else p1 <- NA_real_
        chi_rows <- add(chi_rows, list(test = if (is22) "Fisher'in kesin testi" else "Fisher-Freeman-Halton kesin testi", value = NA_real_, df = NA_real_, p_asym = NA_real_, p_ex2 = fe, p_ex1 = p1))
        lbl <- .a_lbl(N, .a_scores(dd[[rv]], rl)[keep_r], .a_scores(dd[[cv]], cl)[keep_c])
        chi_rows <- add(chi_rows, list(test = "Doğrusal ilişki (lineer-lineer)", value = unname(lbl["stat"]), df = 1, p_asym = unname(lbl["p"]), p_ex2 = NA_real_, p_ex1 = NA_real_))
      }
      if ("mcnemar" %in% meas) {
        if (is22) { b <- N[1, 2]; cc2 <- N[2, 1]; pm <- min(1, 2 * stats::pbinom(min(b, cc2), b + cc2, .5))
          chi_rows <- add(chi_rows, list(test = "McNemar testi (c)", value = NA_real_, df = NA_real_, p_asym = NA_real_, p_ex2 = pm, p_ex1 = NA_real_)) }
        else .a_warn(ctx, "MCNEMAR_SKIPPED", "McNemar testi yalnızca 2×2 tablolar için hesaplanır.")
      }
      if (do_chi || "mcnemar" %in% meas) chi_rows <- add(chi_rows, list(test = "Geçerli gözlem sayısı", value = n, df = NA_real_, p_asym = NA_real_, p_ex2 = NA_real_, p_ex1 = NA_real_, `_bold` = TRUE, `_digits` = 0))
      # simetrik ölçüler
      symadd <- function(kind, name, v, ase = NA_real_, t = NA_real_, p = NA_real_) sym_rows <<- add(sym_rows, list(kind = kind, measure = name, value = v, ase = ase, t = t, p = p))
      if ("phi_v" %in% meas) { symadd("Nominal - Nominal", "Phi", phi, p = pp); symadd("", "Cramér V", V, p = pp) }
      if ("cc" %in% meas) symadd("Nominal - Nominal", "Kontenjans katsayısı", CC, p = pp)
      if ("lambda" %in% meas) {
        lr_ <- .a_lambda_dep(t(N)); lc_ <- .a_lambda_dep(N)    # satır bağımlı: satırı sütundan yordar
        ls_ <- .a_lambda_sym_val(N); ls_ase <- .a_delta_ase(.a_lambda_sym_val, N)
        dadd <- function(name, v) dir_rows <<- add(dir_rows, list(measure = name, value = v[["value"]], ase = v[["ase"]], t = v[["value"]] / v[["ase"]],
                                                                p = 2 * stats::pnorm(-abs(v[["value"]] / v[["ase"]]))))
        dadd("Lambda: simetrik", c(value = ls_, ase = ls_ase)); dadd(paste0("Lambda: ", rv, " bağımlı"), lr_); dadd(paste0("Lambda: ", cv, " bağımlı"), lc_)
      }
      if (somers || gk_tau) {
        estimates <- .a_xt_direction(N, somers, gk_tau)
        for (name in rownames(estimates)) {
          coefficients <- add(coefficients, list(measure = name, row = estimates[name, 1], col = estimates[name, 2]))
        }
      }
      if (any(c("gamma", "tau") %in% meas)) {
        od <- .a_xt_ordinal(N); pz <- function(t) 2 * stats::pnorm(-abs(t))
        if ("tau" %in% meas) { symadd("Sıralı - Sıralı", "Kendall tau-b", od$tau_b[["value"]], od$tau_b[["ase"]], od$tau_b[["t"]], pz(od$tau_b[["t"]]))
                               symadd("", "Kendall tau-c", od$tau_c[["value"]], od$tau_c[["ase"]], od$tau_c[["t"]], pz(od$tau_c[["t"]])) }
        if ("gamma" %in% meas) symadd(if ("tau" %in% meas) "" else "Sıralı - Sıralı", "Gamma", od$gamma[["value"]], od$gamma[["ase"]], od$gamma[["t"]], pz(od$gamma[["t"]]))
      }
      if ("kappa" %in% meas) {
        if (r == cn && identical(rl[keep_r], cl[keep_c])) { k <- .a_kappa(N); symadd("Uyum ölçüsü", "Kappa", k[["value"]], k[["ase"]], k[["t"]], 2 * stats::pnorm(-abs(k[["t"]]))) }
        else .a_warn(ctx, "KAPPA_SKIPPED", "Kappa için tablo kare olmalı ve satır/sütun kategorileri aynı olmalı; hesaplanmadı.")
      }
      if (any(c("phi_v", "cc", "lambda", "gamma", "tau", "kappa") %in% meas)) { sym_rows <- add(sym_rows, list(kind = "", measure = "Geçerli gözlem sayısı", value = n, ase = NA_real_, t = NA_real_, p = NA_real_, `_digits` = 0)) }
      if ("risk" %in% meas) {
        if (is22) { a <- N[1, 1]; b <- N[1, 2]; c2 <- N[2, 1]; d <- N[2, 2]; zc <- stats::qnorm(.975)
          orv <- a * d / (b * c2); seor <- sqrt(1 / a + 1 / b + 1 / c2 + 1 / d)
          rr1 <- (a / (a + b)) / (c2 / (c2 + d)); se1 <- sqrt(1 / a - 1 / (a + b) + 1 / c2 - 1 / (c2 + d))
          rr2 <- (b / (a + b)) / (d / (c2 + d)); se2 <- sqrt(1 / b - 1 / (a + b) + 1 / d - 1 / (c2 + d))
          rr <- function(nm, v, se) risk_rows <<- add(risk_rows, list(measure = nm, value = v, lo = exp(log(v) - zc * se), hi = exp(log(v) + zc * se)))
          rr(sprintf("Odds oranı (%s: %s / %s)", rv, rl[keep_r][1], rl[keep_r][2]), orv, seor)
          rr(sprintf("Kohort %s = %s için", cv, cl[keep_c][1]), rr1, se1); rr(sprintf("Kohort %s = %s için", cv, cl[keep_c][2]), rr2, se2)
          risk_rows <- add(risk_rows, list(measure = "Geçerli gözlem sayısı", value = n, lo = NA_real_, hi = NA_real_, `_bold` = TRUE, `_digits` = 0))
        } else .a_warn(ctx, "RISK_SKIPPED", "Risk/odds oranı yalnızca 2×2 tablolar için hesaplanır.")
      }
    }
    if (length(chi_rows)) {
      fns <- unique(sub(" \\(.*\\)$", "", fn_chi)); fns <- if (length(lv)) fn_chi else fn_chi[1]
      if (any(vapply(chi_rows, function(r) grepl("Süreklilik", r$test), TRUE))) fns <- c(fns, "b. Yalnızca 2×2 tablolar için hesaplanır.")
      if (any(vapply(chi_rows, function(r) grepl("McNemar", r$test), TRUE))) fns <- c(fns, "c. McNemar testi iki terimli (binom) dağılıma dayalı kesin p değeri verir.")
      .a_table(ctx, "xt_chisq", "Ki-Kare Testleri", chi_rows,
        list(.a_c("test", "", "text"), .a_c("value", "Değer", "number", 3), .a_c("df", "sd", "integer"), .a_c("p_asym", "Asimptotik anlamlılık (2 yönlü)", "pvalue", bounded = TRUE),
             .a_c("p_ex2", "Kesin anlamlılık (2 yönlü)", "pvalue", bounded = TRUE), .a_c("p_ex1", "Kesin anlamlılık (1 yönlü)", "pvalue", bounded = TRUE)), footnotes = fns)
    }
    if (length(coefficients)) .a_table(ctx, "xt_coefficients", "Yönlü İlişki Katsayıları", coefficients,
      list(.a_c("measure", "Ölçü", "text"), .a_c("row", paste(rv, "bağımlı"), "number", 3),
           .a_c("col", paste(cv, "bağımlı"), "number", 3)),
      footnotes = c(if (somers) "Somers d için tabloda görünen kategori sırası kullanılır.",
                    if (gk_tau) "Goodman-Kruskal tau, diğer değişken bilindiğinde oransal tahmin hatasındaki göreli azalmayı gösterir."))
    if (length(dir_rows)) .a_table(ctx, "xt_directional", "Yönlü Ölçüler", dir_rows,
      list(.a_c("measure", "", "text"), .a_c("value", "Değer", "number", 3), .a_c("ase", "Asimptotik std. hata (a)", "number", 3), .a_c("t", "Yaklaşık T (b)", "number", 3), .a_c("p", "Yaklaşık anlamlılık", "pvalue", bounded = TRUE)),
      footnotes = c("a. Boş hipotez varsayılmadan.", "b. Lambda için yaklaşık T, boş-olmayan asimptotik standart hata ile hesaplanmıştır (SPSS'in boş hipotez ASE'sinden küçük farklar olabilir)."))
    if (length(sym_rows)) .a_table(ctx, "xt_symmetric", "Simetrik Ölçüler", sym_rows,
      list(.a_c("kind", "", "text"), .a_c("measure", "", "text"), .a_c("value", "Değer", "number", 3), .a_c("ase", "Asimptotik std. hata (a)", "number", 3), .a_c("t", "Yaklaşık T (b)", "number", 3), .a_c("p", "Yaklaşık anlamlılık", "pvalue", bounded = TRUE)),
      footnotes = c("a. Boş hipotez varsayılmadan.", "b. Boş hipotez varsayılarak asimptotik standart hata kullanılmıştır."))
    if (length(risk_rows)) .a_table(ctx, "xt_risk", "Risk Tahmini", risk_rows,
      list(.a_c("measure", "", "text"), .a_c("value", "Değer", "number", 3), .a_c("lo", "%95 GA alt sınır", "number", 3), .a_c("hi", "%95 GA üst sınır", "number", 3)))

    if (do_chart) for (s in subsets) {
      N <- s$N
      .a_plot(ctx, paste0("xt_bar", if (nzchar(s$name)) paste0("_", s$name) else ""), paste0("Kümelenmiş Çubuk Grafik", if (nzchar(s$name)) paste0(": ", s$name) else ""), "bar",
        list(categories = I(rl), series = lapply(seq_along(cl), function(j) list(name = cl[j], values = rders_arr(N[, j])))), rv, "Sayı")
    }

    # --- APA + yorum
    ap <- character(); ip <- character()
    for (s in sums) {
      pre <- if (nzchar(s$name)) paste0(s$name, " için ") else ""
      vname <- if (s$is22) "phi" else "Cramér V"; vv <- if (s$is22) abs(s$phi) else s$V
      dfs <- min(s$r - 1, s$cn - 1); th <- switch(min(dfs, 3), c(.1, .3, .5), c(.07, .21, .35), c(.06, .17, .29))
      eff <- if (vv < th[1]) "ihmal edilebilir" else if (vv < th[2]) "küçük" else if (vv < th[3]) "orta" else "büyük"
      sig <- s$p < .05
      ap <- c(ap, sprintf("%s%s ile %s arasında %s ilişki %s, χ²(%d, N = %d) = %s, %s, %s = %s.", pre, rv, cv, if (sig) "anlamlı bir" else "anlamlı olmayan bir", if (sig) "bulundu" else "bulundu",
                          as.integer(s$df), as.integer(s$n), .a_fmt(s$chi), .a_p(s$p), vname, .a_fmtb(vv)))
      ip <- c(ip, sprintf("%s%s ve %s arasındaki ilişki istatistiksel olarak %s (p %s). İlişkinin gücü %s düzeyde (%s = %s).%s", pre, rv, cv, if (sig) "anlamlı" else "anlamlı değil",
                          .a_pt(s$p), eff, vname, .a_fmtb(vv),
                          if (s$pct5 > 20) sprintf(" Dikkat: hücrelerin %%%s'inde beklenen sayı 5'ten küçük; ki-kare yaklaşımı güvenilir olmayabilir. %s", .a_fmt(s$pct5, 0), if (s$is22) "Fisher'in kesin testine bakın." else "Kategorileri birleştirmeyi veya Fisher-Freeman-Halton testini düşünün.") else ""))
    }
    if (!length(ap)) { ap <- "Çapraz tablo oluşturuldu."; ip <- "Tablo kategorilerin birlikte dağılımını gösterir; test hesaplanamadı (tabloda en az 2 dolu satır ve sütun gerekir)." }
    .a_text(ctx, "apa", ap); .a_text(ctx, "interpretation", c(ip, "Not: Ki-kare testi yalnızca ilişkinin var olup olmadığını söyler; ilişkinin yönünü görmek için düzeltilmiş standartlaştırılmış artıklara (|değer| > 1,96 belirgin hücre) bakın."))

    ctx$code <- c("# Çapraz tablolar (SPSS: Analiz > Betimsel İstatistikler > Çapraz Tablolar)",
      sprintf("tam <- data[complete.cases(data[%s]), ]", .a_vec(vars)),
      sprintf("tab <- table(tam[[%s]], tam[[%s]])", .a_q(rv), .a_q(cv)),
      "tab                                   # gözlenen sayılar",
      "addmargins(tab)                       # satır/sütun toplamları",
      "round(100 * prop.table(tab, 1), 1)    # satır yüzdeleri",
      "round(100 * prop.table(tab, 2), 1)    # sütun yüzdeleri",
      "round(100 * prop.table(tab), 1)       # toplam yüzdeler",
      "ki <- chisq.test(tab, correct = FALSE)  # Pearson ki-kare",
      "ki$expected; ki$stdres               # beklenen sayılar; düzeltilmiş standartlaştırılmış artıklar",
      "ki$statistic; ki$parameter; ki$p.value",
      "if (all(dim(tab) == 2)) chisq.test(tab, correct = TRUE)  # süreklilik düzeltmeli (2x2)",
      "tryCatch(fisher.test(tab), error = function(e) message(conditionMessage(e)))  # Fisher'in kesin testi",
      "# Olabilirlik oranı ki-karesi",
      "E <- ki$expected; 2 * sum(ifelse(tab > 0, tab * log(tab / E), 0))",
      "# Cramér V ve kontenjans katsayısı",
      "n <- sum(tab); sqrt(ki$statistic / (n * (min(dim(tab)) - 1)))",
      "sqrt(ki$statistic / (ki$statistic + n))",
      if (length(lv)) sprintf("# Katman: her %s düzeyi için aynı işlemleri yineleyin\nfor (g in split(tam, tam[[%s]])) print(table(g[[%s]], g[[%s]]))", lv, .a_q(lv), .a_q(rv), .a_q(cv)),
      if ("mcnemar" %in% meas) "mcnemar.test(tab)                     # (SPSS kesin binom p değeri verir: 2*pbinom(min(b,c), b+c, .5))",
      if (do_chart) "barplot(t(tab), beside = TRUE, legend.text = TRUE)")
    if (somers || gk_tau) {
      direction <- deparse(.a_xt_direction, control = "keepInteger")
      direction[1] <- paste("yonlu <-", direction[1])
      args <- sprintf("somers = %s, gk_tau = %s", somers, gk_tau)
      ctx$code <- c(ctx$code, "# Yönlü ilişki katsayıları", direction,
        sprintf("print(yonlu(tab, %s))", args),
        if (length(lv)) sprintf("lapply(split(tam, tam[[%s]]), function(g) yonlu(table(g[[%s]], g[[%s]]), %s))",
                                .a_q(lv), .a_q(rv), .a_q(cv), args))
    }
    .a_done(ctx, "crosstabs", "Çapraz Tablolar")
  })
}
