# Betimsel İstatistikler (SPSS: Analyze > Descriptive Statistics > Descriptives) — sözleşme v0.2

# SPSS uyumlu çarpıklık (G1) ve fazla basıklık (G2); base R, psych gerekmez.
rders_skew <- function(x) {
  x <- x[!is.na(x)]; n <- length(x)
  if (n < 3) return(NA_real_)
  m <- mean(x); s2 <- sum((x - m)^2) / n
  if (s2 == 0) return(NA_real_)
  g1 <- (sum((x - m)^3) / n) / s2^1.5
  g1 * sqrt(n * (n - 1)) / (n - 2)
}
rders_kurt <- function(x) {
  x <- x[!is.na(x)]; n <- length(x)
  if (n < 4) return(NA_real_)
  m <- mean(x); s2 <- sum((x - m)^2) / n
  if (s2 == 0) return(NA_real_)
  g2 <- (sum((x - m)^4) / n) / s2^2 - 3
  ((n - 1) / ((n - 2) * (n - 3))) * ((n + 1) * g2 + 6)
}

# Tüm özet istatistikler (geçerli gözlemler üzerinden)
.a_desc_stats <- function(x) {
  v <- x[!is.na(x) & is.finite(x)]; n <- length(v)
  sdv <- if (n > 1) stats::sd(v) else NA_real_
  list(n = n, miss = length(x) - n, mean = if (n) mean(v) else NA_real_,
       se_mean = if (n > 1) sdv / sqrt(n) else NA_real_, sd = sdv, var = if (n > 1) sdv^2 else NA_real_,
       min = if (n) min(v) else NA_real_, max = if (n) max(v) else NA_real_,
       range = if (n) max(v) - min(v) else NA_real_, sum = if (n) sum(v) else NA_real_,
       median = if (n) stats::median(v) else NA_real_,
       skew = rders_skew(v), se_skew = .a_se_skew(n), kurt = rders_kurt(v), se_kurt = .a_se_kurt(n))
}

.a_desc_spec <- list(   # SPSS sütun sırası
  n = list("N", "integer"), range = list("Ranj", "number"), min = list("Minimum", "number"),
  max = list("Maksimum", "number"), sum = list("Toplam", "number"), mean = list("Ortalama", "number"),
  sd = list("Std. sapma", "number"), var = list("Varyans", "number"), median = list("Medyan", "number"),
  skew = list("Çarpıklık", "number"), kurt = list("Basıklık", "number"))

rders_descriptives <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    allst <- c("n", "mean", "se_mean", "sum", "sd", "var", "range", "min", "max", "median", "skew", "kurt")
    vars <- .a_slot(data, opts, "vars", min = 1, max = 50, numeric = TRUE, label = "Değişkenler")
    st <- .a_multi(opts, "stats", c("n", "mean", "sd", "min", "max"), allst)
    if (!length(st)) rders_stop("BAD_OPTION", "En az bir istatistik seçin.", message = "no statistics selected")
    save_z <- .a_bool(opts, "save_z", FALSE)
    ctx <- .a_ctx()

    S <- list()
    for (v in vars) {
      x <- data[[v]]
      if (all(is.na(x))) { .a_warn(ctx, "ALL_NA", sprintf("'%s' değişkeninin tüm değerleri eksik; atlandı.", v)); next }
      S[[v]] <- .a_desc_stats(x)
      .a_na_warn(ctx, S[[v]]$miss, sprintf("'%s'", v))
    }
    if (!length(S)) rders_stop("ALL_NA", "Seçilen değişkenlerin hepsi tamamen eksik; analiz yapılamadı.", fix = "colSums(!is.na(data))")
    ok <- names(S)
    lw <- sum(stats::complete.cases(data[, ok, drop = FALSE]))

    # sütunlar: SPSS sırasıyla; ortalama/çarpıklık/basıklık için Std. Hata alt sütunu
    cols <- list(.a_c("variable", "Değişken", "text")); groups <- list(.a_gm("", 1))
    keys <- character()
    for (k in names(.a_desc_spec)) {
      if (!k %in% st) next
      lab <- .a_desc_spec[[k]][[1]]; ty <- .a_desc_spec[[k]][[2]]
      if (k == "mean" && "se_mean" %in% st) {
        cols <- c(cols, list(.a_c("mean", "İstatistik"), .a_c("se_mean", "Std. hata"))); groups <- c(groups, list(.a_gm(lab, 2)))
        keys <- c(keys, "mean", "se_mean")
      } else if (k %in% c("skew", "kurt")) {
        cols <- c(cols, list(.a_c(k, "İstatistik", "number", 3), .a_c(paste0("se_", k), "Std. hata", "number", 3)))
        groups <- c(groups, list(.a_gm(lab, 2))); keys <- c(keys, k, paste0("se_", k))
      } else {
        cols <- c(cols, list(.a_c(k, lab, ty, 2))); groups <- c(groups, list(.a_gm("", 1))); keys <- c(keys, k)
      }
    }
    rows <- lapply(ok, function(v) c(list(variable = v), S[[v]][keys]))
    rows[[length(rows) + 1L]] <- c(list(variable = "Geçerli N (liste bazında)"), setNames(as.list(rep(NA_real_, length(keys))), keys))
    rows[[length(rows)]]$n <- if ("n" %in% keys) lw else NA
    if (!"n" %in% keys) { cols <- c(cols, list(.a_c("n", "N", "integer"))); groups <- c(groups, list(.a_gm("", 1)))
      for (r in seq_along(rows)) rows[[r]]$n <- if (r <= length(ok)) S[[ok[r]]]$n else lw }
    .a_heading(ctx, "Betimsel İstatistikler")
    .a_table(ctx, "descriptives", "Betimsel İstatistikler", rows, cols, groups,
             footnotes = "Çarpıklık (G1) ve basıklık (G2) SPSS ile aynı düzeltmeli formüllerle hesaplanmıştır; eksik değerler değişken bazında dışlanmıştır.")

    # APA + yorum
    sent <- vapply(ok, function(v) { s <- S[[v]]
      sprintf("%s için ortalama %s, standart sapma %s (n = %d)", v, .a_fmt(s$mean), .a_fmt(s$sd), s$n) }, "")
    .a_text(ctx, "apa", paste0(paste(sent, collapse = "; "), "."))
    msg <- vapply(ok, function(v) { s <- S[[v]]
      zs <- s$skew / s$se_skew; zk <- s$kurt / s$se_kurt
      shape <- if (is.na(zs) || is.na(zk)) "" else if (abs(zs) < 1.96 && abs(zk) < 1.96)
        "Çarpıklık ve basıklık değerleri sıfırdan anlamlı sapmıyor; dağılım yaklaşık simetrik ve normal gibi görünüyor."
        else if (abs(zs) >= 1.96) sprintf("Çarpıklık (%s) sıfırdan anlamlı farklı: dağılım %s çarpık; ortalama yerine medyan da incelenmeli.", .a_fmt(s$skew), if (s$skew > 0) "sağa" else "sola")
        else "Basıklık sıfırdan anlamlı farklı: dağılımın kuyrukları normalden farklı."
      sprintf("%s: değerler %s ile %s arasında, ortalama %s (SS = %s). %s", v, .a_fmt(s$min), .a_fmt(s$max), .a_fmt(s$mean), .a_fmt(s$sd), shape) }, "")
    .a_text(ctx, "interpretation", c(msg, "Not: Standart hata oranları (çarpıklık/SH) ±1,96'yı geçerse dağılım normalden anlamlı sapmış sayılır; küçük örneklemde kesin karar için grafik ve normallik testine de bakın."))

    saved <- NULL
    if (save_z) {
      cl <- list(); nm_exist <- names(data)
      for (v in ok) {
        x <- data[[v]]; z <- (x - S[[v]]$mean) / S[[v]]$sd
        nm <- paste0("Z", v); nm <- make.unique(c(nm_exist, nm), sep = "_")[length(nm_exist) + 1L]; nm_exist <- c(nm_exist, nm)
        cl[[length(cl) + 1L]] <- list(name = nm, label = paste0("Standartlaştırılmış değer: ", v), measure = "scale", values = rders_arr(z))
      }
      saved <- list(columns = cl)
    }
    q <- .a_vec(ok)
    ctx$code <- c("# Betimsel istatistikler (SPSS: Analiz > Betimsel İstatistikler > Betimsel)",
      sprintf("degiskenler <- %s", q),
      "# Çarpıklık (G1) ve basıklık (G2): SPSS ile aynı düzeltmeli formüller",
      "skew <- function(x) { x <- na.omit(x); n <- length(x); m <- mean(x); s2 <- sum((x-m)^2)/n",
      "  (sum((x-m)^3)/n)/s2^1.5 * sqrt(n*(n-1))/(n-2) }",
      "kurt <- function(x) { x <- na.omit(x); n <- length(x); m <- mean(x); s2 <- sum((x-m)^2)/n",
      "  ((n-1)/((n-2)*(n-3))) * ((n+1)*((sum((x-m)^4)/n)/s2^2 - 3) + 6) }",
      "ozet <- function(x) c(N = sum(!is.na(x)), Min = min(x, na.rm = TRUE), Maks = max(x, na.rm = TRUE),",
      "                      Ort = mean(x, na.rm = TRUE), SH = sd(x, na.rm = TRUE)/sqrt(sum(!is.na(x))),",
      "                      SS = sd(x, na.rm = TRUE), Var = var(x, na.rm = TRUE),",
      "                      Carpiklik = skew(x), Basiklik = kurt(x), Medyan = median(x, na.rm = TRUE))",
      "t(sapply(degiskenler, function(v) ozet(data[[v]])))",
      "sum(complete.cases(data[degiskenler]))   # Geçerli N (liste bazında)")
    if (save_z) ctx$code <- c(ctx$code, "# Standartlaştırılmış (z) değerleri yeni değişken olarak kaydet",
      "for (v in degiskenler) data[[paste0(\"Z\", v)]] <- as.numeric(scale(data[[v]]))")
    .a_done(ctx, "descriptives", "Betimsel İstatistikler", saved)
  })
}
