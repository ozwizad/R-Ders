# Özel Tablolar (sade) (SPSS: Analiz > Tablolar > Özel Tablolar'ın öğretim için sadeleştirilmiş alt kümesi). Sözleşme v0.3.
# Satır değişkenleri (1-2 katman, iç içe), isteğe bağlı sütun değişkeni ve isteğe bağlı özet (ölçek) değişkeni;
# hücrede N, satır %, sütun %, toplam %, ortalama, SS, ortanca. Yalnızca base R + stats (K20).

.ct_stat_labels <- c(n = "N", row_pct = "Satır %", col_pct = "Sütun %", total_pct = "Toplam %", mean = "Ortalama", sd = "Std. Sapma", median = "Ortanca")

.rders_custom_tables_code <- function(rows, colv, sv, stats, totals) {
  allv <- c(rows, colv, sv)
  rr <- paste0("d[[", vapply(rows, rders_b_q, ""), "]]", collapse = ", ")
  code <- c("# Özel tablo (SPSS: Analiz > Tablolar > Özel Tablolar, sade)",
    sprintf("d <- na.omit(data[, %s, drop = FALSE])   # satır/sütun/özet değişkenlerinde eksik olan olgular dışarıda", rders_b_qv(allv)),
    sprintf("kat <- list(%s)   # satır katmanları (iç içe)", paste0(vapply(rows, rders_b_q, ""), " = d[[", vapply(rows, rders_b_q, ""), "]]", collapse = ", ")))
  if (!is.null(colv)) code <- c(code, sprintf("sut <- d[[%s]]   # sütun değişkeni", rders_b_q(colv)))
  tb <- if (!is.null(colv)) "tablo <- table(c(kat, list(sut)))" else "tablo <- table(kat)"
  code <- c(code, tb, "tablo                    # N")
  nr <- length(rows)
  if ("row_pct" %in% stats && !is.null(colv)) code <- c(code, sprintf("round(100 * prop.table(tablo, 1:%d), 1)   # satır %% (satır katmanlarının toplamına göre)", nr))
  if ("col_pct" %in% stats && !is.null(colv)) code <- c(code, sprintf("round(100 * prop.table(tablo, %s), 1)   # sütun %%%s", if (nr == 2) "c(1, 3)" else "2", if (nr == 2) " (en dış satır katmanı içinde)" else ""))
  if ("col_pct" %in% stats && is.null(colv)) code <- c(code, "round(100 * prop.table(tablo), 1)   # sütun değişkeni yok: yüzde = toplama göre")
  if ("total_pct" %in% stats) code <- c(code, "round(100 * prop.table(tablo), 1)   # toplam %")
  if (!is.null(sv)) {
    grp <- if (!is.null(colv)) "c(kat, list(sut))" else "kat"
    for (f in intersect(c("mean", "sd", "median"), stats))
      code <- c(code, sprintf("tapply(d[[%s]], %s, %s)   # %s", rders_b_q(sv), grp, c(mean = "mean", sd = "sd", median = "median")[[f]], .ct_stat_labels[[f]]))
  }
  if (totals) code <- c(code, "addmargins(tablo)      # kenar toplamları")
  code
}

rders_custom_tables <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  rows <- rders_b_vars(opts, "rows"); colv <- rders_b_vars(opts, "col"); sv <- rders_b_vars(opts, "summary")
  if (length(rows) < 1 || length(rows) > 2) rders_stop("UNKNOWN", "1 ya da 2 satır değişkeni seçin (iki katmanlı tablo: ikincisi birincinin içine yerleşir).")
  if (length(colv) > 1) rders_stop("UNKNOWN", "En çok bir sütun değişkeni seçilebilir.")
  if (length(sv) > 1) rders_stop("UNKNOWN", "En çok bir özet değişkeni seçilebilir.")
  colv <- if (length(colv)) colv else NULL; sv <- if (length(sv)) sv else NULL
  allv <- c(rows, colv, sv)
  if (anyDuplicated(allv)) rders_stop("UNKNOWN", "Bir değişken yalnızca bir kutuda yer alabilir.")
  rders_check_vars(data, allv)
  stats <- intersect(names(.ct_stat_labels), rders_b_multi(opts, "stats", c("n", "col_pct")))
  if (!length(stats)) rders_stop("BAD_OPTION", "En az bir hücre istatistiği seçin.", message = "no statistic")
  totals <- rders_b_bool(opts, "totals", TRUE)
  need_sv <- intersect(stats, c("mean", "sd", "median"))
  if (length(need_sv) && is.null(sv)) rders_stop("BAD_OPTION", "Ortalama, std. sapma ya da ortanca için bir özet (ölçek) değişkeni seçin.", message = "summary variable required")
  warnings <- list()
  if (!length(need_sv) && !is.null(sv)) { sv <- NULL; warnings[[1]] <- rders_warning("SUMMARY_IGNORED", "Ortalama/SS/ortanca seçilmediği için özet değişkeni kullanılmadı.") }
  cat_vars <- c(rows, colv)
  cc <- rders_b_cc(data, cat_vars)
  if (cc$n == 0) rders_stop("ALL_NA", "Seçilen değişkenlerde eksik olmayan hiç gözlem kalmadı.", fix = "colSums(!is.na(data))", message = "0 (non-NA) cases")
  d <- cc$d; n <- cc$n; warnings <- c(rders_b_na_warning(cc$removed), warnings)
  sval <- NULL
  if (!is.null(sv)) sval <- rders_b_numeric(data[[sv]][cc$idx], sv, allow_ordered = FALSE)
  fl <- lapply(cat_vars, function(v) { x <- d[[v]]; if (is.factor(x)) droplevels(factor(x, ordered = FALSE)) else factor(x) })
  names(fl) <- cat_vars
  big <- vapply(fl, nlevels, 1L); if (any(big > 50)) rders_stop("UNKNOWN", sprintf("'%s' değişkeni %d düzeyli; özel tablolar kategorik (az düzeyli) değişkenler içindir (en çok 50).", cat_vars[which(big > 50)[1]], max(big)), message = "too many levels")
  r1 <- fl[[1]]; r2 <- if (length(rows) == 2) fl[[2]] else NULL
  cf <- if (!is.null(colv)) fl[[length(fl)]] else factor(rep("Tümü", n))
  # satır birleşimleri
  rkey <- if (is.null(r2)) as.character(r1) else paste(as.character(r1), as.character(r2), sep = "\r")
  combos <- if (is.null(r2)) data.frame(a = levels(r1), b = NA_character_, stringsAsFactors = FALSE)
            else { g <- expand.grid(b = levels(r2), a = levels(r1), stringsAsFactors = FALSE); g[, c("a", "b")] }
  ckey <- if (is.null(r2)) combos$a else paste(combos$a, combos$b, sep = "\r")
  keep <- ckey %in% rkey; combos <- combos[keep, , drop = FALSE]; ckey <- ckey[keep]   # boş birleşimleri gösterme
  cl <- levels(cf); nc <- length(cl)
  N <- matrix(0, length(ckey), nc)
  for (i in seq_along(ckey)) for (j in seq_len(nc)) N[i, j] <- sum(rkey == ckey[i] & cf == cl[j])
  rtot <- rowSums(N); outer_of <- if (is.null(r2)) rep("", nrow(N)) else combos$a
  coltot_out <- vapply(seq_len(nrow(N)), function(i) colSums(N[outer_of == outer_of[i], , drop = FALSE]), numeric(nc))   # nc × satır
  coltot_out <- matrix(coltot_out, nc)
  cellstat <- function(f, idx) {   # idx: satır birleşimi indeksi (ya da NULL = tümü), j: sütun
    function(j) {
      sel <- if (is.null(idx)) rep(TRUE, n) else rkey == ckey[idx]
      if (!is.null(j)) sel <- sel & cf == cl[j]
      v <- sval[sel]; v <- v[is.finite(v)]
      if (!length(v)) return(NA_real_)
      switch(f, mean = mean(v), sd = if (length(v) > 1) stats::sd(v) else NA_real_, median = stats::median(v))
    }
  }
  mk_row <- function(label, grp, bold, indent, nrow_i, nvec, rowtot, coltots, idx) {
    r <- list(label = label)
    cols_j <- seq_len(nc)
    for (j in cols_j) for (s in stats) {
      key <- paste0("c", j, "_", s)
      r[[key]] <- switch(s, n = nvec[j], row_pct = if (rowtot > 0) 100 * nvec[j] / rowtot else NA_real_,
        col_pct = if (coltots[j] > 0) 100 * nvec[j] / coltots[j] else NA_real_, total_pct = 100 * nvec[j] / n,
        mean = , sd = , median = cellstat(s, idx)(if (is.null(colv)) NULL else j))
    }
    if (!is.null(colv) && totals) for (s in stats) {
      key <- paste0("t_", s)
      r[[key]] <- switch(s, n = rowtot, row_pct = if (rowtot > 0) 100 else NA_real_, col_pct = if (sum(coltots) > 0) 100 * rowtot / sum(coltots) else NA_real_,
        total_pct = 100 * rowtot / n, mean = , sd = , median = cellstat(s, idx)(NULL))
    }
    r[["_group"]] <- grp; r[["_indent"]] <- indent; r[["_bold"]] <- bold
    as.data.frame(r, stringsAsFactors = FALSE, check.names = FALSE)
  }
  dfs <- list()
  for (i in seq_along(ckey)) {
    ct <- coltot_out[, i]
    dfs[[length(dfs) + 1]] <- mk_row(if (is.null(r2)) combos$a[i] else combos$b[i], if (is.null(r2)) rows[1] else combos$a[i], FALSE, if (is.null(r2)) 0 else 1, i, N[i, ], rtot[i], ct, i)
  }
  if (totals) {
    allcol <- colSums(N)
    dfs[[length(dfs) + 1]] <- mk_row("Toplam", "", TRUE, 0, NA, allcol, sum(N), allcol, NULL)
  }
  out <- do.call(rbind, dfs)
  # sütun tanımları
  stype <- function(s) switch(s, n = "integer", row_pct = "percent", col_pct = "percent", total_pct = "percent", "number")
  spec <- list(list("label", if (is.null(r2)) rows[1] else paste(rows, collapse = " > "), "text"))
  grps <- list(rders_b_grp("", 1))
  for (j in seq_len(nc)) {
    for (s in stats) spec[[length(spec) + 1]] <- list(paste0("c", j, "_", s), .ct_stat_labels[[s]], stype(s), if (s %in% c("mean", "sd", "median")) 2L else if (s == "n") NULL else 1L)
    grps[[length(grps) + 1]] <- rders_b_grp(if (is.null(colv)) "Tümü" else sprintf("%s = %s", colv, cl[j]), length(stats))
  }
  if (!is.null(colv) && totals) {
    for (s in stats) spec[[length(spec) + 1]] <- list(paste0("t_", s), .ct_stat_labels[[s]], stype(s), if (s %in% c("mean", "sd", "median")) 2L else if (s == "n") NULL else 1L)
    grps[[length(grps) + 1]] <- rders_b_grp("Toplam", length(stats))
  }
  spec <- lapply(spec, function(z) { z <- z[!vapply(z, is.null, TRUE)]; z })
  cols <- lapply(spec, function(s) { dg <- if (length(s) >= 4) as.integer(s[[4]]) else NULL; rders_col(s[[1]], s[[2]], s[[3]], dg) })
  tb <- rders_block_table("custom_table", sprintf("Özel Tablo: %s%s", paste(rows, collapse = " > "), if (!is.null(colv)) paste0(" × ", colv) else ""), out, cols,
    columnGroups = grps,
    footnotes = c(sprintf("Satır %% = hücre N / satır toplamı; sütun %% = hücre N / sütun toplamı%s; toplam %% = hücre N / genel toplam (N = %d).",
                  if (!is.null(r2)) " (en dış satır değişkeninin her kategorisi içinde)" else "", n),
                  if (!is.null(sv)) sprintf("Ortalama, SS ve ortanca '%s' değişkeninin hücredeki geçerli değerlerinden hesaplanır.", sv)))
  blocks <- list(rders_block_heading(sprintf("Özel Tablolar: %s", paste(c(rows, colv), collapse = " × "))), tb)

  # APA + yorum
  top1 <- which.max(rtot)
  lab_top <- if (is.null(r2)) combos$a[top1] else paste(combos$a[top1], combos$b[top1], sep = " / ")
  apa <- sprintf("Toplam N = %d olgunun %s değişkenine göre dağılımında en kalabalık grup %s idi (n = %d, %%%s).", n, paste(rows, collapse = " ve "), lab_top, as.integer(rtot[top1]), rders_fmt(100 * rtot[top1] / n, 1))
  if (!is.null(sv) && "mean" %in% stats) {
    mm <- vapply(seq_along(ckey), function(i) cellstat("mean", i)(NULL), 0)
    if (any(is.finite(mm))) { hi <- which.max(mm); apa <- paste0(apa, sprintf(" %s ortalaması en yüksek grup %s idi (M = %s).", sv, if (is.null(r2)) combos$a[hi] else paste(combos$a[hi], combos$b[hi], sep = " / "), rders_fmt(mm[hi]))) }
  }
  interp <- sprintf("Bu tablo, olguları %s%s kategorilerine göre döküm yapar. %s%s",
    paste(rows, collapse = " ve "), if (!is.null(colv)) paste0(" ile ", colv) else "",
    if (any(c("row_pct", "col_pct") %in% stats)) "Satır yüzdesi, her satır grubunun içinde sütun kategorilerinin dağılımını; sütun yüzdesi, her sütun içinde satır kategorilerinin dağılımını gösterir: hangisini kullanacağınız hangi gruba göre karşılaştırma yapmak istediğinize bağlıdır. " else "",
    if (!is.null(sv)) "Ortalama ve ortanca birbirinden çok farklıysa dağılım çarpık olabilir. Bu tablo betimseldir; gruplar arası farkların anlamlılığı için ilgili testi (ki-kare, t testi, ANOVA) kullanın." else "Bu tablo betimseldir; gruplar arası ilişkinin anlamlılığı için ki-kare bağımsızlık testini (Çapraz Tablolar) kullanın.")
  rders_b_finish("custom_tables", "Özel Tablolar", blocks, .rders_custom_tables_code(rows, colv, sv, stats, totals), warnings, apa, interp)
}
