# Sıralı (ordinal) regresyon: kümülatif bağ modeli (SPSS: Analiz > Regresyon > Sıralı = PLUM). Sözleşme v0.3.
# Kendi ML uygulamamız (analitik gradyan + Newton). SPSS ile aynı parametreleme: g(P(Y <= j)) = θj − β'x.
# Yalnızca base R + stats (K20). MASS::polr yalnızca testte doğrulama için kullanılır.

# ---- bağ fonksiyonları: F = dağılım işlevi, f = yoğunluk, Finv = bağ (g) ------------------
.or_link <- function(link) {
  switch(link,
    logit   = list(F = stats::plogis, f = stats::dlogis, Finv = stats::qlogis, label = "Logit", fcode = "plogis", icode = "qlogis"),
    probit  = list(F = stats::pnorm, f = stats::dnorm, Finv = stats::qnorm, label = "Probit", fcode = "pnorm", icode = "qnorm"),
    cloglog = list(F = function(x) -expm1(-exp(x)), f = function(x) exp(x - exp(x)),
                   Finv = function(p) log(-log1p(-p)), label = "Tamamlayıcı log-log",
                   fcode = "function(x) 1 - exp(-exp(x))", icode = "function(p) log(-log(1 - p))"),
    nloglog = list(F = function(x) exp(-exp(-x)), f = function(x) exp(-x - exp(-x)),
                   Finv = function(p) -log(-log(p)), label = "Negatif log-log",
                   fcode = "function(x) exp(-exp(-x))", icode = "function(p) -log(-log(p))"),
    cauchit = list(F = stats::pcauchy, f = stats::dcauchy, Finv = stats::qcauchy, label = "Cauchit", fcode = "pcauchy", icode = "qcauchy"))
}

# Log-olabilirlik ve gradyan. par = (θ1..θ_{K-1}, β). Olurlu değilse NULL.
.or_ll <- function(par, X, yi, K, lk, grad = TRUE) {
  nth <- K - 1; p <- ncol(X)
  th <- par[seq_len(nth)]
  if (nth > 1 && any(diff(th) <= 0)) return(NULL)
  eta <- if (p) as.vector(X %*% par[nth + seq_len(p)]) else rep(0, length(yi))
  a <- c(th, Inf)[yi] - eta; b <- c(-Inf, th)[yi] - eta
  Pr <- lk$F(a) - lk$F(b)
  if (any(!is.finite(Pr)) || any(Pr <= 1e-300)) return(NULL)
  out <- list(ll = sum(log(Pr)), P = Pr, eta = eta)
  if (grad) {
    fa <- lk$f(a); fb <- lk$f(b); fa[is.infinite(a)] <- 0; fb[is.infinite(b)] <- 0
    ga <- fa / Pr; gb <- fb / Pr
    g <- numeric(nth + p)
    for (j in seq_len(nth)) g[j] <- sum(ga[yi == j]) - sum(gb[yi == j + 1])
    if (p) g[nth + seq_len(p)] <- -as.vector(crossprod(X, ga - gb))
    out$grad <- g
  }
  out
}

.or_hess <- function(par, X, yi, K, lk) {
  k <- length(par); H <- matrix(0, k, k)
  for (i in seq_len(k)) {
    h <- 1e-5 * max(1, abs(par[i])); ok <- FALSE
    for (tries in 1:6) {
      pp <- par; pm <- par; pp[i] <- par[i] + h; pm[i] <- par[i] - h
      gp <- .or_ll(pp, X, yi, K, lk); gm <- .or_ll(pm, X, yi, K, lk)
      if (!is.null(gp) && !is.null(gm)) { H[, i] <- (gp$grad - gm$grad) / (2 * h); ok <- TRUE; break }
      h <- h / 10
    }
    if (!ok) return(NULL)
  }
  (H + t(H)) / 2
}

# Newton-Raphson (adım yarılamalı). X: konum tasarım matrisi (sabit YOK), yi: 1..K kategori kodu.
.or_fit <- function(X, yi, K, lk, maxit = 200) {
  n <- length(yi); nth <- K - 1; p <- ncol(X)
  cp <- cumsum(tabulate(yi, K))[seq_len(nth)] / n
  par <- c(lk$Finv(cp), rep(0, p))
  cur <- .or_ll(par, X, yi, K, lk)
  if (is.null(cur)) return(list(ok = FALSE))
  it <- 0; conv <- FALSE
  repeat {
    it <- it + 1
    H <- .or_hess(par, X, yi, K, lk)
    if (is.null(H)) return(list(ok = FALSE))
    step <- tryCatch(solve(-H, cur$grad), error = function(e) NULL)
    if (is.null(step) || any(!is.finite(step)) || sum(step * cur$grad) <= 0) step <- cur$grad / max(1, max(abs(diag(H))))
    a <- 1; moved <- FALSE
    repeat {
      cand <- .or_ll(par + a * step, X, yi, K, lk)
      if (!is.null(cand) && cand$ll >= cur$ll - 1e-12) { moved <- TRUE; break }
      a <- a / 2; if (a < 1e-10) break
    }
    if (!moved) { conv <- max(abs(cur$grad)) < 1e-5; break }
    d <- max(abs(a * step)); par <- par + a * step; cur <- cand
    if (max(abs(cur$grad)) < 1e-9 || d < 1e-12) { conv <- TRUE; break }
    if (it >= maxit) break
  }
  H <- .or_hess(par, X, yi, K, lk)
  V <- if (is.null(H)) NULL else tryCatch(solve(-H), error = function(e) NULL)
  if (is.null(V) || any(!is.finite(V)) || any(diag(V) <= 0)) return(list(ok = FALSE))
  list(ok = TRUE, par = par, V = V, se = sqrt(diag(V)), ll = cur$ll, P = cur$P, eta = cur$eta, iter = it, conv = conv)
}

# Paralel çizgiler: her eşik için ayrı β (genel model). Başlangıç: kısıtlı çözüm. -2LL döner (olurlu değilse NA).
.or_general <- function(X, yi, K, lk, par0) {
  nth <- K - 1; p <- ncol(X); n <- length(yi)
  unpack <- function(par) list(th = par[seq_len(nth)], B = matrix(par[nth + seq_len(p * nth)], p, nth))
  ll_fn <- function(par) {
    u <- unpack(par)
    C <- matrix(1, n, K + 1); C[, 1] <- 0
    for (j in seq_len(nth)) C[, j + 1] <- lk$F(u$th[j] - as.vector(X %*% u$B[, j]))
    ix <- cbind(seq_len(n), yi + 1L); ixl <- cbind(seq_len(n), yi)
    P <- C[ix] - C[ixl]
    if (any(!is.finite(P)) || any(P <= 1e-300)) return(NA_real_)
    sum(log(P))
  }
  start <- c(par0[seq_len(nth)], rep(par0[nth + seq_len(p)], nth))
  f0 <- ll_fn(start)
  if (!is.finite(f0)) return(NA_real_)
  fn <- function(par) { v <- ll_fn(par); if (is.na(v)) 1e10 else -v }
  best <- start; bv <- -f0
  for (meth in c("BFGS", "Nelder-Mead", "BFGS")) {
    r <- tryCatch(stats::optim(best, fn, method = meth, control = list(maxit = if (meth == "BFGS") 3000 else 20000, reltol = 1e-14)), error = function(e) NULL)
    if (!is.null(r) && is.finite(r$value) && r$value < bv - 1e-13) { best <- r$par; bv <- r$value }
  }
  -2 * (-bv)
}

# Tasarım: kategorik (son düzey referans) + sayısal. Dönüş: X, etiketler, birimler.
.or_design <- function(d, factors, covs) {
  n <- nrow(d); X <- matrix(0, n, 0); lab <- character(0); units <- list()
  for (v in factors) {
    fx <- d[[v]]; fx <- if (is.factor(fx)) droplevels(factor(fx, ordered = FALSE)) else factor(fx)
    L <- levels(fx)
    if (length(L) < 2) rders_stop("NOT_TWO_LEVELS", sprintf("Faktör '%s' için yalnızca tek düzey var; en az 2 düzey gerekir.", v), message = "factor needs 2 levels")
    cols <- matrix(vapply(L[-length(L)], function(l) as.numeric(fx == l), numeric(n)), n)
    X <- cbind(X, cols); lab <- c(lab, sprintf("[%s = %s]", v, L[-length(L)]))
    units[[length(units) + 1]] <- list(name = v, type = "factor", levels = L, ncol = ncol(cols), freq = as.integer(table(fx)))
  }
  for (v in covs) {
    x <- rders_b_numeric(d[[v]], v)
    X <- cbind(X, x); lab <- c(lab, v)
    units[[length(units) + 1]] <- list(name = v, type = "cov", ncol = 1)
  }
  list(X = X, lab = lab, units = units)
}

# 'ivs' kutusundaki değişkenleri türüne göre ayır: sayısal (Ölçek) = kovaryat, diğerleri (faktör/metin/sıralı/mantıksal) = faktör
.c_split_ivs <- function(data, opts) {
  factors <- rders_b_vars(opts, "factors"); covs <- rders_b_vars(opts, "covs"); ivs <- rders_b_vars(opts, "ivs")
  if (length(ivs)) {
    rders_check_vars(data, ivs)
    isn <- vapply(ivs, function(v) is.numeric(data[[v]]), TRUE)
    factors <- c(factors, ivs[!isn]); covs <- c(covs, ivs[isn])
  }
  list(factors = unique(factors), covs = unique(covs))
}

.rders_ordreg_code <- function(dv, factors, covs, link, lk, plr) {
  vars <- c(dv, factors, covs)
  code <- c(sprintf("# Sıralı (ordinal) regresyon, bağ: %s (SPSS: Analiz > Regresyon > Sıralı = PLUM)", lk$label),
    "# Model: g(P(Y <= j)) = eşik_j - (β1 x1 + β2 x2 + ...)   (SPSS ve MASS::polr ile aynı işaret kuralı)",
    sprintf("d <- na.omit(data[, %s])   # liste bazında eksik değer silme", rders_b_qv(vars)),
    sprintf("y <- droplevels(factor(d[[%s]], ordered = TRUE))   # sıralı bağımlı değişken", rders_b_q(dv)),
    "K <- nlevels(y); yi <- as.integer(y); n <- length(yi)")
  for (v in factors) code <- c(code, sprintf("d[[%s]] <- factor(d[[%s]]); contrasts(d[[%s]]) <- contr.treatment(nlevels(d[[%s]]), base = nlevels(d[[%s]]))   # SPSS: son düzey referans (0)",
    rders_b_q(v), rders_b_q(v), rders_b_q(v), rders_b_q(v), rders_b_q(v)))
  rhs <- c(rders_bt(factors), rders_bt(covs))
  if (length(rhs)) code <- c(code, sprintf("X <- model.matrix(~ %s, data = d)[, -1, drop = FALSE]   # konum (location) parametreleri", paste(rhs, collapse = " + ")))
  else code <- c(code, "X <- matrix(0, n, 0)   # konum parametresi yok")
  code <- c(code,
    sprintf("F <- %s   # bağ fonksiyonunun ters bağı (dağılım işlevi)", lk$fcode),
    "negll <- function(par) {   # eksi log-olabilirlik",
    "  th <- par[1:(K - 1)]; be <- par[-(1:(K - 1))]",
    "  eta <- if (length(be)) as.vector(X %*% be) else 0",
    "  p <- F(c(th, Inf)[yi] - eta) - F(c(-Inf, th)[yi] - eta)   # P(Y = y_i)",
    "  if (any(!is.finite(p)) || any(p <= 0)) return(1e10)",
    "  -sum(log(p))",
    "}",
    sprintf("th0 <- (%s)(cumsum(table(y))[1:(K - 1)] / n)   # başlangıç: kenar kümülatif oranlar", lk$icode),
    "fit <- optim(c(th0, rep(0, ncol(X))), negll, method = \"BFGS\", hessian = TRUE, control = list(reltol = 1e-12, maxit = 2000))",
    "est <- fit$par; se <- sqrt(diag(solve(fit$hessian)))",
    "names(est) <- names(se) <- c(paste0(\"eşik \", 1:(K - 1)), colnames(X))",
    "tablo <- cbind(Tahmin = est, SH = se, Wald = (est / se)^2, Sig = pchisq((est / se)^2, 1, lower.tail = FALSE),",
    "               Alt = est - qnorm(.975) * se, Üst = est + qnorm(.975) * se)   # Parametre tahminleri (Wald)",
    "print(round(tablo, 4))",
    "# Model uyum bilgisi: yalnızca eşikli (sabit) model ile karşılaştırma",
    "ll0 <- sum(table(y) * log(table(y) / n))",
    "m2ll0 <- -2 * ll0; m2ll1 <- 2 * fit$value",
    "kai <- m2ll0 - m2ll1; sd_ <- ncol(X)",
    "c(m2LL_sabit = m2ll0, m2LL_son = m2ll1, ki_kare = kai, sd = sd_, p = pchisq(kai, sd_, lower.tail = FALSE))",
    "# Sözde R²",
    "cs <- 1 - exp((m2ll1 - m2ll0) / n); nag <- cs / (1 - exp(-m2ll0 / n)); mcf <- 1 - m2ll1 / m2ll0",
    "c(CoxSnell = cs, Nagelkerke = nag, McFadden = mcf)")
  if (plr) code <- c(code, "# Paralel çizgiler testi için genel model (her eşik için ayrı β) tabloda hesaplanır; elle kontrol için:",
    "# her j için glm(I(yi <= j) ~ X, family = binomial) kümülatif ikili modelleri kıyaslanabilir.")
  code
}

rders_ordreg <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  dv <- rders_b_vars(opts, "dv"); sp <- .c_split_ivs(data, opts); factors <- sp$factors; covs <- sp$covs
  if (length(dv) != 1) rders_stop("BAD_OPTION", "Tek bir bağımlı (sıralı) değişken seçin.")
  if (!length(factors) && !length(covs)) rders_stop("BAD_OPTION", "En az bir faktör ya da ortak değişken (kovaryat) seçin.")
  if (dv %in% c(factors, covs) || any(factors %in% covs)) rders_stop("BAD_OPTION", "Bir değişken yalnızca bir kutuda yer alabilir (bağımlı, faktör, kovaryat).")
  rders_check_vars(data, c(dv, factors, covs))
  link <- rders_b_enum(opts, "link", c("logit", "probit", "cloglog", "nloglog", "cauchit"))
  lk <- .or_link(link)
  plr <- rders_b_bool(opts, "parallel", TRUE); pr2 <- rders_b_bool(opts, "pseudo", TRUE); gof <- rders_b_bool(opts, "gof", TRUE)
  orb <- rders_b_bool(opts, "expb", TRUE); conf <- rders_b_num(opts, "conf", 95)
  if (!is.finite(conf) || conf <= 50 || conf >= 100) rders_stop("BAD_OPTION", "Güven düzeyi 50 ile 100 arasında olmalı.", message = "invalid conf")
  zc <- stats::qnorm(1 - (1 - conf / 100) / 2)

  cc <- rders_b_cc(data, c(dv, factors, covs))
  if (cc$n == 0) rders_stop("ALL_NA", "Seçilen değişkenlerde eksik olmayan hiç gözlem kalmadı.", fix = "colSums(!is.na(data))", message = "0 (non-NA) cases")
  d <- cc$d; n <- cc$n; warnings <- rders_b_na_warning(cc$removed)

  yv <- d[[dv]]
  if (is.factor(yv)) { yf <- droplevels(factor(yv, ordered = TRUE)); ylev <- levels(yf); yi <- as.integer(yf) }
  else { ylev0 <- sort(unique(yv)); ylev <- as.character(ylev0); yi <- match(yv, ylev0) }
  K <- length(ylev)
  if (K < 2) rders_stop("UNKNOWN", "Bağımlı değişkenin en az iki düzeyi olmalı.", message = "need >= 2 categories")
  if (K > 15) rders_stop("UNKNOWN", sprintf("Bağımlı değişken '%s' %d düzeyli; sıralı regresyon az sayıda sıralı kategori (en çok 15) için uygundur. Sürekli bir değişken için doğrusal regresyonu kullanın.", dv, K), message = "too many categories")
  ds <- .or_design(d, factors, covs)
  X <- ds$X; p <- ncol(X)
  if (p && qr(X)$rank < p) rders_stop("SINGULAR_FIT", "Bağımsız değişkenler arasında tam doğrusal bağımlılık var; model tahmin edilemedi. Birbirinin kopyası olan değişkenleri çıkarın.",
    fix = "cor(data[sapply(data, is.numeric)], use = 'complete.obs')", message = "singular fit")
  fit <- .or_fit(X, yi, K, lk)
  if (!isTRUE(fit$ok)) rders_stop("SINGULAR_FIT", "Model tahmin edilemedi (ayrışma ya da tekil Hessian). Kategorileri birleştirmeyi ya da yordayıcıları azaltmayı deneyin.", message = "unexpected singularities in the Hessian matrix")
  if (!isTRUE(fit$conv)) warnings[[length(warnings) + 1]] <- rders_warning("NO_CONVERGENCE", "Newton yinelemeleri tam yakınsamadı; tahminler dikkatle yorumlanmalı.")
  nth <- K - 1; est <- fit$par; se <- fit$se
  if (any(se > 1e3)) warnings[[length(warnings) + 1]] <- rders_warning("SEPARATION", "Çok büyük standart hatalar: ayrışma (separation) olabilir; tahminler güvenilir olmayabilir.")
  nj <- tabulate(yi, K); ll0 <- sum(nj * log(nj / n)); ll1 <- fit$ll
  m2l0 <- -2 * ll0; m2l1 <- -2 * ll1; chi <- m2l0 - m2l1

  blocks <- list(rders_block_heading(sprintf("Sıralı Regresyon: %s", dv)))
  # ---- Olgu işlem özeti ----
  rows <- list(rders_b_df(label = ylev, n = nj, pct = 100 * nj / n, `_group` = dv))
  for (u in ds$units) if (u$type == "factor")
    rows[[length(rows) + 1]] <- rders_b_df(label = u$levels, n = u$freq, pct = 100 * u$freq / n, `_group` = u$name)
  rows[[length(rows) + 1]] <- rders_b_df(label = c("Geçerli", "Eksik", "Toplam"), n = c(n, cc$removed, cc$n_total),
    pct = c(NA_real_, NA_real_, NA_real_), `_group` = "Olgular")
  blocks[[length(blocks) + 1]] <- rders_b_tbl("case_processing", "Olgu İşlem Özeti", do.call(rbind, rows),
    list(list("label", "Düzey", "text"), list("n", "N", "integer"), list("pct", "Marjinal Yüzde", "percent", 1)))

  # ---- Model uyum bilgisi ----
  mf <- rders_b_df(model = c("Yalnız Eşikler", "Son"), m2ll = c(m2l0, m2l1), chi = c(NA_real_, chi), df = c(NA_real_, p),
                   p = c(NA_real_, if (p) stats::pchisq(chi, p, lower.tail = FALSE) else NA_real_))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("model_fitting", "Model Uyum Bilgisi", mf,
    list(list("model", "Model", "text"), list("m2ll", "-2 Log Olabilirlik"), list("chi", "Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")),
    footnotes = sprintf("Bağ fonksiyonu: %s.", lk$label))

  # ---- Uyum iyiliği (altnüfus = benzersiz yordayıcı bileşimi) ----
  gof_res <- NULL
  if (gof) {
    key <- if (p) apply(round(X, 10), 1, paste, collapse = "|") else rep("1", n)
    pop <- match(key, unique(key)); np <- max(pop)
    O <- matrix(0, np, K); for (i in seq_len(n)) O[pop[i], yi[i]] <- O[pop[i], yi[i]] + 1
    first <- match(seq_len(np), pop)
    thv <- est[seq_len(nth)]
    etap <- fit$eta[first]
    Cc <- cbind(0, vapply(thv, function(t) lk$F(t - etap), numeric(np)), 1)
    Pp <- Cc[, -1, drop = FALSE] - Cc[, -ncol(Cc), drop = FALSE]
    Ee <- Pp * rowSums(O)
    pearson <- sum((O - Ee)^2 / Ee); dev <- 2 * sum(ifelse(O > 0, O * log(O / Ee), 0))
    dfg <- np * (K - 1) - (nth + p)
    nz <- sum(O == 0)
    gof_res <- list(pearson = pearson, dev = dev, df = dfg, nz = nz, ncell = length(O))
    gdf <- rders_b_df(stat = c("Pearson", "Sapma"), chi = c(pearson, dev), df = dfg,
                      p = if (dfg > 0) stats::pchisq(c(pearson, dev), dfg, lower.tail = FALSE) else c(NA_real_, NA_real_))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("goodness_of_fit", "Uyum İyiliği", gdf,
      list(list("stat", "", "text"), list("chi", "Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")),
      footnotes = sprintf("%d (%%%s) hücrede (bağımlı değişken düzeyi × gözlenen yordayıcı bileşimi) sıfır frekans var.%s", nz, rders_fmt(100 * nz / length(O), 1),
        if (nz > 0.2 * length(O)) " Sürekli yordayıcılar varken Pearson ve sapma istatistikleri ki-kare dağılımına uymayabilir." else ""))
  }
  # ---- Sözde R² ----
  cs <- 1 - exp((2 / n) * (ll0 - ll1)); nr <- cs / (1 - exp((2 / n) * ll0)); mf2 <- 1 - ll1 / ll0
  if (pr2) blocks[[length(blocks) + 1]] <- rders_b_tbl("pseudo_r2", "Sözde R Kare",
    rders_b_df(stat = c("Cox ve Snell", "Nagelkerke", "McFadden"), v = c(cs, nr, mf2)),
    list(list("stat", "", "text"), list("v", "Değer", "number", 3)),
    footnotes = sprintf("Bağ fonksiyonu: %s.", lk$label))

  # ---- Parametre tahminleri ----
  prow <- list(); idx <- 0
  for (j in seq_len(nth)) {
    b <- est[j]; s <- se[j]; w <- (b / s)^2
    prow[[length(prow) + 1]] <- rders_b_df(term = sprintf("[%s = %s]", dv, ylev[j]), b = b, se = s, wald = w, df = 1,
      p = stats::pchisq(w, 1, lower.tail = FALSE), lo = b - zc * s, hi = b + zc * s, expb = NA_real_, `_group` = "Eşik")
  }
  pos <- nth
  for (u in ds$units) {
    if (u$type == "cov") {
      pos <- pos + 1; b <- est[pos]; s <- se[pos]; w <- (b / s)^2
      prow[[length(prow) + 1]] <- rders_b_df(term = u$name, b = b, se = s, wald = w, df = 1, p = stats::pchisq(w, 1, lower.tail = FALSE),
        lo = b - zc * s, hi = b + zc * s, expb = exp(b), `_group` = "Konum")
    } else {
      for (l in seq_along(u$levels)) {
        if (l < length(u$levels)) {
          pos <- pos + 1; b <- est[pos]; s <- se[pos]; w <- (b / s)^2
          prow[[length(prow) + 1]] <- rders_b_df(term = sprintf("[%s = %s]", u$name, u$levels[l]), b = b, se = s, wald = w, df = 1,
            p = stats::pchisq(w, 1, lower.tail = FALSE), lo = b - zc * s, hi = b + zc * s, expb = exp(b), `_group` = "Konum")
        } else {
          prow[[length(prow) + 1]] <- rders_b_df(term = sprintf("[%s = %s]", u$name, u$levels[l]), b = 0, se = NA_real_, wald = NA_real_, df = 0,
            p = NA_real_, lo = NA_real_, hi = NA_real_, expb = NA_real_, `_group` = "Konum")
        }
      }
    }
  }
  pe <- do.call(rbind, prow)
  showexp <- orb && link == "logit"
  spec <- list(list("term", "Terim", "text"), list("b", "Tahmin"), list("se", "S.H."), list("wald", "Wald"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue"),
               list("lo", sprintf("%%%s GA Alt", format(conf))), list("hi", sprintf("%%%s GA Üst", format(conf))))
  if (showexp) spec <- c(spec, list(list("expb", "Exp(B)")))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("parameter_estimates", "Parametre Tahminleri", pe, spec,
    footnotes = c("Bu parametre gereksiz olduğu için sıfıra eşitlendi (son düzey referans).",
                  sprintf("Eşikler θj ve konum parametreleri β: %s(P(Y <= j)) = θj − β'x (SPSS PLUM ile aynı işaret kuralı).", lk$label),
                  if (showexp) "Exp(B): ilgili değişken bir birim arttığında (kategorikte referansa göre) daha yüksek bir kategoride olma odds'unun çarpanı."),
    groups = list(rders_b_grp("", 1), rders_b_grp("", 5), rders_b_grp(sprintf("%%%s Wald Güven Aralığı", format(conf)), 2), if (showexp) rders_b_grp("", 1)))
  blocks[[length(blocks)]]$columnGroups <- Filter(Negate(is.null), blocks[[length(blocks)]]$columnGroups)

  # ---- Paralel çizgiler ----
  par_res <- NULL
  if (plr && p > 0 && K > 2) {
    m2g <- .or_general(X, yi, K, lk, est)
    if (is.finite(m2g) && m2g <= m2l1 + 1e-6) {
      chi_g <- max(0, m2l1 - m2g); dfp <- p * (K - 2)
      par_res <- list(chi = chi_g, df = dfp, p = stats::pchisq(chi_g, dfp, lower.tail = FALSE), m2g = m2g)
      blocks[[length(blocks) + 1]] <- rders_b_tbl("parallel_lines", "Paralel Çizgiler Testi",
        rders_b_df(model = c("Null Hipotez", "Genel"), m2ll = c(m2l1, m2g), chi = c(NA_real_, chi_g), df = c(NA_real_, dfp), p = c(NA_real_, par_res$p)),
        list(list("model", "Model", "text"), list("m2ll", "-2 Log Olabilirlik"), list("chi", "Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")),
        footnotes = "Null hipotez: konum parametreleri tüm bağımlı değişken düzeylerinde aynıdır (paralel çizgiler).")
    } else warnings[[length(warnings) + 1]] <- rders_warning("PARALLEL_FAILED",
      "Paralel çizgiler testi için genel model tahmin edilemedi (SPSS'te de görülebilen bir durum); test atlandı.")
  }

  # ---- APA ve yorum ----
  pm <- if (p) stats::pchisq(chi, p, lower.tail = FALSE) else NA_real_
  apa <- sprintf("Sıralı (%s bağlı) regresyon modeli %s, χ²(%d, N = %d) = %s, %s, Nagelkerke R² = %s.",
    tolower(lk$label), if (is.finite(pm) && pm < .05) "yalnızca eşikli modele göre anlamlı bir iyileşme sağladı" else "yalnızca eşikli modele göre anlamlı bir iyileşme sağlamadı",
    as.integer(p), n, rders_fmt(chi), rders_b_pp(pm), rders_fmt_nolead(nr))
  loc <- pe[pe[["_group"]] == "Konum" & !is.na(pe$se), , drop = FALSE]
  sg <- loc[loc$p < .05, , drop = FALSE]
  if (nrow(sg)) apa <- paste0(apa, " Anlamlı yordayıcılar: ", paste(sprintf("%s (B = %s, SH = %s, Wald χ²(1) = %s, %s%s)", sg$term, rders_fmt_sig(sg$b), rders_fmt_sig(sg$se),
      rders_fmt(sg$wald), rders_b_pp(sg$p), if (showexp) sprintf(", OR = %s", rders_fmt_sig(sg$expb)) else ""), collapse = "; "), ".")
  else if (nrow(loc)) apa <- paste0(apa, " Hiçbir yordayıcı tek başına anlamlı değildi.")
  if (!is.null(par_res)) apa <- paste0(apa, sprintf(" Paralel çizgiler varsayımı %s, χ²(%d) = %s, %s.", if (par_res$p >= .05) "sağlandı" else "sağlanmadı", as.integer(par_res$df), rders_fmt(par_res$chi), rders_b_pp(par_res$p)))
  interp <- sprintf("Bu model, bağımlı değişkenin (%s) sıralı kategorilerini yordayıcılarla açıklar. Model uyum testi %s (χ² = %s, %s). Nagelkerke R² = %s: modelin açıkladığı yaklaşık değişim oranı.",
    dv, if (is.finite(pm) && pm < .05) "anlamlı: yordayıcılar eklenince model eşik-modeline göre iyileşiyor" else "anlamlı değil: yordayıcılar modeli eşik-modeline göre anlamlı biçimde iyileştirmiyor",
    rders_fmt(chi), rders_b_pp(pm), rders_fmt_nolead(nr))
  if (nrow(sg) && showexp) interp <- paste0(interp, " SPSS işaret kuralında pozitif bir B, yordayıcı arttıkça daha yüksek bir kategoride olma olasılığının arttığını gösterir; Exp(B) bu odds'un çarpanıdır: ",
    paste(sprintf("%s için %s", sg$term, rders_fmt_sig(sg$expb)), collapse = "; "), ".")
  else if (nrow(sg)) interp <- paste0(interp, " SPSS işaret kuralında pozitif bir B, yordayıcı arttıkça daha yüksek bir kategoride olma olasılığının arttığını gösterir.")
  if (!is.null(par_res)) interp <- paste0(interp, if (par_res$p >= .05) " Paralel çizgiler testi anlamlı olmadığı için tek bir konum parametresi seti tüm eşikler için kabul edilebilir." else " Paralel çizgiler testi anlamlı: etki, eşikten eşiğe değişiyor olabilir; sıralı modelin varsayımı sorgulanmalı (ör. çok terimli ya da kısmi orantılı odds modeli).")
  if (!is.null(gof_res) && gof_res$df > 0 && gof_res$nz > 0.2 * gof_res$ncell) interp <- paste0(interp, " Not: sürekli yordayıcılarda uyum iyiliği istatistikleri güvenilir değildir (çok sayıda boş hücre).")

  rders_b_finish("ordreg", "Sıralı Regresyon", blocks, .rders_ordreg_code(dv, factors, covs, link, lk, plr), warnings, apa, interp)
}
