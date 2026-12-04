# Veri yükleyiciler: csv (otomatik ayraç), xlsx (readxl), sav (haven)

.rders_detect_sep <- function(lines) {
  l <- utils::head(lines[nzchar(lines)], 5)
  l <- gsub('"[^"]*"', "", l)            # tırnak içindekileri say-ma
  cnt <- vapply(c(";", ",", "\t"), function(s) sum(nchar(gsub(paste0("[^", s, "]"), "", l))), 0)
  if (max(cnt) == 0) "," else names(cnt)[which.max(cnt)]
}

.rders_read_csv <- function(path) {
  lines <- readLines(path, warn = FALSE, encoding = "UTF-8")
  if (!all(validUTF8(lines))) {          # eski Türkçe Excel: Windows-1254 / ISO-8859-9
    lines <- iconv(readLines(path, warn = FALSE), "CP1254", "UTF-8")
  }
  lines[1] <- sub("^﻿", "", lines[1])
  sep <- .rders_detect_sep(lines)
  df <- utils::read.table(text = lines, sep = sep, header = TRUE, quote = "\"",
                          comment.char = "", colClasses = "character",
                          na.strings = c("", "NA"), strip.white = TRUE,
                          fill = TRUE, stringsAsFactors = FALSE, encoding = "UTF-8")
  dec1 <- if (sep == ";") "," else "."
  dec2 <- if (dec1 == ",") "." else ","
  for (j in seq_along(df)) {
    x <- utils::type.convert(df[[j]], as.is = TRUE, dec = dec1)
    if (is.character(x)) {
      y <- utils::type.convert(df[[j]], as.is = TRUE, dec = dec2)
      if (!is.character(y)) x <- y
    }
    df[[j]] <- x
  }
  attr(df, "rders_sep") <- sep
  df
}

rders_read <- function(path, format = NULL) {
  if (is.null(format)) format <- tolower(tools::file_ext(path))
  format <- sub("^\\.", "", tolower(format))
  switch(format,
    csv = , txt = , tsv = .rders_read_csv(path),
    xlsx = , xls = {
      rders_require("readxl", "Excel dosyası okumak için gerekli")
      as.data.frame(readxl::read_excel(path))
    },
    sav = , zsav = {
      rders_require("haven", "SPSS .sav dosyası okumak için gerekli")
      df <- haven::read_sav(path)
      for (j in seq_along(df)) {
        x <- df[[j]]
        if (inherits(x, "haven_labelled")) df[[j]] <- haven::as_factor(x)
        else if (!is.null(attr(x, "label"))) df[[j]] <- as.vector(x)
      }
      as.data.frame(df)
    },
    rders_stop("UNKNOWN", sprintf("Desteklenmeyen dosya biçimi: '%s'. csv, xlsx veya sav kullanın.", format),
               fix = 'rders_read(path, format = "csv")', message = "unsupported format"))
}

# WebR/Rscript için: R/*.R dosyalarını sırayla yükler
rders_source_all <- function(dir = "R") {
  for (f in sort(list.files(dir, pattern = "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")
  invisible(TRUE)
}
