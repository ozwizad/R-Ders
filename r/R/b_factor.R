# Faktör analizi (SPSS: Analiz > Boyut İndirgeme > Faktör). Temel bileşenler, temel eksen faktörleme, en çok olabilirlik.

# Temel eksen faktörleme (yinelemeli); SPSS varsayılanları: yakınsama .001, en çok 25 yineleme.
.fa_paf <- function(R, nf, conv = 0.001, maxit = 25) {
  h <- 1 - 1 / diag(solve(R)); it <- 0; d <- Inf
  repeat {
    it <- it + 1; Rr <- R; diag(Rr) <- h
    e <- eigen(Rr, symmetric = TRUE)
    L <- e$vectors[, seq_len(nf), drop = FALSE] %*% diag(sqrt(pmax(e$values[seq_len(nf)], 0)), nf)
    hn <- rowSums(L^2); d <- max(abs(hn - h)); h <- hn
    if (d < conv || it >= maxit) break
  }
  list(L = L, h = h, iter = it, converged = d < conv, delta = d)
}

# KMO (kısmi korelasyonlar), değişken başına MSA ve Bartlett küresellik testi
.fa_kmo <- function(R, n) {
  p <- ncol(R); Ri <- solve(R); Q <- -Ri / sqrt(outer(diag(Ri), diag(Ri))); diag(Q) <- 0
  R0 <- R; diag(R0) <- 0
  kmo <- sum(R0^2) / (sum(R0^2) + sum(Q^2))
  msa <- rowSums(R0^2) / (rowSums(R0^2) + rowSums(Q^2))
  chi <- -(n - 1 - (2 * p + 5) / 6) * log(det(R)); df <- p * (p - 1) / 2
  list(kmo = kmo, msa = msa, chi = chi, df = df, p = stats::pchisq(chi, df, lower.tail = FALSE))
}

.fa_flip <- function(L) { s <- sign(colSums(L)); s[s == 0] <- 1; sweep(L, 2, s, "*") }

.fa_sort_order <- function(L) {
  dom <- apply(abs(L), 1, which.max); mx <- abs(L[cbind(seq_len(nrow(L)), dom)])
  order(dom, -mx)
}

.rders_factor_code <- function(vars, extraction, nf_mode, nf, rotation, kmo) {
  code <- c("# Faktör analizi (SPSS: Analiz > Boyut İndirgeme > Faktör)",
    sprintf("x <- na.omit(data[, %s])   # liste bazında eksik değer silme", rders_b_qv(vars)),
    "R <- cor(x); n <- nrow(x); p <- ncol(x)",
    "ev <- eigen(R)$values            # başlangıç özdeğerleri (yamaç grafiği için)")
  code <- c(code, if (nf_mode == "eigen") "nf <- sum(ev > 1)              # Kaiser ölçütü: özdeğer > 1" else sprintf("nf <- %d", as.integer(nf)))
  if (kmo) code <- c(code,
    "# Bartlett küresellik testi",
    "chi <- -(n - 1 - (2 * p + 5) / 6) * log(det(R)); sd <- p * (p - 1) / 2; pchisq(chi, sd, lower.tail = FALSE)",
    "# KMO: korelasyonlar / (korelasyonlar + kısmi korelasyonlar)",
    "Ri <- solve(R); Q <- -Ri / sqrt(outer(diag(Ri), diag(Ri)))",
    "r2 <- sum(R[upper.tri(R)]^2); q2 <- sum(Q[upper.tri(Q)]^2); r2 / (r2 + q2)")
  code <- c(code, switch(extraction,
    pca = c("e <- eigen(R); L <- e$vectors[, 1:nf, drop = FALSE] %*% diag(sqrt(e$values[1:nf]), nf)   # temel bileşenler yükleri"),
    ml = c("fa <- factanal(covmat = R, factors = nf, n.obs = n, rotation = \"none\")   # en çok olabilirlik",
           "L <- unclass(fa$loadings); fa$STATISTIC; fa$dof; fa$PVAL   # uyum iyiliği testi"),
    paf = c("h <- 1 - 1 / diag(solve(R))      # başlangıç ortak varyansları (SMC)",
            "for (it in 1:25) {              # temel eksen faktörleme: SPSS en çok 25 yineleme, yakınsama .001",
            "  Rr <- R; diag(Rr) <- h; e <- eigen(Rr)",
            "  L <- e$vectors[, 1:nf, drop = FALSE] %*% diag(sqrt(pmax(e$values[1:nf], 0)), nf)",
            "  hn <- rowSums(L^2); if (max(abs(hn - h)) < 0.001) break; h <- hn }")),
    "ortak <- rowSums(L^2)                # çıkarım sonrası ortak varyanslar (communalities)",
    "colSums(L^2)                         # çıkarım kareler toplamı (özdeğerler)")
  code <- c(code, switch(rotation,
    none = character(0),
    varimax = c("v <- varimax(L, normalize = TRUE)      # Kaiser normalleştirmeli varimax", "Lrot <- unclass(v$loadings); v$rotmat   # döndürülmüş yükler ve dönüşüm matrisi"),
    c("pm <- promax(L, m = 4)             # promax (kappa = 4)", "Pattern <- unclass(pm$loadings)",
      "Phi <- solve(crossprod(pm$rotmat))   # faktörler arası korelasyon", "Structure <- Pattern %*% Phi")))
  c(code, "plot(ev, type = \"b\"); abline(h = 1, lty = 2)   # yamaç grafiği")
}

rders_factor <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vars <- rders_b_vars(opts, "vars")
  if (length(vars) < 3) rders_stop("TOO_FEW_OBS", "Faktör analizi için en az 3 değişken seçin.", message = "need at least 3 variables")
  rders_check_vars(data, vars)
  extraction <- rders_b_enum(opts, "extraction", c("pca", "ml", "paf"))
  nf_mode <- rders_b_enum(opts, "n_mode", c("eigen", "fixed"))
  rotation <- rders_b_enum(opts, "rotation", c("varimax", "none", "promax", "oblimin"))
  kmo_on <- rders_b_bool(opts, "kmo", TRUE); suppress <- rders_b_num(opts, "suppress", 0.3)
  sort_on <- rders_b_bool(opts, "sort", TRUE); scree_on <- rders_b_bool(opts, "scree", TRUE)
  descr_on <- rders_b_bool(opts, "descriptives", FALSE)
  X <- as.data.frame(lapply(vars, function(v) rders_b_numeric(data[[v]], v)), col.names = vars, check.names = FALSE); names(X) <- vars
  ok <- stats::complete.cases(X); n <- sum(ok); nt <- nrow(X); p <- length(vars)
  if (n < p + 1) rders_stop("TOO_FEW_OBS", sprintf("Gözlem sayısı (%d) değişken sayısından (%d) az; faktör analizi yapılamaz.", n, p), message = "too few observations")
  Xm <- as.matrix(X[ok, , drop = FALSE])
  const_v <- vars[apply(Xm, 2, stats::sd) == 0]
  if (length(const_v)) rders_stop("CONSTANT", sprintf("Sabit (tüm değerleri aynı) değişken(ler): %s. Varyansı sıfır olan değişkenlerle faktör analizi yapılamaz; bunları çıkarın.", paste(const_v, collapse = ", ")),
    fix = "sapply(data[vars], sd, na.rm = TRUE)  # sd = 0 olanları çıkarın", message = "zero variance variable")
  warnings <- rders_b_na_warning(nt - n)
  R <- stats::cor(Xm)
  ev <- eigen(R, symmetric = TRUE); evals <- ev$values
  if (min(evals) < 1e-10) rders_stop("SINGULAR_FIT", "Korelasyon matrisi tekil (bazı değişkenler diğerlerinin tam doğrusal bileşimi). Birbirinin kopyası ya da toplamı olan değişkenleri çıkarın.",
    fix = "round(cor(data[vars], use = 'complete.obs'), 2)", message = "system is computationally singular")
  nf <- if (nf_mode == "eigen") sum(evals > 1) else as.integer(rders_b_num(opts, "n_factors", 2))
  if (nf < 1) { nf <- 1; warnings[[length(warnings) + 1]] <- rders_warning("NO_EIGEN_GT1", "Özdeğeri 1'den büyük bileşen yok; 1 faktör çıkarıldı.") }
  if (nf > p) rders_stop("BAD_OPTION", sprintf("Faktör sayısı (%d) değişken sayısından (%d) büyük olamaz.", nf, p), message = "too many factors")
  rot_eff <- if (rotation == "oblimin") "promax" else rotation
  if (rotation == "oblimin") warnings[[length(warnings) + 1]] <- rders_warning("OBLIMIN_APPROX", "Doğrudan Oblimin bu sürümde Promax (kappa = 4) ile yaklaşıklanır.")
  if (nf == 1 && rot_eff != "none") { rot_eff <- "none"; warnings[[length(warnings) + 1]] <- rders_warning("ROTATION_SKIPPED", "Tek faktörde döndürme yapılmaz.") }

  fname <- if (extraction == "pca") "Bileşen" else "Faktör"
  blocks <- list(rders_block_heading("Faktör Analizi"))
  if (descr_on) blocks[[length(blocks) + 1]] <- rders_b_tbl("descriptives", "Betimsel İstatistikler",
    rders_b_df(v = vars, mean = colMeans(Xm), sd = apply(Xm, 2, stats::sd), n = n),
    list(list("v", "Değişken", "text"), list("mean", "Ortalama"), list("sd", "Std. Sapma"), list("n", "Analiz N", "integer")))
  km <- .fa_kmo(R, n)
  if (kmo_on) blocks[[length(blocks) + 1]] <- rders_b_tbl("kmo_bartlett", "KMO ve Bartlett Testi",
    rders_b_df(kmo = km$kmo, chi = km$chi, df = km$df, p = km$p),
    list(list("kmo", "Kaiser-Meyer-Olkin Örneklem Yeterliliği"), list("chi", "Yaklaşık Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")),
    vertical = TRUE, vgroups = list(chi = "Bartlett Küresellik Testi", df = "Bartlett Küresellik Testi", p = "Bartlett Küresellik Testi"))

  # ---- çıkarım -------------------------------------------------------------------
  init_h <- rep(1, p); extra <- NULL; gof <- NULL
  if (extraction == "pca") {
    L <- ev$vectors[, seq_len(nf), drop = FALSE] %*% diag(sqrt(evals[seq_len(nf)]), nf)
  } else if (extraction == "paf") {
    init_h <- 1 - 1 / diag(solve(R))
    pf <- .fa_paf(R, nf); L <- pf$L
    if (!pf$converged) warnings[[length(warnings) + 1]] <- rders_warning("PAF_NOT_CONVERGED",
      sprintf("%d faktör çıkarılmaya çalışıldı; 25 yinelemede yakınsama sağlanamadı (yakınsama = %s).", nf, rders_fmt(pf$delta, 3)))
    if (any(pf$h > 1)) warnings[[length(warnings) + 1]] <- rders_warning("HEYWOOD", "Bir ya da daha fazla ortak varyans 1'i aştı (Heywood durumu); çözüm güvenilmeyebilir. Faktör sayısını azaltın.")
  } else {
    init_h <- 1 - 1 / diag(solve(R))
    dof <- ((p - nf)^2 - (p + nf)) / 2
    if (dof < 0) rders_stop("BAD_OPTION", sprintf("%d değişkenle %d faktör en çok olabilirlik yöntemiyle çıkarılamaz (serbestlik derecesi negatif). Faktör sayısını azaltın.", p, nf), message = "too many factors for ML")
    fa <- tryCatch(suppressWarnings(stats::factanal(covmat = R, factors = nf, n.obs = n, rotation = "none")),
      error = function(e) rders_stop("SINGULAR_FIT", "En çok olabilirlik çıkarımı yakınsamadı. Temel bileşenler ya da temel eksen faktörleme yöntemini deneyin.", message = conditionMessage(e)))
    L <- matrix(unclass(fa$loadings), p, nf)
    if (dof > 0) gof <- list(chi = unname(fa$STATISTIC), df = unname(fa$dof), p = unname(fa$PVAL))
    if (any(fa$uniquenesses < 0.0051)) warnings[[length(warnings) + 1]] <- rders_warning("HEYWOOD", "Bir ya da daha fazla ortak varyans 1'e çok yakın (Heywood durumu); çözüm güvenilmeyebilir.")
  }
  L <- .fa_flip(L); h <- rowSums(L^2)
  blocks[[length(blocks) + 1]] <- rders_b_tbl("communalities", "Ortak Varyanslar (Communalities)",
    rders_b_df(v = vars, init = init_h, ext = h), list(list("v", "Değişken", "text"), list("init", "Başlangıç"), list("ext", "Çıkarım")),
    footnotes = sprintf("Çıkarım Yöntemi: %s.", switch(extraction, pca = "Temel Bileşenler Analizi", paf = "Temel Eksen Faktörleme", ml = "En Çok Olabilirlik")))

  # ---- döndürme ----------------------------------------------------------------------
  Lrot <- NULL; rotmat <- NULL; Phi <- NULL; Struct <- NULL; ss_rot <- NULL
  if (rot_eff == "varimax") {
    v <- stats::varimax(L, normalize = TRUE, eps = 1e-5)
    Lrot <- matrix(unclass(v$loadings), p, nf); rotmat <- v$rotmat
    sg <- sign(colSums(Lrot)); sg[sg == 0] <- 1; Lrot <- sweep(Lrot, 2, sg, "*"); rotmat <- sweep(rotmat, 2, sg, "*")
    ss_rot <- colSums(Lrot^2)
  } else if (rot_eff == "promax") {
    pm <- stats::promax(L, m = 4)
    Lrot <- matrix(unclass(pm$loadings), p, nf); U <- pm$rotmat
    Phi <- solve(crossprod(U))
    sg <- sign(colSums(Lrot)); sg[sg == 0] <- 1
    Lrot <- sweep(Lrot, 2, sg, "*"); Phi <- Phi * outer(sg, sg)
    Struct <- Lrot %*% Phi
    ss_rot <- diag(Phi %*% crossprod(Lrot))          # = sütun toplamları (örüntü x yapı)
  }

  # ---- toplam açıklanan varyans ------------------------------------------------------
  ext_ss <- colSums(L^2)
  tv <- rders_b_df(comp = as.character(seq_len(p)), tot = evals, pct = 100 * evals / p, cum = cumsum(100 * evals / p),
    etot = c(ext_ss, rep(NA, p - nf)), epct = c(100 * ext_ss / p, rep(NA, p - nf)), ecum = c(cumsum(100 * ext_ss / p), rep(NA, p - nf)))
  tspec <- list(list("comp", fname, "text"), list("tot", "Toplam"), list("pct", "Varyansın %'si", "percent", 3), list("cum", "Kümülatif %", "percent", 3),
                list("etot", "Toplam"), list("epct", "Varyansın %'si", "percent", 3), list("ecum", "Kümülatif %", "percent", 3))
  tgrp <- list(rders_b_grp("", 1), rders_b_grp("Başlangıç Özdeğerleri", 3), rders_b_grp("Çıkarım Kareler Toplamı Yükleri", 3))
  if (!is.null(ss_rot)) {
    tv$rtot <- c(ss_rot, rep(NA, p - nf))
    tspec <- c(tspec, list(list("rtot", "Toplam")))
    if (rot_eff == "varimax") {
      tv$rpct <- c(100 * ss_rot / p, rep(NA, p - nf)); tv$rcum <- c(cumsum(100 * ss_rot / p), rep(NA, p - nf))
      tspec <- c(tspec, list(list("rpct", "Varyansın %'si", "percent", 3), list("rcum", "Kümülatif %", "percent", 3)))
      tgrp <- c(tgrp, list(rders_b_grp("Döndürme Kareler Toplamı Yükleri", 3)))
    } else tgrp <- c(tgrp, list(rders_b_grp("Döndürme Kareler Toplamı Yükleri", 1)))
  }
  blocks[[length(blocks) + 1]] <- rders_b_tbl("total_variance", "Açıklanan Toplam Varyans", tv, tspec, groups = tgrp,
    footnotes = c(sprintf("Çıkarım Yöntemi: %s.", switch(extraction, pca = "Temel Bileşenler Analizi", paf = "Temel Eksen Faktörleme", ml = "En Çok Olabilirlik")),
                  if (rot_eff == "promax") "a. Bileşenler ilişkili olduğunda kareler toplamı yükleri toplam varyansı elde etmek için eklenemez." else NULL))
  if (scree_on) blocks[[length(blocks) + 1]] <- rders_block_plot("scree", "Yamaç Grafiği (Scree Plot)", "scree",
    list(x = I(as.integer(seq_len(p))), y = rders_b_arr(evals)), xLabel = fname, yLabel = "Özdeğer")

  # ---- yük matrisleri ------------------------------------------------------------------
  load_tbl <- function(id, title, M, foot = NULL, ord = TRUE) {
    o <- if (sort_on && ord) .fa_sort_order(M) else seq_len(p)
    df <- rders_b_df(v = vars[o])
    for (j in seq_len(nf)) { x <- M[o, j]; x[abs(x) < suppress] <- NA; df[[paste0("f", j)]] <- x }
    rders_b_tbl(id, title, df, c(list(list("v", "Değişken", "text")), lapply(seq_len(nf), function(j) list(paste0("f", j), as.character(j), "number", 3))),
      footnotes = foot, groups = list(rders_b_grp("", 1), rders_b_grp(fname, nf)))
  }
  sup_note <- if (suppress > 0) sprintf("Mutlak değeri %s'in altındaki yükler gizlenmiştir.", rders_fmt(suppress)) else NULL
  mat_title <- if (extraction == "pca") "Bileşen Matrisi" else "Faktör Matrisi"
  blocks[[length(blocks) + 1]] <- load_tbl("loadings", mat_title, L, c(sprintf("a. %d %s çıkarıldı.", nf, tolower(fname)), sup_note))
  if (extraction == "ml" && !is.null(gof)) blocks[[length(blocks) + 1]] <- rders_b_tbl("gof", "Uyum İyiliği Testi",
    rders_b_df(chi = gof$chi, df = gof$df, p = gof$p), list(list("chi", "Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")))
  if (rot_eff == "varimax") {
    blocks[[length(blocks) + 1]] <- load_tbl("rotated", paste0("Döndürülmüş ", mat_title), Lrot,
      c(paste0("Çıkarım Yöntemi: ", switch(extraction, pca = "Temel Bileşenler Analizi.", paf = "Temel Eksen Faktörleme.", ml = "En Çok Olabilirlik.")),
        "Döndürme Yöntemi: Kaiser Normalleştirmeli Varimax.", sup_note))
    tm <- rders_b_df(c = as.character(seq_len(nf))); for (j in seq_len(nf)) tm[[paste0("f", j)]] <- rotmat[, j]
    blocks[[length(blocks) + 1]] <- rders_b_tbl("transformation", paste0(fname, " Dönüşüm Matrisi"), tm,
      c(list(list("c", fname, "text")), lapply(seq_len(nf), function(j) list(paste0("f", j), as.character(j), "number", 3))))
  } else if (rot_eff == "promax") {
    rm_ <- "Döndürme Yöntemi: Kaiser Normalleştirmeli Promax (kappa = 4)."
    blocks[[length(blocks) + 1]] <- load_tbl("pattern", "Örüntü Matrisi", Lrot, c(rm_, sup_note))
    blocks[[length(blocks) + 1]] <- load_tbl("structure", "Yapı Matrisi", Struct, c(rm_, sup_note))
    cm <- rders_b_df(c = as.character(seq_len(nf))); for (j in seq_len(nf)) cm[[paste0("f", j)]] <- Phi[, j]
    blocks[[length(blocks) + 1]] <- rders_b_tbl("factor_correlation", paste0(fname, " Korelasyon Matrisi"), cm,
      c(list(list("c", fname, "text")), lapply(seq_len(nf), function(j) list(paste0("f", j), as.character(j), "number", 3))), footnotes = rm_)
  }

  # ---- APA / yorum ------------------------------------------------------------------
  kmo_word <- function(k) if (k >= .9) "mükemmel" else if (k >= .8) "çok iyi" else if (k >= .7) "iyi" else if (k >= .6) "orta" else if (k >= .5) "zayıf" else "kabul edilemez"
  tot_var <- sum(ext_ss) / p * 100
  meth <- switch(extraction, pca = "temel bileşenler analizi", paf = "temel eksen faktörleme", ml = "en çok olabilirlik faktör analizi")
  rotw <- switch(rot_eff, none = "döndürme uygulanmadan", varimax = "varimax döndürmeyle", promax = "promax döndürmeyle")
  apa <- sprintf("%s%s %s, %s %d %s ortaya koymuştur; bunlar toplam varyansın %%%s'ini açıklamıştır.",
    if (kmo_on) sprintf("Verinin faktör analizine uygunluğu Kaiser-Meyer-Olkin ölçüsü (KMO = %s) ve Bartlett küresellik testi (χ²(%d, N = %d) = %s, %s) ile değerlendirilmiştir. ", rders_fmt_nolead(km$kmo), as.integer(km$df), n, rders_fmt(km$chi), rders_b_pp(km$p)) else "",
    sprintf("%d değişkene uygulanan %s", p, meth), rotw, if (nf_mode == "eigen") "özdeğeri 1'den büyük" else "belirlenen", nf, tolower(fname), rders_fmt(tot_var, 1))
  interp <- ""
  if (kmo_on) {
    interp <- sprintf("KMO = %s (%s): değişkenler arası ilişkiler faktör analizi için %s. Bartlett testi %s (%s), yani korelasyon matrisi birim matristen %s.",
      rders_fmt_nolead(km$kmo), kmo_word(km$kmo), if (km$kmo >= .6) "yeterli" else "yetersiz olabilir", if (km$p < .05) "anlamlı" else "anlamlı değil", rders_b_pp(km$p),
      if (km$p < .05) "farklı (değişkenler arasında ilişki var)" else "farklı değil (faktörleşme beklenmez)")
    low <- vars[km$msa < .5]
    if (length(low)) interp <- paste0(interp, sprintf(" Değişken başına örneklem yeterliliği .50'nin altında olanlar: %s (çıkarılması düşünülebilir).", paste(low, collapse = ", ")))
    if (km$kmo < .5) warnings[[length(warnings) + 1]] <- rders_warning("KMO_LOW", "KMO .50'nin altında: veri faktör analizi için uygun olmayabilir.")
  }
  interp <- paste(interp, sprintf("%s ile %d %s çıkarıldı ve toplam varyansın yaklaşık %%%s'ini açıkladı. Ortak varyansı (communality) düşük (< .30) olan değişkenler faktörlerle zayıf ilişkilidir.",
    rders_b_cap(meth), nf, tolower(fname), rders_fmt(tot_var, 1)))
  low_h <- vars[h < .3]; if (length(low_h)) interp <- paste0(interp, sprintf(" Bu veride düşük ortak varyanslı değişkenler: %s.", paste(low_h, collapse = ", ")))
  if (!is.null(Lrot)) interp <- paste0(interp, sprintf(" Döndürülmüş matriste her değişkenin en yüksek yüklendiği %s o değişkenin ait olduğu boyuttur; %s'in altındaki yükler gizlenmiştir.", tolower(fname), rders_fmt(suppress)))
  if (!is.null(Lrot)) { cross <- vars[rowSums(abs(Lrot) >= suppress) > 1]
    if (length(cross)) interp <- paste0(interp, sprintf(" Birden fazla boyuta yüklenen (çapraz yük) değişkenler: %s.", paste(cross, collapse = ", "))) }
  rders_b_finish("factor", "Faktör Analizi", blocks, .rders_factor_code(vars, extraction, nf_mode, nf, rot_eff, kmo_on), warnings, apa, interp)
}
