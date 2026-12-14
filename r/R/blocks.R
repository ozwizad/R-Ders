# R-Ders: çıktı blokları (sözleşme v0.2) ve analiz dağıtıcısı
# Her analiz rders_<id>(data, opts) biçiminde yazılır ve rders_result(...) döndürür.

rders_block_heading <- function(text) list(type = "heading", text = text)

rders_block_text <- function(text, style = c("apa", "interpretation", "note")) {
  list(type = "text", style = match.arg(style), text = paste(text, collapse = " "))
}

# df: data.frame (satırlar), columns: rders_col(...) listesi
# columnGroups: list(list(label=, span=), ...) ; footnotes: character
rders_block_table <- function(id, title, df, columns, apaNumber = NULL,
                              columnGroups = NULL, footnotes = NULL, note = NULL) {
  b <- list(type = "table", id = id, title = title, columns = columns,
            rows = rders_df_rows(df))
  if (!is.null(apaNumber)) b$apaNumber <- apaNumber
  if (!is.null(columnGroups)) b$columnGroups <- columnGroups
  if (length(footnotes)) b$footnotes <- I(as.character(footnotes))
  if (!is.null(note)) b$note <- note
  b
}

# kind: histogram | bar | pie | box | scatter | line | qq | scree ; data: sözleşmedeki yapı
rders_block_plot <- function(id, title, kind, data, xLabel = NULL, yLabel = NULL) {
  b <- list(type = "plot", id = id, title = title, kind = kind, data = data)
  if (!is.null(xLabel)) b$xLabel <- xLabel
  if (!is.null(yLabel)) b$yLabel <- yLabel
  b
}

# items: list(list(name=, statistic=, p=, passed=, message=), ...)
rders_block_assumptions <- function(items) list(type = "assumptions", items = items)

# Sonuç: blocks listesi; warnings listesi; saved = list(columns = list(...))
rders_result <- function(analysis, title, blocks, code = "", warnings = list(), saved = NULL) {
  out <- list(analysis = analysis, title = title, code = code,
              blocks = blocks, warnings = warnings)
  if (!is.null(saved)) out$saved <- saved
  if (isTRUE(.rders_state$list_mode)) return(out)   # dosya bölme / ağırlık: sonuç listesi birleştirilecek
  rders_to_json(out)
}

# Dahili durum: list_mode = TRUE iken rders_result JSON yerine liste döndürür (yalnızca rders_run içinde).
.rders_state <- new.env(parent = emptyenv())
.rders_state$list_mode <- FALSE

# opts yardımcıları: katalogdaki varsayılanlarla güvenli okuma
rders_opt <- function(opts, name, default = NULL) {
  v <- opts[[name]]
  if (is.null(v) || (length(v) == 1 && is.na(v))) default else v
}
rders_has_opt <- function(opts, name, value) value %in% rders_opt(opts, name, character(0))

# ---- Olguları Ağırlıklandır (SPSS WEIGHT; sözleşme v0.3) ----------------------
# Ağırlık değişkeni tamsayıya yuvarlanır; satırlar o kadar çoğaltılır. NA / <= 0 / yuvarlayınca 0 olan satırlar düşer.
# Analiz fonksiyonları ağırlıktan habersizdir. Dönen veri çerçevesinde attr "rders_notes" = list(warnings=, code=) taşınır.
.RDERS_WEIGHT_MAX <- 5e6
rders_apply_weight <- function(data, opts) {
  wv <- opts[[".weight"]]
  if (is.null(wv) || length(wv) != 1L || is.na(wv) || !nzchar(wv)) return(data)
  wv <- as.character(wv)
  if (!(wv %in% names(data)))
    rders_stop("BAD_OPTION", sprintf("Ağırlık değişkeni '%s' veride yok.", wv), message = "weight variable not found")
  w <- data[[wv]]
  if (!is.numeric(w))
    rders_stop("BAD_OPTION", sprintf("Ağırlık değişkeni '%s' sayısal olmalı.", wv),
               fix = "Veri > Olguları Ağırlıklandır ile sayısal bir değişken seçin.", message = "weight variable not numeric")
  w <- as.numeric(w)
  ok <- !is.na(w) & w > 0
  wr <- rep(0, length(w))
  wr[ok] <- round(w[ok])
  if (sum(wr) > .RDERS_WEIGHT_MAX)
    rders_stop("BAD_OPTION", sprintf("Ağırlıklı toplam gözlem sayısı çok büyük (%s; sınır %s).",
                                     format(sum(wr), scientific = FALSE), format(.RDERS_WEIGHT_MAX, scientific = FALSE)),
               message = "weighted n too large")
  warns <- list()
  if (any(ok & abs(w - round(w)) > 1e-9))
    warns[[length(warns) + 1L]] <- rders_warning("WEIGHT_ROUNDED",
      sprintf("'%s' ağırlıkları tamsayıya yuvarlandı (satırlar yuvarlanmış ağırlık kadar çoğaltıldı).", wv))
  dropped <- sum(wr == 0)
  if (dropped > 0)
    warns[[length(warns) + 1L]] <- rders_warning("WEIGHT_DROPPED",
      sprintf("%d gözlem ağırlığı eksik, 0 ya da negatif (ya da yuvarlanınca 0) olduğu için analize alınmadı.", dropped))
  idx <- rep(seq_len(nrow(data)), wr)
  out <- data[idx, , drop = FALSE]
  rownames(out) <- NULL
  attr(out, "rders_notes") <- list(
    warnings = warns,
    identity = identical(idx, seq_len(nrow(data))),
    code = c(sprintf("# Olguları ağırlıklandır: %s (satırlar ağırlık kadar çoğaltılır)", wv),
             sprintf("data <- data[rep(seq_len(nrow(data)), round(data[[%s]])), , drop = FALSE]", encodeString(wv, quote = "\""))))
  out
}

# ---- Dosyayı Böl (SPSS SPLIT FILE): analiz her alt grup için ayrı çalışır -----
.rders_split_groups <- function(data, vars) {
  if (!length(vars) || length(vars) > 3L)
    rders_stop("BAD_OPTION", "Dosyayı bölmek için 1-3 değişken seçilmelidir.", message = "bad split vars")
  miss <- setdiff(vars, names(data))
  if (length(miss))
    rders_stop("BAD_OPTION", sprintf("Bölme değişkeni veride yok: %s.", paste(miss, collapse = ", ")), message = "split var not found")
  keys <- lapply(vars, function(v) {
    x <- data[[v]]
    if (is.factor(x)) as.integer(x) else if (is.numeric(x)) x else as.integer(factor(as.character(x), levels = sort(unique(as.character(x)))))
  })
  lab <- lapply(vars, function(v) as.character(data[[v]]))
  has_na <- Reduce(`|`, lapply(keys, is.na))
  valid <- which(!has_na)
  ord <- do.call(order, c(lapply(keys, function(k) k[valid]), list(method = "radix")))
  valid <- valid[ord]
  id <- do.call(paste, c(lapply(keys, function(k) format(k[valid], digits = 15, trim = TRUE)), sep = "\r"))
  groups <- split(valid, factor(id, levels = unique(id)))
  labels <- vapply(groups, function(ix) {
    i <- ix[1]
    paste(sprintf("%s = %s", vars, vapply(lab, function(l) l[i], "")), collapse = ", ")
  }, "")
  list(rows = unname(groups), labels = unname(labels), n_missing = sum(has_na))
}

.rders_group_error_text <- function(e) {
  if (inherits(e, "rders_error")) e$trMessage else rders_translate_error(conditionMessage(e))$trMessage
}

rders_run_split <- function(fn, data, opts, vars, mode = "organize") {
  g <- .rders_split_groups(data, vars)
  if (!length(g$rows))
    rders_stop("ALL_NA", "Bölme değişkenlerinde geçerli değer yok.", message = "no split groups")
  res <- vector("list", length(g$rows)); errs <- vector("list", length(g$rows))
  for (k in seq_along(g$rows)) {
    sub <- droplevels(data[g$rows[[k]], , drop = FALSE]); rownames(sub) <- NULL
    r <- tryCatch(fn(sub, opts), error = function(e) e)
    if (inherits(r, "error")) errs[[k]] <- r else res[[k]] <- r
  }
  okk <- which(!vapply(res, is.null, TRUE))
  if (!length(okk)) stop(errs[[1]])
  first <- res[[okk[1]]]
  blocks <- list(); warns <- list()
  add_title <- function(b, lbl) {
    if (b$type %in% c("table", "plot") && !is.null(b$title)) b$title <- paste0(b$title, " [", lbl, "]")
    b
  }
  if (identical(mode, "compare")) {
    nmax <- max(vapply(res[okk], function(r) length(r$blocks), 0L))
    for (j in seq_len(nmax)) {
      is_h <- vapply(okk, function(k) j <= length(res[[k]]$blocks) && identical(res[[k]]$blocks[[j]]$type, "heading"), TRUE)
      if (all(is_h) && length(unique(vapply(okk, function(k) res[[k]]$blocks[[j]]$text, ""))) == 1L) {
        blocks[[length(blocks) + 1L]] <- res[[okk[1]]]$blocks[[j]]; next
      }
      for (k in okk) {
        if (j > length(res[[k]]$blocks)) next
        blocks[[length(blocks) + 1L]] <- rders_block_heading(g$labels[k])
        blocks[[length(blocks) + 1L]] <- add_title(res[[k]]$blocks[[j]], g$labels[k])
      }
    }
  } else {
    for (k in seq_along(g$rows)) {
      blocks[[length(blocks) + 1L]] <- rders_block_heading(g$labels[k])
      if (is.null(res[[k]])) {
        blocks[[length(blocks) + 1L]] <- rders_block_text(paste("Bu grupta analiz yapılamadı:", .rders_group_error_text(errs[[k]])), "note")
      } else for (b in res[[k]]$blocks) blocks[[length(blocks) + 1L]] <- b
    }
  }
  for (k in seq_along(g$rows)) {
    if (is.null(res[[k]])) {
      warns[[length(warns) + 1L]] <- rders_warning("SPLIT_GROUP_FAILED", sprintf("[%s] %s", g$labels[k], .rders_group_error_text(errs[[k]])))
    } else for (w in res[[k]]$warnings) { w$message <- sprintf("[%s] %s", g$labels[k], w$message); warns[[length(warns) + 1L]] <- w }
  }
  if (g$n_missing > 0)
    warns[[length(warns) + 1L]] <- rders_warning("SPLIT_MISSING", sprintf("Bölme değişkeninde eksik değeri olan %d gözlem hiçbir gruba alınmadı.", g$n_missing))
  # saved: grup sonuçlarını özgün satır sırasına yerleştir
  saved <- NULL
  scols <- unique(unlist(lapply(res[okk], function(r) vapply(r$saved$columns, function(cl) cl$name, ""))))
  if (length(scols)) {
    cols <- list()
    for (nm in scols) {
      full <- NULL; meta <- NULL
      for (k in okk) for (cl in res[[k]]$saved$columns) if (identical(cl$name, nm)) {
        v <- cl$values
        if (is.null(full)) { full <- if (is.character(v)) rep(NA_character_, nrow(data)) else rep(NA_real_, nrow(data)); meta <- cl }
        full[g$rows[[k]]] <- v
      }
      meta$values <- full
      cols[[length(cols) + 1L]] <- meta
    }
    saved <- list(columns = cols)
  }
  code <- paste0(sprintf("# Dosya bölündü: %s (%s). Aşağıdaki kod her grup için ayrı çalıştırılır:\n",
                         paste(vars, collapse = ", "), if (identical(mode, "compare")) "grupları karşılaştır" else "çıktıyı gruplara göre düzenle"),
                 first$code)
  out <- list(analysis = first$analysis, title = first$title, code = code, blocks = blocks, warnings = warns)
  if (!is.null(saved)) out$saved <- saved
  out
}

# Dağıtıcı: UI yalnızca bunu çağırır. id katalogdaki anahtar olmalı.
# Motor ayrıca opts[".weight"] (ağırlık değişkeni), opts[".split"] (1-3 değişken) ve opts[".split_mode"] ("organize" | "compare") geçirebilir.
rders_run <- function(id, data, opts = list()) {
  rders_safe({
    if (!is.character(id) || length(id) != 1 || !grepl("^[a-z_]+$", id)) {
      rders_stop("BAD_OPTION", "Geçersiz analiz adı.", message = "invalid analysis id")
    }
    fn <- paste0("rders_", id)
    if (!exists(fn, mode = "function")) {
      rders_stop("BAD_OPTION", sprintf("'%s' analizi bu sürümde yok.", id),
                 message = sprintf("unknown analysis '%s'", id))
    }
    data <- rders_prepare_df(data)
    f <- get(fn, mode = "function")
    wv <- opts[[".weight"]]; sv <- opts[[".split"]]
    if (is.null(wv) && is.null(sv)) return(f(data, opts))
    # ağırlık ve/veya bölme: sonuç JSON yerine liste olarak toplanır, birleştirilip bir kez JSON'a çevrilir
    old <- .rders_state$list_mode; .rders_state$list_mode <- TRUE
    on.exit(.rders_state$list_mode <- old, add = TRUE)
    data <- rders_apply_weight(data, opts)
    notes <- attr(data, "rders_notes"); attr(data, "rders_notes") <- NULL
    out <- if (!is.null(sv)) rders_run_split(f, data, opts, as.character(sv), as.character(opts[[".split_mode"]] %||% "organize"))
           else f(data, opts)
    if (!is.null(notes)) {
      out$warnings <- c(notes$warnings, out$warnings)
      out$code <- paste(c(notes$code, "", out$code), collapse = "\n")
      if (!isTRUE(notes$identity) && !is.null(out$saved)) {
        out$saved <- NULL
        out$warnings <- c(out$warnings, list(rders_warning("WEIGHT_SAVED_DROPPED", "Ağırlık açıkken yeni değişkenler (z puanı, artık vb.) veriye kaydedilmez.")))
      }
    }
    rders_to_json(out)
  })
}
