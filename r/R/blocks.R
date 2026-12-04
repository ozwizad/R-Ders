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
  rders_to_json(out)
}

# opts yardımcıları: katalogdaki varsayılanlarla güvenli okuma
rders_opt <- function(opts, name, default = NULL) {
  v <- opts[[name]]
  if (is.null(v) || (length(v) == 1 && is.na(v))) default else v
}
rders_has_opt <- function(opts, name, value) value %in% rders_opt(opts, name, character(0))

# Dağıtıcı: UI yalnızca bunu çağırır. id katalogdaki anahtar olmalı.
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
    get(fn, mode = "function")(data, opts)
  })
}
