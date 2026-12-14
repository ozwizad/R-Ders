# Özel Tablolar (SPSS: Analiz > Tablolar > Özel Tablolar = CTABLES'ın öğretimde kullanılan çekirdeği). Sözleşme v0.4.
#  - Satırlarda 1-3 düzey iç içe (nesting) YA DA birden çok değişken alt alta (stacking); isteğe bağlı katman (en dış satır düzeyi, Katman %).
#  - Sütunlarda 1-3 düzey iç içe değişken.
#  - Kategorik hücre istatistikleri: Sayı, Satır %, Sütun %, Tablo %, Katman %; ölçek (özet) değişkeni istatistikleri:
#    Ortalama, Ortanca, SS, Min, Maks, Geçerli N, Toplam. Birden çok istatistik yan yana.
#  - Ara toplamlar (iç içe düzeylerde) ve genel toplam satırı/sütunu.
#  - Sütun oranı z testi ve sütun ortalaması t testi (isteğe bağlı Bonferroni), SPSS harf gösterimiyle (A, B, C...).
# Yalnızca base R + stats (K20).

.ct_stat_labels <- c(n = "Sayı", row_pct = "Satır %", col_pct = "Sütun %", total_pct = "Tablo %", layer_pct = "Katman %",
                     mean = "Ortalama", median = "Ortanca", sd = "Std. Sapma", min = "Minimum", max = "Maksimum", sv_n = "Geçerli N", sum = "Toplam")
.ct_scale_stats <- c("mean", "median", "sd", "min", "max", "sv_n", "sum")
.CT_MAX_CELLS <- 4000L

.ct_letters <- function(i) vapply(i, function(n) { s <- ""; while (n > 0) { r <- (n - 1) %% 26; s <- paste0(LETTERS[r + 1], s); n <- (n - 1) %/% 26 }; s }, "")
.ct_pct <- function(a, b) if (b > 0) 100 * a / b else NA_real_

# Hiyerarşik girdiler (satır ya da sütun): yaprak, ara toplam, genel toplam. codes: n x k tamsayı matrisi (dışarıdaki olgular 0).
# Her girdi: type, depth, path (düzey kodları), sel (mantıksal), scope (yüzde paydası için üst küme).
.ct_entries <- function(codes, ok, subtotals, total) {
  k <- ncol(codes); out <- list()
  if (k == 0L) return(list(list(type = "leaf", depth = 0L, path = integer(0), sel = ok, scope = ok)))
  leafu <- unique(codes[ok, , drop = FALSE])
  leafu <- leafu[do.call(order, lapply(seq_len(k), function(j) leafu[, j])), , drop = FALSE]
  msel <- function(pref) { s <- ok; for (j in seq_along(pref)) s <- s & codes[, j] == pref[j]; s }
  rec <- function(pref, rows) {
    j <- length(pref) + 1L
    for (cd in unique(rows[, j])) {
      sub <- rows[rows[, j] == cd, , drop = FALSE]; p2 <- c(pref, cd)
      if (j == k) out[[length(out) + 1L]] <<- list(type = "leaf", depth = k, path = p2, sel = msel(p2), scope = msel(pref))
      else {
        rec(p2, sub)
        if (subtotals) out[[length(out) + 1L]] <<- list(type = "sub", depth = j, path = p2, sel = msel(p2), scope = msel(p2))
      }
    }
  }
  rec(integer(0), leafu)
  if (total) out[[length(out) + 1L]] <- list(type = "total", depth = 0L, path = integer(0), sel = ok, scope = ok)
  out
}

.rders_custom_tables_code <- function(blocks, colv, sv, stats, totals, tests) {
  nc <- length(colv); code <- c("# Özel tablo (SPSS: Analiz > Tablolar > Özel Tablolar)")
  statf <- c(mean = "mean", median = "median", sd = "sd", min = "min", max = "max", sum = "sum")
  for (bi in seq_along(blocks)) {
    rv <- blocks[[bi]]; nr <- length(rv); allv <- c(rv, colv, sv); dm <- nr + nc
    code <- c(code, if (length(blocks) > 1) sprintf("\n# --- Blok %d: %s ---", bi, paste(rv, collapse = " > ")),
      sprintf("d <- data[complete.cases(data[, %s, drop = FALSE]), , drop = FALSE]   # satır/sütun değişkenlerinde eksik olan olgular dışarıda", rders_b_qv(c(rv, colv))),
      sprintf("kat <- list(%s)   # satır düzeyleri (iç içe)", paste0(rders_b_q(rv), " = d[[", rders_b_q(rv), "]]", collapse = ", ")))
    if (nc) code <- c(code, sprintf("sut <- list(%s)   # sütun düzeyleri (iç içe)", paste0(rders_b_q(colv), " = d[[", rders_b_q(colv), "]]", collapse = ", ")))
    code <- c(code, sprintf("tablo <- table(%s)", if (nc) "c(kat, sut)" else "kat"), "tablo                    # Sayı")
    pt <- function(m) if (length(m)) sprintf("prop.table(tablo, %s)", if (length(m) == 1) m else paste0("c(", paste(m, collapse = ", "), ")")) else "prop.table(tablo)"
    if ("row_pct" %in% stats && nc) code <- c(code, sprintf("round(100 * %s, 1)   # satır %%: satırın, en iç sütun değişkeni üzerindeki toplamına göre", pt(setdiff(seq_len(dm), dm))))
    if ("col_pct" %in% stats) code <- c(code, sprintf("round(100 * %s, 1)   # sütun %%: en iç satır değişkeni üzerindeki toplama göre", pt(setdiff(seq_len(dm), nr))))
    if ("total_pct" %in% stats) code <- c(code, "round(100 * prop.table(tablo), 1)   # tablo %")
    if ("layer_pct" %in% stats) code <- c(code, sprintf("round(100 * %s, 1)   # katman %% (ilk satır değişkeni = katman)", if (nr > 1 || nc > 0) pt(1) else "prop.table(tablo)"))
    if (!is.null(sv)) {
      grp <- if (nc) "c(kat, sut)" else "kat"
      for (f in intersect(c("mean", "median", "sd", "min", "max", "sum"), stats))
        code <- c(code, sprintf("tapply(d[[%s]], %s, function(x) %s(x, na.rm = TRUE))   # %s", rders_b_q(sv), grp, statf[[f]], .ct_stat_labels[[f]]))
      if ("sv_n" %in% stats) code <- c(code, sprintf("tapply(d[[%s]], %s, function(x) sum(is.finite(x)))   # %s", rders_b_q(sv), grp, .ct_stat_labels[["sv_n"]]))
    }
    if (totals || "subtotals" %in% tests) code <- c(code, "addmargins(tablo)      # kenar toplamları (ara ve genel)")
    if (nc && "props" %in% tests) code <- c(code,
      "# Sütun oranları z testi (SPSS: Sütun oranlarını karşılaştır): aynı üst düzeydeki sütun çiftleri, her satır için",
      "satir <- if (length(kat) > 1) interaction(kat[-length(kat)], drop = TRUE) else factor(rep(1, nrow(d)))   # yüzde kapsamı",
      "rk <- interaction(kat, drop = TRUE); ck <- interaction(sut, drop = TRUE)",
      "ust <- if (length(sut) > 1) interaction(sut[-length(sut)], drop = TRUE) else factor(rep(1, nrow(d)))",
      "for (r in levels(rk)) for (g in levels(ust)) {",
      "  kol <- levels(droplevels(ck[ust == g])); sc <- satir[which(rk == r)[1]]",
      "  for (i in seq_along(kol)) for (j in seq_along(kol)) if (i < j) {",
      "    x <- c(sum(rk == r & ck == kol[i]), sum(rk == r & ck == kol[j])); n <- c(sum(ck == kol[i] & satir == sc), sum(ck == kol[j] & satir == sc))",
      "    p <- prop.test(x, n, correct = FALSE)$p.value   # iki yönlü z testi (Bonferroni: p * karşılaştırma sayısı)",
      "    if (p * choose(length(kol), 2) < 0.05) cat(r, \":\", kol[i], \"-\", kol[j], \"farklı, p =\", round(p, 4), \"\\n\")",
      "  }",
      "}")
    if (nc && !is.null(sv) && "means" %in% tests) code <- c(code,
      "# Sütun ortalamaları t testi (eşit varyans varsayımıyla): aynı üst düzeydeki sütun çiftleri, her satır için",
      "rk <- interaction(kat, drop = TRUE); ck <- interaction(sut, drop = TRUE)",
      "ust <- if (length(sut) > 1) interaction(sut[-length(sut)], drop = TRUE) else factor(rep(1, nrow(d)))",
      "for (r in levels(rk)) for (g in levels(ust)) {",
      "  kol <- levels(droplevels(ck[ust == g]))",
      "  for (i in seq_along(kol)) for (j in seq_along(kol)) if (i < j) {",
      sprintf("    a <- d[[%s]][rk == r & ck == kol[i]]; b <- d[[%s]][rk == r & ck == kol[j]]", rders_b_q(sv), rders_b_q(sv)),
      "    if (sum(is.finite(a)) > 1 && sum(is.finite(b)) > 1) {",
      "      p <- t.test(a, b, var.equal = TRUE)$p.value",
      "      if (p * choose(length(kol), 2) < 0.05) cat(r, \":\", kol[i], \"-\", kol[j], \"ortalamalar farklı, p =\", round(p, 4), \"\\n\")",
      "    }",
      "  }",
      "}")
  }
  code
}

rders_custom_tables <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  rows <- rders_b_vars(opts, "rows"); colv <- rders_b_vars(opts, "col"); sv <- rders_b_vars(opts, "summary"); layer <- rders_b_vars(opts, "layer")
  rowmode <- rders_b_enum(opts, "rowmode", c("nested", "stacked"), "nested")
  stacked <- rowmode == "stacked"
  if (length(layer) > 1) rders_stop("UNKNOWN", "En çok bir katman değişkeni seçilebilir.")
  if (stacked && length(layer)) rders_stop("UNKNOWN", "Katman değişkeni yalnızca iç içe düzende kullanılır; 'Alt alta' düzeninde katmanı boş bırakın.")
  if (length(rows) < 1) rders_stop("UNKNOWN", "En az bir satır değişkeni seçin.")
  if (!stacked && length(rows) > 3) rders_stop("UNKNOWN", "İç içe düzende en çok 3 satır değişkeni seçilebilir (alt alta dizmek için 'Satır düzeni: alt alta' seçin).")
  if (stacked && length(rows) > 6) rders_stop("UNKNOWN", "Alt alta düzende en çok 6 satır değişkeni seçilebilir.")
  if (length(colv) > 3) rders_stop("UNKNOWN", "Sütunlarda en çok 3 düzey iç içe değişken seçilebilir.")
  if (length(sv) > 1) rders_stop("UNKNOWN", "En çok bir özet değişkeni seçilebilir.")
  layer <- if (length(layer)) layer else NULL; sv <- if (length(sv)) sv else NULL
  allv <- c(layer, rows, colv, sv)
  if (anyDuplicated(allv)) rders_stop("UNKNOWN", "Bir değişken yalnızca bir kutuda yer alabilir.")
  rders_check_vars(data, allv)
  stats <- intersect(names(.ct_stat_labels), rders_b_multi(opts, "stats", c("n", "col_pct")))
  if (!length(stats)) rders_stop("BAD_OPTION", "En az bir hücre istatistiği seçin.", message = "no statistic")
  totals <- rders_b_bool(opts, "totals", TRUE); subtotals <- rders_b_bool(opts, "subtotals", FALSE)
  t_props <- rders_b_bool(opts, "test_props", FALSE); t_means <- rders_b_bool(opts, "test_means", FALSE)
  alpha <- rders_b_num(opts, "alpha", 0.05)
  if (!is.finite(alpha) || alpha <= 0 || alpha >= 1) rders_stop("BAD_OPTION", "Anlamlılık düzeyi 0 ile 1 arasında olmalı.", message = "bad alpha")
  adjust <- rders_b_enum(opts, "adjust", c("bonferroni", "none"), "bonferroni")
  need_sv <- intersect(stats, .ct_scale_stats)
  if (length(need_sv) && is.null(sv)) rders_stop("BAD_OPTION", "Ortalama, ortanca, std. sapma, min, maks, geçerli N ya da toplam için bir özet (ölçek) değişkeni seçin.", message = "summary variable required")
  warnings <- list()
  if (!length(need_sv) && !is.null(sv)) { sv <- NULL; warnings[[length(warnings) + 1L]] <- rders_warning("SUMMARY_IGNORED", "Ölçek istatistiği seçilmediği için özet değişkeni kullanılmadı.") }
  if ((t_props || t_means) && !length(colv)) { t_props <- FALSE; t_means <- FALSE; warnings[[length(warnings) + 1L]] <- rders_warning("TEST_IGNORED", "Karşılaştırma testleri için sütun değişkeni gerekir; testler yapılmadı.") }
  if (t_props && !any(c("n", "col_pct") %in% stats)) rders_stop("BAD_OPTION", "Sütun oranı testi için hücre istatistiklerinden 'Sayı' ya da 'Sütun %' seçin.", message = "props test needs n/col_pct")
  if (t_means && !"mean" %in% stats) rders_stop("BAD_OPTION", "Sütun ortalaması testi için 'Ortalama' istatistiğini ve bir özet değişkeni seçin.", message = "means test needs mean")
  cat_vars <- c(layer, rows, colv)
  fl <- lapply(cat_vars, function(v) { x <- data[[v]]; if (is.factor(x)) droplevels(factor(x, ordered = FALSE)) else factor(x) })
  names(fl) <- cat_vars
  big <- vapply(fl, nlevels, 1L)
  if (any(big > 50)) rders_stop("UNKNOWN", sprintf("'%s' değişkeni %d düzeyli; özel tablolar kategorik (az düzeyli) değişkenler içindir (en çok 50).", cat_vars[which(big > 50)[1]], max(big)), message = "too many levels")
  sval <- NULL
  if (!is.null(sv)) sval <- rders_b_numeric(data[[sv]], sv, allow_ordered = FALSE)
  nall <- nrow(data)
  cod <- function(v) { x <- as.integer(fl[[v]]); x[is.na(x)] <- 0L; x }
  ok_c <- rep(TRUE, nall); for (v in colv) ok_c <- ok_c & !is.na(fl[[v]])
  blocks_vars <- if (stacked) lapply(rows, function(v) v) else list(c(layer, rows))
  # --- sütun girdileri (bütün bloklar için ortak) ---
  ccodes <- if (length(colv)) do.call(cbind, lapply(colv, cod)) else matrix(0L, nall, 0)
  if (length(colv)) ccodes[!ok_c, ] <- 0L
  cols <- .ct_entries(ccodes, ok_c, subtotals, totals && length(colv) > 0)
  leaf_cols <- which(vapply(cols, function(e) e$type == "leaf", TRUE))
  if (length(leaf_cols) > 60) rders_stop("UNKNOWN", sprintf("Sütun kombinasyonu çok fazla (%d). Sütun değişkenlerinin düzey sayısını azaltın.", length(leaf_cols)), message = "too many columns")
  if (!any(ok_c)) rders_stop("ALL_NA", "Seçilen sütun değişkenlerinde eksik olmayan hiç gözlem kalmadı.", fix = "colSums(!is.na(data))", message = "0 (non-NA) cases")
  ncol_e <- length(cols); ns <- length(stats)
  clabel <- function(e) {  # sütun grup etiketi parçaları (düzey başına)
    if (e$type == "total") return("Toplam")
    out <- character(0)
    for (j in seq_along(colv)) out <- c(out, if (j <= e$depth) sprintf("%s = %s", colv[j], levels(fl[[colv[j]]])[e$path[j]]) else if (j == e$depth + 1L) "Toplam" else "")
    out
  }
  # harfler: yalnızca yaprak sütunlar; karşılaştırma grupları = en iç düzey hariç yol aynı olanlar
  letters_of <- rep("", ncol_e); grp_of <- rep(NA_character_, ncol_e)
  if ((t_props || t_means) && length(colv)) {
    letters_of[leaf_cols] <- .ct_letters(seq_along(leaf_cols))
    for (j in leaf_cols) grp_of[j] <- paste(cols[[j]]$path[-length(cols[[j]]$path)], collapse = "/")
  }
  # --- satır blokları ---
  out_rows <- list(); apa_info <- NULL; n_first <- NA; has_group_rows <- FALSE
  kmax <- max(vapply(blocks_vars, length, 1L)); grand_n <- integer(0)
  nest_k <- if (stacked) 1L else length(blocks_vars[[1]])
  for (bi in seq_along(blocks_vars)) {
    rv <- blocks_vars[[bi]]; k <- length(rv)
    ok_b <- ok_c; for (v in rv) ok_b <- ok_b & !is.na(fl[[v]])
    if (!any(ok_b)) { if (stacked) { warnings[[length(warnings) + 1L]] <- rders_warning("BLOCK_EMPTY", sprintf("'%s' değişkeninde eksik olmayan gözlem yok; bu blok atlandı.", rv)); next } else rders_stop("ALL_NA", "Seçilen değişkenlerde eksik olmayan hiç gözlem kalmadı.", fix = "colSums(!is.na(data))", message = "0 (non-NA) cases") }
    rcodes <- do.call(cbind, lapply(rv, cod)); rcodes[!ok_b, ] <- 0L
    rents <- .ct_entries(rcodes, ok_b, subtotals && k >= 2L, totals)
    if (length(rents) * ncol_e > .CT_MAX_CELLS) rders_stop("UNKNOWN", sprintf("Tablo çok büyük (%d satır × %d sütun grubu). Düzey sayısını ya da düzeyleri azaltın.", length(rents), ncol_e), message = "table too large")
    Nb <- sum(ok_b); grand_n <- c(grand_n, Nb)
    if (nall - Nb > 0) warnings <- c(warnings, if (stacked) list(rders_warning("NA_REMOVED", sprintf("'%s' bloğunda %d gözlem eksik veri nedeniyle çıkarıldı.", rv, nall - Nb))) else rders_b_na_warning(nall - Nb))
    has_layer <- length(layer) > 0 && !stacked
    for (ri in seq_along(rents)) {
      r <- rents[[ri]]
      lsel <- if (has_layer && r$depth >= 1L) (ok_b & rcodes[, 1] == r$path[1]) else ok_b
      # etiketler
      lev_lab <- function(L) levels(fl[[rv[L]]])[r$path[L]]
      row <- list()
      if (stacked) { row[["_group"]] <- rv; row$label <- if (r$type == "total") "Toplam" else lev_lab(1) }
      else if (k == 1L) { row[["_group"]] <- rv[1]; row$label <- if (r$type == "total") "Toplam" else lev_lab(1) }
      else {
        row[["_group"]] <- if (r$type == "total") "" else lev_lab(1)
        lab <- rep("", k); first <- FALSE
        if (r$type == "leaf") for (L in 2:k) lab[L] <- lev_lab(L)
        else if (r$type == "sub") { if (r$depth >= 2L) for (L in 2:r$depth) lab[L] <- lev_lab(L); if (r$depth + 1L <= k) lab[r$depth + 1L] <- "Toplam" }
        else lab[k] <- "Toplam"
        if (r$type == "sub") lab[seq_len(r$depth)[-1]] <- ""   # ara toplam satırında üst düzey etiketleri tekrar yazılmaz
        for (L in seq_len(k)[-1]) { if (L < k) row[[paste0("g", L)]] <- lab[L] }
        row$label <- lab[k]
      }
      row[["_indent"]] <- if (!stacked && k == 2L && r$type == "leaf") 1L else 0L
      row[["_bold"]] <- r$type != "leaf"
      row[["_k"]] <- k
      row[["_rtype"]] <- r$type
      # hücreler
      cache <- vector("list", ncol_e)
      for (j in seq_len(ncol_e)) {
        cc <- cols[[j]]; sel <- r$sel & cc$sel; n <- sum(sel)
        cd <- sum(cc$sel & r$scope); rd <- sum(r$sel & cc$scope)
        v <- if (!is.null(sval)) { x <- sval[sel]; x[is.finite(x)] } else numeric(0)
        cache[[j]] <- list(n = n, cd = cd, v = v)
        pre <- if (cc$type == "total") "t" else paste0("c", j)
        for (s in stats) {
          row[[paste0(pre, "_", s)]] <- switch(s,
            n = n, row_pct = .ct_pct(n, rd), col_pct = .ct_pct(n, cd), total_pct = .ct_pct(n, Nb), layer_pct = .ct_pct(n, sum(lsel & ok_c)),
            mean = if (length(v)) mean(v) else NA_real_, median = if (length(v)) stats::median(v) else NA_real_,
            sd = if (length(v) > 1) stats::sd(v) else NA_real_, min = if (length(v)) min(v) else NA_real_,
            max = if (length(v)) max(v) else NA_real_, sv_n = length(v), sum = if (length(v)) sum(v) else NA_real_)
        }
      }
      # karşılaştırma testleri (yalnızca yaprak satırlar, yaprak sütunlar)
      if ((t_props || t_means) && r$type == "leaf") {
        for (g in unique(grp_of[leaf_cols])) {
          cj <- leaf_cols[grp_of[leaf_cols] == g]; m <- length(cj)
          if (m < 2L) next
          a2 <- if (adjust == "bonferroni") alpha / choose(m, 2) else alpha
          for (ia in cj) {
            hp <- character(0); hm <- character(0)
            for (ib in cj) if (ib != ia) {
              A <- cache[[ia]]; B <- cache[[ib]]
              if (t_props && A$cd > 0 && B$cd > 0) {
                pa <- A$n / A$cd; pb <- B$n / B$cd; pp <- (A$n + B$n) / (A$cd + B$cd); se <- sqrt(pp * (1 - pp) * (1 / A$cd + 1 / B$cd))
                if (is.finite(se) && se > 0) { p <- 2 * stats::pnorm(-abs((pa - pb) / se)); if (p < a2 && pa > pb) hp <- c(hp, letters_of[ib]) }
              }
              if (t_means && length(A$v) > 1 && length(B$v) > 1) {
                df <- length(A$v) + length(B$v) - 2; sp2 <- ((length(A$v) - 1) * stats::var(A$v) + (length(B$v) - 1) * stats::var(B$v)) / df
                se <- sqrt(sp2 * (1 / length(A$v) + 1 / length(B$v)))
                if (is.finite(se) && se > 0) { p <- 2 * stats::pt(-abs((mean(A$v) - mean(B$v)) / se), df); if (p < a2 && mean(A$v) > mean(B$v)) hm <- c(hm, letters_of[ib]) }
              }
            }
            if (length(hp)) { key <- if ("col_pct" %in% stats) "col_pct" else "n"; kk <- paste0("c", ia, "_", key); row[[kk]] <- list(v = row[[kk]], flag = paste(hp, collapse = "")) }
            if (length(hm)) { kk <- paste0("c", ia, "_mean"); row[[kk]] <- list(v = row[[kk]], flag = paste(hm, collapse = "")) }
          }
        }
      }
      out_rows[[length(out_rows) + 1L]] <- row
      if (r$type == "leaf") {
        tn <- sum(r$sel & ok_c)
        lab_full <- paste(vapply(seq_len(k), function(L) lev_lab(L), ""), collapse = " / ")
        apa_info <- c(apa_info, list(list(lab = lab_full, n = tn, N = Nb, mean = if (!is.null(sval)) { x <- sval[r$sel & ok_c]; x <- x[is.finite(x)]; if (length(x)) mean(x) else NA_real_ } else NA_real_)))
      }
    }
  }
  if (!length(out_rows)) rders_stop("ALL_NA", "Seçilen değişkenlerde eksik olmayan hiç gözlem kalmadı.", fix = "colSums(!is.na(data))", message = "0 (non-NA) cases")
  # satır meta alanlarını ayıkla; ara toplam satırlarında _group korunur (birleşik hücre)
  for (i in seq_along(out_rows)) { out_rows[[i]][["_k"]] <- NULL; out_rows[[i]][["_rtype"]] <- NULL }
  # g2.. sütunlarında yalnızca grup başında göster (SPSS birleşik hücre görünümü)
  if (!stacked && nest_k >= 3L) {
    for (L in 2:(nest_k - 1L)) {
      key <- paste0("g", L); prevkey <- NULL
      last <- NULL
      for (i in seq_along(out_rows)) { v <- out_rows[[i]][[key]]; grp <- out_rows[[i]][["_group"]]
        if (!is.null(last) && !is.na(last$g) && nzchar(v) && v == last$v && grp == last$grp) out_rows[[i]][[key]] <- "" else if (nzchar(v)) last <- list(v = v, grp = grp, g = TRUE) }
    }
  }
  # --- sütun tanımları ---
  stub_hdr <- paste(c(layer, rows), collapse = if (stacked) " + " else " > ")
  stype <- function(s) switch(s, n = "integer", sv_n = "integer", row_pct = "percent", col_pct = "percent", total_pct = "percent", layer_pct = "percent", "number")
  sdig <- function(s) if (s %in% c("n", "sv_n")) NULL else if (grepl("pct", s)) 1L else 2L
  spec <- list(rders_col("label", stub_hdr, "text"))
  nstub <- 1L
  if (!stacked && nest_k >= 3L) { for (L in 2:(nest_k - 1L)) { spec <- c(list(rders_col(paste0("g", L), if (L <= length(blocks_vars[[1]])) blocks_vars[[1]][L] else "", "text")), spec) ; nstub <- nstub + 1L } }
  # sıra: g2.. sonra label (yukarıdaki c() başa ekler; g2, g3 sırasına çevir)
  if (nstub > 1L) { gs <- spec[seq_len(nstub - 1L)]; gs <- gs[order(vapply(gs, function(z) z$key, ""))]; spec <- c(gs, spec[nstub]) }
  for (j in seq_len(ncol_e)) for (s in stats) spec[[length(spec) + 1L]] <- rders_col(if (cols[[j]]$type == "total") paste0("t_", s) else paste0("c", j, "_", s), .ct_stat_labels[[s]], stype(s), sdig(s))
  # üst başlıklar
  kc <- length(colv)
  lab_leaf <- function(j) { p <- clabel(cols[[j]]); paste0(p[length(p)], if (nzchar(letters_of[j])) paste0(" (", letters_of[j], ")") else "") }
  gl1 <- list(rders_b_grp("", nstub)); gl2 <- NULL
  if (kc == 0L) gl1[[2]] <- rders_b_grp("Tümü", ns)
  else if (kc == 1L) for (j in seq_len(ncol_e)) gl1[[length(gl1) + 1L]] <- rders_b_grp(if (cols[[j]]$type == "total") "Toplam" else lab_leaf(j), ns)
  else {
    gl2 <- list(rders_b_grp("", nstub))
    outer_lab <- vapply(cols, function(e) if (e$type == "total") "Toplam" else sprintf("%s = %s", colv[1], levels(fl[[colv[1]]])[e$path[1]]), "")
    inner_lab <- vapply(seq_len(ncol_e), function(j) {
      e <- cols[[j]]; if (e$type == "total") return("")
      p <- clabel(e)[-1]
      if (e$type == "sub") return("Toplam")
      paste0(paste(p, collapse = " / "), if (nzchar(letters_of[j])) paste0(" (", letters_of[j], ")") else "")
    }, "")
    for (j in seq_len(ncol_e)) gl1[[length(gl1) + 1L]] <- rders_b_grp(inner_lab[j], ns)
    # dış satır: ardışık aynı dış etiketleri birleştir
    j <- 1L
    while (j <= ncol_e) { j2 <- j; while (j2 < ncol_e && outer_lab[j2 + 1L] == outer_lab[j] && cols[[j]]$type != "total") j2 <- j2 + 1L; gl2[[length(gl2) + 1L]] <- rders_b_grp(outer_lab[j], ns * (j2 - j + 1L)); j <- j2 + 1L }
    # alt satırda alt toplam sütunu: dış etiket zaten ait olduğu gruptur
  }
  fn <- character(0)
  pcts <- intersect(stats, c("row_pct", "col_pct", "total_pct", "layer_pct"))
  if ("row_pct" %in% pcts) fn <- c(fn, "Satır %: hücre sayısı / satır toplamı (iç içe sütunlarda en iç sütun değişkeninin toplamı üzerinden).")
  if ("col_pct" %in% pcts) fn <- c(fn, sprintf("Sütun %%: hücre sayısı / sütun toplamı%s.", if (nest_k >= 2L && !stacked) " (en iç satır değişkeninin toplamı üzerinden: her üst kategori içinde %100'e tamamlanır)" else ""))
  if ("total_pct" %in% pcts) fn <- c(fn, sprintf("Tablo %%: hücre sayısı / tablo toplamı (N = %s).", paste(grand_n, collapse = ", ")))
  if ("layer_pct" %in% pcts) fn <- c(fn, if (length(layer)) sprintf("Katman %%: hücre sayısı / '%s' katmanının toplamı.", layer) else "Katman %: katman değişkeni seçilmediği için Tablo % ile aynıdır.")
  if (length(need_sv) && !is.null(sv)) fn <- c(fn, sprintf("%s: '%s' değişkeninin hücredeki geçerli değerlerinden hesaplanır.", paste(.ct_stat_labels[need_sv], collapse = ", "), sv))
  if (stacked) fn <- c(fn, "Alt alta dizilen her değişken kendi geçerli gözlemleriyle hesaplanır.")
  if (t_props || t_means) {
    fn <- c(fn, sprintf("Hücredeki harf: o sütunun değeri, harfi verilen sütunun değerinden anlamlı olarak büyüktür (aynı üst başlık altındaki sütunlar; α = %s; %s).",
      sub("^0", "", format(alpha)), if (adjust == "bonferroni") "Bonferroni düzeltmesi" else "düzeltmesiz"))
    if (t_props) fn <- c(fn, "Sütun oranları iki yönlü z testiyle (birleşik oran) karşılaştırılmıştır.")
    if (t_means) fn <- c(fn, "Sütun ortalamaları iki yönlü t testiyle (eşit varyans varsayımıyla) karşılaştırılmıştır.")
  }
  ttl <- sprintf("Özel Tablo: %s%s", paste(c(layer, rows), collapse = if (stacked) " + " else " > "), if (kc) paste0(" × ", paste(colv, collapse = " > ")) else "")
  tb <- list(type = "table", id = "custom_table", title = ttl, columns = spec, rows = out_rows)
  if (!is.null(gl2)) tb$columnGroups2 <- gl2
  tb$columnGroups <- gl1
  if (length(fn)) tb$footnotes <- I(fn)
  blocks <- list(rders_block_heading(sprintf("Özel Tablolar: %s", paste(c(layer, rows, colv), collapse = " × "))), tb)
  # APA + yorum
  top <- apa_info[[which.max(vapply(apa_info, function(z) z$n, 0))]]
  apa <- sprintf("N = %d olgunun %s değişkenine göre dağılımında en kalabalık grup %s idi (n = %d, %%%s).", as.integer(top$N), paste(c(layer, rows), collapse = " ve "), top$lab, as.integer(top$n), rders_fmt(100 * top$n / top$N, 1))
  if (!is.null(sv) && "mean" %in% stats) {
    mm <- vapply(apa_info, function(z) z$mean, 0)
    if (any(is.finite(mm))) { hi <- which.max(mm); apa <- paste0(apa, sprintf(" %s ortalaması en yüksek grup %s idi (M = %s).", sv, apa_info[[hi]]$lab, rders_fmt(mm[hi]))) }
  }
  interp <- sprintf("Bu tablo, olguları %s%s kategorilerine göre döküm yapar. %s%s%s",
    paste(c(layer, rows), collapse = if (stacked) ", " else " ve "), if (kc) paste0(" ile ", paste(colv, collapse = " ve ")) else "",
    if (any(c("row_pct", "col_pct") %in% stats)) "Satır yüzdesi, her satır grubunun içinde sütun kategorilerinin dağılımını; sütun yüzdesi, her sütun içinde satır kategorilerinin dağılımını gösterir: hangisini kullanacağınız hangi gruba göre karşılaştırma yapmak istediğinize bağlıdır. " else "",
    if (t_props || t_means) "Hücredeki harfler, o sütunun başka bir sütundan anlamlı biçimde büyük olduğunu gösterir; çok sayıda karşılaştırma yapıldığı için Bonferroni düzeltmesi kullanmak yanlış pozitifleri azaltır. " else "",
    if (!is.null(sv)) "Ortalama ve ortanca birbirinden çok farklıysa dağılım çarpık olabilir. Bu tablo betimseldir; gruplar arası farkların anlamlılığı için ilgili testi (ki-kare, t testi, ANOVA) kullanın." else "Bu tablo betimseldir; gruplar arası ilişkinin anlamlılığı için ki-kare bağımsızlık testini (Çapraz Tablolar) kullanın.")
  tests <- c(if (t_props) "props", if (t_means) "means", if (subtotals) "subtotals")
  rders_b_finish("custom_tables", "Özel Tablolar", blocks, .rders_custom_tables_code(lapply(blocks_vars, identity), colv, sv, stats, totals, tests), warnings, apa, interp)
}
