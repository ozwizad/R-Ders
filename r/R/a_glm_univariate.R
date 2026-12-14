# Tek Değişkenli GLM (SPSS: Analyze > General Linear Model > Univariate)
# Tip III KT: sum-to-zero (contr.sum) kodlama + terim sütunlarını çıkararak (SPSS ile aynı).

.a_rss <- function(X, y, cols) {
  if (!length(cols)) return(list(rss = sum(y^2), rank = 0L))
  f <- stats::lm.fit(X[, cols, drop = FALSE], y); list(rss = sum(f$residuals^2), rank = f$rank)
}

rders_glm_univariate <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    dv <- .a_slot(data, opts, "dv", min = 1, max = 1, numeric = TRUE, label = "Bağımlı Değişken")
    fs <- .a_slot_opt(data, opts, "factors", min = 0, max = 4, label = "Sabit Faktör(ler)")
    rs <- .a_slot_opt(data, opts, "random", min = 0, max = 4, label = "Rasgele Faktör(ler)")
    if (length(fs) + length(rs) < 1) rders_stop("BAD_OPTION", "'Sabit Faktör(ler)' ya da 'Rasgele Faktör(ler)' alanına en az bir değişken seçmelisiniz.", message = "need a factor")
    if (length(fs) + length(rs) > 5) rders_stop("BAD_OPTION", "Sabit ve rasgele faktörler toplamda en çok 5 olabilir.", message = "too many factors")
    nfix <- length(fs); fs <- c(fs, rs); isr <- c(rep(FALSE, nfix), rep(TRUE, length(rs))); any_rand <- length(rs) > 0
    cv <- .a_slot_opt(data, opts, "covariates", min = 0, max = 10, numeric = TRUE, label = "Ortak Değişken(ler)")
    sst_type <- .a_enum(opts, "ss_type", "3", c("1", "2", "3")); inter <- .a_bool(opts, "interactions", TRUE)
    do_desc <- .a_bool(opts, "descriptives", TRUE); do_eff <- .a_bool(opts, "effect", TRUE); do_lev <- .a_bool(opts, "homogeneity", TRUE)
    do_em <- .a_bool(opts, "emmeans", FALSE); ph <- .a_multi(opts, "posthoc", character(), c("tukey", "bonferroni", "scheffe", "lsd", "snk"))
    emc <- .a_enum(opts, "emmeans_compare", "none", c("none", "lsd", "bonferroni", "sidak")); do_prof <- .a_bool(opts, "profile_plot", FALSE)
    if (anyDuplicated(c(dv, fs, cv))) rders_stop("BAD_OPTION", "Bir değişken yalnızca bir alana (bağımlı, faktör veya ortak değişken) konabilir.", message = "duplicate variables")
    ctx <- .a_ctx()
    if (any_rand && sst_type != "3") { .a_warn(ctx, "SS_TYPE_III_FORCED", "Rasgele faktörlü modellerde beklenen kareler ortalamaları Tip III kareler toplamına göre hesaplanır; Tip III kullanıldı."); sst_type <- "3" }
    vars <- c(dv, fs, cv); cc <- .a_cc(data, vars); .a_na_warn(ctx, sum(!cc), "GLM (liste bazında dışlama)")
    d <- data[cc, , drop = FALSE]; N <- nrow(d)
    nf <- length(fs); nc <- length(cv)
    y <- d[[dv]]
    wd <- data.frame(y = y)                              # güvenli adlı çalışma verisi (adlar asla parse edilmez)
    flev <- list()
    for (i in seq_len(nf)) { f <- .a_factor(d[[fs[i]]]); wd[[paste0("f", i)]] <- f; flev[[i]] <- levels(f)
      if (nlevels(f) < 2) rders_stop("TOO_FEW_OBS", sprintf("'%s' faktörünün (eksik veri çıkarıldıktan sonra) en az 2 düzeyi olmalı.", fs[i]), fix = sprintf("table(data[[%s]])", .a_q(fs[i])), message = "factor needs 2 levels") }
    for (j in seq_len(nc)) wd[[paste0("c", j)]] <- d[[cv[j]]]
    fn <- paste0("f", seq_len(nf)); cn <- if (nc) paste0("c", seq_len(nc)) else character()
    terms_f <- fn
    if (inter && nf >= 2) for (m in 2:nf) terms_f <- c(terms_f, apply(utils::combn(fn, m), 2, paste, collapse = ":"))
    tl <- c(cn, terms_f)                                 # SPSS sırası: ortak değişkenler, faktörler, etkileşimler
    disp <- function(t) { parts <- strsplit(t, ":")[[1]]; paste(vapply(parts, function(p) if (substr(p, 1, 1) == "f") fs[as.integer(substring(p, 2))] else cv[as.integer(substring(p, 2))], ""), collapse = " * ") }
    if (N < length(tl) + 3) rders_stop("TOO_FEW_OBS", "Model için gözlem sayısı yetersiz.", message = "not enough observations")
    carg <- setNames(rep(list("contr.sum"), nf), fn)
    rhs <- stats::reformulate(tl)
    X <- stats::model.matrix(rhs, wd, contrasts.arg = carg); asg <- attr(X, "assign")   # 0 = kesişim
    fullfit <- stats::lm.fit(X, y); rk <- fullfit$rank; sse <- sum(fullfit$residuals^2); dfe <- N - rk
    if (dfe < 1) rders_stop("TOO_FEW_OBS", "Hata serbestlik derecesi 0: model gözlem sayısına göre çok karmaşık (her hücrede tek gözlem olabilir).", message = "no residual df")
    if (stats::var(y) == 0) rders_stop("TOO_FEW_OBS", sprintf("'%s' bağımlı değişkeni sabit (varyansı sıfır); model kurulamaz.", dv), fix = sprintf("sd(data[[%s]], na.rm = TRUE)", .a_q(dv)), message = "zero variance")
    mse <- sse / dfe; sstc <- sum((y - mean(y))^2); ssm <- sstc - sse
    colsOf <- function(idx) which(asg %in% idx)
    nterm <- length(tl); ss <- numeric(nterm); dft <- numeric(nterm)
    varsof <- lapply(tl, function(t) strsplit(t, ":")[[1]])
    if (sst_type == "3") {
      for (t in seq_len(nterm)) { w <- .a_rss(X, y, colsOf(setdiff(c(0, seq_len(nterm)), t))); ss[t] <- w$rss - sse; dft[t] <- rk - w$rank }
      int_ss <- .a_rss(X, y, colsOf(seq_len(nterm)))$rss - sse
    } else if (sst_type == "2") {
      for (t in seq_len(nterm)) {
        contains <- vapply(seq_len(nterm), function(u) all(varsof[[t]] %in% varsof[[u]]), TRUE)   # t'yi içeren terimler (t dahil)
        a <- .a_rss(X, y, colsOf(c(0, which(!contains)))); b <- .a_rss(X, y, colsOf(c(0, which(!contains), t)))
        ss[t] <- a$rss - b$rss; dft[t] <- b$rank - a$rank }
      int_ss <- .a_rss(X, y, colsOf(seq_len(nterm)))$rss - sse
    } else {
      prev <- 0; for (t in seq_len(nterm)) { a <- .a_rss(X, y, colsOf(prev)); b <- .a_rss(X, y, colsOf(c(prev, t))); ss[t] <- a$rss - b$rss; dft[t] <- b$rank - a$rank; prev <- c(prev, t) }
      int_ss <- N * mean(y)^2
    }
    ms <- ifelse(dft > 0, ss / dft, NA_real_); Fv <- ms / mse; pv <- ifelse(dft > 0, stats::pf(Fv, dft, dfe, lower.tail = FALSE), NA_real_)
    peta <- ss / (ss + sse)
    r2 <- ssm / sstc; adj <- 1 - (sse / dfe) / (sstc / (N - 1))
    int_df <- 1; int_F <- int_ss / mse; int_p <- stats::pf(int_F, 1, dfe, lower.tail = FALSE)
    tname <- c("1" = "I", "2" = "II", "3" = "III")[[sst_type]]
    .a_heading(ctx, paste0("Tek Değişkenli Genel Doğrusal Model: ", dv))
    # --- denekler arası faktörler
    brow <- list()
    for (i in seq_len(nf)) { tb <- table(wd[[fn[i]]]); for (l in names(tb)) brow[[length(brow) + 1L]] <- list(factor = if (l == names(tb)[1]) fs[i] else "", level = l, n = as.integer(tb[[l]])) }
    .a_table(ctx, "glm_factors", "Denekler Arası Faktörler", brow, list(.a_c("factor", "Faktör", "text"), .a_c("level", "Düzey", "text"), .a_c("n", "N", "integer")))
    # --- betimsel
    if (do_desc) {
      cell <- function(idx) { yy <- y[idx]; list(mean = mean(yy), sd = if (length(yy) > 1) sd(yy) else NA_real_, n = length(yy)) }
      rows <- list(); key <- do.call(paste, c(lapply(fn, function(f) as.character(wd[[f]])), sep = "\r"))
      mkrow <- function(lab, idx, bold = FALSE) { r <- c(setNames(as.list(lab), paste0("l", seq_len(nf))), cell(idx)); if (bold) r[["_bold"]] <- TRUE; r }
      for (a in flev[[1]]) {
        ia <- which(wd$f1 == a)
        if (!length(ia)) next
        if (nf == 1) { rows[[length(rows) + 1L]] <- mkrow(a, ia); next }
        rest <- unique(do.call(paste, c(lapply(fn[-1], function(f) as.character(wd[[f]][ia])), sep = "\r")))
        combos <- unique(as.data.frame(lapply(fn[-1], function(f) as.character(wd[[f]][ia])), stringsAsFactors = FALSE))
        names(combos) <- fn[-1]
        for (r in seq_len(nrow(combos))) { sel <- ia[Reduce(`&`, lapply(fn[-1], function(f) as.character(wd[[f]][ia]) == combos[[f]][r]))]
          rows[[length(rows) + 1L]] <- mkrow(c(a, unlist(combos[r, ])), sel) }
        rows[[length(rows) + 1L]] <- mkrow(c(a, "Toplam", rep("", nf - 2)), ia, TRUE)
      }
      rows[[length(rows) + 1L]] <- mkrow(c("Toplam", rep("", nf - 1)), seq_len(N), TRUE)
      .a_table(ctx, "glm_desc", paste0("Betimsel İstatistikler (bağımlı değişken: ", dv, ")"), rows,
               c(lapply(seq_len(nf), function(i) .a_c(paste0("l", i), fs[i], "text")), list(.a_c("mean", "Ortalama"), .a_c("sd", "Std. sapma"), .a_c("n", "N", "integer"))))
    }
    # --- Levene
    items <- list(); lev_p <- NA
    if (do_lev) {
      cellf <- droplevels(interaction(wd[fn], drop = TRUE))
      if (nlevels(cellf) >= 2 && N - nlevels(cellf) >= 1) {
        l1 <- .a_levene(y, cellf, "mean"); l2 <- .a_levene(y, cellf, "median"); l3 <- .a_levene(y, cellf, "trimmed"); lev_p <- l1$p
        rows <- list(list(src = "Ortalamaya dayalı", f = l1$F, df1 = l1$df1, df2 = l1$df2, p = l1$p), list(src = "Medyana dayalı", f = l2$F, df1 = l2$df1, df2 = l2$df2, p = l2$p),
                     list(src = "Medyana dayalı ve düzeltilmiş sd ile", f = l2$F, df1 = l2$df1, df2 = l2$df2adj, p = l2$padj), list(src = "Budanmış ortalamaya dayalı", f = l3$F, df1 = l3$df1, df2 = l3$df2, p = l3$p))
        .a_table(ctx, "glm_levene", "Hata Varyanslarının Eşitliği için Levene Testi (a)", rows,
          list(.a_c("src", "", "text"), .a_c("f", "Levene istatistiği", "number", 3, italic = TRUE), .a_c("df1", "sd1", "integer"), .a_c("df2", "sd2", "number", 3), .a_c("p", "Sig.", "pvalue", bounded = TRUE)),
          footnotes = c("Bağımlı değişkenin hata varyansının gruplar arasında eşit olduğu boş hipotezini sınar.", paste0("a. Tasarım: Kesişim + ", paste(vapply(tl, disp, ""), collapse = " + "))))
        items[[1]] <- .a_item("Hata varyanslarının eşitliği (Levene)", l1$F, l1$p, l1$p >= .05, if (l1$p >= .05) "Varyanslar homojen varsayılabilir." else "Varyanslar homojen değil; sonuçları temkinli yorumlayın (daha dengeli gruplar ya da dönüşüm düşünün).")
      }
    }
    dfd <- rep(dfe, nterm)
    if (any_rand) {
      # --- rasgele faktörlü model: EMS ve uygun paydalar (gerekirse Satterthwaite birleşik hata)
      rt <- vapply(varsof, function(vs) any(vs %in% fn[isr]), TRUE)
      Hf <- .a_proj(X); Zs <- lapply(which(rt), function(t) .a_cellZ(wd, varsof[[t]])); nR <- length(Zs)
      ssA <- dfA <- numeric(nterm + 1L); Cm <- matrix(0, nterm + 1L, nR)
      for (t in 0:nterm) { A <- Hf - .a_proj(X[, asg != t, drop = FALSE]); ssA[t + 1L] <- sum(y * (A %*% y)); dfA[t + 1L] <- round(sum(diag(A)))
        if (dfA[t + 1L] > 0) Cm[t + 1L, ] <- .a_ems_coef(A, Zs) / dfA[t + 1L] }
      msA <- ifelse(dfA > 0, ssA / dfA, NA_real_); srcn <- c("Kesişim", vapply(tl, disp, ""))
      rpos <- which(rt)                                              # rasgele terim indeksleri (1..nterm)
      candM <- cbind(vapply(rpos, function(m) c(Cm[m + 1L, ], 1), numeric(nR + 1L)), c(rep(0, nR), 1))
      cmsv <- c(msA[rpos + 1L], mse); cdf <- c(dfA[rpos + 1L], dfe); cnm <- c(srcn[rpos + 1L], "Error")
      res <- list(); letters_used <- character()
      for (t in 0:nterm) {
        tgt <- c(Cm[t + 1L, ], 1); excl <- integer()
        if (t > 0 && rt[t]) { tgt[match(t, rpos)] <- 0; excl <- match(t, rpos) }
        ok <- setdiff(seq_len(ncol(candM)), excl)
        w <- .a_solve_den(tgt, candM[, ok, drop = FALSE]); wfull <- numeric(ncol(candM))
        if (is.null(w)) { .a_warn(ctx, "NO_EXACT_DENOMINATOR", sprintf("'%s' için tam uygun bir payda bulunamadı; Hata kareler ortalaması kullanıldı.", srcn[t + 1L])); wfull[ncol(candM)] <- 1 } else wfull[ok] <- w
        Dm <- sum(wfull * cmsv); dD <- if (Dm > 0) Dm^2 / sum(ifelse(wfull == 0, 0, (wfull * cmsv)^2 / cdf)) else NA_real_
        Ft <- msA[t + 1L] / Dm
        res[[t + 1L]] <- list(D = Dm, dfD = dD, F = if (is.finite(Ft) && Dm > 0) Ft else NA_real_, expr = .a_ms_expr(wfull, cnm)) }
      exprs <- unique(vapply(res, function(r) r$expr, "")); lett <- letters[seq_along(exprs)]
      rows <- list()
      for (t in 0:nterm) { r <- res[[t + 1L]]; lt <- lett[match(r$expr, exprs)]; pF <- if (is.na(r$F) || dfA[t + 1L] < 1) NA_real_ else stats::pf(r$F, dfA[t + 1L], r$dfD, lower.tail = FALSE)
        if (t > 0) { Fv[t] <- r$F; pv[t] <- pF; dfd[t] <- r$dfD; peta[t] <- ssA[t + 1L] / (ssA[t + 1L] + r$D * r$dfD) }
        rows[[length(rows) + 1L]] <- list(src = srcn[t + 1L], kind = "Hipotez", ss = ssA[t + 1L], df = dfA[t + 1L], ms = msA[t + 1L], f = r$F, p = pF,
                                          peta = ssA[t + 1L] / (ssA[t + 1L] + r$D * r$dfD), `_group` = srcn[t + 1L])
        rows[[length(rows) + 1L]] <- list(src = srcn[t + 1L], kind = sprintf("Hata (%s)", lt), ss = r$D * r$dfD, df = r$dfD, ms = r$D, f = NA_real_, p = NA_real_, peta = NA_real_, `_group` = srcn[t + 1L]) }
      cols <- list(.a_c("src", "Kaynak", "text"), .a_c("kind", "", "text"), .a_c("ss", "Tip III kareler toplamı", "number", 3), .a_c("df", "sd", "number", 3), .a_c("ms", "Kareler ortalaması", "number", 3),
                   .a_c("f", "F", "number", 3, italic = TRUE), .a_c("p", "Sig.", "pvalue", bounded = TRUE))
      if (do_eff) cols <- c(cols, list(.a_c("peta", "Kısmi eta kare", "number", 3, bounded = TRUE)))
      .a_table(ctx, "glm_tests", paste0("Denekler Arası Etkilerin Testleri (bağımlı değişken: ", dv, ")"), rows, cols,
               footnotes = c(sprintf("%s. %s", lett, exprs), "Her etki, beklenen kareler ortalamasına uygun hata terimiyle sınanır; birleşik hata teriminde serbestlik derecesi Satterthwaite yaklaşımıyla (kesirli) hesaplanır."))
      erows <- list()
      for (t in 0:nterm) { r <- list(src = srcn[t + 1L], quad = if (t == 0) "Kesişim" else if (rt[t]) "" else srcn[t + 1L])
        for (jj in seq_len(nR)) r[[paste0("c", jj)]] <- if (dfA[t + 1L] < 1) NA_real_ else Cm[t + 1L, jj]; r$ce <- 1; erows[[length(erows) + 1L]] <- r }
      r <- list(src = "Hata", quad = ""); for (jj in seq_len(nR)) r[[paste0("c", jj)]] <- 0; r$ce <- 1; erows[[length(erows) + 1L]] <- r
      .a_table(ctx, "glm_ems", "Beklenen Kareler Ortalamaları (Tip III)", erows,
               c(list(.a_c("src", "Kaynak", "text")), lapply(seq_len(nR), function(jj) .a_c(paste0("c", jj), sprintf("Var(%s)", srcn[rpos[jj] + 1L]), "number", 3)), list(.a_c("ce", "Var(Error)", "number", 3), .a_c("quad", "Karesel terim", "text"))),
               groups = list(.a_gm("", 1), .a_gm("Beklenen kareler ortalaması: varyans bileşeni katsayıları", nR + 1L), .a_gm("", 1)),
               footnotes = "E(KO) = Σ katsayı × varyans bileşeni + karesel terim (sabit etkiler); bir etkinin sınanması için payda, E(KO)'nun sıfır hipotezi altında eşleştiği KO birleşimidir.")
    } else {
    # --- Denekler arası etkilerin testleri
    mk <- function(src, ss_, df_, ms_, f_, p_, pe_, bold = FALSE) { r <- list(src = src, ss = ss_, df = df_, ms = ms_, f = f_, p = p_, peta = pe_); if (bold) r[["_bold"]] <- TRUE; r }
    rows <- list(mk("Düzeltilmiş model (a)", ssm, rk - 1, ssm / (rk - 1), (ssm / (rk - 1)) / mse, stats::pf((ssm / (rk - 1)) / mse, rk - 1, dfe, lower.tail = FALSE), ssm / (ssm + sse)),
                 mk("Kesişim", int_ss, int_df, int_ss, int_F, int_p, int_ss / (int_ss + sse)))
    for (t in seq_len(nterm)) rows[[length(rows) + 1L]] <- mk(disp(tl[t]), ss[t], dft[t], ms[t], Fv[t], pv[t], peta[t])
    rows <- c(rows, list(mk("Hata", sse, dfe, mse, NA_real_, NA_real_, NA_real_), mk("Toplam", sum(y^2), N, NA_real_, NA_real_, NA_real_, NA_real_, TRUE), mk("Düzeltilmiş toplam", sstc, N - 1, NA_real_, NA_real_, NA_real_, NA_real_, TRUE)))
    cols <- list(.a_c("src", "Kaynak", "text"), .a_c("ss", paste0("Tip ", tname, " kareler toplamı"), "number", 3), .a_c("df", "sd", "integer"), .a_c("ms", "Kareler ortalaması", "number", 3),
                 .a_c("f", "F", "number", 3, italic = TRUE), .a_c("p", "Sig.", "pvalue", bounded = TRUE))
    if (do_eff) cols <- c(cols, list(.a_c("peta", "Kısmi eta kare", "number", 3, bounded = TRUE)))
    .a_table(ctx, "glm_tests", paste0("Denekler Arası Etkilerin Testleri (bağımlı değişken: ", dv, ")"), rows, cols,
             footnotes = c(sprintf("a. R kare = %s (Düzeltilmiş R kare = %s)", .a_fmtb(r2, 3), .a_fmtb(adj, 3)),
                           if (sst_type == "1") "Tip I (sıralı) kareler toplamı: terimler tabloda göründükleri sırayla modele girer (ortak değişkenler önce)."))
    }
    .a_assump(ctx, items)

    # --- kestirilmiş marjinal ortalamalar
    piv <- fullfit$qr$pivot[seq_len(rk)]; Xs <- X[, piv, drop = FALSE]; XtXi <- tryCatch(solve(crossprod(Xs)), error = function(e) NULL)
    bs <- fullfit$coefficients[piv]
    cmeans <- if (nc) vapply(cn, function(c) mean(wd[[c]]), 0) else numeric()
    grid <- do.call(expand.grid, c(setNames(lapply(seq_len(nf), function(i) factor(flev[[i]], levels = flev[[i]])), fn), list(KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)))
    for (j in seq_along(cn)) grid[[cn[j]]] <- cmeans[[j]]
    Xg <- stats::model.matrix(rhs, grid, contrasts.arg = carg)
    emm <- function(fvars) {   # fvars: faktör anahtarları (ör. c("f1","f2"))
      combos <- do.call(expand.grid, c(setNames(lapply(fvars, function(f) flev[[as.integer(substring(f, 2))]]), fvars), list(KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)))
      out <- lapply(seq_len(nrow(combos)), function(r) {
        sel <- Reduce(`&`, lapply(fvars, function(f) as.character(grid[[f]]) == combos[[f]][r]))
        L <- colMeans(Xg[sel, piv, drop = FALSE]); est <- sum(L * bs); se <- sqrt(mse * as.numeric(t(L) %*% XtXi %*% L))
        tc <- stats::qt(.975, dfe); c(est, se, est - tc * se, est + tc * se) })
      cbind(combos, as.data.frame(do.call(rbind, out), row.names = NULL))
    }
    if (do_em && !is.null(XtXi)) {
      for (tm in terms_f[!vapply(strsplit(terms_f, ":"), function(v) any(v %in% fn[isr]), TRUE)]) { fv_ <- strsplit(tm, ":")[[1]]; e <- emm(fv_); names(e)[length(fv_) + 1:4] <- c("mean", "se", "lo", "hi")
        rows <- lapply(seq_len(nrow(e)), function(r) c(setNames(as.list(vapply(fv_, function(f) as.character(e[[f]][r]), "")), paste0("l", seq_along(fv_))), list(mean = e$mean[r], se = e$se[r], lo = e$lo[r], hi = e$hi[r])))
        .a_table(ctx, paste0("glm_emm_", gsub(":", "_", tm)), paste0("Kestirilmiş Marjinal Ortalamalar: ", disp(tm)), rows,
          c(lapply(seq_along(fv_), function(i) .a_c(paste0("l", i), fs[as.integer(substring(fv_[i], 2))], "text")), list(.a_c("mean", "Ortalama", "number", 3), .a_c("se", "Std. Hata", "number", 3), .a_c("lo", "%95 GA alt", "number", 3), .a_c("hi", "%95 GA üst", "number", 3))),
          footnotes = c(paste0("Bağımlı değişken: ", dv), if (nc) paste0("Modelde yer alan ortak değişkenler şu değerlerde değerlendirilmiştir: ", paste(sprintf("%s = %s", cv, .a_fmt(cmeans, 3)), collapse = ", "))))
      }
    }
    # --- post hoc
    if (emc != "none" && !is.null(XtXi)) for (i in which(!isr)) {
      lev <- flev[[i]]; kk <- length(lev); if (kk < 2) next
      Ls <- lapply(lev, function(l) colMeans(Xg[as.character(grid[[fn[i]]]) == l, piv, drop = FALSE])); mp <- kk * (kk - 1) / 2
      ac <- switch(emc, lsd = .05, bonferroni = .05 / mp, sidak = 1 - (1 - .05)^(1 / mp)); tcc <- stats::qt(1 - ac / 2, dfe); prow <- list()
      for (a in seq_len(kk)) for (b2 in seq_len(kk)) if (a != b2) { dl <- Ls[[a]] - Ls[[b2]]; dif <- sum(dl * bs); se <- sqrt(mse * as.numeric(t(dl) %*% XtXi %*% dl))
        pr <- 2 * stats::pt(-abs(dif / se), dfe); pa <- switch(emc, lsd = pr, bonferroni = min(1, pr * mp), sidak = 1 - (1 - pr)^mp)
        prow[[length(prow) + 1L]] <- list(i = lev[a], j = lev[b2], diff = .a_cell(dif, if (pa < .05) "*" else ""), se = se, p = pa, lo = dif - tcc * se, hi = dif + tcc * se, `_group` = fs[i]) }
      .a_table(ctx, paste0("glm_pair_f", i), paste0("İkili Karşılaştırmalar (kestirilmiş marjinal ortalamalara dayalı): ", fs[i]), prow,
        list(.a_c("i", "(I)", "text"), .a_c("j", "(J)", "text"), .a_c("diff", "Ortalama Fark (I-J)", "number", 3), .a_c("se", "Std. Hata", "number", 3), .a_c("p", "Sig. (b)", "pvalue", bounded = TRUE), .a_c("lo", "Alt sınır (b)", "number", 3), .a_c("hi", "Üst sınır (b)", "number", 3)),
        groups = list(.a_gm("", 5), .a_gm("Fark için %95 GA (b)", 2)),
        footnotes = c("*. Ortalama farkı .05 düzeyinde anlamlıdır.", paste0("b. Çoklu karşılaştırma düzeltmesi: ", c(lsd = "En küçük anlamlı fark (düzeltmesiz)", bonferroni = "Bonferroni", sidak = "Šidák")[[emc]], "."),
                      "Farklar ve standart hatalar, modelin kestirilmiş marjinal ortalamalarından (L·β kontrastları) hesaplanmıştır; eksik hücreli (BIBD) tasarımlarda düzeltilmiş ortalamaları kullanır."))
    }
    for (i in which(!isr)) for (m in ph) {
      lev <- flev[[i]]
      if (length(lev) < 3) { if (m == ph[1]) .a_warn(ctx, "POSTHOC_SKIPPED", sprintf("'%s' faktörünün 3'ten az düzeyi var; post hoc testi yapılmadı (SPSS de yapmaz).", fs[i])); next }
      mm <- as.numeric(tapply(y, wd[[fn[i]]], mean)); nn <- as.numeric(table(wd[[fn[i]]]))
      if (m == "snk") { .a_subsets_table(ctx, paste0("glm_subsets_snk_f", i), .a_subsets("snk", lev, mm, nn, mse, dfe), fs[i], dv, mse); next }
      p_ <- .a_posthoc(m, lev, mm, nn, mse, dfe)
      if (m == "tukey") .a_subsets_table(ctx, paste0("glm_subsets_f", i), .a_subsets("tukey", lev, mm, nn, mse, dfe), fs[i], dv, mse)
      .a_ph_table(ctx, paste0("glm_ph_", m, "_f", i), m, paste0(dv, " / ", fs[i]), p_, extra_note = sprintf("Gözlenen ortalamalara dayalıdır. Hata terimi Ortalama Kare(Hata) = %s.", .a_fmt(mse, 3)))
    }
    # --- profil grafiği
    if (do_prof && !is.null(XtXi)) {
      e <- if (nf >= 2) emm(c("f1", "f2")) else emm("f1")
      if (nf > 2) .a_warn(ctx, "PROFILE_FIRST_TWO", "Profil grafiği ilk iki faktör için çizildi; diğer faktörler üzerinden ortalama alındı.")
      ser <- if (nf >= 2) lapply(flev[[2]], function(l2) list(name = l2, values = rders_arr(e[[length(e) - 3]][e$f2 == l2]))) else list(list(name = dv, values = rders_arr(e[[2]])))
      .a_plot(ctx, "glm_profile", paste0("Kestirilmiş Marjinal Ortalamalar: ", dv), "line", list(categories = I(flev[[1]]), series = ser), fs[1], dv)
    }
    # --- APA ve yorum
    ap <- character(); ip <- character()
    for (t in seq_len(nterm)) { if (dft[t] < 1) next
      nm <- disp(tl[t]); isint <- grepl(":", tl[t]); sig <- pv[t] < .05
      ap <- c(ap, sprintf("%s %s %s, F(%d, %s) = %s, %s, ηp² = %s", nm, if (isint) "etkileşimi" else "ana etkisi", if (sig) "anlamlıydı" else "anlamlı değildi", as.integer(dft[t]), if (abs(dfd[t] - round(dfd[t])) < 1e-9) format(round(dfd[t])) else .a_fmt(dfd[t], 2), .a_fmt(Fv[t]), .a_p(pv[t]), .a_fmtb(peta[t])))
      ip <- c(ip, sprintf("%s: %s (F = %s, p %s). Kısmi eta kare = %s (%s etki).", nm, if (sig) "istatistiksel olarak anlamlı etki" else "anlamlı etki yok", .a_fmt(Fv[t]), .a_pt(pv[t]), .a_fmtb(peta[t]), .a_eta_word(peta[t]))) }
    ap <- paste0(paste(ap, collapse = "; "), if (any_rand) "." else sprintf(". Model toplam varyansın %%%s'ini açıkladı (R² = %s).", .a_fmt(100 * r2, 1), .a_fmtb(r2, 3)))
    if (any(grepl(":", tl) & pv < .05, na.rm = TRUE)) ip <- c(ip, "Anlamlı bir etkileşim var: bir faktörün etkisi diğer faktörün düzeyine göre değişiyor; ana etkileri tek başına yorumlamak yanıltıcı olabilir, profil grafiğine bakın.")
    if (!is.na(lev_p) && lev_p < .05) ip <- c(ip, sprintf("Uyarı: Levene testi hata varyanslarının eşit olmadığını gösteriyor (p %s); F testleri bu durumda, özellikle gruplar dengesizse, güvenilir olmayabilir.", .a_pt(lev_p)))
    if (any_rand) ip <- c(ip, "Rasgele faktörlü modelde her etki kendi beklenen kareler ortalamasına uygun hata terimiyle sınanır (Beklenen Kareler Ortalamaları tablosu); rasgele bir etkinin anlamlı çıkması, o etkiden kaynaklanan varyans bileşeninin sıfırdan büyük olduğu anlamına gelir (büyüklüğü için Varyans Bileşenleri analizini kullanın).")
    if (!any_rand) ip <- c(ip, sprintf("Model R² = %s (düzeltilmiş R² = %s): bağımlı değişkendeki değişkenliğin yaklaşık %%%s'i modelle açıklanıyor.", .a_fmtb(r2, 3), .a_fmtb(adj, 3), .a_fmt(100 * r2, 1)))
    .a_text(ctx, "apa", ap); .a_text(ctx, "interpretation", ip)
    ctx$code <- c("# Tek değişkenli GLM / faktöriyel ANOVA (SPSS: Analiz > Genel Doğrusal Model > Tek Değişkenli)",
      "# Çalışma verisi: eksik gözlemler çıkarılır (liste bazında), kısa adlar kullanılır",
      sprintf("tam <- data[complete.cases(data[%s]), ]", .a_vec(vars)),
      sprintf("wd <- data.frame(y = tam[[%s]])   # y = %s", .a_q(dv), dv),
      unlist(lapply(seq_len(nf), function(i) sprintf("wd$f%d <- factor(tam[[%s]])   # f%d = %s", i, .a_q(fs[i]), i, fs[i]))),
      unlist(lapply(seq_len(nc), function(j) sprintf("wd$c%d <- tam[[%s]]   # c%d = %s", j, .a_q(cv[j]), j, cv[j]))),
      "# SPSS ile aynı sonuç için sum-to-zero kodlama (Tip III KT için gerekli)",
      "options(contrasts = c(\"contr.sum\", \"contr.poly\"))",
      sprintf("fit <- lm(y ~ %s, data = wd)", paste(tl, collapse = " + ")),
      switch(sst_type, "3" = c("drop1(fit, scope = ~ ., test = \"F\")   # Tip III kareler toplamı", "# (alternatif: car::Anova(fit, type = 3))"),
             "2" = "# Tip II: car::Anova(fit, type = 2)   (paket gerektirir)", "1" = "anova(fit)   # Tip I (sıralı) kareler toplamı"),
      "summary(fit)$r.squared; summary(fit)$adj.r.squared",
      if (do_lev) "z <- abs(wd$y - ave(wd$y, interaction(wd[, grep('^f', names(wd))]))); anova(lm(z ~ interaction(wd[, grep('^f', names(wd))])))  # Levene (ortalamaya dayalı)",
      if (do_em) "# Kestirilmiş marjinal ortalamalar: emmeans::emmeans(fit, ~ f1)  (paket) ya da model tahminlerinin dengeli ortalaması",
      if (length(ph)) "# Post hoc: TukeyHSD(aov(y ~ f1, data = wd)) ; pairwise.t.test(wd$y, wd$f1, p.adjust.method = \"bonferroni\")",
      if (do_prof) "interaction.plot(wd$f1, wd$f2, wd$y)   # (gözlenen ortalamalarla) profil grafiği")
    .a_done(ctx, "glm_univariate", "Tek Değişkenli Genel Doğrusal Model")
  })
}
