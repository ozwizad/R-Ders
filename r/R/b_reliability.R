# Güvenilirlik analizi (SPSS: Analiz > Ölçek > Güvenilirlik Analizi). Alfa ve iki yarı modeli.

.rl_alpha <- function(C) { k <- ncol(C); if (k < 2) return(NA_real_); (k / (k - 1)) * (1 - sum(diag(C)) / sum(C)) }

# Eşit olmayan uzunlukta Spearman-Brown: yarılar arası r'den, madde başına ortak güvenirlik u çözülür
# (standardize paralel maddeler: r = n1 n2 u / sqrt(n1 (1 + (n1-1) u) n2 (1 + (n2-1) u))); toplam = n u / (1 + (n-1) u).
# n1 = n2 iken 2r/(1+r) ile aynıdır.
.rl_sb_unequal <- function(r, n1, n2) {
  if (!is.finite(r)) return(NA_real_)
  rm_ <- function(u) n1 * n2 * u / sqrt(n1 * (1 + (n1 - 1) * u) * n2 * (1 + (n2 - 1) * u))
  lo <- if (r > 0) 1e-12 else -1 / (max(n1, n2) - 1) + 1e-9; hi <- if (r > 0) 1 - 1e-12 else -1e-12
  u <- tryCatch(stats::uniroot(function(u) rm_(u) - r, c(lo, hi), tol = 1e-13)$root, error = function(e) NA_real_)
  n <- n1 + n2; n * u / (1 + (n - 1) * u)
}

.rders_reliability_code <- function(items, model, item_stats, item_total, inter_item) {
  code <- c("# Güvenilirlik analizi (SPSS: Analiz > Ölçek > Güvenilirlik)",
    sprintf("x <- na.omit(data[, %s])   # liste bazında eksik değer silme", rders_b_qv(items)),
    "C <- cov(x); k <- ncol(x)")
  if (model == "alpha") {
    code <- c(code,
      "alfa <- k / (k - 1) * (1 - sum(diag(C)) / sum(C))                # Cronbach alfa",
      "R <- cor(x); rbar <- mean(R[lower.tri(R)])",
      "alfa_std <- k * rbar / (1 + (k - 1) * rbar)                      # standardize maddelere dayalı alfa",
      "toplam <- rowSums(x)",
      "# Madde-toplam istatistikleri",
      "sapply(seq_len(k), function(i) c(",
      "  olcek_ort_silinirse = mean(toplam) - mean(x[[i]]),",
      "  olcek_var_silinirse = var(toplam - x[[i]]),",
      "  duzeltilmis_madde_toplam_r = cor(x[[i]], toplam - x[[i]]),",
      "  coklu_r2 = 1 - 1 / solve(R)[i, i],",
      "  alfa_silinirse = (k - 1) / (k - 2) * (1 - sum(diag(C[-i, -i])) / sum(C[-i, -i]))))")
    if (inter_item) code <- c(code, "round(cor(x), 3)   # maddeler arası korelasyon matrisi")
    code <- c(code, "c(ortalama = mean(toplam), varyans = var(toplam), ss = sd(toplam), madde = k)   # ölçek istatistikleri")
  } else {
    code <- c(code,
      "h1 <- seq_len(ceiling(k / 2)); h2 <- setdiff(seq_len(k), h1)       # SPSS: ilk yarı / ikinci yarı",
      "p1 <- rowSums(x[, h1, drop = FALSE]); p2 <- rowSums(x[, h2, drop = FALSE])",
      "alfa1 <- .a <- function(M) { m <- ncol(M); m / (m - 1) * (1 - sum(diag(cov(M))) / sum(cov(M))) }",
      "c(alfa_bolum1 = .a(x[, h1]), alfa_bolum2 = .a(x[, h2]))",
      "r <- cor(p1, p2)                          # formlar arası korelasyon",
      "sb_esit <- 2 * r / (1 + r)                # Spearman-Brown (eşit uzunluk)",
      "n1 <- length(h1); n2 <- length(h2); n <- n1 + n2",
      "# eşit olmayan uzunluk: madde başına ortak güvenirlik u, r = n1*n2*u / sqrt(n1(1+(n1-1)u) * n2(1+(n2-1)u)) denkleminden çözülür",
      "u <- uniroot(function(u) n1 * n2 * u / sqrt(n1 * (1 + (n1 - 1) * u) * n2 * (1 + (n2 - 1) * u)) - r, c(1e-12, 1 - 1e-12))$root",
      "sb_esit_olmayan <- n * u / (1 + (n - 1) * u)",
      "guttman <- 2 * (1 - (var(p1) + var(p2)) / var(p1 + p2))  # Guttman iki yarı")
  }
  code
}

rders_reliability <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  items <- rders_b_vars(opts, "items")
  if (length(items) < 2) rders_stop("TOO_FEW_OBS", "Güvenilirlik analizi için en az 2 madde seçin.", message = "need at least 2 items")
  rders_check_vars(data, items)
  model <- rders_b_enum(opts, "model", c("alpha", "split"))
  item_stats <- rders_b_bool(opts, "item_stats", TRUE); item_total <- rders_b_bool(opts, "item_total", TRUE)
  inter_item <- rders_b_bool(opts, "inter_item", FALSE); scale_stats <- rders_b_bool(opts, "scale_stats", TRUE)
  X <- as.data.frame(lapply(items, function(v) rders_b_numeric(data[[v]], v)), col.names = items, check.names = FALSE)
  names(X) <- items
  ok <- stats::complete.cases(X); n <- sum(ok); nt <- nrow(X)
  if (n < 3) rders_stop("TOO_FEW_OBS", sprintf("Eksiksiz yanıtlı gözlem sayısı (%d) güvenilirlik için yetersiz.", n), message = "too few observations")
  Xm <- as.matrix(X[ok, , drop = FALSE]); k <- ncol(Xm)
  const_v <- items[apply(Xm, 2, stats::sd) == 0]
  if (length(const_v)) rders_stop("CONSTANT", sprintf("Sabit madde(ler): %s (herkes aynı yanıtı vermiş, varyans sıfır). Güvenilirlik hesaplanamaz; bu maddeleri çıkarın.", paste(const_v, collapse = ", ")),
    fix = "sapply(data[items], sd, na.rm = TRUE)  # sd = 0 olan maddeleri çıkarın", message = "zero variance item")
  warnings <- rders_b_na_warning(nt - n)
  C <- stats::cov(Xm); R <- stats::cor(Xm); total <- rowSums(Xm)
  blocks <- list(rders_block_heading("Güvenilirlik Analizi"))
  cp <- rders_b_df(label = c("Geçerli", "Dışlanan", "Toplam"), n = c(n, nt - n, nt), pct = 100 * c(n, nt - n, nt) / nt)
  blocks[[length(blocks) + 1]] <- rders_b_tbl("case_processing", "Olgu İşlem Özeti", cp,
    list(list("label", "", "text"), list("n", "N", "integer"), list("pct", "%", "percent", 1)),
    footnotes = "a. Prosedürdeki tüm değişkenlere göre liste bazında silme.")
  apa <- ""; interp <- ""

  if (model == "alpha") {
    alpha <- .rl_alpha(C); rbar <- mean(R[lower.tri(R)]); alpha_std <- k * rbar / (1 + (k - 1) * rbar)
    blocks[[length(blocks) + 1]] <- rders_b_tbl("reliability_stats", "Güvenilirlik İstatistikleri",
      rders_b_df(alpha = alpha, alpha_std = alpha_std, k = k),
      list(list("alpha", "Cronbach Alfa"), list("alpha_std", "Standardize Maddelere Dayalı Cronbach Alfa"), list("k", "Madde Sayısı", "integer")))
    if (alpha < 0) warnings[[length(warnings) + 1]] <- rders_warning("NEGATIVE_ALPHA",
      "Alfa değeri negatif: maddeler arası ortalama kovaryans negatif. Ters kodlanmış madde olabilir; maddeleri gözden geçirin.")
    if (item_stats) blocks[[length(blocks) + 1]] <- rders_b_tbl("item_stats", "Madde İstatistikleri",
      rders_b_df(item = items, mean = colMeans(Xm), sd = apply(Xm, 2, stats::sd), n = n),
      list(list("item", "Madde", "text"), list("mean", "Ortalama"), list("sd", "Std. Sapma"), list("n", "N", "integer")))
    if (inter_item) {
      df <- rders_b_df(item = items); for (j in seq_len(k)) df[[paste0("c", j)]] <- R[, j]
      blocks[[length(blocks) + 1]] <- rders_b_tbl("inter_item", "Maddeler Arası Korelasyon Matrisi", df,
        c(list(list("item", "", "text")), lapply(seq_len(k), function(j) list(paste0("c", j), items[j]))),
        footnotes = if (any(eigen(R, only.values = TRUE)$values < 0)) "a. Matris pozitif tanımlı değil." else NULL)
    }
    Ri <- tryCatch(solve(R), error = function(e) NULL)
    smc <- if (is.null(Ri)) rep(NA_real_, k) else 1 - 1 / diag(Ri)
    it <- rders_b_df(item = items, m = mean(total) - colMeans(Xm),
      v = vapply(seq_len(k), function(i) stats::var(total - Xm[, i]), 0),
      r = vapply(seq_len(k), function(i) stats::cor(Xm[, i], total - Xm[, i]), 0), smc = smc,
      a = vapply(seq_len(k), function(i) if (k > 2) .rl_alpha(C[-i, -i, drop = FALSE]) else NA_real_, 0))
    if (item_total) blocks[[length(blocks) + 1]] <- rders_b_tbl("item_total", "Madde-Toplam İstatistikleri", it,
      list(list("item", "Madde", "text"), list("m", "Madde Silinirse Ölçek Ortalaması"), list("v", "Madde Silinirse Ölçek Varyansı"),
           list("r", "Düzeltilmiş Madde-Toplam Korelasyonu"), list("smc", "Çoklu Korelasyon Karesi"), list("a", "Madde Silinirse Cronbach Alfa")),
      footnotes = if (any(it$a > alpha + 1e-9, na.rm = TRUE)) "Not. Alfa değerinin madde silinince arttığı maddeler ölçeğin tutarlılığını düşürüyor olabilir." else NULL)
    if (scale_stats) blocks[[length(blocks) + 1]] <- rders_b_tbl("scale_stats", "Ölçek İstatistikleri",
      rders_b_df(mean = mean(total), var = stats::var(total), sd = stats::sd(total), k = k),
      list(list("mean", "Ortalama"), list("var", "Varyans"), list("sd", "Std. Sapma"), list("k", "Madde Sayısı", "integer")))
    lvl <- if (!is.finite(alpha)) "hesaplanamadı" else if (alpha >= .9) "mükemmel" else if (alpha >= .8) "iyi" else if (alpha >= .7) "kabul edilebilir" else if (alpha >= .6) "sorgulanabilir" else if (alpha >= .5) "zayıf" else "kabul edilemez"
    apa <- sprintf("Ölçeğin iç tutarlılığı Cronbach alfa ile incelenmiştir (%d madde, N = %d). Cronbach alfa katsayısı %s olarak bulunmuştur (standardize alfa = %s).",
                   k, n, rders_fmt_nolead(alpha), rders_fmt_nolead(alpha_std))
    interp <- sprintf("Cronbach alfa = %s: ölçeğin iç tutarlılığı %s düzeydedir (genel ölçüt: .70 ve üzeri kabul edilebilir). Alfa, maddelerin aynı yapıyı ölçüp ölçmediğini gösterir; madde sayısı arttıkça yükselir.", rders_fmt_nolead(alpha), lvl)
    worse <- items[which(it$r < .2)]
    if (length(worse)) interp <- paste0(interp, sprintf(" Düzeltilmiş madde-toplam korelasyonu .20'nin altında olan maddeler: %s; bu maddeler ölçekle zayıf ilişkili (ya da ters kodlanmış) olabilir.", paste(worse, collapse = ", ")))
    better <- items[which(it$a > alpha + 0.005)]
    if (length(better)) interp <- paste0(interp, sprintf(" Şu maddeler silinirse alfa artıyor: %s.", paste(better, collapse = ", ")))
  } else {
    if (k < 3) rders_stop("TOO_FEW_OBS", "İki yarı yöntemi için en az 3 madde gerekir (SPSS iki yarıyı madde sayısına göre böler).", message = "need at least 3 items")
    h1 <- seq_len(ceiling(k / 2)); h2 <- setdiff(seq_len(k), h1)
    p1 <- rowSums(Xm[, h1, drop = FALSE]); p2 <- rowSums(Xm[, h2, drop = FALSE])
    a1 <- .rl_alpha(C[h1, h1, drop = FALSE]); a2 <- .rl_alpha(C[h2, h2, drop = FALSE])
    r <- stats::cor(p1, p2); sb_eq <- 2 * r / (1 + r)
    n1 <- length(h1); n2 <- length(h2); s12 <- stats::cov(p1, p2); sx <- stats::var(p1 + p2)
    sb_un <- .rl_sb_unequal(r, n1, n2)
    gut <- 2 * (1 - (stats::var(p1) + stats::var(p2)) / sx)
    rs <- rders_b_df(stat = c("Bölüm 1: Değer", "Bölüm 1: Madde Sayısı", "Bölüm 2: Değer", "Bölüm 2: Madde Sayısı", "Toplam Madde Sayısı",
                              "Formlar Arası Korelasyon", "Spearman-Brown Katsayısı: Eşit Uzunluk", "Spearman-Brown Katsayısı: Eşit Olmayan Uzunluk", "Guttman İki Yarı Katsayısı"),
                     value = c(a1, NA, a2, NA, NA, r, sb_eq, sb_un, gut), n = c(NA, n1, NA, n2, k, NA, NA, NA, NA),
                     `_group` = c(rep("Cronbach Alfa", 5), "Formlar Arası Korelasyon", "Spearman-Brown Katsayısı", "Spearman-Brown Katsayısı", "Guttman İki Yarı Katsayısı"))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("reliability_stats", "Güvenilirlik İstatistikleri", rs,
      list(list("stat", "", "text"), list("value", "Değer"), list("n", "Madde Sayısı", "integer")),
      footnotes = c(sprintf("a. Bölüm 1 maddeleri: %s.", paste(items[h1], collapse = ", ")), sprintf("b. Bölüm 2 maddeleri: %s.", paste(items[h2], collapse = ", ")),
                    if (n1 != n2) "c. Bölümlerin madde sayıları eşit değil; eşit olmayan uzunluk katsayısı raporlanır." else NULL))
    ss <- rders_b_df(part = c("Bölüm 1", "Bölüm 2", "Her İki Bölüm"), mean = c(mean(p1), mean(p2), mean(p1 + p2)),
      var = c(stats::var(p1), stats::var(p2), sx), sd = c(stats::sd(p1), stats::sd(p2), sqrt(sx)), k = c(n1, n2, k))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("scale_stats", "Ölçek İstatistikleri", ss,
      list(list("part", "", "text"), list("mean", "Ortalama"), list("var", "Varyans"), list("sd", "Std. Sapma"), list("k", "Madde Sayısı", "integer")))
    sbuse <- if (n1 == n2) sb_eq else sb_un
    apa <- sprintf("İki yarı güvenilirliği incelenmiştir (%d madde, N = %d). Yarılar arası korelasyon r = %s; Spearman-Brown düzeltmeli güvenilirlik %s, Guttman iki yarı katsayısı %s olarak bulunmuştur (Bölüm 1 α = %s, Bölüm 2 α = %s).",
                   k, n, rders_fmt_nolead(r), rders_fmt_nolead(sbuse), rders_fmt_nolead(gut), rders_fmt_nolead(a1), rders_fmt_nolead(a2))
    interp <- sprintf("Ölçek maddeleri iki yarıya bölündü ve iki yarının toplam puanları arasındaki korelasyon %s bulundu. Test uzunluğu iki katına çıktığında beklenen güvenilirlik (Spearman-Brown) %s'dir; .70 ve üzeri genellikle kabul edilebilir sayılır.", rders_fmt_nolead(r), rders_fmt_nolead(sbuse))
  }
  rders_b_finish("reliability", "Güvenilirlik Analizi", blocks, .rders_reliability_code(items, model, item_stats, item_total, inter_item), warnings, apa, interp)
}
