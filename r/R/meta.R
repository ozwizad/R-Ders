# Değişken meta verisi (Variable View) -> R tipleri
# meta örneği (R listesi; JSON metni kabul edilmez, UI ayrıştırıp liste olarak aktarır):
# {"variables":[{"name":"cinsiyet","measure":"nominal","labels":{"1":"Kadın","2":"Erkek"},"missing":[99],"label":"Cinsiyet"}]}

.rders_meta_labels <- function(lbl) {
  if (is.null(lbl) || !length(lbl)) return(NULL)
  if (is.null(names(lbl))) {            # [{"value":1,"label":"Kadın"}, ...]
    vals <- vapply(lbl, function(z) as.character(z$value), "")
    labs <- vapply(lbl, function(z) as.character(z$label), "")
  } else { vals <- names(lbl); labs <- vapply(lbl, as.character, "") }
  list(values = vals, labels = unname(labs))
}

rders_apply_meta <- function(data, meta) {
  data <- rders_prepare_df(data)
  # K20: R tarafında paket yok (jsonlite dahil). Meta, UI'dan ayrıştırılmış R listesi olarak gelir.
  if (is.character(meta)) rders_stop("BAD_OPTION",
    "Değişken meta verisi JSON metni olarak değil, liste olarak verilmelidir (UI bunu zaten ayrıştırır).",
    fix = "meta <- list(variables = list(list(name = \"x\", measure = \"nominal\")))",
    message = "meta must be an R list")
  if (!is.null(meta$variables)) meta <- meta$variables
  warns <- list()
  for (m in meta) {
    nm <- m$name
    if (is.null(nm) || !nm %in% names(data)) next
    x <- data[[nm]]
    # 1) eksik değer kodları -> NA
    mc <- unlist(m$missing)
    if (length(mc)) {
      hit <- as.character(x) %in% as.character(mc)
      if (is.numeric(x)) hit <- hit | x %in% suppressWarnings(as.numeric(mc))
      hit[is.na(hit)] <- FALSE
      x[hit] <- NA
    }
    # 2) ölçek -> tip
    measure <- if (is.null(m$measure)) "scale" else tolower(m$measure)
    lb <- .rders_meta_labels(m$labels %||% m$valueLabels)
    if (measure == "scale") {
      if (!is.numeric(x)) {
        before <- sum(is.na(x))
        x <- suppressWarnings(as.numeric(gsub(",", ".", as.character(x), fixed = TRUE)))
        extra <- sum(is.na(x)) - before
        if (extra > 0) warns[[length(warns) + 1]] <- rders_warning("COERCE_NA",
          sprintf("'%s' sayısala çevrilirken %d değer NA oldu.", nm, extra))
      }
    } else if (measure %in% c("nominal", "ordinal")) {
      xc <- as.character(x)
      if (!is.null(lb)) {
        x <- factor(xc, levels = lb$values, labels = lb$labels, ordered = measure == "ordinal")
        lost <- sum(!is.na(xc) & is.na(x))
        if (lost > 0) warns[[length(warns) + 1]] <- rders_warning("UNLABELED_VALUES",
          sprintf("'%s' içinde etiketi tanımlı olmayan %d değer NA yapıldı.", nm, lost))
      } else {
        lv <- if (is.numeric(data[[nm]])) as.character(sort(unique(data[[nm]][!is.na(x)]))) else sort(unique(xc[!is.na(xc)]))
        x <- factor(xc, levels = lv, ordered = measure == "ordinal")
      }
    }
    if (!is.null(m$label)) attr(x, "label") <- m$label
    data[[nm]] <- x
  }
  if (length(warns)) attr(data, "rders_warnings") <- warns
  data
}

`%||%` <- function(a, b) if (is.null(a)) b else a
