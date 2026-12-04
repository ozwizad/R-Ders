# İkili lojistik regresyon (SPSS: Analiz > Regresyon > İkili Lojistik). Sözleşme v0.2.
# Kendi Newton-Raphson (IRLS) uygulamamız; çıktı glm(family = binomial) ile aynıdır.

.lg_ll <- function(eta, y) sum(ifelse(y == 1, stats::plogis(eta, log.p = TRUE), stats::plogis(-eta, log.p = TRUE)))

# X: sabit sütunlu tasarım matrisi. SPSS yakınsama ölçütü (parametre değişimi < .001) ile yineleme sayısı da döner.
.lg_fit <- function(X, y, maxit = 60) {
  k <- ncol(X)
  if (qr(X)$rank < k) return(list(ok = FALSE))          # tam doğrusal bağımlılık
  b <- rep(0, k)
  eta <- as.vector(X %*% b); ll <- .lg_ll(eta, y)
  spss_iter <- NA_integer_; it <- 0; delta <- Inf; conv <- FALSE
  slv <- function(H, g) {
    r <- tryCatch(solve(H, g), error = function(e) NULL)
    if (is.null(r)) r <- tryCatch(solve(H + diag(1e-8 * max(diag(H), 1e-8), nrow(H)), g), error = function(e) NULL)
    r
  }
  repeat {
    it <- it + 1
    p <- stats::plogis(eta); w <- p * (1 - p)
    H <- crossprod(X * w, X); g <- crossprod(X, y - p)
    st <- slv(H, g)
    if (is.null(st) || any(!is.finite(st))) return(list(ok = FALSE))
    st <- as.vector(st); a <- 1
    repeat {                                  # adım yarılama
      nb <- b + a * st; ne <- as.vector(X %*% nb); nl <- .lg_ll(ne, y)
      if (is.finite(nl) && nl >= ll - 1e-10) break
      a <- a / 2; if (a < 1e-6) break
    }
    delta <- max(abs(a * st)); b <- nb; eta <- ne; ll <- nl
    if (is.na(spss_iter) && delta < 0.001) spss_iter <- it
    if (delta < 1e-10) { conv <- TRUE; break }
    if (it >= maxit) break
  }
  p <- stats::plogis(eta); w <- p * (1 - p)
  H <- crossprod(X * w, X)
  Hi <- slv(H, diag(k))
  if (is.null(Hi)) return(list(ok = FALSE))
  V <- Hi
  sep <- !conv || any(p < 1e-9 | p > 1 - 1e-9) || any(sqrt(abs(diag(V))) > 1e3)
  list(ok = TRUE, b = b, V = V, se = sqrt(abs(diag(V))), ll = ll, p = p, iter = if (is.na(spss_iter)) it else spss_iter,
       sep = sep, conv = conv)
}

# Skor testi: mevcut modele (Xcur sabit dahil, olasılıklar p) Xn sütunlarını eklemenin skor istatistiği
.lg_score <- function(Xcur, Xn, y, p) {
  w <- p * (1 - p)
  U <- as.vector(crossprod(Xn, y - p))
  Ixx <- crossprod(Xn * w, Xn); Ixc <- crossprod(Xn * w, Xcur); Icc <- crossprod(Xcur * w, Xcur)
  I <- Ixx - Ixc %*% solve(Icc, t(Ixc))
  s <- tryCatch(as.numeric(t(U) %*% solve(I, U)), error = function(e) NA_real_)
  list(score = s, df = ncol(Xn), p = stats::pchisq(s, ncol(Xn), lower.tail = FALSE))
}

# Hosmer-Lemeshow: SPSS gibi sıralı olasılıklara göre ~eşit büyüklükte gruplar; aynı olasılıklar aynı grupta
.lg_hl <- function(y, p, G = 10) {
  n <- length(y); o <- order(p); ps <- p[o]; ys <- y[o]
  rl <- rle(ps)$lengths; grp_r <- integer(length(rl)); gi <- 1; cum <- 0; gs <- 0
  for (r in seq_along(rl)) {
    repeat {
      if (gi >= G) break
      target <- n * gi / G; over <- cum + rl[r] - target
      if (over <= 0) break
      if (cum - gs == 0) break
      if (over < target - cum) break
      gi <- gi + 1; gs <- cum
    }
    grp_r[r] <- gi; cum <- cum + rl[r]
  }
  grp <- rep(grp_r, rl)
  ug <- sort(unique(grp))
  O1 <- vapply(ug, function(g) sum(ys[grp == g]), 0); Nn <- vapply(ug, function(g) sum(grp == g), 0)
  E1 <- vapply(ug, function(g) sum(ps[grp == g]), 0)
  O0 <- Nn - O1; E0 <- Nn - E1
  chi <- sum((O1 - E1)^2 / (E1 * (1 - E1 / Nn)))
  df <- length(ug) - 2
  list(O0 = O0, E0 = E0, O1 = O1, E1 = E1, N = Nn, chi = chi, df = df,
       p = if (df > 0) stats::pchisq(chi, df, lower.tail = FALSE) else NA_real_)
}

.rders_logreg_code <- function(dv, ivs, cats, method, cutoff, ci, hl, save) {
  vars <- c(dv, ivs)
  code <- c("# İkili lojistik regresyon (SPSS: Analiz > Regresyon > İkili Lojistik)",
    sprintf("d <- na.omit(data[, %s])   # liste bazında eksik değer silme", rders_b_qv(vars)),
    sprintf("d[[%s]] <- factor(d[[%s]])   # ikinci düzey = 1 (olay), SPSS Dependent Variable Encoding", rders_b_q(dv), rders_b_q(dv)))
  for (v in cats) code <- c(code, sprintf("d[[%s]] <- factor(d[[%s]]); contrasts(d[[%s]]) <- contr.treatment(nlevels(d[[%s]]), base = nlevels(d[[%s]]))   # SPSS Indicator: son düzey referans",
    rders_b_q(v), rders_b_q(v), rders_b_q(v), rders_b_q(v), rders_b_q(v)))
  f_txt <- paste0(rders_bt(dv), " ~ ", paste(rders_bt(ivs), collapse = " + "))
  if (method == "enter") {
    code <- c(code, sprintf("model <- glm(%s, data = d, family = binomial)", f_txt))
  } else {
    code <- c(code, sprintf("tam <- glm(%s, data = d, family = binomial)", f_txt),
      "PIN <- 0.05; POUT <- 0.10   # SPSS ölçütleri")
    if (method == "backward") code <- c(code, "model <- tam",
      "repeat {   # Backward (LR): olabilirlik oranı p >= POUT olan en büyük p'li değişkeni çıkar",
      "  cik <- drop1(model, test = \"Chisq\")[-1, , drop = FALSE]",
      "  if (nrow(cik) <= 1 || max(cik[[\"Pr(>Chi)\"]]) < POUT) break",
      "  model <- update(model, as.formula(paste(\". ~ . -\", rownames(cik)[which.max(cik[[\"Pr(>Chi)\"]])])))",
      "}")
    else code <- c(code, sprintf("model <- glm(%s ~ 1, data = d, family = binomial)", rders_bt(dv)),
      "repeat {   # Forward (LR): giriş skor testiyle (Rao), çıkarma olabilirlik oranıyla",
      "  ekle <- add1(model, scope = formula(tam), test = \"Rao\")[-1, , drop = FALSE]",
      "  if (nrow(ekle) == 0 || min(ekle[[\"Pr(>Chi)\"]]) > PIN) break",
      "  model <- update(model, as.formula(paste(\". ~ . +\", rownames(ekle)[which.min(ekle[[\"Pr(>Chi)\"]])])))",
      "  cik <- drop1(model, test = \"Chisq\")[-1, , drop = FALSE]",
      "  if (nrow(cik) > 0 && max(cik[[\"Pr(>Chi)\"]]) >= POUT) model <- update(model, as.formula(paste(\". ~ . -\", rownames(cik)[which.max(cik[[\"Pr(>Chi)\"]])])))",
      "}")
  }
  code <- c(code, "summary(model)                              # B, S.E., z (Wald = z^2), p",
    "cbind(B = coef(model), `Exp(B)` = exp(coef(model)))   # olasılık oranları",
    if (ci) "exp(confint.default(model))                   # Exp(B) için Wald güven aralığı (SPSS ile aynı)",
    "n <- nobs(model)",
    "chi2 <- model$null.deviance - model$deviance          # Omnibus testi: -2LL farkı",
    "pchisq(chi2, model$df.null - model$df.residual, lower.tail = FALSE)   # Sig.",
    "-2 * as.numeric(logLik(model))                        # -2 Log Likelihood",
    "cs <- 1 - exp((model$deviance - model$null.deviance) / n)   # Cox & Snell R²",
    "nr <- cs / (1 - exp(-model$null.deviance / n))              # Nagelkerke R²",
    sprintf("tahmin <- as.integer(fitted(model) > %s)", format(cutoff)),
    "table(Gozlenen = as.integer(model.frame(model)[[1]]) - 1, Tahmin = tahmin)   # Sınıflama tablosu")
  if (hl) code <- c(code, "# Hosmer-Lemeshow (10 grup; SPSS'te eşit olasılıklar aynı grupta tutulur, burada kantil yaklaşımı)",
    "p <- fitted(model); y <- as.integer(model.frame(model)[[1]]) - 1",
    "g <- cut(p, unique(quantile(p, 0:10 / 10)), include.lowest = TRUE)",
    "O <- tapply(y, g, sum); E <- tapply(p, g, sum); N <- as.vector(table(g))",
    "hl <- sum((O - E)^2 / (E * (1 - E / N))); pchisq(hl, nlevels(g) - 2, lower.tail = FALSE)")
  code[!vapply(code, is.null, TRUE)]
}

rders_logreg <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  dv <- rders_b_vars(opts, "dv"); ivs <- rders_b_vars(opts, "ivs")
  if (length(dv) != 1) rders_stop("UNKNOWN", "Tek bir bağımlı değişken seçin.")
  if (!length(ivs)) rders_stop("UNKNOWN", "En az bir ortak değişken (yordayıcı) seçin.")
  if (dv %in% ivs) rders_stop("UNKNOWN", "Bağımlı değişken aynı zamanda yordayıcı olamaz.")
  rders_check_vars(data, c(dv, ivs))
  method <- rders_b_enum(opts, "method", c("enter", "forward", "backward"))
  ci <- rders_b_bool(opts, "ci", TRUE); hl <- rders_b_bool(opts, "hl", TRUE)
  cutoff <- rders_b_num(opts, "cutoff", 0.5)
  if (!is.finite(cutoff) || cutoff <= 0 || cutoff >= 1) rders_stop("BAD_OPTION", "Sınıflama kesim noktası 0 ile 1 arasında olmalı.", message = "invalid cutoff")
  save <- rders_b_multi(opts, "save")
  PIN <- 0.05; POUT <- 0.10

  cc <- rders_b_cc(data, c(dv, ivs))
  if (cc$n == 0) rders_stop("ALL_NA", "Seçilen değişkenlerde eksik olmayan hiç gözlem kalmadı.", fix = "colSums(!is.na(data))", message = "0 (non-NA) cases")
  d <- cc$d; n <- cc$n; warnings <- rders_b_na_warning(cc$removed)

  # bağımlı değişken kodlaması: ilk düzey = 0, ikinci = 1
  yf <- d[[dv]]
  ylev <- if (is.factor(yf)) levels(droplevels(yf)) else as.character(sort(unique(yf)))
  if (length(ylev) != 2) rders_stop("NOT_TWO_LEVELS",
    sprintf("Bağımlı değişken '%s' tam olarak iki düzeyli olmalı; %d düzey bulundu. İkili lojistik regresyon yalnızca iki sonuçlu (ör. evet/hayır) değişkenlerle çalışır.", dv, length(ylev)),
    fix = sprintf("table(data[[\"%s\"]])", dv), message = "dependent variable must be binary")
  y <- as.numeric(as.character(yf) == ylev[2])

  # birimler (değişken başına bir birim; kategorik ise kukla sütunlar, referans = SON düzey)
  Xall <- matrix(0, n, 0); units <- list(); plab <- character(0); cats <- character(0)
  for (v in ivs) {
    x <- d[[v]]
    if (is.character(x) || is.logical(x) || is.factor(x)) {
      fx <- if (is.factor(x)) droplevels(factor(x, ordered = FALSE)) else factor(x)
      L <- levels(fx)
      if (length(L) < 2) rders_stop("UNKNOWN", sprintf("Kategorik değişken '%s' için yalnızca tek düzey var; en az 2 düzey gerekir.", v),
        message = "contrasts can be applied only to factors with 2 or more levels")
      cols <- vapply(L[-length(L)], function(l) as.numeric(fx == l), numeric(n))
      cols <- matrix(cols, n)
      idx <- ncol(Xall) + seq_len(ncol(cols)); Xall <- cbind(Xall, cols)
      pl <- sprintf("%s(%d)", v, seq_len(ncol(cols))); plab <- c(plab, pl)
      units[[length(units) + 1]] <- list(name = v, cols = idx, cat = TRUE, levels = L, labels = pl, freq = as.integer(table(fx)))
      cats <- c(cats, v)
    } else {
      x <- as.numeric(x); idx <- ncol(Xall) + 1; Xall <- cbind(Xall, x); plab <- c(plab, v)
      units[[length(units) + 1]] <- list(name = v, cols = idx, cat = FALSE, labels = v)
    }
  }
  nu <- length(units)
  if (min(table(y)) == 0) rders_stop("NOT_TWO_LEVELS", "Eksik değerler çıkarıldıktan sonra bağımlı değişkenin yalnızca bir düzeyi kaldı.", message = "one class")
  ucols <- function(us) unlist(lapply(units[us], `[[`, "cols"))
  fit_units <- function(us) {
    cols <- ucols(us)
    f <- .lg_fit(cbind(1, Xall[, cols, drop = FALSE]), y)
    if (!f$ok) rders_stop("SINGULAR_FIT", "Bağımsız değişkenler arasında tam doğrusal bağımlılık ya da tam ayrışma var; model tahmin edilemedi. Birbirinin kopyası olan değişkenleri çıkarın.",
      fix = "cor(data[sapply(data, is.numeric)], use = 'complete.obs')", message = "singular fit")
    f$cols <- cols; f$us <- us; f
  }
  if (method %in% c("enter", "backward")) fit_units(seq_len(nu))   # tam model tekil/ayrışık mı?
  f0 <- .lg_fit(matrix(1, n, 1), y); ll0 <- f0$ll

  # ---- adımlar -------------------------------------------------------------------
  steps <- list()
  lr_p <- function(fit_full, us_wo) {            # birim çıkarılırsa olabilirlik oranı p
    fw <- if (length(us_wo)) fit_units(us_wo) else list(ll = ll0)
    chi <- 2 * (fit_full$ll - fw$ll); dfu <- length(fit_full$cols) - length(if (length(us_wo)) fw$cols else integer(0))
    list(chi = chi, df = dfu, p = stats::pchisq(max(chi, 0), dfu, lower.tail = FALSE), ll = fw$ll)
  }
  if (method == "enter") {
    steps[[1]] <- list(us = seq_len(nu), entered = seq_len(nu), removed = integer(0))
  } else if (method == "backward") {
    us <- seq_len(nu); steps[[1]] <- list(us = us, entered = us, removed = integer(0))
    repeat {
      if (length(us) <= 1) break
      ff <- fit_units(us)
      ps <- vapply(seq_along(us), function(i) lr_p(ff, us[-i])$p, 0)
      w <- which.max(ps); if (ps[w] < POUT) break
      rem <- us[w]; us <- us[-w]
      steps[[length(steps) + 1]] <- list(us = us, entered = integer(0), removed = rem)
    }
  } else {
    us <- integer(0); guard <- 0
    repeat {
      guard <- guard + 1; if (guard > 3 * nu + 5) break
      cand <- setdiff(seq_len(nu), us); if (!length(cand)) break
      Xcur <- cbind(1, Xall[, ucols(us), drop = FALSE])
      pcur <- if (length(us)) fit_units(us)$p else f0$p
      sc <- lapply(cand, function(j) tryCatch(.lg_score(Xcur, Xall[, units[[j]]$cols, drop = FALSE], y, pcur), error = function(e) list(p = NA_real_)))
      ps <- vapply(sc, function(s) s$p, 0); if (all(is.na(ps))) break
      w <- which.min(ps); if (ps[w] > PIN) break
      us <- c(us, cand[w])
      steps[[length(steps) + 1]] <- list(us = us, entered = cand[w], removed = integer(0))
      repeat {
        if (length(us) <= 1) break
        ff <- fit_units(us)
        pr <- vapply(seq_along(us), function(i) lr_p(ff, us[-i])$p, 0)
        w2 <- which.max(pr); if (pr[w2] < POUT) break
        rem <- us[w2]; us <- us[-w2]
        steps[[length(steps) + 1]] <- list(us = us, entered = integer(0), removed = rem)
      }
    }
    if (!length(steps)) rders_stop("BAD_OPTION", "Hiçbir değişken giriş ölçütünü (skor testi p <= .05) karşılamadı; model kurulamadı. Enter yöntemini deneyin.", message = "no variables entered")
  }
  nm <- length(steps)

  # ---- her adımın istatistikleri -----------------------------------------------------
  S <- vector("list", nm)
  for (m in seq_len(nm)) {
    st <- steps[[m]]; f <- fit_units(st$us); k <- length(f$cols)
    chi_m <- 2 * (f$ll - ll0)
    prev_ll <- if (m == 1) ll0 else S[[m - 1]]$fit$ll; prev_k <- if (m == 1) 0 else length(S[[m - 1]]$fit$cols)
    chi_s <- 2 * (f$ll - prev_ll); df_s <- k - prev_k
    cs <- 1 - exp((2 / n) * (ll0 - f$ll)); nr <- cs / (1 - exp((2 / n) * ll0))
    pred <- as.numeric(f$p > cutoff)
    tab <- table(factor(y, 0:1), factor(pred, 0:1))
    S[[m]] <- list(fit = f, us = st$us, chi_m = chi_m, chi_s = chi_s, df_s = df_s, k = k, cs = cs, nr = nr,
                   hl = if (hl) .lg_hl(y, f$p) else NULL, tab = tab, m2ll = -2 * f$ll)
    if (f$sep) warnings[[length(warnings) + 1]] <- rders_warning("SEPARATION",
      sprintf("Adım %d: model yakınsamadı ya da tahmin edilen olasılıklar 0/1'e çok yakın. Tam veya yarı tam ayrışma (separation) olabilir; katsayılar ve standart hatalar çok büyük/güvenilmez olabilir. Yordayıcıları ya da kategorileri gözden geçirin.", m))
  }
  fin <- S[[nm]]; ff <- fin$fit

  # ---- tablolar ------------------------------------------------------------------------
  blocks <- list(rders_block_heading(sprintf("İkili Lojistik Regresyon: %s", dv)))
  cp <- rders_b_df(label = c("Analize dahil edilen olgular", "Eksik olgular", "Toplam"), n = c(n, cc$removed, cc$n_total),
                   pct = 100 * c(n, cc$removed, cc$n_total) / cc$n_total, `_group` = "Ağırlıksız Olgular")
  cp <- rbind(cp, rders_b_df(label = c("Seçilmeyen olgular", "Toplam"), n = c(0, cc$n_total), pct = c(0, 100), `_group` = "Ağırlıksız Olgular"))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("case_processing", "Olgu İşlem Özeti", cp,
    list(list("label", "Ağırlıksız Olgular", "text"), list("n", "N", "integer"), list("pct", "Yüzde", "percent", 1)),
    footnotes = "a. Ağırlık etkinse toplam olgu sayısı için sınıflama tablosuna bakın.")
  blocks[[length(blocks) + 1]] <- rders_b_tbl("dv_encoding", "Bağımlı Değişken Kodlaması",
    rders_b_df(orig = ylev, internal = c(0, 1)), list(list("orig", "Özgün Değer", "text"), list("internal", "İç Değer", "integer")))
  if (length(cats)) {
    rows <- list(); mx <- max(vapply(units[vapply(units, `[[`, TRUE, "cat")], function(u) length(u$levels) - 1, 0))
    for (u in units[vapply(units, `[[`, TRUE, "cat")]) {
      m1 <- length(u$levels) - 1
      for (i in seq_along(u$levels)) {
        r <- rders_b_df(level = u$levels[i], freq = u$freq[i], `_group` = u$name)
        for (j in seq_len(mx)) r[[paste0("p", j)]] <- if (j <= m1) as.numeric(i == j) else NA_real_
        rows[[length(rows) + 1]] <- r
      }
    }
    sp <- c(list(list("level", "Kategori", "text"), list("freq", "Frekans", "integer")),
            lapply(seq_len(mx), function(j) list(paste0("p", j), sprintf("(%d)", j), "number", 0)))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("cat_codings", "Kategorik Değişken Kodlamaları", do.call(rbind, rows), sp,
      footnotes = "Referans kategori: son düzey (SPSS 'Indicator' varsayılanı).", groups = list(rders_b_grp("", 2), rders_b_grp("Parametre Kodlaması", mx)))
  }

  class_df <- function(tab, grp = NULL) {
    pc <- c(100 * tab[1, 1] / sum(tab[1, ]), 100 * tab[2, 2] / sum(tab[2, ]), 100 * sum(diag(tab)) / sum(tab))
    df <- rders_b_df(obs = c(ylev, "Toplam Yüzde"), c0 = c(tab[1, 1], tab[2, 1], NA), c1 = c(tab[1, 2], tab[2, 2], NA), pc = pc)
    if (!is.null(grp)) df[["_group"]] <- grp
    df
  }
  class_spec <- list(list("obs", paste0("Gözlenen (", dv, ")"), "text"), list("c0", ylev[1], "integer"),
                     list("c1", ylev[2], "integer"), list("pc", "Doğru Yüzde", "percent", 1))
  class_grp <- list(rders_b_grp("", 1), rders_b_grp(paste0("Tahmin Edilen (", dv, ")"), 2), rders_b_grp("", 1))
  coef_df <- function(S1, grp) {
    f <- S1$fit; rows <- list(); z <- stats::qnorm(0.975)
    for (i in S1$us) {
      u <- units[[i]]; pos <- match(u$cols, f$cols) + 1
      if (u$cat) {
        bc <- f$b[pos]; Vc <- f$V[pos, pos, drop = FALSE]; wd <- as.numeric(t(bc) %*% solve(Vc, bc))
        rows[[length(rows) + 1]] <- rders_b_df(term = u$name, b = NA_real_, se = NA_real_, wald = wd, df = length(pos),
          p = stats::pchisq(wd, length(pos), lower.tail = FALSE), expb = NA_real_, lo = NA_real_, hi = NA_real_, `_group` = grp, `_indent` = 0)
      }
      for (j in seq_along(pos)) {
        b <- f$b[pos[j]]; se <- f$se[pos[j]]; wd <- (b / se)^2
        rows[[length(rows) + 1]] <- rders_b_df(term = plab[u$cols[j]], b = b, se = se, wald = wd, df = 1,
          p = stats::pchisq(wd, 1, lower.tail = FALSE), expb = exp(b), lo = exp(b - z * se), hi = exp(b + z * se), `_group` = grp, `_indent` = if (u$cat) 1 else 0)
      }
    }
    b <- f$b[1]; se <- f$se[1]; wd <- (b / se)^2
    rows[[length(rows) + 1]] <- rders_b_df(term = "Sabit", b = b, se = se, wald = wd, df = 1, p = stats::pchisq(wd, 1, lower.tail = FALSE),
      expb = exp(b), lo = exp(b - z * se), hi = exp(b + z * se), `_group` = grp, `_indent` = 0)
    do.call(rbind, rows)
  }
  coef_spec <- function(withci) {
    s <- list(list("term", "Terim", "text"), list("b", "B"), list("se", "S.H."), list("wald", "Wald"), list("df", "sd", "integer"),
              list("p", "Sig.", "pvalue"), list("expb", "Exp(B)"))
    if (withci) s <- c(s, list(list("lo", "%95 GA Alt"), list("hi", "%95 GA Üst")))
    s
  }

  # Blok 0
  blocks[[length(blocks) + 1]] <- rders_block_heading("Blok 0: Başlangıç Bloğu")
  p0 <- f0$p[1]; pred0 <- as.numeric(f0$p > cutoff); tab0 <- table(factor(y, 0:1), factor(pred0, 0:1))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("classification_0", "Sınıflama Tablosu (Adım 0)", class_df(tab0), class_spec,
    footnotes = c("a. Modelde sabit yer alır.", sprintf("b. Kesim değeri %s", rders_fmt(cutoff, 3))), groups = class_grp)
  b0 <- f0$b[1]; se0 <- f0$se[1]
  blocks[[length(blocks) + 1]] <- rders_b_tbl("vars_in_eq_0", "Denklemdeki Değişkenler (Adım 0)",
    rders_b_df(term = "Sabit", b = b0, se = se0, wald = (b0 / se0)^2, df = 1, p = stats::pchisq((b0 / se0)^2, 1, lower.tail = FALSE), expb = exp(b0)),
    list(list("term", "Terim", "text"), list("b", "B"), list("se", "S.H."), list("wald", "Wald"), list("df", "sd", "integer"),
         list("p", "Sig.", "pvalue"), list("expb", "Exp(B)")))
  not_in <- function(us, p_cur, grp = NULL) {
    Xcur <- cbind(1, Xall[, ucols(us), drop = FALSE]); rows <- list(); cand <- setdiff(seq_len(nu), us)
    if (!length(cand)) return(NULL)
    for (i in cand) {
      u <- units[[i]]; sc <- .lg_score(Xcur, Xall[, u$cols, drop = FALSE], y, p_cur)
      if (u$cat) rows[[length(rows) + 1]] <- rders_b_df(term = u$name, score = sc$score, df = sc$df, p = sc$p, `_indent` = 0)
      if (u$cat && length(u$cols) > 1 || u$cat) for (j in u$cols) {
        s1 <- .lg_score(Xcur, Xall[, j, drop = FALSE], y, p_cur)
        rows[[length(rows) + 1]] <- rders_b_df(term = plab[j], score = s1$score, df = 1, p = s1$p, `_indent` = 1)
      }
      if (!u$cat) rows[[length(rows) + 1]] <- rders_b_df(term = u$name, score = sc$score, df = sc$df, p = sc$p, `_indent` = 0)
    }
    ov <- .lg_score(Xcur, Xall[, ucols(cand), drop = FALSE], y, p_cur)
    rows[[length(rows) + 1]] <- rders_b_df(term = "Genel İstatistikler", score = ov$score, df = ov$df, p = ov$p, `_indent` = 0)
    r <- do.call(rbind, rows); if (!is.null(grp)) r[["_group"]] <- grp; r
  }
  ni0 <- not_in(integer(0), f0$p)
  ni_spec <- list(list("term", "Terim", "text"), list("score", "Skor"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue"))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("vars_not_in_eq_0", "Denklemde Olmayan Değişkenler (Adım 0)", ni0, ni_spec,
    groups = list(rders_b_grp("", 1), rders_b_grp("", 3)))

  # Blok 1
  mname <- switch(method, enter = "Enter", forward = "Forward Stepwise (Olabilirlik Oranı)", backward = "Backward Stepwise (Olabilirlik Oranı)")
  blocks[[length(blocks) + 1]] <- rders_block_heading(sprintf("Blok 1: Yöntem = %s", mname))
  om <- do.call(rbind, lapply(seq_len(nm), function(m) {
    s <- S[[m]]
    rders_b_df(row = c("Adım", "Blok", "Model"), chi = c(s$chi_s, s$chi_m, s$chi_m), df = c(s$df_s, s$k, s$k),
      p = c(stats::pchisq(abs(s$chi_s), abs(s$df_s), lower.tail = FALSE), stats::pchisq(s$chi_m, s$k, lower.tail = FALSE), stats::pchisq(s$chi_m, s$k, lower.tail = FALSE)),
      `_group` = paste("Adım", m))
  }))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("omnibus", "Model Katsayılarının Omnibus Testleri", om,
    list(list("row", "", "text"), list("chi", "Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")))
  msd <- rders_b_df(step = as.character(seq_len(nm)), m2ll = vapply(S, function(s) s$m2ll, 0), cs = vapply(S, function(s) s$cs, 0), nr = vapply(S, function(s) s$nr, 0))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("model_summary", "Model Özeti", msd,
    list(list("step", "Adım", "text"), list("m2ll", "-2 Log Olabilirlik"), list("cs", "Cox & Snell R Kare"), list("nr", "Nagelkerke R Kare")),
    footnotes = sprintf("a. Parametre tahminleri .001'den az değiştiği için tahmin %s numaralı yinelemede sonlandırıldı.",
                        paste(vapply(S, function(s) as.character(s$fit$iter), ""), collapse = " / ")))
  if (hl) {
    hd <- rders_b_df(step = as.character(seq_len(nm)), chi = vapply(S, function(s) s$hl$chi, 0), df = vapply(S, function(s) s$hl$df, 0), p = vapply(S, function(s) s$hl$p, 0))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("hosmer_lemeshow", "Hosmer ve Lemeshow Testi", hd,
      list(list("step", "Adım", "text"), list("chi", "Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")))
    for (m in seq_len(nm)) {
      h <- S[[m]]$hl
      hc <- rders_b_df(g = as.character(seq_along(h$N)), o0 = h$O0, e0 = h$E0, o1 = h$O1, e1 = h$E1, tot = h$N)
      blocks[[length(blocks) + 1]] <- rders_b_tbl(paste0("hl_contingency_", m), sprintf("Hosmer ve Lemeshow Testi İçin Olasılık Tablosu (Adım %d)", m), hc,
        list(list("g", "Grup", "text"), list("o0", "Gözlenen", "integer"), list("e0", "Beklenen", "number", 3), list("o1", "Gözlenen", "integer"),
             list("e1", "Beklenen", "number", 3), list("tot", "Toplam", "integer")),
        groups = list(rders_b_grp("", 1), rders_b_grp(sprintf("%s = %s", dv, ylev[1]), 2), rders_b_grp(sprintf("%s = %s", dv, ylev[2]), 2), rders_b_grp("", 1)))
    }
  }
  cl <- do.call(rbind, lapply(seq_len(nm), function(m) class_df(S[[m]]$tab, paste("Adım", m))))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("classification", "Sınıflama Tablosu", cl, class_spec,
    footnotes = sprintf("a. Kesim değeri %s", rders_fmt(cutoff, 3)), groups = class_grp)
  cf <- do.call(rbind, lapply(seq_len(nm), function(m) coef_df(S[[m]], paste("Adım", m))))
  fnv <- vapply(seq_len(nm), function(m) {
    st <- steps[[m]]
    if (length(st$entered)) sprintf("%s. Adım %d'de girilen değişken(ler): %s.", letters[m], m, paste(vapply(units[st$entered], `[[`, "", "name"), collapse = ", "))
    else sprintf("%s. Adım %d'de çıkarılan değişken: %s.", letters[m], m, paste(vapply(units[st$removed], `[[`, "", "name"), collapse = ", "))
  }, "")
  blocks[[length(blocks) + 1]] <- rders_b_tbl("vars_in_eq", "Denklemdeki Değişkenler", cf, coef_spec(ci), footnotes = fnv,
    groups = if (ci) list(rders_b_grp("", 6), rders_b_grp("Exp(B) için %95 Güven Aralığı", 2)) else NULL)
  if (!ci) { cf <- cf }
  if (method != "enter") {
    mr <- list()
    for (m in seq_len(nm)) {
      s <- S[[m]]
      for (i in s$us) { r <- lr_p(s$fit, setdiff(s$us, i))
        mr[[length(mr) + 1]] <- rders_b_df(term = units[[i]]$name, ll = r$ll, chg = r$chi, df = r$df, p = r$p, `_group` = paste("Adım", m)) }
    }
    blocks[[length(blocks) + 1]] <- rders_b_tbl("model_if_removed", "Terim Çıkarılırsa Model", do.call(rbind, mr),
      list(list("term", "Değişken", "text"), list("ll", "Modelin Log Olabilirliği"), list("chg", "-2 Log Olabilirlikteki Değişim"),
           list("df", "sd", "integer"), list("p", "Değişimin Sig.", "pvalue")))
    nl <- list()
    for (m in seq_len(nm)) { r <- not_in(S[[m]]$us, S[[m]]$fit$p, paste("Adım", m)); if (!is.null(r)) nl[[length(nl) + 1]] <- r }
    if (length(nl)) blocks[[length(blocks) + 1]] <- rders_b_tbl("vars_not_in_eq", "Denklemde Olmayan Değişkenler", do.call(rbind, nl), ni_spec)
  }

  # ---- kaydet ---------------------------------------------------------------------------
  saved <- NULL
  if (length(save)) {
    full <- function(v) { o <- rep(NA_real_, cc$n_total); o[cc$idx] <- v; o }
    cols_ <- list()
    if ("prob" %in% save) cols_[[length(cols_) + 1]] <- rders_b_saved_col("PRE_1", "Tahmin edilen olasılık", full(ff$p))
    if ("group" %in% save) cols_[[length(cols_) + 1]] <- rders_b_saved_col("PGR_1", "Tahmin edilen grup", full(as.numeric(ff$p > cutoff)), "nominal")
    if (length(cols_)) saved <- list(columns = cols_)
  }

  # ---- APA ve yorum -----------------------------------------------------------------------
  pm <- stats::pchisq(fin$chi_m, fin$k, lower.tail = FALSE)
  acc <- 100 * sum(diag(fin$tab)) / n
  cfin <- coef_df(fin, "x"); cfin <- cfin[!is.na(cfin$b) & cfin$term != "Sabit", , drop = FALSE]
  sigm <- cfin[cfin$p < .05, , drop = FALSE]
  apa <- sprintf("Lojistik regresyon modeli %s, χ²(%d, N = %d) = %s, %s, Nagelkerke R² = %s. Model olguların %%%s'ini doğru sınıflandırdı.",
    if (pm < .05) "istatistiksel olarak anlamlıydı" else "istatistiksel olarak anlamlı değildi", as.integer(fin$k), n, rders_fmt(fin$chi_m), rders_b_pp(pm),
    rders_fmt_nolead(fin$nr), rders_fmt(acc, 1))
  if (nrow(sigm)) apa <- paste0(apa, " Anlamlı yordayıcılar: ", paste(sprintf("%s (B = %s, SH = %s, Wald = %s, %s, OR = %s, %%95 GA [%s, %s])",
    sigm$term, rders_fmt_sig(sigm$b), rders_fmt_sig(sigm$se), rders_fmt(sigm$wald), rders_b_pp(sigm$p), rders_fmt_sig(sigm$expb), rders_fmt_sig(sigm$lo), rders_fmt_sig(sigm$hi)), collapse = "; "), ".")
  else apa <- paste0(apa, " Hiçbir yordayıcı tek başına anlamlı değildi.")
  interp <- sprintf("Model, bağımlı değişken (%s = %s olasılığı) için sabit-modele göre %s (χ² = %s, %s). Nagelkerke R² = %s: bu değer, modelin açıkladığı yaklaşık varyans oranını gösterir. Model olguların %%%s'ini doğru sınıflandırıyor.",
    dv, ylev[2], if (pm < .05) "anlamlı bir iyileşme sağlıyor" else "anlamlı bir iyileşme sağlamıyor", rders_fmt(fin$chi_m), rders_b_pp(pm), rders_fmt_nolead(fin$nr), rders_fmt(acc, 1))
  if (nrow(sigm)) {
    one <- vapply(seq_len(nrow(sigm)), function(i) {
      e <- sigm$expb[i]
      sprintf("%s için Exp(B) = %s; yani bu değişken bir birim arttığında (kategorik ise referans kategoriye göre) olayın odds'u yaklaşık %s",
        sigm$term[i], rders_fmt_sig(e),
        if (e >= 1) sprintf("%s katına çıkar", rders_fmt_sig(e))
        else if (e < 0.001) "0.001 katının altına iner (odds'ta %99.9'dan fazla azalma)"
        else sprintf("%s katına düşer (yaklaşık %%%s azalma)", rders_fmt_sig(e), rders_fmt(100 * (1 - e), if (e > 0.99) 1 else 0)))
    }, "")
    interp <- paste0(interp, " Exp(B) olasılık oranıdır (odds ratio): ", paste(one, collapse = "; "), ".")
  }
  if (hl && is.finite(fin$hl$p)) interp <- paste0(interp, sprintf(" Hosmer-Lemeshow testi %s (p %s): %s", if (fin$hl$p > .05) "anlamlı değil" else "anlamlı", rders_fmt_p(fin$hl$p),
    if (fin$hl$p > .05) "model veriye iyi uyuyor." else "model veriye iyi uymuyor olabilir."))
  if (any(vapply(S, function(s) s$fit$sep, TRUE))) interp <- paste0(interp, " Uyarı: ayrışma (separation) belirtisi var; katsayılar güvenilir olmayabilir.")

  rders_b_finish("logreg", "İkili Lojistik Regresyon", blocks, .rders_logreg_code(dv, ivs, cats, method, cutoff, ci, hl, save), warnings, apa, interp, saved)
}
