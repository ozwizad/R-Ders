# R-Ders: ortak yardımcılar
# Bağımlılık: YOK (yalnızca base R + stats). car/lmtest/readxl/haven isteğe bağlı, varsa doğrulama için.
# Dosyalar UTF-8'dir; WebR'da source(file, encoding = "UTF-8") ile yükleyin.

rders_version <- "0.1.0"

# ---- JSON (paketsiz, base R) -------------------------------------------------
# jsonlite::toJSON(auto_unbox=TRUE, na="null", digits=NA, null="null") ile aynı biçim.
# WebR'da hiçbir paket indirilmeden çalışabilmek için kendi yazarımız (K9).
rders_json_str <- function(x) {
  x <- enc2utf8(as.character(x))
  x <- gsub("\\\\", "\\\\\\\\", x)
  x <- gsub("\"", "\\\\\"", x, fixed = FALSE)
  x <- gsub("\n", "\\\\n", x); x <- gsub("\r", "\\\\r", x); x <- gsub("\t", "\\\\t", x)
  x <- gsub("[\x01-\x08\x0b\x0c\x0e-\x1f]", "", x, perl = TRUE)
  paste0("\"", x, "\"")
}
rders_json_atom <- function(v) {
  if (is.factor(v)) v <- as.character(v)
  if (is.logical(v)) return(ifelse(is.na(v), "null", ifelse(v, "true", "false")))
  if (is.numeric(v)) {
    out <- ifelse(is.finite(v), formatC(v, digits = 15, format = "g"), "null")
    out <- trimws(out)
    out <- sub("^(-?)\\.", "\\10.", out)
    return(out)
  }
  if (inherits(v, "Date") || inherits(v, "POSIXt")) v <- format(v)
  ifelse(is.na(v), "null", rders_json_str(v))
}
rders_to_json <- function(x) {
  if (is.null(x)) return("null")
  if (is.data.frame(x)) {
    if (nrow(x) == 0) return("[]")
    return(rders_to_json(rders_df_rows(x)))
  }
  if (is.list(x)) {
    nm <- names(x)
    parts <- vapply(x, rders_to_json, character(1), USE.NAMES = FALSE)
    if (!is.null(nm) && length(x) > 0 && all(nzchar(nm))) {
      return(paste0("{", paste0(rders_json_str(nm), ":", parts, collapse = ","), "}"))
    }
    if (!is.null(nm) && length(x) == 0) return("{}")
    return(paste0("[", paste(parts, collapse = ","), "]"))
  }
  if (is.matrix(x)) x <- as.vector(x)
  a <- rders_json_atom(x)
  if (length(a) == 1 && is.null(attr(x, "rders_array")) && !inherits(x, "AsIs")) return(a)
  paste0("[", paste(a, collapse = ","), "]")
}

# ---- Hata altyapısı ---------------------------------------------------------
# Kodlar: MISSING_PACKAGE, NON_NUMERIC, ALL_NA, TOO_FEW_OBS, SINGULAR_FIT, UNKNOWN
rders_stop <- function(code, trMessage, fix = "", message = trMessage) {
  stop(structure(
    class = c("rders_error", "error", "condition"),
    list(message = message, call = NULL, code = code,
         trMessage = trMessage, fix = fix)
  ))
}

rders_error_list <- function(code, message, trMessage, fix = "") {
  list(error = list(code = code, message = message,
                    trMessage = trMessage, fix = fix))
}

# Bir ifadeyi çalıştırır; hata olursa sözleşmedeki hata JSON'unu döndürür.
rders_safe <- function(expr) {
  # Dosya bölme/ağırlık sırasında (rders_run içinde) hata koşulları dışarı geçer: grup bazında yakalanır (blocks.R)
  if (isTRUE(.rders_state$list_mode)) return(expr)
  tryCatch(expr,
    rders_error = function(e) {
      rders_to_json(rders_error_list(e$code, conditionMessage(e), e$trMessage, e$fix))
    },
    error = function(e) {
      msg <- conditionMessage(e)
      tr <- rders_translate_error(msg)
      rders_to_json(rders_error_list(tr$code, msg, tr$trMessage, tr$fix))
    })
}

rders_require <- function(pkg, why = "") {
  if (!requireNamespace(pkg, quietly = TRUE)) {
    rders_stop("MISSING_PACKAGE",
      sprintf("'%s' paketi yüklü değil%s.", pkg, if (nzchar(why)) paste0(" (", why, ")") else ""),
      fix = sprintf("install.packages('%s')", pkg),
      message = sprintf("there is no package called '%s'", pkg))
  }
  invisible(TRUE)
}

rders_has <- function(pkg) requireNamespace(pkg, quietly = TRUE)

# ---- Biçim yardımcıları (APA metni için) ------------------------------------
rders_fmt <- function(x, d = 2) sprintf(paste0("%.", d, "f"), x)
# 3 anlamlı basamak (varsayılan): küçük katsayı/OR değerleri 0.00 diye yuvarlanmasın (ör. -0.0318, 0.000310);
# 1e-4'ün altı ve 1e5'in üstü bilimsel gösterim (3.10e-05). NA -> "NA".
rders_fmt_sig <- function(x, sig = 3) {
  vapply(as.numeric(x), function(v) {
    if (is.na(v)) return("NA")
    if (!is.finite(v)) return(if (v > 0) "∞" else "-∞")
    if (v == 0) return("0")
    a <- abs(v)
    if (a >= 1e5 || a < 1e-4) return(formatC(v, digits = sig - 1, format = "e"))
    sprintf(paste0("%.", max(0, sig - 1 - floor(log10(a))), "f"), v)
  }, "")
}
rders_fmt_nolead <- function(x, d = 2) sub("^(-?)0\\.", "\\1.", sprintf(paste0("%.", d, "f"), x))
# "< .001" veya "= .021"
rders_fmt_p <- function(p) {
  if (is.na(p)) return("= NA")
  if (p < .001) "< .001" else paste0("= ", sub("^0\\.", ".", sprintf("%.3f", p)))
}

# ---- Tablo yardımcıları -----------------------------------------------------
rders_col <- function(key, label, type = "number", digits = NULL) {
  col <- list(key = key, label = label, type = type)
  if (!is.null(digits)) col$digits <- digits
  col
}

rders_df_rows <- function(df) {
  lapply(seq_len(nrow(df)), function(i) {
    r <- as.list(df[i, , drop = FALSE])
    lapply(r, function(v) {
      if (is.factor(v)) v <- as.character(v)
      if (is.numeric(v) && length(v) == 1 && !is.finite(v)) v <- NA_real_
      v
    })
  })
}

rders_table <- function(id, title, apaNumber, df, columns, note = NULL) {
  tb <- list(id = id, title = title, apaNumber = apaNumber,
             columns = columns, rows = rders_df_rows(df))
  if (!is.null(note)) tb$note <- note
  tb
}

rders_warning <- function(code, message) list(code = code, message = message)

# Sonlu olmayanları NA yap, vektörü dizi olarak korumak için I() ile sar
rders_arr <- function(x) { x <- as.numeric(x); x[!is.finite(x)] <- NA; I(x) }

# n'den fazlaysa eşit aralıklı en çok `max_n` indeks (tekrarlanabilir, rastgelesiz)
rders_sample_idx <- function(n, max_n = 500) {
  if (n <= max_n) seq_len(n) else unique(round(seq(1, n, length.out = max_n)))
}

# Arka tik ile değişken adı (sözdizimsel olmayan adlar için). YALNIZCA GÖSTERİLEN (öğretim) kodu içindir ve
# hiçbir zaman çalıştırılmaz. Ters tırnak ve ters bölü encodeString ile kaçışlanır (kontrol karakterleri de \n gibi
# kaçışlanır), böylece her ad TEK bir simge olarak ayrışır (Y2). Çalıştırılan hiçbir kod adlardan formül KURMAZ:
# analizler adları iç adlara (.v1, .v2, ...) eşler.
rders_bt <- function(x) {
  x <- as.character(x)
  ifelse(make.names(x) == x, x, encodeString(x, quote = "`"))
}

rders_prepare_df <- function(data) {
  if (!is.data.frame(data)) data <- as.data.frame(data, stringsAsFactors = FALSE)
  data
}

rders_check_vars <- function(data, vars) {
  miss <- setdiff(vars, names(data))
  if (length(miss)) {
    rders_stop("UNKNOWN",
      sprintf("Veride bulunamayan değişken(ler): %s.", paste(miss, collapse = ", ")),
      fix = "names(data)  # mevcut değişken adlarını listeler",
      message = sprintf("object '%s' not found", miss[1]))
  }
}
