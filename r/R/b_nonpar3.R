# Parametrik olmayan testler, 3. bölüm (Hacettepe İST377 uygulama soruları):
# tek örneklem konum testleri (İşaret / Wilcoxon), R'ın wilcox.test kuralları, Siegel-Tukey, Nemenyi, Durbin, Cramér-von Mises.
# Yalnızca base R + stats + utils (K20). Hocanın kullandığı paketli işlevlerin (DescTools, PMCMRplus, agricolae, goftest)
# MATEMATİĞİ burada kendi kodumuzla yazılmıştır; kod kopyalanmamıştır.

.np_alts <- c("two", "greater", "less")
.np_alt_r <- function(a) c(two = "two.sided", greater = "greater", less = "less")[[a]]
.np_ci_txt <- function(lo, hi) {
  f <- function(v, inf) if (is.infinite(v)) inf else format(signif(v, 7), trim = TRUE)
  sprintf("[%s, %s]", f(lo, "−∞"), f(hi, "+∞"))
}
.np_alt_word <- function(a, left, right) switch(a, two = "iki yönlü", greater = right, less = left)

# ---- İşaret testi (DescTools::SignTest ile aynı) -------------------------------------------------
# Ortanca için sıra-istatistiği güven aralığı (tek ortalama için binom, ulaşılan gerçek güven düzeyiyle).
.np_median_ci <- function(v, alt = "two", conf = 0.95) {
  v <- sort(v[is.finite(v)]); n <- length(v); al <- 1 - conf
  if (n == 0) return(list(lo = -Inf, hi = Inf, level = 1))
  at <- function(k) if (k < 1) -Inf else if (k > n) Inf else v[k]
  if (alt == "two") { k <- stats::qbinom(al / 2, n, 0.5); lo <- at(k); hi <- at(n - k + 1); lev <- 1 - 2 * stats::pbinom(k - 1, n, 0.5) }
  else if (alt == "greater") { k <- stats::qbinom(al, n, 0.5); lo <- at(k); hi <- Inf; lev <- 1 - stats::pbinom(k - 1, n, 0.5) }
  else { k <- stats::qbinom(conf, n, 0.5); lo <- -Inf; hi <- at(k); lev <- stats::pbinom(k, n, 0.5) }
  if (alt == "two" && (is.infinite(lo) || is.infinite(hi))) { lo <- -Inf; hi <- Inf; lev <- 1 }
  list(lo = lo, hi = hi, level = lev)
}
# d: farklar (x - mu ya da x1 - x2); mu: ortanca tahmini için eklenen sabit. S = pozitif fark sayısı.
.np_sign_test <- function(d, mu = 0, alt = "two", conf = 0.95) {
  d <- d[is.finite(d)]
  pos <- sum(d > 0); neg <- sum(d < 0); n <- pos + neg
  p <- if (n > 0) stats::binom.test(pos, n, 0.5, alternative = .np_alt_r(alt))$p.value else 1
  ci <- .np_median_ci(d[d != 0] + mu, alt, conf)
  list(S = pos, neg = neg, n = n, ties = sum(d == 0), p = p, est = stats::median(d + mu), lo = ci$lo, hi = ci$hi, level = ci$level)
}

# ---- Wilcoxon işaretli sıralar: R'ın wilcox.test(x, mu =, alternative =, exact =, correct = TRUE) kuralları -------------
# d: farklar. exact = NULL → R varsayılanı (n < 50 ve bağ/sıfır yoksa kesin). V = pozitif farkların sıra toplamı.
.np_wsr <- function(d, alt = "two", exact = NULL, correct = TRUE) {
  d <- d[is.finite(d)]; zer <- any(d == 0); d <- d[d != 0]; n <- length(d)
  if (n == 0) return(list(V = NA_real_, n = 0L, p = NA_real_, method = "hesaplanamadı", exact = FALSE))
  if (is.null(exact)) exact <- n < 50
  r <- rank(abs(d)); V <- sum(r[d > 0]); ties <- length(r) != length(unique(r))
  if (exact && !ties && !zer) {
    p <- switch(alt,
      two = { q <- if (V > n * (n + 1) / 4) stats::psignrank(V - 1, n, lower.tail = FALSE) else stats::psignrank(V, n); min(2 * q, 1) },
      greater = stats::psignrank(V - 1, n, lower.tail = FALSE), less = stats::psignrank(V, n))
    return(list(V = V, n = n, p = p, method = "Kesin", exact = TRUE))
  }
  z <- V - n * (n + 1) / 4; tt <- as.numeric(table(r))
  sg <- sqrt(n * (n + 1) * (2 * n + 1) / 24 - sum(tt^3 - tt) / 48)
  cc <- if (correct) switch(alt, two = sign(z) * 0.5, greater = 0.5, less = -0.5) else 0
  z <- (z - cc) / sg
  p <- switch(alt, less = stats::pnorm(z), greater = stats::pnorm(z, lower.tail = FALSE), two = 2 * min(stats::pnorm(z), stats::pnorm(z, lower.tail = FALSE)))
  list(V = V, n = n, p = p, method = if (correct) "Normal yaklaşım (süreklilik düzeltmeli)" else "Normal yaklaşım", exact = FALSE)
}
# SPSS tarzı: küçük sıra toplamına dayalı Z (bağ düzeltmeli, süreklilik düzeltmesiz). Tek yönlü p: V'ye dayalı Z.
.np_wsr_spss <- function(d, alt = "two") {
  d <- d[is.finite(d)]; d <- d[d != 0]; m <- length(d)
  if (m == 0) return(list(Sn = 0, Sp = 0, m = 0L, z = NA_real_, zv = NA_real_, p = NA_real_, basis = ""))
  r <- rank(abs(d)); Sn <- sum(r[d < 0]); Sp <- sum(r[d > 0]); tt <- rders_b_ties(abs(d))
  sg <- sqrt((m * (m + 1) * (2 * m + 1) - 0.5 * sum(tt^3 - tt)) / 24)
  zv <- (Sp - m * (m + 1) / 4) / sg
  z <- (min(Sn, Sp) - m * (m + 1) / 4) / sg
  p <- switch(alt, two = 2 * stats::pnorm(-abs(z)), greater = stats::pnorm(zv, lower.tail = FALSE), less = stats::pnorm(zv))
  list(Sn = Sn, Sp = Sp, m = m, z = z, zv = zv, p = p, basis = if (Sp > Sn) "negatif sıralara" else "pozitif sıralara")
}

# ---- Mann-Whitney: R'ın wilcox.test(x, y) kuralları ------------------------------------------------
.np_wmw <- function(x, y, alt = "two", exact = NULL, correct = TRUE) {
  x <- x[is.finite(x)]; y <- y[is.finite(y)]; nx <- length(x); ny <- length(y)
  if (is.null(exact)) exact <- nx < 50 && ny < 50
  r <- rank(c(x, y)); W <- sum(r[seq_len(nx)]) - nx * (nx + 1) / 2; ties <- length(r) != length(unique(r))
  if (exact && !ties) {
    p <- switch(alt,
      two = { q <- if (W > nx * ny / 2) stats::pwilcox(W - 1, nx, ny, lower.tail = FALSE) else stats::pwilcox(W, nx, ny); min(2 * q, 1) },
      greater = stats::pwilcox(W - 1, nx, ny, lower.tail = FALSE), less = stats::pwilcox(W, nx, ny))
    return(list(W = W, p = p, method = "Kesin", exact = TRUE))
  }
  z <- W - nx * ny / 2; tt <- as.numeric(table(r)); N <- nx + ny
  sg <- sqrt((nx * ny / 12) * ((N + 1) - sum(tt^3 - tt) / (N * (N - 1))))
  cc <- if (correct) switch(alt, two = sign(z) * 0.5, greater = 0.5, less = -0.5) else 0
  z <- (z - cc) / sg
  p <- switch(alt, less = stats::pnorm(z), greater = stats::pnorm(z, lower.tail = FALSE), two = 2 * min(stats::pnorm(z), stats::pnorm(z, lower.tail = FALSE)))
  list(W = W, p = p, method = if (correct) "Normal yaklaşım (süreklilik düzeltmeli)" else "Normal yaklaşım", exact = FALSE)
}

# ---- Siegel-Tukey (yayılım) --------------------------------------------------------------------------
# Sıralı N gözlem için Siegel-Tukey sıra şeması: 1 = en küçük; 2,3 = en büyük iki; 4,5 = sonraki iki küçük; ...
.np_st_scheme <- function(N) {
  rk <- numeric(N); lo <- 1L; hi <- N; r <- 1
  rk[lo] <- r; lo <- lo + 1L; r <- r + 1
  side <- "hi"
  while (lo <= hi) {
    for (j in 1:2) {
      if (lo > hi) break
      if (side == "hi") { rk[hi] <- r; hi <- hi - 1L } else { rk[lo] <- r; lo <- lo + 1L }
      r <- r + 1
    }
    side <- if (side == "hi") "lo" else "hi"
  }
  rk
}
# x: 1. grup, y: 2. grup. DescTools::SiegelTukeyTest ile aynı: ST sıraları (eşit değerlerde ortalama), sonra wilcox.test.
.np_siegel <- function(x, y, alt = "two", adjust_median = FALSE, exact = NULL) {
  x <- x[is.finite(x)]; y <- y[is.finite(y)]
  if (adjust_median) { x <- x - stats::median(x); y <- y - stats::median(y) }
  z <- c(x, y); N <- length(z); o <- order(z); zs <- z[o]
  rk <- .np_st_scheme(N)
  rk <- stats::ave(rk, match(zs, unique(zs)), FUN = mean)
  st <- numeric(N); st[o] <- rk
  sx <- st[seq_along(x)]; sy <- st[-seq_along(x)]
  w <- .np_wmw(sx, sy, alt, exact, TRUE)
  list(ST = w$W, p = w$p, method = w$method, exact = w$exact, Rx = sum(sx), Ry = sum(sy), nx = length(x), ny = length(y))
}

# ---- Nemenyi (K bağımsız; ki-kare yaklaşımı) -----------------------------------------------------------
# PMCMRplus::kwAllPairsNemenyiTest(method = "Chisq"): (Ri - Rj)^2 / ((N(N+1)/12)(1/ni + 1/nj)) / C, p = pchisq(., k-1, üst kuyruk)
.np_nemenyi_kw <- function(x, g) {
  lv <- levels(g); k <- length(lv); N <- length(x); r <- rank(x)
  nk <- as.numeric(table(g)); mr <- vapply(lv, function(l) mean(r[g == l]), 0)
  tt <- rders_b_ties(x); C <- 1 - sum(tt^3 - tt) / (N^3 - N)
  cmp <- utils::combn(k, 2); out <- vector("list", ncol(cmp))
  for (c_ in seq_len(ncol(cmp))) { i <- cmp[1, c_]; j <- cmp[2, c_]
    st <- (mr[i] - mr[j])^2 / ((N * (N + 1) / 12) * (1 / nk[i] + 1 / nk[j])) / C
    out[[c_]] <- data.frame(cmp_ = paste(lv[i], lv[j], sep = " - "), ts = mr[i] - mr[j], chi = st, p = stats::pchisq(st, k - 1, lower.tail = FALSE), stringsAsFactors = FALSE) }
  do.call(rbind, out)
}
# SPSS ikili medyan testleri: her çift kendi ortancasıyla (> ortanca / <= ortanca), düzeltmesiz ki-kare, Bonferroni
.np_median_pairs <- function(x, g) {
  lv <- levels(g); k <- length(lv); cmp <- utils::combn(k, 2); m <- ncol(cmp); out <- vector("list", m)
  for (c_ in seq_len(m)) { i <- cmp[1, c_]; j <- cmp[2, c_]
    s <- g %in% lv[c(i, j)]; xs <- x[s]; gs <- factor(as.character(g[s]), levels = lv[c(i, j)])
    md <- stats::median(xs); ab <- xs > md
    tab <- rbind(tabulate(as.integer(gs)[ab], 2), tabulate(as.integer(gs)[!ab], 2))   # satır: üstünde / altında
    rs <- rowSums(tab); cs <- colSums(tab)
    chi <- if (any(rs == 0) || any(cs == 0)) 0 else { E <- outer(rs, cs) / sum(tab); sum((tab - E)^2 / E) }
    p <- stats::pchisq(chi, 1, lower.tail = FALSE)
    out[[c_]] <- data.frame(cmp_ = paste(lv[i], lv[j], sep = " - "), med = md, chi = chi, p = p, padj = min(1, p * m), stringsAsFactors = FALSE) }
  do.call(rbind, out)
}

# ---- Friedman ikili karşılaştırmalar ---------------------------------------------------------------------
# mr: ortalama sıralar (n blok, k ölçüm). dunn: SPSS (z, Bonferroni); nemenyi: PMCMRplus frdAllPairsNemenyiTest (ptukey).
.np_frd_pairs <- function(mr, n, labs, method = "dunn") {
  k <- length(mr); se <- sqrt(k * (k + 1) / (6 * n)); cmp <- utils::combn(k, 2); m <- ncol(cmp); out <- vector("list", m)
  for (c_ in seq_len(m)) { i <- cmp[1, c_]; j <- cmp[2, c_]; dif <- mr[i] - mr[j]
    if (method == "nemenyi") { q <- abs(dif) / se * sqrt(2); p <- stats::ptukey(q, k, Inf, lower.tail = FALSE); padj <- p; st <- q }
    else { st <- dif / se; p <- 2 * stats::pnorm(-abs(st)); padj <- min(1, p * m) }
    out[[c_]] <- data.frame(cmp_ = paste(labs[i], labs[j], sep = " - "), ts = dif, se = se, z = st, p = p, padj = padj, stringsAsFactors = FALSE) }
  do.call(rbind, out)
}

# ---- Durbin (dengeli tamamlanmamış blok): Conover 1999 / agricolae::durbin.test ---------------------------------
# M: b blok x t tedavi matrisi, NA = o blokta o tedavi yok.
.np_durbin <- function(M) {
  b <- nrow(M); t <- ncol(M); obs <- !is.na(M)
  kb <- rowSums(obs); k <- kb[1]; rj <- colSums(obs); r <- rj[1]
  if (any(kb != k)) rders_stop("BAD_OPTION", "Durbin testi için her blokta (satırda) aynı sayıda ölçüm olmalı; boş hücreler dengeli olmalı.", message = "blocks must have equal size")
  if (any(rj != r)) rders_stop("BAD_OPTION", "Durbin testi için her tedavinin (sütunun) aynı sayıda blokta bulunması gerekir (dengeli tamamlanmamış blok).", message = "treatments must have equal replication")
  if (k < 2 || k >= t) rders_stop("BAD_OPTION", sprintf("Durbin testi için blok başına ölçüm sayısı 2 ile tedavi sayısı - 1 (%d) arasında olmalı; tüm hücreler doluysa Friedman testini kullanın.", t - 1), message = "invalid block size")
  Rk <- t(apply(M, 1, function(u) { o <- rep(NA_real_, length(u)); ok <- !is.na(u); o[ok] <- rank(u[ok]); o }))
  Rk <- matrix(Rk, b, t)
  Rj <- colSums(Rk, na.rm = TRUE); A <- sum(Rk^2, na.rm = TRUE); C <- b * k * (k + 1)^2 / 4
  s1 <- sum((Rj - r * (k + 1) / 2)^2)
  T1 <- if (A - C > 0) (t - 1) * s1 / (A - C) else NA_real_
  df2 <- b * k - t - b + 1
  Fv <- if (is.finite(T1) && b * (k - 1) - T1 > 0) (T1 / (t - 1)) / ((b * (k - 1) - T1) / df2) else NA_real_
  cc <- crossprod(obs) ; off <- cc[upper.tri(cc)]
  list(b = b, t = t, k = k, r = r, lambda = r * (k - 1) / (t - 1), balanced = length(unique(off)) == 1,
       Rj = Rj, A = A, C = C, T1 = T1, p = if (is.finite(T1)) stats::pchisq(T1, t - 1, lower.tail = FALSE) else NA_real_,
       F = Fv, df1 = t - 1, df2 = df2, pF = if (is.finite(Fv)) stats::pf(Fv, t - 1, df2, lower.tail = FALSE) else NA_real_,
       sdif = if (is.finite(T1)) sqrt(max(0, 2 * r * (A - C) * (1 - T1 / (b * (k - 1))) / df2)) else NA_real_)
}

# ---- Cramér-von Mises ------------------------------------------------------------------------------------------
# W^2 = 1/(12n) + sum (U(i) - (2i-1)/(2n))^2. Asimptotik dağılım: Anderson & Darling (1952) serisi (besselK);
# sonlu örneklem: Csörgő & Faraway (1996) düzeltmesi, P(W^2 <= q) ≈ V(q) + psi1(q)/n.
.np_cvm_stat <- function(u) { u <- sort(u); n <- length(u); 1 / (12 * n) + sum((u - (2 * seq_len(n) - 1) / (2 * n))^2) }
.np_cvm_Vinf <- function(q) {
  vapply(q, function(x) {
    tot <- 0
    for (k in 0:200) {
      a <- (4 * k + 1)^2 / (16 * x)
      z <- (-1)^k * choose(-1 / 2, k) * sqrt(4 * k + 1) * exp(-a) * besselK(a, 1 / 4) / sqrt(x)
      tot <- tot + z
      if (k > 10 && abs(z) < 1e-9) break
    }
    tot / pi }, 0)
}
# Csörgő-Faraway düzeltme terimi için parabolik silindir türevleri (besselK ile)
.np_cvm_E2 <- function(x) { z <- x^2 / 4; exp(-z) * sqrt(x^3 / (8 * pi)) * (besselK(z, 1 / 4) + besselK(z, 3 / 4)) }
.np_cvm_E3 <- function(x) { z <- x^2 / 4; exp(-z) * sqrt(x^5 / (32 * pi)) * (2 * besselK(z, 1 / 4) + 3 * besselK(z, 3 / 4) - besselK(z, 5 / 4)) }
.np_cvm_psi1 <- function(q) {
  vapply(q, function(x) {
    s <- 2 * sqrt(x); x34 <- x^(3 / 4); x54 <- x^(5 / 4); tot <- 0
    for (k in 0:200) {
      f1 <- (4 * k + 1) / s; f3 <- (4 * k + 3) / s; f5 <- (4 * k + 5) / s
      gk <- exp(lgamma(k + 1 / 2) - lgamma(k + 1))
      ak <- gk * (.np_cvm_E3(f1) / (72 * x54) + (2 * k + 1) * (.np_cvm_E2(f3) / (9 * x34) + (2 * k + 3) * .np_cvm_E3(f5) / (12 * x54) +
                  7 * (.np_cvm_E2(f1) + .np_cvm_E2(f5)) / (144 * x34)))
      z <- -ak / pi; tot <- tot + z
      if (k > 20 && abs(z) < 1e-9) break
    }
    tot + .np_cvm_Vinf(x) / 12 }, 0)
}
# P(W^2 > q) (üst kuyruk); n = Inf → asimptotik
.np_cvm_p <- function(q, n = Inf) {
  nn <- min(100, n); lower <- 1 / (12 * nn); upper <- nn / 3
  cdf <- if (q <= lower) 0 else if (q >= upper) 1 else if (is.infinite(n)) .np_cvm_Vinf(q) else .np_cvm_Vinf(q) + .np_cvm_psi1(q) / n
  if (cdf < 2e-10) cdf <- 0
  if (1 - cdf < 2e-10) cdf <- 1
  1 - cdf
}

# ---- Tek örneklem konum testleri (İşaret / Wilcoxon) ---------------------------------------------------------------
rders_np_one_sample <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vars <- rders_b_vars(opts, "vars"); if (!length(vars)) rders_stop("UNKNOWN", "En az bir test değişkeni seçin.")
  rders_check_vars(data, vars)
  tests <- rders_b_multi(opts, "tests", "wilcoxon"); if (!length(tests)) tests <- "wilcoxon"
  if (!all(tests %in% c("sign", "wilcoxon"))) rders_stop("BAD_OPTION", "Geçerli testler: sign, wilcoxon.", message = "invalid tests")
  mu <- rders_b_num(opts, "mu", 0); alt <- rders_b_enum(opts, "alternative", .np_alts, "two")
  conf <- rders_b_num(opts, "conf", 0.95)
  if (!is.finite(conf) || conf < 0.5 || conf > 0.999) rders_stop("BAD_OPTION", "Güven düzeyi 0.5 ile 0.999 arasında olmalı (ör. 0.95).", message = "invalid confidence level")
  exact <- rders_b_bool(opts, "exact", FALSE)
  blocks <- list(rders_block_heading("Tek Örneklem Konum Testleri")); warnings <- list()
  dr <- list(); fr <- list(); sg <- list(); wr <- list(); wt <- list(); apa <- character(); interp <- character()
  code <- c("# Tek örneklem konum testleri (SPSS: Parametrik Olmayan Testler > Tek Örneklem)",
            sprintf("mu <- %s   # test değeri (hipotez edilen ortanca)", format(mu)))
  aw <- c(two = "two.sided", greater = "greater", less = "less")[[alt]]
  hyp <- switch(alt, two = sprintf("ortanca %s değerinden farklı", format(mu)), greater = sprintf("ortanca %s değerinden büyük", format(mu)), less = sprintf("ortanca %s değerinden küçük", format(mu)))
  for (v in vars) {
    x0 <- rders_b_numeric(data[[v]], v); removed <- sum(is.na(x0)); x <- x0[!is.na(x0)]
    if (removed) warnings <- c(warnings, list(rders_warning("NA_REMOVED", sprintf("'%s' değişkeninde %d eksik değer çıkarıldı.", v, removed))))
    n <- length(x); if (n < 1) rders_stop("TOO_FEW_OBS", sprintf("'%s' için gözlem yok.", v), message = "not enough observations")
    d <- x - mu; npos <- sum(d > 0); nneg <- sum(d < 0); nz <- sum(d == 0)
    dr[[length(dr) + 1]] <- rders_b_df(v = v, n = n, med = stats::median(x), mu = mu)
    fr[[length(fr) + 1]] <- rders_b_df(row = c("Test değerinden küçük", "Test değerinden büyük", "Test değerine eşit", "Toplam"), n = c(nneg, npos, nz, n), `_group` = v)
    code <- c(code, sprintf("x <- na.omit(data[[%s]])", rders_b_q(v)))
    if ("sign" %in% tests) {
      s <- .np_sign_test(d, mu, alt, conf)
      if (s$n == 0) warnings <- c(warnings, list(rders_warning("TOO_FEW_OBS", sprintf("'%s': tüm değerler test değerine eşit; işaret testi hesaplanamadı.", v))))
      sg[[length(sg) + 1]] <- rders_b_df(v = v, S = s$S, n = s$n, p = s$p, est = s$est, ci = .np_ci_txt(s$lo, s$hi), lev = 100 * s$level)
      apa <- c(apa, sprintf("%s için işaret testi (%s) %s, S = %d, n = %d, %s; ortanca = %s, %s GA %s.", v, .np_alt_word(alt, "tek yönlü", "tek yönlü"),
        if (s$p < .05) sprintf("ortancanın %s olduğu hipotezini reddetti", format(mu)) else sprintf("ortancanın %s'dan farklı olduğuna dair kanıt bulmadı", format(mu)), as.integer(s$S), as.integer(s$n), rders_b_pp(s$p),
        rders_fmt(s$est, 2), paste0("%", rders_fmt(100 * s$level, 1)), .np_ci_txt(s$lo, s$hi)))
      interp <- c(interp, sprintf("%s (işaret testi): %d gözlem test değerinin (%s) üstünde, %d altında, %d eşit. Kesin iki terimli (binom) p %s; H1: %s. Ortanca için ulaşılan güven düzeyi %%%s.", v, npos, format(mu), nneg, nz, rders_fmt_p(s$p), hyp, rders_fmt(100 * s$level, 1)))
      code <- c(code, "# İşaret testi: farkların işaretlerine dayanır; DescTools::SignTest ile aynı sonucu verir",
        "S <- sum(x > mu); n_fark <- sum(x != mu)   # S = test değerinden büyük gözlem sayısı; eşit olanlar atılır",
        sprintf("binom.test(S, n_fark, p = 0.5, alternative = %s)$p.value   # DescTools::SignTest ile aynı p", rders_b_q(aw)),
        sprintf("# Ortanca için güven aralığı (sıra istatistiği): k <- qbinom(%s, n_fark, 0.5); sort(x[x != mu])[c(k, n_fark - k + 1)]", format(switch(alt, two = (1 - conf) / 2, greater = 1 - conf, less = conf))))
    }
    if ("wilcoxon" %in% tests) {
      sp <- .np_wsr_spss(d, alt)
      if (sp$m == 0) { warnings <- c(warnings, list(rders_warning("TOO_FEW_OBS", sprintf("'%s': tüm değerler test değerine eşit; Wilcoxon testi hesaplanamadı.", v)))) }
      else {
        rw <- .np_wsr(d, alt, if (exact) TRUE else NULL, TRUE)
        wr[[length(wr) + 1]] <- rders_b_df(row = c("Negatif Sıralar", "Pozitif Sıralar", "Eşitlikler", "Toplam"), n = c(nneg, npos, nz, n),
          mr = c(if (nneg) sp$Sn / nneg else NA, if (npos) sp$Sp / npos else NA, NA, NA), sr = c(if (nneg) sp$Sn else NA, if (npos) sp$Sp else NA, NA, NA), `_group` = v)
        wt[[length(wt) + 1]] <- rders_b_df(v = v, V = rw$V, z = sp$z, pz = sp$p, pr = rw$p, meth = rw$method, basis = sp$basis)
        decision <- if (rw$p < .05) "sıfır hipotezi reddedildi" else "sıfır hipotezi reddedilemedi"
        disagreement <- (rw$p < .05) != (sp$p < .05)
        apa <- c(apa, sprintf("%s için Wilcoxon işaretli sıralar testinde (%s) R sonucuna göre %s, V = %s, %s (%s). SPSS asimptotik sonucu Z = %s, %s.",
          v, .np_alt_word(alt, "tek yönlü", "tek yönlü"), decision, rders_fmt(rw$V, 1), rders_b_pp(rw$p), tolower(rw$method), rders_fmt(sp$z), rders_b_pp(sp$p)))
        interp <- c(interp, sprintf("%s (Wilcoxon): H1: %s. R yöntemi (%s) ile p %s, SPSS asimptotik yöntemle p %s. %sR sonucu esas alındığında α = .05 düzeyinde %s.%s",
          v, hyp, tolower(rw$method), rders_fmt_p(rw$p), rders_fmt_p(sp$p),
          if (disagreement) "İki yöntem farklı kararlara yol açıyor. " else "", decision,
          if (sp$m < 10 && !rw$exact) " Sıfırdan farklı gözlem sayısı az olduğundan normal yaklaşımı dikkatle yorumlayın." else ""))
        code <- c(code, "# Wilcoxon işaretli sıralar testi",
          sprintf("wilcox.test(x, mu = mu, alternative = %s, exact = %s, correct = TRUE)   # R: V ve p", rders_b_q(aw), rw$exact),
          "d <- x - mu; d <- d[d != 0]; r <- rank(abs(d)); c(Negatif = sum(r[d < 0]), Pozitif = sum(r[d > 0]))",
          "# SPSS: bağ düzeltmeli, süreklilik düzeltmesiz asimptotik p",
          sprintf("wilcox.test(x, mu = mu, alternative = %s, exact = FALSE, correct = FALSE)$p.value", rders_b_q(aw)))
      }
    }
  }
  blocks[[length(blocks) + 1]] <- rders_b_tbl("descriptives", "Betimsel İstatistikler", do.call(rbind, dr),
    list(list("v", "Değişken", "text"), list("n", "N", "integer"), list("med", "Ortanca"), list("mu", "Test Değeri")))
  if ("sign" %in% tests) {
    blocks[[length(blocks) + 1]] <- rders_b_tbl("freq_sign", "Frekanslar (İşaret Testi)", do.call(rbind, fr), list(list("row", "", "text"), list("n", "N", "integer")))
    d <- do.call(rbind, sg)
    blocks[[length(blocks) + 1]] <- rders_b_tbl("test_sign", "Test İstatistikleri (İşaret Testi)", d,
      list(list("v", "Değişken", "text"), list("S", "S (pozitif fark sayısı)", "integer"), list("n", "Fark Sayısı", "integer"), list("p", paste0("Kesin Sig. (", .np_sidew(alt), ")"), "pvalue"),
           list("est", "Örneklem Ortancası"), list("ci", paste0("Ortanca için ", rders_fmt(100 * conf, 1), "% GA"), "text"), list("lev", "Ulaşılan Güven Düzeyi (%)", "number", 1)),
      footnotes = c("a. İşaret testi: iki terimli (binom) dağılımla kesin p; DescTools::SignTest ile aynıdır. Test değerine eşit gözlemler atılır.",
                    "b. Güven aralığı sıra istatistiklerinden (en küçük/en büyük değerler arasından) seçilir; ulaşılan gerçek güven düzeyi istenenden büyük olabilir."))
  }
  if ("wilcoxon" %in% tests && length(wt)) {
    blocks[[length(blocks) + 1]] <- rders_b_tbl("ranks_wilcoxon", "Sıralar (Wilcoxon)", do.call(rbind, wr),
      list(list("row", "", "text"), list("n", "N", "integer"), list("mr", "Sıra Ortalaması", "number", 2), list("sr", "Sıra Toplamı", "number", 2)),
      footnotes = c("a. Gözlem < test değeri", "b. Gözlem > test değeri", "c. Gözlem = test değeri"))
    d <- do.call(rbind, wt)
    blocks[[length(blocks) + 1]] <- rders_b_tbl("test_wilcoxon", "Test İstatistikleri (Wilcoxon)", d[, c("v", "V", "z", "pz", "pr", "meth")],
      list(list("v", "Değişken", "text"), list("V", "V (pozitif sıra toplamı)", "number", 1), list("z", "Z (SPSS)"),
           list("pz", paste0("Asimp. Sig. (", .np_sidew(alt), ")"), "pvalue"), list("pr", "p (R wilcox.test)", "pvalue"), list("meth", "R Yöntemi", "text")),
      footnotes = c(paste0("a. Wilcoxon İşaretli Sıralar Testi. Z, ", paste(unique(d$basis), collapse = " / "), " dayanır (SPSS)."),
                    "b. V ve p (R wilcox.test): n < 50 ve bağ/sıfır fark yoksa kesin p, aksi halde süreklilik düzeltmeli normal yaklaşım.",
                    "c. SPSS asimptotik p: bağ düzeltmeli, süreklilik düzeltmesiz."))
  }
  rders_b_finish("np_one_sample", "Tek Örneklem Konum Testleri", blocks, code, warnings, paste(apa, collapse = " "), paste(interp, collapse = " "))
}

.np_sidew <- function(a) if (a == "two") "2 yönlü" else "1 yönlü"
