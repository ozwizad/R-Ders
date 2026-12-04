# R-Ders: Analiz-2 (çok değişkenli, kalite kontrol, yaşam çözümlemesi) ortak yardımcıları.
# Yalnızca base R + stats + utils (K20). Tüm adlar .d_ önekiyle başlar. Çıktı bağlamı .a_ctx() ile aynıdır.

# Tablo: spec = list(list(key, label, type, digits), ...)  ; df = data.frame
.d_tab <- function(ctx, id, title, df, spec, groups = NULL, footnotes = NULL, note = NULL, apa = TRUE) {
  cols <- lapply(spec, function(s) {
    type <- if (length(s) >= 3) s[[3]] else "number"
    dg <- if (length(s) >= 4) as.integer(s[[4]]) else 3L
    .a_c(s[[1]], s[[2]], type, dg)
  })
  rows <- if (nrow(df)) rders_df_rows(df) else list()
  .a_table(ctx, id, title, rows, cols, groups = groups, footnotes = footnotes, note = note, apa = apa)
}
.d_df <- function(...) data.frame(..., stringsAsFactors = FALSE, check.names = FALSE)

# Sayısal matris hazırlama: liste bazında eksik değer silme, sabit değişken denetimi.
# Dönüş: X (matris), idx (özgün satırlar), nt (toplam satır)
.d_matrix <- function(data, vars, ctx, what = "Analiz", min_n = 3, check_const = TRUE) {
  X <- do.call(cbind, lapply(vars, function(v) as.numeric(data[[v]]))); colnames(X) <- vars
  ok <- stats::complete.cases(X)
  .a_na_warn(ctx, sum(!ok), what)
  X <- X[ok, , drop = FALSE]
  .a_need_n(nrow(X), min_n, what)
  if (check_const) {
    cs <- vars[apply(X, 2, stats::sd) == 0]
    if (length(cs)) rders_stop("CONSTANT", sprintf("Sabit (tüm değerleri aynı) değişken(ler): %s. Varyansı sıfır olan değişkenlerle bu analiz yapılamaz; bunları çıkarın.", paste(cs, collapse = ", ")),
      fix = "sapply(data[vars], sd, na.rm = TRUE)  # sd = 0 olanları çıkarın", message = "zero variance variable")
  }
  list(X = X, idx = which(ok), nt = nrow(data))
}
# Tam uzunlukta kaydedilecek sütun (eksik satırlar NA)
.d_full <- function(idx, nt, v) { out <- rep(NA_real_, nt); out[idx] <- as.numeric(v); out }
.d_saved <- function(name, label, values, measure = "scale")
  list(name = name, label = label, measure = measure, values = rders_arr(values))
.d_pf <- function(Fv, d1, d2) stats::pf(Fv, d1, d2, lower.tail = FALSE)
.d_pchi <- function(x, df) stats::pchisq(x, df, lower.tail = FALSE)
.d_num_lit <- function(x) paste0("c(", paste(trimws(formatC(as.numeric(x), digits = 10, format = "g")), collapse = ", "), ")")
.d_lbl <- function(data, opts, slot, idx) {
  v <- as.character(unlist(opts[[slot]])); v <- v[!is.na(v) & nzchar(v)]
  if (!length(v)) return(as.character(idx))
  rders_check_vars(data, v[1]); as.character(data[[v[1]]])[idx]
}
.d_thin <- function(n, max_n = 2000) rders_sample_idx(n, max_n)
# SPSS yöntemiyle tek bir eşik cümlesi için etki sözcüğü
.d_corr_word <- function(r) .a_r_word(r)
