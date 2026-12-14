# R-Ders: B mühendisi ortak yardımcıları (linreg, logreg, reliability, factor, nonparametrik, grafikler)
# Yalnızca base R + stats + utils. Tüm adlar rders_b_ önekiyle başlar.

# ---- opts okuma -------------------------------------------------------------
rders_b_vars <- function(opts, slot) {
  v <- opts[[slot]]
  if (is.null(v)) return(character(0))
  v <- as.character(unlist(v))
  v[!is.na(v) & nzchar(v)]
}
rders_b_bool <- function(opts, name, default = FALSE) {
  v <- opts[[name]]
  if (is.null(v) || !length(v) || is.na(v[[1]])) return(default)
  isTRUE(as.logical(v[[1]]))
}
rders_b_num <- function(opts, name, default) {
  v <- suppressWarnings(as.numeric(unlist(opts[[name]])[1]))
  if (!length(v) || is.na(v)) default else v
}
rders_b_str <- function(opts, name, default = "") {
  v <- opts[[name]]
  if (is.null(v) || !length(v) || is.na(v[[1]])) return(default)
  as.character(v[[1]])
}
rders_b_multi <- function(opts, name, default = character(0)) {
  v <- opts[[name]]
  if (is.null(v)) return(default)
  as.character(unlist(v))
}
rders_b_enum <- function(opts, name, choices, default = choices[1]) {
  v <- rders_b_str(opts, name, default)
  if (!v %in% choices) rders_stop("BAD_OPTION",
    sprintf("'%s' seçeneği için geçersiz değer: '%s'. Geçerli değerler: %s.", name, v, paste(choices, collapse = ", ")),
    message = "invalid option")
  v
}

# ---- veri hazırlama ---------------------------------------------------------
# Liste bazında eksik değer silme. idx = özgün satır numaraları.
rders_b_cc <- function(data, vars) {
  rders_check_vars(data, vars)
  d <- data[, vars, drop = FALSE]
  ok <- stats::complete.cases(d)
  list(d = d[ok, , drop = FALSE], idx = which(ok), n_total = nrow(d), n = sum(ok),
       removed = nrow(d) - sum(ok))
}
rders_b_na_warning <- function(removed, what = "gözlem") {
  if (removed > 0) list(rders_warning("NA_REMOVED",
    sprintf("%d %s eksik veri nedeniyle çıkarıldı.", removed, what))) else list()
}
# Sayısala çevir: sayısal -> aynen; sıralı faktör -> düzey kodu; diğerleri hata.
rders_b_numeric <- function(x, name, allow_ordered = TRUE) {
  if (is.numeric(x)) return(as.numeric(x))
  if (is.logical(x)) return(as.numeric(x))
  if (allow_ordered && is.ordered(x)) return(as.numeric(as.integer(x)))
  # Sayı kodlu kategorik (ör. .csv'den Nominal gelen Likert 1-5): SPSS gibi sayısal kodlarıyla kullan
  if (is.factor(x)) {
    lv <- suppressWarnings(as.numeric(levels(x)))
    if (length(lv) && !anyNA(lv)) return(lv[as.integer(x)])
  }
  rders_stop("NON_NUMERIC",
    sprintf("'%s' değişkeni sayısal değil. Bu analiz sayısal (Scale) ya da sıralı (Ordinal) değişken gerektirir.", name),
    fix = "Değişken Görünümü'nde bu değişkenin Ölçü sütununu 'Ölçek' yapın (yalnızca sayı içeriyorsa); metin ise analizde kategorik bir değişken kullanın.",
    message = "argument is not numeric or logical")
}
rders_b_factor <- function(x) {
  if (is.factor(x)) return(droplevels(factor(x, ordered = FALSE)))
  factor(x)
}
# İki düzeyli gruplama: levels_opt "A,B" biçiminde olabilir.
rders_b_two_groups <- function(x, levels_opt = "", name = "grup") {
  g <- rders_b_factor(x)
  lv <- levels(g)
  if (nzchar(trimws(levels_opt))) {
    want <- trimws(strsplit(levels_opt, ",", fixed = TRUE)[[1]])
    if (length(want) != 2 || !all(want %in% lv))
      rders_stop("NOT_TWO_LEVELS", sprintf("'%s' için belirtilen iki grup değeri bulunamadı. Mevcut düzeyler: %s.", name, paste(lv, collapse = ", ")),
                 message = "groups not found")
    lv <- want
  }
  if (length(lv) < 2) rders_stop("NOT_TWO_LEVELS", sprintf("'%s' değişkeninin en az iki düzeyi olmalı.", name), message = "need two levels")
  if (length(lv) > 2 && !nzchar(trimws(levels_opt)))
    rders_stop("NOT_TWO_LEVELS", sprintf("'%s' değişkeninin %d düzeyi var; iki grup seçin ('Gruplar' kutusuna iki değer yazın) ya da K bağımsız örneklem testini kullanın.", name, length(lv)),
               message = "grouping variable must have two levels")
  factor(as.character(g), levels = lv)
}

# ---- biçim ------------------------------------------------------------------
rders_b_pp <- function(p) vapply(p, function(x) paste0("p ", rders_fmt_p(x)), "", USE.NAMES = FALSE)            # "p < .001" / "p = .021"
rders_b_q <- function(v) encodeString(as.character(v), quote = "\"")  # kod içinde güvenli dizgi
rders_b_qv <- function(v) paste0("c(", paste(rders_b_q(v), collapse = ", "), ")")
rders_b_list <- function(v) paste(v, collapse = ", ")
rders_b_df <- function(...) data.frame(..., stringsAsFactors = FALSE, check.names = FALSE)
rders_b_cols <- function(spec) {
  lapply(spec, function(s) {
    key <- s[[1]]; label <- s[[2]]; type <- if (length(s) >= 3) s[[3]] else "number"
    dg <- if (length(s) >= 4) as.integer(s[[4]]) else if (type == "number") 3L else NULL
    rders_col(key, label, type, dg)
  })
}
rders_b_tbl <- function(id, title, df, spec, footnotes = NULL, groups = NULL, note = NULL, vertical = FALSE, vgroups = NULL) {
  if (vertical) return(rders_b_vtbl(id, title, df, spec, footnotes = footnotes, note = note, vgroups = vgroups))
  rders_block_table(id, title, df, rders_b_cols(spec), columnGroups = groups,
                    footnotes = footnotes, note = note)
}
# SPSS "Test İstatistikleri" düzeni: satır = istatistik, sütun = değişken (NPAR TESTS tabloları dikeydir).
# df: değişken başına bir satır; spec: (anahtar, etiket, tür, ondalık) listesi. İlk spec metin türündeyse
# değişken/çift adıdır (sütun başlığı olur); yoksa tek sütun, başlıksız. Tamamen boş (NA) istatistik satırları atlanır.
# Her satırda `statKey` = özgün sütun anahtarı (testler ve ders paketi kontrolleri için). vgroups: istatistik anahtarı -> satır grubu
# adı (ör. "En Uç Farklar"); grubu olmayan satırlar, gruplar varsa, etiketini grup hücresinde taşır.
rders_b_vtbl <- function(id, title, df, spec, footnotes = NULL, note = NULL, vgroups = NULL) {
  has_lab <- length(spec[[1]]) >= 3 && identical(spec[[1]][[3]], "text")
  labs <- if (has_lab) as.character(df[[spec[[1]][[1]]]]) else rep("", nrow(df))
  body <- if (has_lab) spec[-1] else spec
  cols <- c(list(rders_col("stat", "", "text")), lapply(seq_len(nrow(df)), function(j) rders_col(paste0("v", j), labs[j], "number", 3)))
  rows <- list()
  for (s in body) {
    key <- s[[1]]; label <- s[[2]]; type <- if (length(s) >= 3) s[[3]] else "number"
    dg <- if (length(s) >= 4) as.integer(s[[4]]) else 3L
    vals <- lapply(seq_len(nrow(df)), function(j) { v <- df[[key]][j]; if (type == "text") (if (is.na(v)) NA_character_ else as.character(v)) else (if (is.na(v)) NA_real_ else as.numeric(v)) })
    if (all(vapply(vals, function(v) length(v) != 1L || is.na(v), TRUE))) next
    r <- list(stat = label, statKey = key)
    for (j in seq_along(vals)) r[[paste0("v", j)]] <- vals[[j]]
    if (type %in% c("pvalue", "integer", "text")) r[["_type"]] <- type else r[["_digits"]] <- dg
    if (!is.null(vgroups)) { g <- vgroups[[key]]; if (is.null(g)) { r[["_group"]] <- label; r$stat <- "" } else r[["_group"]] <- g }
    rows[[length(rows) + 1L]] <- r
  }
  b <- list(type = "table", id = id, title = title, columns = cols, rows = rows)
  if (length(footnotes)) b$footnotes <- I(as.character(footnotes))
  if (!is.null(note)) b$note <- note
  b
}
rders_b_grp <- function(label, span) list(label = label, span = span)

# n'den fazlaysa eşit aralıklı seyrelt
rders_b_thin <- function(n, max_n = 2000) rders_sample_idx(n, max_n)
rders_b_arr <- function(x) rders_arr(x)
rders_b_sarr <- function(x) I(as.character(x))

# Kolmogorov dağılımı (asimptotik) P(K > z)
rders_b_pkolm <- function(z) {
  if (!is.finite(z) || z <= 0) return(1)
  if (z > 8) return(0)
  k <- 1:100
  p <- 2 * sum((-1)^(k - 1) * exp(-2 * k^2 * z^2))
  min(1, max(0, p))
}

# Eşit değerlerin (tie) t sayıları
rders_b_ties <- function(x) { tb <- tabulate(match(x, unique(x))); tb[tb > 1] }

# Ağırlıklı ortalama (SPSS) yüzdelik: tip 6
rders_b_q6 <- function(x, p) as.numeric(stats::quantile(x, p, type = 6, names = FALSE))

# Histogram verisi (sözleşme: breaks, counts, normal, mean, sd, n)
rders_b_hist <- function(x, bins = 0, normal = TRUE, breaks = NULL) {
  x <- x[is.finite(x)]; n <- length(x)
  if (n == 0) return(NULL)
  if (is.null(breaks)) {
    if (bins > 0) {
      r <- range(x); if (r[1] == r[2]) r <- r + c(-0.5, 0.5)
      breaks <- pretty(r, bins)
      if (length(breaks) - 1 != bins) breaks <- seq(r[1], r[2], length.out = bins + 1)
    } else {
      breaks <- pretty(range(x), grDevices_nclass_sturges(n))
    }
  }
  counts <- tabulate(as.integer(cut(x, breaks, include.lowest = TRUE)), nbins = length(breaks) - 1)
  m <- mean(x); s <- if (n > 1) stats::sd(x) else NA_real_
  nrm <- NULL
  if (normal && is.finite(s) && s > 0) {
    xs <- seq(min(breaks), max(breaks), length.out = 100)
    w <- (max(breaks) - min(breaks)) / (length(breaks) - 1)
    nrm <- list(x = rders_b_arr(xs), y = rders_b_arr(n * w * stats::dnorm(xs, m, s)))
  }
  list(breaks = rders_b_arr(breaks), counts = I(as.integer(counts)), normal = nrm,
       mean = m, sd = s, n = n)
}
grDevices_nclass_sturges <- function(n) ceiling(log2(n) + 1)

# Normal dağılım P-P / Q-Q verisi
rders_b_qq <- function(z) {
  z <- sort(z[is.finite(z)]); n <- length(z)
  th <- stats::qnorm(stats::ppoints(n))
  qi <- rders_b_thin(n)
  q <- stats::quantile(z, c(.25, .75), names = FALSE); tq <- stats::qnorm(c(.25, .75))
  sl <- (q[2] - q[1]) / (tq[2] - tq[1]); ic <- q[1] - sl * tq[1]
  rng <- range(th)
  list(theoretical = rders_b_arr(th[qi]), sample = rders_b_arr(z[qi]),
       line = list(x = rders_b_arr(rng), y = rders_b_arr(ic + sl * rng)))
}

# Kaydedilecek sütun
rders_b_saved_col <- function(name, label, values_full, measure = "scale") {
  list(name = name, label = label, measure = measure, values = rders_b_arr(values_full))
}

# Ortalama sıralar (ties = ortalama)
rders_b_rank <- function(x) rank(x, ties.method = "average")

# Güvenli sayısal dize ayrıştırma ("1, 2,3")
rders_b_parse_nums <- function(txt) {
  if (is.null(txt) || !nzchar(trimws(txt))) return(numeric(0))
  v <- suppressWarnings(as.numeric(gsub(",", ".", trimws(strsplit(txt, "[;[:space:]]+|,\\s+")[[1]]), fixed = TRUE)))
  v[!is.na(v)]
}

# Sonuç sarmalayıcı: apa + yorum bloklarını ekler
rders_b_finish <- function(analysis, title, blocks, code, warnings, apa, interp, saved = NULL) {
  if (!is.null(apa) && length(apa) && nzchar(apa[1])) blocks[[length(blocks) + 1]] <- rders_block_text(apa, "apa")
  if (!is.null(interp) && length(interp) && nzchar(interp[1])) blocks[[length(blocks) + 1]] <- rders_block_text(interp, "interpretation")
  rders_result(analysis, title, blocks, code = paste(code, collapse = "\n"), warnings = warnings, saved = saved)
}

# SPSS "." boş hücre için sayı yerine NA kullanılır.
rders_b_sig_word <- function(p, alpha = .05) if (is.finite(p) && p < alpha) "anlamlı" else "anlamlı değil"
rders_b_signif_phrase <- function(p, yes, no) if (is.finite(p) && p < .05) yes else no

rders_b_cap <- function(x) paste0(toupper(substr(x, 1, 1)), substr(x, 2, nchar(x)))
