# Varyans Bileşenleri (SPSS: Analyze > General Linear Model > Variance Components, yöntem: ANOVA, Tip I KT)
# Her rasgele terim için Tip I kareler toplamının beklenen değeri (E[KT_i] = sd_i σ²_e + Σ_j tr(Z_j' A_i Z_j) σ²_j) yazılır,
# gözlenen KT'lere eşitlenir ve doğrusal sistem çözülür (moment çözümü; dengesiz veride de geçerli, SPSS VARCOMP ANOVA ile aynı).
# Terim sırası (Tip I): sabit ana etkiler, rasgele ana etkiler, sonra (isteğe bağlı) etkileşimler; bir etkileşim rasgele faktör içeriyorsa rasgeledir.
# Sabit etkilerin ikinci dereceden terimi rasgele satırlara yalnızca sabit terim rasgele terimden SONRA girerse karışır; SPSS gibi yok sayılır.

rders_varcomp <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    dv <- .a_slot(data, opts, "dv", min = 1, max = 1, numeric = TRUE, label = "Bağımlı Değişken")
    rs <- .a_slot(data, opts, "random", min = 1, max = 3, label = "Rasgele Faktör(ler)")
    fs <- .a_slot_opt(data, opts, "fixed", min = 0, max = 3, label = "Sabit Faktör(ler)")
    .a_enum(opts, "method", "anova", c("anova")); inter <- .a_bool(opts, "interactions", FALSE)
    if (anyDuplicated(c(dv, fs, rs))) rders_stop("BAD_OPTION", "Bir değişken yalnızca bir alana (bağımlı, sabit veya rasgele faktör) konabilir.", message = "duplicate variables")
    ctx <- .a_ctx()
    vars <- c(dv, fs, rs); cc <- .a_cc(data, vars); .a_na_warn(ctx, sum(!cc), "Varyans bileşenleri (liste bazında dışlama)")
    d <- data[cc, , drop = FALSE]; N <- nrow(d); y <- d[[dv]]
    nfx <- length(fs); nrn <- length(rs); nf <- nfx + nrn
    all_nm <- c(fs, rs); keys <- c(if (nfx) paste0("f", seq_len(nfx)), paste0("r", seq_len(nrn))); isr <- c(rep(FALSE, nfx), rep(TRUE, nrn))
    wd <- data.frame(y = y); flev <- list()
    for (i in seq_len(nf)) { f <- .a_factor(d[[all_nm[i]]]); wd[[keys[i]]] <- f; flev[[i]] <- levels(f)
      if (nlevels(f) < 2) rders_stop("TOO_FEW_OBS", sprintf("'%s' faktörünün (eksik veri çıkarıldıktan sonra) en az 2 düzeyi olmalı.", all_nm[i]), fix = sprintf("table(data[[%s]])", .a_q(all_nm[i])), message = "factor needs 2 levels") }
    tl <- keys
    if (inter && nf >= 2) for (m in 2:nf) tl <- c(tl, apply(utils::combn(keys, m), 2, paste, collapse = ":"))
    varsof <- lapply(tl, function(t) strsplit(t, ":")[[1]])
    trand <- vapply(varsof, function(vs) any(isr[match(vs, keys)]), TRUE)
    disp <- function(t) paste(all_nm[match(strsplit(t, ":")[[1]], keys)], collapse = " * ")
    nterm <- length(tl)
    X <- stats::model.matrix(stats::reformulate(tl), wd, contrasts.arg = setNames(rep(list("contr.sum"), nf), keys)); asg <- attr(X, "assign")
    fit <- stats::lm.fit(X, y); rk <- fit$rank; dfe <- N - rk; sse <- sum(fit$residuals^2)
    if (dfe < 1) rders_stop("TOO_FEW_OBS", "Hata serbestlik derecesi 0: model gözlem sayısına göre çok karmaşık (etkileşimleri kapatmayı deneyin).", message = "no residual df")
    if (stats::var(y) == 0) rders_stop("TOO_FEW_OBS", sprintf("'%s' bağımlı değişkeni sabit (varyansı sıfır); varyans bileşenleri tahmin edilemez.", dv), message = "zero variance")
    mse <- sse / dfe
    # --- Tip I (sıralı) kareler toplamları ve rasgele terimler için katsayılar
    H <- list(.a_proj(X[, asg == 0, drop = FALSE]))
    for (t in seq_len(nterm)) H[[t + 1L]] <- .a_proj(X[, asg %in% 0:t, drop = FALSE])
    Zs <- lapply(which(trand), function(t) .a_cellZ(wd, varsof[[t]]))
    ss <- numeric(nterm); dft <- numeric(nterm); C <- matrix(0, nterm, length(Zs))
    for (t in seq_len(nterm)) { A <- H[[t + 1L]] - H[[t]]; ss[t] <- sum(y * (A %*% y)); dft[t] <- round(sum(diag(A)))
      if (dft[t] > 0) C[t, ] <- .a_ems_coef(A, Zs) }
    ms <- ifelse(dft > 0, ss / dft, NA_real_)
    ridx <- which(trand); nr <- length(ridx)
    dead <- ridx[dft[ridx] < 1]
    if (length(dead)) { .a_warn(ctx, "ALIASED_TERM", sprintf("Şu terim(ler) için serbestlik derecesi 0 (modelde ayrı tahmin edilemiyor): %s.", paste(vapply(tl[dead], disp, ""), collapse = ", "))); ridx <- setdiff(ridx, dead); nr <- length(ridx) }
    if (nr < 1) rders_stop("TOO_FEW_OBS", "Tahmin edilebilir rasgele terim kalmadı.", message = "no random terms")
    col_of <- match(ridx, which(trand))                    # C'deki sütunlar
    # E[KO_i] = sum_j (C_ij/sd_i) σ²_j + σ²_e   (satırlar: rasgele terimler, son satır: hata)
    M <- cbind(rbind(C[ridx, col_of, drop = FALSE] / dft[ridx], matrix(0, 1, nr)), 1)
    est <- tryCatch(solve(M, c(ms[ridx], mse)), error = function(e) NULL)
    if (is.null(est)) rders_stop("SINGULAR_FIT", "Beklenen kareler ortalamaları sistemi tekil: varyans bileşenleri ayrı ayrı tahmin edilemiyor (veri çok dengesiz ya da terimler birbirine bağlı).", message = "singular EMS system")
    comp <- c(est[seq_len(nr)], est[nr + 1L]); cname <- c(vapply(tl[ridx], function(t) sprintf("Var(%s)", disp(t)), ""), "Var(Error)")
    pos <- pmax(comp, 0); have_fixed <- nfx > 0 || any(!trand)
    shares <- if (!have_fixed && sum(pos) > 0) 100 * pos / sum(pos) else rep(NA_real_, length(comp))
    .a_heading(ctx, paste0("Varyans Bileşenleri: ", dv))
    rows <- lapply(seq_along(comp), function(i) list(comp = cname[i], est = comp[i], share = shares[i]))
    cols <- c(list(.a_c("comp", "Bileşen", "text"), .a_c("est", "Tahmin", "number", 3)), if (!have_fixed) list(.a_c("share", "Toplam varyanstaki pay (%)", "percent", 1)))
    if (have_fixed) rows <- lapply(rows, function(r) { r$share <- NULL; r })
    .a_table(ctx, "vc_estimates", paste0("Varyans Tahminleri (bağımlı değişken: ", dv, ")"), rows, cols,
             footnotes = c("Yöntem: ANOVA (Tip I kareler toplamı); beklenen kareler ortalamalarının doğrusal sistemi çözülmüştür.",
                           if (any(comp < 0)) "Negatif tahmin: örnekteki değişkenlik beklenen hata düzeyinden küçük; bileşen 0'a yakın kabul edilir (SPSS de negatif tahmini olduğu gibi verir).",
                           if (have_fixed) "Modelde sabit faktör olduğundan toplam varyans tanımlı değildir; yüzde pay verilmez." else "Pay (%), tahminlerin toplam içindeki oranıdır (negatif tahminler 0 sayılır)."))
    # --- KT ve EMS katsayıları
    rows <- list()
    for (t in seq_len(nterm)) { r <- list(src = disp(tl[t]), kind = if (trand[t]) "rasgele" else "sabit", ss = ss[t], df = dft[t], ms = ms[t])
      for (jj in seq_len(nr)) r[[paste0("c", jj)]] <- if (trand[t] && !(t %in% ridx) || dft[t] < 1) NA_real_ else C[t, col_of[jj]] / dft[t]
      r$ce <- 1; rows[[length(rows) + 1L]] <- r }
    r <- list(src = "Hata", kind = "", ss = sse, df = dfe, ms = mse); for (jj in seq_len(nr)) r[[paste0("c", jj)]] <- 0; r$ce <- 1; r[["_bold"]] <- TRUE; rows[[length(rows) + 1L]] <- r
    .a_table(ctx, "vc_ems", "Tip I Kareler Toplamı ve Beklenen Kareler Ortalamaları", rows,
             c(list(.a_c("src", "Kaynak", "text"), .a_c("kind", "Etki", "text"), .a_c("ss", "Tip I kareler toplamı", "number", 3), .a_c("df", "sd", "integer"), .a_c("ms", "Kareler ortalaması", "number", 3)),
               lapply(seq_len(nr), function(jj) .a_c(paste0("c", jj), cname[jj], "number", 3)), list(.a_c("ce", "Var(Error)", "number", 3))),
             groups = list(.a_gm("", 5), .a_gm("Beklenen kareler ortalaması: bileşen katsayıları", nr + 1L)),
             footnotes = "E(KO) = Σ katsayı × varyans bileşeni; sabit etkilerin ikinci dereceden terimi, sabit terimler rasgele terimlerden önce girdiği için rasgele satırları etkilemez.")
    # --- formüller ve yorum
    ftx <- character(); fcode <- character()
    for (jj in seq_len(nr)) { t <- ridx[jj]; cj <- C[t, col_of[jj]] / dft[t]; other <- C[t, col_of[-jj]] / dft[t]
      if (all(abs(other) < 1e-8 * max(1, cj))) ftx <- c(ftx, sprintf("σ²(%s) = (KO(%s) − KO(Hata)) / n = (%s − %s) / %s = %s", disp(tl[t]), disp(tl[t]), .a_fmt(ms[t], 3), .a_fmt(mse, 3), .a_fmt(cj, 3), .a_fmt(comp[jj], 3)))
      else ftx <- c(ftx, sprintf("σ²(%s) = %s (diğer rasgele terimlerin katkısı da beklenen kareler ortalamasında yer aldığından denklem sistemi birlikte çözüldü)", disp(tl[t]), .a_fmt(comp[jj], 3))) }
    ftx <- c(ftx, sprintf("σ²(Hata) = KO(Hata) = %s", .a_fmt(mse, 3)))
    .a_text(ctx, "note", paste("Varyans bileşenlerinin hesabı (KO: kareler ortalaması):", paste(ftx, collapse = "; "), "."))
    ap <- paste0(paste(sprintf("%s = %s", cname, .a_fmt(comp, 3)), collapse = ", "), " (ANOVA yöntemi, Tip I kareler toplamı).")
    if (!have_fixed && sum(pos) > 0) ap <- paste0(ap, " Toplam varyansın ", paste(sprintf("%%%s'i %s", .a_fmt(shares, 0), c(vapply(tl[ridx], disp, ""), "hata")), collapse = ", "), " kaynaklıdır.")
    .a_text(ctx, "apa", ap)
    ip <- sprintf("Varyans bileşenleri, bağımlı değişkendeki değişimin hangi kaynaktan ne kadar geldiğini gösterir. %s", paste(sprintf("%s tahmini %s", cname, .a_fmt(comp, 3)), collapse = "; "))
    ip <- paste0(ip, ".")
    if (!have_fixed && sum(pos) > 0) {
      ip <- paste(ip, sprintf("Değişimin %s.", paste(sprintf("%%%s'i %s", .a_fmt(shares, 0), c(vapply(tl[ridx], function(t) paste0(disp(t), " kaynaklı (rasgele etki)"), ""), "hata (denemeler içi) kaynaklı")), collapse = ", ")))
      if (nr == 1 && length(ridx) == 1) ip <- paste(ip, sprintf("Bu pay sınıf içi korelasyon katsayısı (ICC = σ²(%s) / (σ²(%s) + σ²(Hata))) olarak da yorumlanır: ICC = %s. ICC yüksekse gözlemler aynı %s düzeyi içinde birbirine benzer, düzeyler arasında ise belirgin biçimde farklıdır.", disp(tl[ridx]), disp(tl[ridx]), .a_fmtb(pos[1] / sum(pos), 2), disp(tl[ridx])))
    } else if (have_fixed) ip <- paste(ip, "Modelde sabit faktör bulunduğundan toplam varyans tanımlı değildir; yüzde pay verilmez, yalnızca rasgele bileşenlerin büyüklüğü yorumlanır.")
    if (any(comp < 0)) ip <- paste(ip, "Negatif tahmin, ilgili bileşenin sıfıra yakın olduğunu gösterir.")
    .a_text(ctx, "interpretation", ip)
    ctx$code <- c("# Varyans bileşenleri - ANOVA yöntemi, Tip I KT (SPSS: Analiz > Genel Doğrusal Model > Varyans Bileşenleri)",
      sprintf("tam <- data[complete.cases(data[%s]), ]", .a_vec(vars)),
      sprintf("y <- tam[[%s]]   # bağımlı: %s", .a_q(dv), dv),
      unlist(lapply(seq_len(nf), function(i) sprintf("%s <- factor(tam[[%s]])   # %s: %s", keys[i], .a_q(all_nm[i]), if (isr[i]) "rasgele" else "sabit", all_nm[i]))),
      sprintf("fit <- lm(y ~ %s, contrasts = list(%s))", paste(tl, collapse = " + "), paste(sprintf("%s = \"contr.sum\"", keys), collapse = ", ")),
      "tab <- anova(fit)                       # Tip I (sıralı) KT: terimler yukarıdaki sırayla modele girer",
      "# Beklenen kareler ortalaması katsayıları: her rasgele terim j için Z_j (hücre göstergeleri), A_i = H_i - H_(i-1) (sıralı izdüşüm farkı)",
      "proj <- function(M) { q <- qr(M); Q <- qr.Q(q)[, seq_len(q$rank), drop = FALSE]; tcrossprod(Q) }",
      "X <- model.matrix(fit); asg <- attr(X, \"assign\")",
      "H <- lapply(0:max(asg), function(i) proj(X[, asg <= i, drop = FALSE]))",
      "# c_ij = tr(Z_j' A_i Z_j) / sd_i ;  KO_i = Σ_j c_ij σ²_j + σ²_hata  (rasgele satırlar + hata satırı) -> solve(M, KO)",
      "# Tek rasgele faktör ve dengeli veri için kısa yol: σ²_faktör = (KO_faktör - KO_hata) / n ; σ²_hata = KO_hata")
    .a_done(ctx, "varcomp", "Varyans Bileşenleri")
  })
}
