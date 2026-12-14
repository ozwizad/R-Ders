# Loglineer model seçimi (SPSS: Analiz > Loglineer > Model Seçimi = HILOGLINEAR). Sözleşme v0.3.
# stats::loglin (IPF) ile; yalnızca base R + stats (K20).

.ll_terms_chr <- function(gen, fn) {
  if (!length(gen)) return("(yok: eş olasılık modeli)")
  paste(vapply(gen, function(t) paste(fn[t], collapse = " * "), ""), collapse = ", ")
}
# Hiyerarşik modelde başka bir terimin içinde yer alan terimleri ayıkla; yinelenenleri sil
.ll_prune <- function(gen) {
  gen <- lapply(gen, sort); gen <- gen[!duplicated(vapply(gen, paste, "", collapse = "-"))]
  keep <- vapply(seq_along(gen), function(i) !any(vapply(seq_along(gen)[-i], function(j) length(gen[[j]]) > length(gen[[i]]) && all(gen[[i]] %in% gen[[j]]), TRUE)), TRUE)
  gen[keep]
}
.ll_fit <- function(tab, gen) {
  O <- as.vector(tab); N <- sum(O); nc <- length(O)
  if (!length(gen)) {
    E <- rep(N / nc, nc); df <- nc - 1; fitv <- array(E, dim(tab), dimnames(tab))
  } else {
    r <- stats::loglin(tab, gen, fit = TRUE, eps = 1e-10, iter = 1000, print = FALSE)
    fitv <- r$fit; E <- as.vector(fitv); df <- r$df
  }
  pos <- E > 0
  list(lrt = 2 * sum(ifelse(O > 0, O * log(O / ifelse(pos, E, 1)), 0)), pearson = sum((O[pos] - E[pos])^2 / E[pos]), df = df, fit = fitv, E = E, gen = gen)
}
.ll_combn <- function(v, k) if (k == 0) list() else utils::combn(v, k, simplify = FALSE)

# Tablodan Poisson log bağlantılı model kur. Formülde yalnızca dahili
# isimler kullanılır. İlk düzey referans, etkileşimler hiyerarşiktir.
.ll_parameters <- function(tab, model) {
  if (length(tab) > 400) return(NULL)
  grid <- expand.grid(lapply(dim(tab), seq_len))
  ids <- paste0("F", seq_along(grid))
  names(grid) <- ids
  labels <- list()
  for (j in seq_along(ids)) {
    categories <- dimnames(tab)[[j]]
    grid[[j]] <- factor(grid[[j]], labels = paste0("L", seq_along(categories)))
    contrasts(grid[[j]]) <- stats::contr.treatment(levels(grid[[j]]))
    keys <- paste0(ids[j], levels(grid[[j]]))
    labels[keys] <- paste0(names(dimnames(tab))[j], " = ", categories)
  }
  grid$count <- as.vector(tab)
  terms <- vapply(model, function(idx) paste(ids[idx], collapse = "*"), "")
  formula <- stats::reformulate(terms, response = "count")
  fit <- stats::glm(formula, family = stats::poisson(), data = grid,
                    control = stats::glm.control(epsilon = 1e-11, maxit = 50))
  if (!fit$converged || fit$boundary || anyNA(coef(fit)) || any(fitted(fit) < 1e-8)) return(NULL)
  values <- summary(fit)$coefficients
  rownames(values) <- vapply(strsplit(rownames(values), ":", fixed = TRUE), function(keys) {
    if (identical(keys, "(Intercept)")) return("(Sabit)")
    paste(unlist(labels[keys]), collapse = " × ")
  }, "")
  values
}

.rders_loglinear_code <- function(fv, method, enter_order, alpha, parameters) {
  nf <- length(fv)
  c("# Loglineer model seçimi (SPSS: Analiz > Loglineer > Model Seçimi = HILOGLINEAR)",
    sprintf("d <- na.omit(data[, %s])   # liste bazında eksik değer silme", rders_b_qv(fv)),
    "tab <- table(droplevels(d))   # çok yönlü olumsallık tablosu (olgu verisinden)",
    "nf <- length(dim(tab)); O <- as.vector(tab)",
    "uyum <- function(model) loglin(tab, model, fit = TRUE, eps = 1e-10, iter = 1000, print = FALSE)",
    "# 1) K-yönlü ve daha yüksek dereceli etkilerin testi: derecesi < K olan tüm etkileri içeren modelin uyumu",
    "kway <- t(sapply(1:nf, function(k) {",
    "  if (k == 1) { E <- rep(sum(O) / length(O), length(O)); lrt <- 2 * sum(ifelse(O > 0, O * log(O / E), 0)); return(c(k, length(O) - 1, lrt, pchisq(lrt, length(O) - 1, lower.tail = FALSE))) }",
    "  r <- uyum(combn(nf, k - 1, simplify = FALSE))",
    "  c(k, r$df, r$lrt, pchisq(r$lrt, r$df, lower.tail = FALSE))",
    "}))",
    "colnames(kway) <- c(\"K\", \"sd\", \"LR ki-kare\", \"Sig\"); print(round(kway, 4))",
    "# 2) Model: " %+% ifelse(method == "backward", sprintf("geriye doğru eleme (çıkarma ölçütü p > %s)", format(alpha)), sprintf("tek adımda, %s. dereceye kadar tüm etkiler", enter_order)),
    if (method == "backward") c(
      "ayikla <- function(g) { g <- lapply(g, sort); g <- g[!duplicated(sapply(g, paste, collapse = \"-\"))]",
      "  g[sapply(seq_along(g), function(i) !any(sapply(seq_along(g)[-i], function(j) length(g[[j]]) > length(g[[i]]) && all(g[[i]] %in% g[[j]]))))] }",
      "model <- list(seq_len(nf))     # başlangıç: doymuş model",
      "repeat {",
      "  mevcut <- uyum(model); aday <- list()",
      "  for (i in seq_along(model)) if (length(model[[i]]) >= 2) {",
      "    yeni <- ayikla(c(model[-i], combn(model[[i]], length(model[[i]]) - 1, simplify = FALSE)))",
      "    r <- uyum(yeni); fark <- r$lrt - mevcut$lrt; sdf <- r$df - mevcut$df",
      "    aday[[length(aday) + 1]] <- list(model = yeni, p = pchisq(fark, sdf, lower.tail = FALSE))",
      "  }",
      "  if (!length(aday)) break",
      "  en <- which.max(sapply(aday, function(a) a$p))",
      sprintf("  if (aday[[en]]$p <= %s) break   # silinecek etki kalmadı", format(alpha)),
      "  model <- aday[[en]]$model",
      "}")
    else sprintf("model <- if (%d >= nf) list(seq_len(nf)) else combn(nf, %d, simplify = FALSE)   # %d. dereceye kadar tüm etkiler", enter_order, enter_order, enter_order),
    "son <- uyum(model)",
    "c(LR = son$lrt, Pearson = son$pearson, sd = son$df, p_LR = pchisq(son$lrt, son$df, lower.tail = FALSE))",
    "# 3) Beklenen frekanslar ve artıklar",
    "E <- as.vector(son$fit)",
    "cbind(expand.grid(dimnames(tab)), Gozlenen = O, Beklenen = E, Artik = O - E, Std.Artik = (O - E) / sqrt(E))",
    if (parameters) c("# 4) Parametreler: her faktörün ilk düzeyi referanstır",
                      paste0("parametreler <- ", paste(deparse(.ll_parameters), collapse = "\n")),
                      "print(parametreler(tab, model))"))
}
`%+%` <- function(a, b) paste0(a, b)

rders_loglinear <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  fv <- rders_b_vars(opts, "factors")
  if (length(fv) < 2 || length(fv) > 4) rders_stop("BAD_OPTION", "Loglineer model için 2 ile 4 arasında kategorik değişken seçin.")
  rders_check_vars(data, fv)
  method <- rders_b_enum(opts, "method", c("backward", "enter"))
  alpha <- rders_b_num(opts, "alpha", 0.05)
  if (!is.finite(alpha) || alpha <= 0 || alpha >= 1) rders_stop("BAD_OPTION", "Çıkarma ölçütü (p) 0 ile 1 arasında olmalı.", message = "invalid alpha")
  nf <- length(fv)
  eo <- as.integer(rders_b_num(opts, "enter_order", nf)); if (!is.finite(eo) || eo < 1 || eo > nf) eo <- nf
  show_k <- rders_b_bool(opts, "kway", TRUE); show_p <- rders_b_bool(opts, "partial", TRUE)
  show_s <- rders_b_bool(opts, "steps", TRUE); show_c <- rders_b_bool(opts, "cells", TRUE)
  parameters <- rders_b_bool(opts, "parameters", FALSE)

  cc <- rders_b_cc(data, fv)
  if (cc$n == 0) rders_stop("ALL_NA", "Seçilen değişkenlerde eksik olmayan hiç gözlem kalmadı.", fix = "colSums(!is.na(data))", message = "0 (non-NA) cases")
  d <- cc$d; n <- cc$n; warnings <- rders_b_na_warning(cc$removed)
  fl <- lapply(fv, function(v) { x <- d[[v]]; if (is.factor(x)) droplevels(factor(x, ordered = FALSE)) else factor(x) })
  names(fl) <- fv
  lv <- vapply(fl, nlevels, 1L)
  if (any(lv < 2)) rders_stop("NOT_TWO_LEVELS", sprintf("'%s' değişkeninin yalnızca tek düzeyi var; en az 2 düzey gerekir.", fv[which(lv < 2)[1]]), message = "need >= 2 levels")
  if (any(lv > 15)) rders_stop("BAD_OPTION", sprintf("'%s' değişkeni %d düzeyli; loglineer analiz az düzeyli kategorik değişkenler içindir (en çok 15).", fv[which(lv > 15)[1]], max(lv)), message = "too many levels")
  tab <- table(fl)
  O <- as.vector(tab)
  if (n / length(O) < 1) warnings[[length(warnings) + 1]] <- rders_warning("SPARSE", sprintf("Ortalama hücre sıklığı %s (< 1): tablo seyrek; ki-kare yaklaşımı güvenilir olmayabilir.", rders_fmt(n / length(O), 2)))
  if (sum(O == 0) > 0) warnings[[length(warnings) + 1]] <- rders_warning("ZERO_CELLS", sprintf("%d hücre boş (0 gözlem).", sum(O == 0)))
  idx <- seq_len(nf); fn <- fv

  blocks <- list(rders_block_heading(sprintf("Loglineer Model Seçimi: %s", paste(fv, collapse = " × "))))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("data_info", "Veri Bilgisi",
    rders_b_df(f = c(fv, "Olgu sayısı (N)", "Hücre sayısı"), n = c(lv, n, length(O))),
    list(list("f", "Faktör", "text"), list("n", "Düzey sayısı / sayı", "integer")))

  # ---- K-yönlü testler ----
  full_by_k <- lapply(seq_len(nf), function(k) if (k == 1) .ll_fit(tab, list()) else .ll_fit(tab, .ll_combn(idx, k - 1)))
  if (show_k) {
    hi <- do.call(rbind, lapply(seq_len(nf), function(k) { r <- full_by_k[[k]]
      rders_b_df(k = k, df = r$df, lr = r$lrt, p1 = stats::pchisq(r$lrt, r$df, lower.tail = FALSE), pe = r$pearson, p2 = stats::pchisq(r$pearson, r$df, lower.tail = FALSE), `_group` = "K ve daha yüksek dereceli etkiler") }))
    only <- do.call(rbind, lapply(seq_len(nf), function(k) {
      a <- full_by_k[[k]]; lr2 <- if (k < nf) full_by_k[[k + 1]]$lrt else 0; pe2 <- if (k < nf) full_by_k[[k + 1]]$pearson else 0; df2 <- if (k < nf) full_by_k[[k + 1]]$df else 0
      ddf <- a$df - df2
      rders_b_df(k = k, df = ddf, lr = a$lrt - lr2, p1 = stats::pchisq(a$lrt - lr2, ddf, lower.tail = FALSE), pe = a$pearson - pe2, p2 = stats::pchisq(a$pearson - pe2, ddf, lower.tail = FALSE), `_group` = "K-yönlü etkiler") }))
    blocks[[length(blocks) + 1]] <- rders_b_tbl("kway_tests", "K-Yönlü ve Daha Yüksek Dereceli Etkilerin Testleri", rbind(hi, only),
      list(list("k", "K", "integer"), list("df", "sd", "integer"), list("lr", "Olabilirlik Oranı Ki-kare"), list("p1", "Sig.", "pvalue"),
           list("pe", "Pearson Ki-kare"), list("p2", "Sig.", "pvalue")),
      footnotes = "K ve daha yüksek dereceli etkiler: derecesi K'dan küçük etkileri içeren modelin doymuş modele karşı uyum testi (H0: K. ve daha yüksek derece etkiler sıfırdır). K-yönlü etkiler: ardışık iki satırın farkı.")
  }

  # ---- Kısmi ilişkiler ----
  if (show_p) {
    pr <- list()
    for (k in seq_len(nf)) {
      Mk <- .ll_combn(idx, k)
      Mfull <- full_by_k[[min(k + 1, nf)]]
      fk <- if (k < nf) full_by_k[[k + 1]] else .ll_fit(tab, list(idx))  # tüm k. dereceye kadar etkileri içeren model
      for (E in Mk) {
        keep <- Mk[!vapply(Mk, function(t) identical(sort(t), sort(E)), TRUE)]
        low <- if (k > 1) .ll_combn(idx, k - 1) else list()
        gen <- .ll_prune(c(keep, low))
        r <- .ll_fit(tab, gen)
        ch <- r$lrt - fk$lrt; ddf <- r$df - fk$df
        pr[[length(pr) + 1]] <- rders_b_df(eff = paste(fn[E], collapse = " * "), df = ddf, chi = ch, p = stats::pchisq(ch, ddf, lower.tail = FALSE))
      }
    }
    blocks[[length(blocks) + 1]] <- rders_b_tbl("partial_assoc", "Kısmi İlişkilerin Testleri", do.call(rbind, pr),
      list(list("eff", "Etki", "text"), list("df", "sd", "integer"), list("chi", "Kısmi Ki-kare (OO değişimi)"), list("p", "Sig.", "pvalue")),
      footnotes = "Kısmi ki-kare: etki, aynı ve daha düşük dereceli tüm etkileri içeren modelden çıkarıldığında olabilirlik oranı ki-karedeki artış.")
  }

  # ---- Model seçimi ----
  steps <- list(); model <- list(idx)
  if (method == "enter") {
    model <- if (eo >= nf) list(idx) else .ll_combn(idx, eo)
    model <- .ll_prune(model)
  } else {
    stepno <- 0
    repeat {
      cur <- .ll_fit(tab, model); cand <- list()
      for (i in seq_along(model)) if (length(model[[i]]) >= 2) {
        nw <- .ll_prune(c(model[-i], .ll_combn(model[[i]], length(model[[i]]) - 1)))
        r <- .ll_fit(tab, nw); ch <- r$lrt - cur$lrt; ddf <- r$df - cur$df
        cand[[length(cand) + 1]] <- list(model = nw, eff = paste(fn[model[[i]]], collapse = " * "), chi = ch, df = ddf, p = stats::pchisq(ch, ddf, lower.tail = FALSE))
      }
      if (!length(cand)) break
      ps <- vapply(cand, function(a) a$p, 0); w <- which.max(ps)
      rem <- ps[w] > alpha
      for (j in seq_along(cand)) steps[[length(steps) + 1]] <- rders_b_df(step = stepno, gen = .ll_terms_chr(model, fn), eff = cand[[j]]$eff,
        chi = cand[[j]]$chi, df = cand[[j]]$df, p = cand[[j]]$p, dec = if (j == w && rem) "Silindi" else "Korundu", `_group` = paste("Adım", stepno))
      if (!rem) break
      model <- cand[[w]]$model; stepno <- stepno + 1
      if (stepno > 50) break
    }
  }
  fin <- .ll_fit(tab, model)
  saturated <- length(model) == 1 && length(model[[1]]) == nf
  if (method == "backward" && show_s && length(steps)) blocks[[length(blocks) + 1]] <- rders_b_tbl("steps", "Geriye Doğru Eleme Adımları", do.call(rbind, steps),
    list(list("gen", "Model (üretici sınıf)", "text"), list("eff", "Sınanan etki", "text"), list("chi", "Olabilirlik Oranı Ki-kare Değişimi"), list("df", "sd", "integer"),
         list("p", "Sig.", "pvalue"), list("dec", "Karar", "text")),
    footnotes = sprintf("Her adımda üretici sınıftaki her etki ayrı ayrı çıkarılıp ki-kare değişimi sınanır; p > %s olan en büyük p'li etki silinir. Tek faktörlü (ana) etkiler silinmez.", format(alpha)))
  fm <- rders_b_df(item = c("Final model (üretici sınıf)", "Olabilirlik oranı ki-kare", "Pearson ki-kare"), v = c(NA_real_, fin$lrt, fin$pearson),
                   df = c(NA_real_, fin$df, fin$df), p = if (fin$df > 0) c(NA_real_, stats::pchisq(fin$lrt, fin$df, lower.tail = FALSE), stats::pchisq(fin$pearson, fin$df, lower.tail = FALSE)) else rep(NA_real_, 3))
  fm$item[1] <- paste0("Final model: ", .ll_terms_chr(model, fn))
  blocks[[length(blocks) + 1]] <- rders_b_tbl("final_model", if (method == "backward") "Final Model ve Uyum İyiliği" else "Model ve Uyum İyiliği", fm,
    list(list("item", "", "text"), list("v", "Ki-kare"), list("df", "sd", "integer"), list("p", "Sig.", "pvalue")),
    footnotes = if (saturated) "Doymuş model: gözlenen ve beklenen frekanslar eşittir, uyum testi tanımsızdır (sd = 0)." else NULL)

  if (parameters) {
    estimates <- tryCatch(suppressWarnings(.ll_parameters(tab, model)), error = function(e) NULL)
    if (is.null(estimates)) {
      reason <- if (length(tab) > 400) "Hücre sayısı 400'ü aştığı için parametre tablosu gösterilmedi." else
        "Son modelde kararlı parametre tahminleri elde edilemedi. Boş hücreleri ve model derecesini kontrol edin."
      warnings[[length(warnings) + 1]] <- rders_warning(if (length(tab) > 400) "TABLE_TOO_LARGE" else "NO_CONVERGENCE", reason)
    } else {
      rows <- rders_b_df(term = rownames(estimates), b = estimates[, 1], se = estimates[, 2],
                         z = estimates[, 3], p = estimates[, 4])
      reference <- paste(fv, vapply(fl, function(v) levels(v)[1], ""), sep = " = ", collapse = ", ")
      blocks[[length(blocks) + 1]] <- rders_b_tbl("parameter_estimates", "Son Modelin Parametre Tahminleri", rows,
        list(list("term", "Parametre", "text"), list("b", "B"), list("se", "Std. Hata"), list("z", "z"), list("p", "Sig.", "pvalue")),
        footnotes = paste0("Poisson modeli, log bağlantısı. Referans düzeyleri: ", reference, "."))
    }
  }

  # ---- beklenen frekanslar ve artıklar ----
  if (show_c) {
    if (length(O) > 400) warnings[[length(warnings) + 1]] <- rders_warning("TABLE_TOO_LARGE", "Hücre sayısı 400'ü aştığı için beklenen frekans tablosu gösterilmedi.")
    else {
      E <- fin$E; eg <- expand.grid(lapply(fl, levels), stringsAsFactors = FALSE)
      df_c <- rders_b_df(.rn = seq_along(O)); df_c$.rn <- NULL
      for (j in seq_len(nf)) df_c[[paste0("f", j)]] <- eg[[j]]
      df_c$o <- O; df_c$op <- 100 * O / n; df_c$e <- E; df_c$ep <- 100 * E / n; df_c$r <- O - E
      df_c$sr <- ifelse(E > 0, (O - E) / sqrt(E), NA_real_)
      sp <- c(lapply(seq_len(nf), function(j) list(paste0("f", j), fv[j], "text")),
              list(list("o", "Gözlenen Sayı", "number", 2), list("op", "%", "percent", 2), list("e", "Beklenen Sayı", "number", 2), list("ep", "%", "percent", 2),
                   list("r", "Artık", "number", 2), list("sr", "Std. Artık", "number", 2)))
      blocks[[length(blocks) + 1]] <- rders_b_tbl("cells", "Gözlenen ve Beklenen Frekanslar ve Artıklar", df_c, sp,
        footnotes = "Std. artık = (gözlenen − beklenen) / √beklenen.",
        groups = list(rders_b_grp("Faktör düzeyleri", nf), rders_b_grp("Gözlenen", 2), rders_b_grp("Beklenen", 2), rders_b_grp("Artıklar", 2)))
    }
  }

  # ---- APA ve yorum ----
  mt <- .ll_terms_chr(model, fn)
  pf <- if (fin$df > 0) stats::pchisq(fin$lrt, fin$df, lower.tail = FALSE) else NA_real_
  apa <- if (saturated) sprintf("Loglineer analizde (N = %d) doymuş model (%s) elde edildi. Artık serbestlik derecesi sıfır olduğu için uyum testi hesaplanamadı.", n, mt)
    else sprintf("Loglineer model seçimi (%s) sonucunda %s modeli elde edildi; model veriye %s uydu, G²(%d) = %s, %s (Pearson χ²(%d) = %s, %s).",
      if (method == "backward") sprintf("geriye doğru eleme, α = %s", rders_fmt_nolead(alpha, 2)) else "tek adım", mt, if (is.na(pf) || pf >= .05) "iyi" else "yeterince iyi olmayarak",
      as.integer(fin$df), rders_fmt(fin$lrt), rders_b_pp(pf), as.integer(fin$df), rders_fmt(fin$pearson), rders_b_pp(stats::pchisq(fin$pearson, fin$df, lower.tail = FALSE)))
  interp <- if (saturated) "Doymuş model tüm etkileşimleri içerdiği için gözlenen hücre frekanslarını tam olarak verir. Her etkileşimin anlamlılığını incelemek için daha basit modellerle karşılaştırın."
    else sprintf("Final modelde yer alan terimler: %s. Birden fazla değişkeni içeren terimler (ör. A * B) bu değişkenler arasında ilişki olduğunu gösterir; modelde yer almayan etkileşimler istatistiksel olarak sıfırdan farklı bulunmamıştır. Uyum iyiliği testi anlamlı olmadığında (p > .05) model gözlenen frekansları iyi açıklar.", mt)
  if (any(fin$E > 0 & fin$E < 5)) interp <- paste0(interp, " Not: bazı beklenen frekanslar 5'in altında; ki-kare yaklaşımı dikkatle yorumlanmalı.")
  rders_b_finish("loglinear", "Loglineer Model Seçimi", blocks, .rders_loglinear_code(fv, method, eo, alpha, parameters), warnings, apa, interp)
}
