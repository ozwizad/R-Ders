# Yaşam Çözümlemesi: Kaplan-Meier, Cox Regresyonu, Yaşam Tabloları (aktüeryal)
# Yalnızca base R (K20): survival paketi kullanılmaz; testlerde varsa karşılaştırma için kullanılır.

# ---- ortak: süre, durum, olay değeri ----------------------------------------------
.d_event_vec <- function(status, event_txt, name) {
  ev_vals <- trimws(unlist(strsplit(paste(event_txt, collapse = ","), ",")))
  ev_vals <- ev_vals[nzchar(ev_vals)]
  if (!length(ev_vals)) rders_stop("BAD_OPTION", "'Olay değeri' boş olamaz (ör. 1).", message = "event value missing")
  chr <- trimws(as.character(status))
  if (is.numeric(status)) chr <- trimws(format(status, trim = TRUE, digits = 15))
  hit <- chr %in% ev_vals
  if (!any(hit, na.rm = TRUE)) rders_stop("BAD_OPTION",
    sprintf("'%s' değişkeninde olay değeri (%s) bulunamadı. Değişkenin değerleri: %s.", name, paste(ev_vals, collapse = ", "), paste(utils::head(unique(chr[!is.na(chr)]), 8), collapse = ", ")),
    fix = sprintf("table(data[[%s]])", .a_q(name)), message = "event value not found")
  list(ev = as.integer(hit), vals = ev_vals)
}
.d_surv_data <- function(data, tv, sv, event_txt, fv = NULL, ctx, what) {
  vars <- c(tv, sv, fv)
  ok <- !is.na(data[[tv]]) & !is.na(data[[sv]]) & (if (!is.null(fv)) !is.na(data[[fv]]) else TRUE)
  .a_na_warn(ctx, sum(!ok), what)
  idx <- which(ok); t <- as.numeric(data[[tv]][idx])
  if (any(t < 0)) rders_stop("BAD_OPTION", sprintf("'%s' (süre) değişkeninde negatif değer var.", tv), message = "negative times")
  ev <- .d_event_vec(data[[sv]][idx], event_txt, sv)
  if (length(idx) < 2) rders_stop("TOO_FEW_OBS", "Yaşam çözümlemesi için en az 2 geçerli gözlem gerekir.", message = "too few observations")
  list(t = t, ev = ev$ev, idx = idx, nt = nrow(data), evvals = ev$vals,
       g = if (!is.null(fv)) .a_factor(data[[fv]][idx]) else NULL)
}

# ---- Kaplan-Meier -----------------------------------------------------------------------------
# Dönüş: olay zamanlarında ut, n (risk altında), d, S, se (Greenwood), ve ortalama/medyan bilgisi
.d_km <- function(t, ev) {
  ut <- sort(unique(t[ev == 1]))
  if (!length(ut)) return(list(ut = numeric(), n = numeric(), d = numeric(), S = numeric(), se = numeric(), tmax = max(t), N = length(t)))
  ts <- sort(t)
  n <- length(t) - findInterval(ut, ts, left.open = TRUE)
  d <- as.numeric(table(factor(t[ev == 1], levels = ut)))
  S <- cumprod(1 - d / n)
  gw <- ifelse(n > d, d / (n * (n - d)), 0); se <- S * sqrt(cumsum(gw)); se[S == 0] <- 0
  list(ut = ut, n = n, d = d, S = S, se = se, tmax = max(t), N = length(t))
}
.d_km_at <- function(k, x) { i <- findInterval(x, k$ut); ifelse(i == 0, 1, k$S[pmax(i, 1)]) }
# SPSS yöntemi: ortalama = en büyük gözlem süresine kadar S(t) altındaki alan
.d_km_mean <- function(k, conf = 95) {
  if (!length(k$ut)) return(c(est = k$tmax, se = NA_real_))
  w <- diff(c(0, k$ut, k$tmax)); Sv <- c(1, k$S); est <- sum(w * Sv)
  # A_i = t_i'den tmax'a S altındaki alan
  A <- vapply(seq_along(k$ut), function(i) sum(w[(i + 1):length(w)] * Sv[(i + 1):length(w)]), 0)
  v <- ifelse(k$n > k$d, A^2 * k$d / (k$n * (k$n - k$d)), 0)
  c(est = est, se = sqrt(sum(v)))
}
# SPSS/Collett: medyan = S(t) <= .5 olan en küçük süre (tam .5 ise sonraki süreyle orta nokta)
.d_km_median <- function(k) {
  if (!length(k$ut)) return(c(est = NA_real_, se = NA_real_))
  j <- which(k$S <= 0.5 + 1e-12)[1]
  if (is.na(j)) return(c(est = NA_real_, se = NA_real_))
  est <- if (abs(k$S[j] - 0.5) < 1e-12 && j < length(k$ut)) (k$ut[j] + k$ut[j + 1]) / 2 else k$ut[j]
  hi <- which(k$S >= 0.55); lo <- which(k$S <= 0.45)
  u <- if (length(hi)) k$ut[max(hi)] else 0; Su <- if (length(hi)) k$S[max(hi)] else 1
  if (!length(lo)) return(c(est = est, se = NA_real_))
  l <- k$ut[min(lo)]; Sl <- k$S[min(lo)]
  f <- (Su - Sl) / (l - u)
  c(est = est, se = if (is.finite(f) && f > 0) k$se[j] / f else NA_real_)
}

# K-örneklem ağırlıklı log-rank ailesi: w = "logrank" (1), "breslow" (n_j: genelleştirilmiş Wilcoxon), "tarone" (sqrt(n_j))
.d_lr_test <- function(t, ev, g) {
  g <- droplevels(factor(g)); K <- nlevels(g); gi <- as.integer(g)
  ut <- sort(unique(t[ev == 1])); J <- length(ut)
  if (K < 2 || J < 1) return(NULL)
  Nk <- matrix(0, K, J); Dk <- matrix(0, K, J)
  for (k in seq_len(K)) { tk <- sort(t[gi == k]); Nk[k, ] <- length(tk) - findInterval(ut, tk, left.open = TRUE)
    Dk[k, ] <- as.numeric(table(factor(t[gi == k & ev == 1], levels = ut))) }
  nj <- colSums(Nk); dj <- colSums(Dk)
  out <- list()
  for (w in c("logrank", "breslow", "tarone")) {
    wj <- switch(w, logrank = rep(1, J), breslow = nj, tarone = sqrt(nj))
    U <- rowSums(sweep(Dk - sweep(Nk, 2, dj / nj, "*"), 2, wj, "*"))
    V <- matrix(0, K, K); ok <- nj > 1
    cf <- ifelse(ok, wj^2 * dj * (nj - dj) / (nj^2 * (nj - 1)), 0)
    for (a in seq_len(K)) for (b in seq_len(K)) V[a, b] <- sum(cf * Nk[a, ] * ((a == b) * nj - Nk[b, ]))
    ix <- seq_len(K - 1); Vs <- V[ix, ix, drop = FALSE]
    chi <- tryCatch(drop(t(U[ix]) %*% solve(Vs, U[ix])), error = function(e) NA_real_)
    out[[w]] <- list(chi = chi, df = K - 1, p = .d_pchi(chi, K - 1), U = U, V = V, obs = rowSums(Dk), exp = rowSums(sweep(Nk, 2, dj / nj, "*")))
  }
  out
}

.d_kmsurv_code <- function(tv, sv, fv, event_txt, plot, pairwise) {
  evs <- trimws(unlist(strsplit(event_txt, ",")))
  c("# Kaplan-Meier sağkalım analizi (SPSS: Analiz > Yaşam Çözümlemesi > Kaplan-Meier); yalnızca temel R",
    sprintf("d <- na.omit(data[, c(%s)])", paste(.a_q(c(tv, sv, fv)), collapse = ", ")),
    sprintf("t <- d[[%s]]", .a_q(tv)),
    sprintf("ev <- as.integer(as.character(d[[%s]]) %%in%% %s)        # 1 = olay, 0 = sansürlü", .a_q(sv), .a_vec(evs)),
    if (length(fv)) sprintf("g <- factor(d[[%s]])", .a_q(fv)) else "g <- factor(rep(\"Tümü\", length(t)))",
    "km <- function(t, ev) {                 # tek grup için Kaplan-Meier tahmini",
    "  ut <- sort(unique(t[ev == 1]))",
    "  n <- sapply(ut, function(u) sum(t >= u))             # risk altındaki gözlem sayısı",
    "  d <- sapply(ut, function(u) sum(t == u & ev == 1))   # olay sayısı",
    "  S <- cumprod(1 - d / n)                              # Kaplan-Meier: S(t) = çarpım (1 - d/n)",
    "  se <- S * sqrt(cumsum(d / (n * (n - d))))            # Greenwood standart hatası",
    "  list(ut = ut, n = n, d = d, S = S, se = se, tmax = max(t))",
    "}",
    "for (h in levels(g)) {",
    "  k <- with(list(i = g == h), km(t[i], ev[i]))",
    "  print(h); print(data.frame(zaman = k$ut, risk = k$n, olay = k$d, S = k$S, se = k$se))",
    "  ortalama <- sum(diff(c(0, k$ut, k$tmax)) * c(1, k$S))   # ortalama sağkalım (en büyük süreye kısıtlı)",
    "  medyan <- k$ut[which(k$S <= 0.5)[1]]                    # ortanca: S <= .5 olan ilk süre",
    "  print(c(ortalama = ortalama, medyan = medyan))",
    "}",
    if (length(fv)) c("# Log-rank / Breslow / Tarone-Ware: ağırlıklı gözlenen - beklenen olay farkı",
      "ut <- sort(unique(t[ev == 1])); K <- nlevels(g)",
      "Nk <- sapply(ut, function(u) tapply(t >= u, g, sum)); Dk <- sapply(ut, function(u) tapply(t == u & ev == 1, g, sum))",
      "nj <- colSums(Nk); dj <- colSums(Dk)",
      "for (w in list(logrank = rep(1, length(ut)), breslow = nj, tarone = sqrt(nj))) {",
      "  U <- rowSums(sweep(Dk - sweep(Nk, 2, dj / nj, \"*\"), 2, w, \"*\"))",
      "  V <- sapply(1:K, function(b) sapply(1:K, function(a) sum(ifelse(nj > 1, w^2 * dj * (nj - dj) / (nj^2 * (nj - 1)), 0) * Nk[a, ] * ((a == b) * nj - Nk[b, ]))))",
      "  chi <- t(U[-K]) %*% solve(V[-K, -K], U[-K]); print(c(ki_kare = chi, sd = K - 1, p = pchisq(chi, K - 1, lower.tail = FALSE)))",
      "}", "# survival paketi kuruluysa: survival::survdiff(survival::Surv(t, ev) ~ g)  (log-rank)") else NULL,
    if (plot != "none") c("# Sağkalım eğrisi (basamak)", "k <- km(t, ev); plot(c(0, k$ut), c(1, k$S), type = \"s\", xlab = \"Süre\", ylab = \"Kümülatif sağkalım\", ylim = c(0, 1))") else NULL)
}

rders_km <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    tv <- .a_slot(data, opts, "time", min = 1, max = 1, numeric = TRUE, label = "Süre")
    sv <- .a_slot(data, opts, "status", min = 1, max = 1, label = "Durum")
    fvv <- .a_slot_opt(data, opts, "factor", min = 0, max = 1, label = "Faktör")
    fv <- if (length(fvv)) fvv else NULL
    if (anyDuplicated(c(tv, sv, fv))) rders_stop("BAD_OPTION", "Süre, durum ve faktör farklı değişkenler olmalı.", message = "duplicate variables")
    event_txt <- paste(unlist(rders_opt(opts, "event", "1")), collapse = ",")
    plot <- .a_enum(opts, "plot", "survival", c("none", "survival", "onems", "hazard"))
    do_tab <- .a_bool(opts, "table", TRUE); do_pair <- .a_bool(opts, "pairwise", FALSE); conf <- .a_num(opts, "conf", 95, 50, 99.9)
    ctx <- .a_ctx()
    sd_ <- .d_surv_data(data, tv, sv, event_txt, fv, ctx, "Kaplan-Meier")
    t <- sd_$t; ev <- sd_$ev; g <- sd_$g; N <- length(t)
    gl <- if (is.null(g)) "Tümü" else levels(g); G <- length(gl); gi <- if (is.null(g)) rep(1L, N) else as.integer(g)
    z <- stats::qnorm(1 - (1 - conf / 100) / 2)
    kms <- lapply(seq_len(G), function(j) .d_km(t[gi == j], ev[gi == j])); kall <- .d_km(t, ev)
    .a_heading(ctx, "Kaplan-Meier Sağkalım Analizi")
    nev <- vapply(seq_len(G), function(j) sum(ev[gi == j]), 0); nn <- as.numeric(tabulate(gi, G)); ncn <- nn - nev
    cps <- .d_df(g = c(gl, if (G > 1) "Toplam"), n = c(nn, if (G > 1) N), e = c(nev, if (G > 1) sum(nev)), c = c(ncn, if (G > 1) sum(ncn)), pc = 100 * c(ncn / nn, if (G > 1) sum(ncn) / N))
    .d_tab(ctx, "case_summary", "Olay ve Sansür Özeti", cps, list(list("g", if (is.null(g)) "" else fv, "text"), list("n", "Toplam N", "integer"), list("e", "Olay Sayısı", "integer"), list("c", "Sansürlü: N", "integer"), list("pc", "Sansürlü: %", "percent", 1)), apa = FALSE)
    if (sum(nev) == 0) .a_warn(ctx, "NO_EVENTS", "Hiç olay (ölüm vb.) gözlenmedi; sağkalım eğrisi 1'de kalır. 'Olay değeri' ayarını kontrol edin.")
    if (do_tab) {
      rows_all <- list(); trunc <- FALSE
      for (j in seq_len(G)) {
        tj <- t[gi == j]; ej <- ev[gi == j]; k <- kms[[j]]; o <- order(tj, -ej); tj <- tj[o]; ej <- ej[o]
        Sv <- ifelse(ej == 1, .d_km_at(k, tj), NA_real_); sev <- ifelse(ej == 1, { i <- findInterval(tj, k$ut); ifelse(i == 0, 0, k$se[pmax(i, 1)]) }, NA_real_)
        df <- .d_df(`_group` = gl[j], t = tj, st = ifelse(ej == 1, "Olay", "Sansürlü"), S = Sv, se = sev, ce = cumsum(ej), rem = length(tj) - seq_along(tj))
        rows_all[[j]] <- df }
      tab <- do.call(rbind, rows_all)
      if (nrow(tab) > 500) { tab <- tab[tab$st == "Olay", , drop = FALSE]; trunc <- TRUE
        .a_warn(ctx, "TABLE_EVENTS_ONLY", "Gözlem sayısı 500'ü aştığı için yaşam tablosunda yalnızca olay satırları gösterildi.")
        if (nrow(tab) > 500) { tab <- tab[seq_len(500), , drop = FALSE]; .a_warn(ctx, "TABLE_TRUNCATED", "Yaşam tablosu ilk 500 satırla sınırlandı.") } }
      if (G == 1) tab$`_group` <- NULL
      .d_tab(ctx, "survival_table", "Sağkalım Tablosu", tab,
             list(list("t", "Süre", "number", 3), list("st", "Durum", "text"), list("S", "Kümülatif Sağkalım: Tahmin", "number", 3), list("se", "Std. Hata", "number", 3), list("ce", "Kümülatif Olay Sayısı", "integer"), list("rem", "Kalan Gözlem Sayısı", "integer")),
             list(.a_gm("", 2), .a_gm("Kümülatif Sağkalım (Kaplan-Meier)", 2), .a_gm("", 2)),
             footnotes = c("Std. hata Greenwood formülüyle hesaplandı.", "Sansürlü gözlemlerde sağkalım tahmini gösterilmez; eşit sürede olay önce sıralanır."), apa = FALSE)
    }
    mm <- lapply(c(kms, list(kall)), function(k) list(mean = .d_km_mean(k), med = .d_km_median(k)))
    lbl <- c(gl, if (G > 1) "Toplam")
    rowsm <- lapply(seq_along(lbl), function(i) { me <- mm[[i]]$mean; md <- mm[[i]]$med
      list(g = lbl[i], me = me[["est"]], mse = me[["se"]], mlo = me[["est"]] - z * me[["se"]], mhi = me[["est"]] + z * me[["se"]],
           md = md[["est"]], dse = md[["se"]], dlo = md[["est"]] - z * md[["se"]], dhi = md[["est"]] + z * md[["se"]]) })
    mdf <- do.call(rbind, lapply(rowsm, as.data.frame, stringsAsFactors = FALSE))
    kk <- c(kms, if (G > 1) list(kall))
    mcen <- vapply(seq_along(kk), function(i) { j <- if (i <= G) which(gi == i) else seq_len(N); ev[j][which.max(t[j])] == 0 }, TRUE)
    .d_tab(ctx, "means_medians", "Ortalama ve Ortanca Sağkalım Süreleri", mdf,
           list(list("g", if (is.null(g)) "" else fv, "text"), list("me", "Tahmin", "number", 3), list("mse", "Std. Hata", "number", 3), list("mlo", "Alt", "number", 3), list("mhi", "Üst", "number", 3),
                list("md", "Tahmin", "number", 3), list("dse", "Std. Hata", "number", 3), list("dlo", "Alt", "number", 3), list("dhi", "Üst", "number", 3)),
           list(.a_gm("", 1), .a_gm(sprintf("Ortalama (a): %%%s GA", format(conf)), 4), .a_gm(sprintf("Ortanca: %%%s GA", format(conf)), 4)),
           footnotes = c(if (any(mcen)) "a. Tahmin en büyük sağkalım süresine kısıtlıdır: en büyük süre sansürlü olduğundan ortalama sağkalım tahmini bu süreyle sınırlıdır." else "a. Tahmin en büyük sağkalım süresine kısıtlıdır.",
                         "Ortancanın boş (NA) olması S(t) eğrisinin hiç 0,5'in altına inmediğini gösterir. Ortancanın std. hatası Collett'in yoğunluk yaklaşımıyla (SPSS yöntemi) hesaplanır."))
    if (G > 1) {
      lr <- .d_lr_test(t, ev, g)
      if (!is.null(lr)) {
        tn <- c(logrank = "Log Rank (Mantel-Cox)", breslow = "Breslow (Genelleştirilmiş Wilcoxon)", tarone = "Tarone-Ware")
        .d_tab(ctx, "overall_comparison", sprintf("Genel Karşılaştırmalar (%s)", fv),
               .d_df(a = unname(tn), chi = vapply(lr, `[[`, 0, "chi"), df = vapply(lr, `[[`, 0, "df"), p = vapply(lr, `[[`, 0, "p")),
               list(list("a", "Test", "text"), list("chi", "Ki-kare", "number", 3), list("df", "sd", "integer"), list("p", "Anlamlılık", "pvalue")),
               footnotes = sprintf("%s düzeylerinde sağkalım dağılımlarının eşitliği sınanır.", fv))
        if (do_pair && G > 2) {
          prs <- utils::combn(G, 2); pr <- lapply(seq_len(ncol(prs)), function(i) { s <- gi %in% prs[, i]
            r <- .d_lr_test(t[s], ev[s], factor(gi[s])); .d_df(a = paste(gl[prs[1, i]], "-", gl[prs[2, i]]), c1 = r$logrank$chi, p1 = r$logrank$p, c2 = r$breslow$chi, p2 = r$breslow$p, c3 = r$tarone$chi, p3 = r$tarone$p) })
          .d_tab(ctx, "pairwise", "İkili Karşılaştırmalar", do.call(rbind, pr),
                 list(list("a", "Grup çifti", "text"), list("c1", "Ki-kare", "number", 3), list("p1", "Anlamlılık", "pvalue"), list("c2", "Ki-kare", "number", 3), list("p2", "Anlamlılık", "pvalue"), list("c3", "Ki-kare", "number", 3), list("p3", "Anlamlılık", "pvalue")),
                 list(.a_gm("", 1), .a_gm("Log Rank", 2), .a_gm("Breslow", 2), .a_gm("Tarone-Ware", 2)),
                 footnotes = sprintf("Her çift için yalnızca o iki grup alınarak sınanmıştır; %d karşılaştırma yapıldığından Bonferroni için anlamlılık düzeyi .05/%d = %s alınabilir.", ncol(prs), ncol(prs), rders_fmt_nolead(.05 / ncol(prs), 4)))
        }
      }
    } else lr <- NULL
    if (plot != "none") {
      ser <- list()
      for (j in seq_len(G)) { k <- kms[[j]]; x <- c(0, k$ut); S <- c(1, k$S)
        if (k$tmax > max(x)) { x <- c(x, k$tmax); S <- c(S, S[length(S)]) }   # eğriyi son gözlem süresine uzat
        yv <- switch(plot, survival = S, onems = 1 - S, hazard = -log(S)); yv[!is.finite(yv)] <- NA
        tj <- t[gi == j]; ej <- ev[gi == j]; cn <- tj[ej == 0]
        cs <- list(x = rders_arr(cn), y = rders_arr(switch(plot, survival = .d_km_at(k, cn), onems = 1 - .d_km_at(k, cn), hazard = -log(.d_km_at(k, cn)))))
        s <- list(name = gl[j], x = rders_arr(x), y = rders_arr(yv), mode = "step"); if (length(cn)) s$censor <- cs
        ser[[j]] <- s }
      yl <- c(survival = "Kümülatif sağkalım", onems = "Kümülatif olay oranı (1 - S)", hazard = "Kümülatif hazard (-ln S)")[[plot]]
      .a_plot(ctx, "km_plot", c(survival = "Sağkalım Eğrisi", onems = "Birikimli Olay Eğrisi", hazard = "Kümülatif Hazard")[[plot]], "xy", list(series = ser), xLabel = tv, yLabel = yl)
    }
    totev <- sum(nev); med_all <- mm[[length(mm)]]$med[["est"]]
    apa <- sprintf("Kaplan-Meier analizinde %d gözlemin %d'inde olay gözlenmiş (%%%s sansürlü).", N, totev, rders_fmt(100 * (1 - totev / N), 1))
    apa <- paste(apa, if (is.na(med_all)) "Ortanca sağkalım süresi tahmin edilememiştir (sağkalım eğrisi %50'nin altına inmemiştir)." else sprintf("Ortanca sağkalım süresi %s (%%%s GA [%s, %s]) olarak tahmin edilmiştir.", rders_fmt(med_all), format(conf), rders_fmt(mm[[length(mm)]]$med[["est"]] - z * mm[[length(mm)]]$med[["se"]]), rders_fmt(mm[[length(mm)]]$med[["est"]] + z * mm[[length(mm)]]$med[["se"]])))
    if (!is.null(lr)) apa <- paste(apa, sprintf("%s gruplarının sağkalım dağılımları log-rank testine göre %s, χ²(%d) = %s, %s.", fv, if (lr$logrank$p < .05) "anlamlı biçimde farklıdır" else "anlamlı biçimde farklı değildir", as.integer(lr$logrank$df), rders_fmt(lr$logrank$chi), .a_p(lr$logrank$p)))
    .a_text(ctx, "apa", apa)
    .a_text(ctx, "interpretation", paste0(
      "Kaplan-Meier eğrisi, belirli bir zamana kadar olay yaşamayanların oranını gösterir; sansürlü gözlemler (olay görülmeden izlemeden çıkanlar) eğride '+' işaretiyle belirtilir ve risk kümesinden çıkarılır. ",
      "Ortanca sağkalım, eğrinin %50'nin altına indiği ilk süredir; ortalama sağkalım ise en büyük gözlem süresine kısıtlı olduğundan sansür yüksekse küçük tahmin edilir. ",
      if (!is.null(lr)) sprintf("Log-rank testi grupların tüm izlem süresi boyunca eşit hazard'a sahip olduğunu sınar; Breslow ve Tarone-Ware erken zamanlardaki farkları daha çok önemser. Bu veride log-rank p %s: %s. ", rders_fmt_p(lr$logrank$p), if (lr$logrank$p < .05) "gruplar arasında sağkalım farkı vardır" else "gruplar arasında sağkalım farkı gösterilemedi") else "",
      if (mean(ncn / nn) > .5) "Sansür oranı yüksek; sonuçların güvenilirliği için izlem süresinin yeterli olup olmadığını düşünün." else ""))
    ctx$code <- .d_kmsurv_code(tv, sv, fv, event_txt, plot, do_pair)
    .a_done(ctx, "km", "Kaplan-Meier Sağkalım Analizi")
  })
}

# ---- Cox regresyonu ---------------------------------------------------------------------------
.d_cox_prep <- function(t, ev, X) {
  o <- order(t); t <- t[o]; ev <- ev[o]; X <- X[o, , drop = FALSE]
  ut <- sort(unique(t[ev == 1]))
  list(t = t, ev = ev, X = X, ut = ut, i0 = findInterval(ut, t, left.open = TRUE) + 1L,
       eidx = lapply(ut, function(u) which(t == u & ev == 1)), n = length(t), p = ncol(X))
}
# kısmi log-olabilirlik, gradyan ve bilgi matrisi (Breslow ya da Efron bağ düzeltmesi)
.d_cox_ll <- function(b, P, ties, deriv = TRUE) {
  p <- P$p; X <- P$X; eta <- drop(X %*% b); eta <- eta - max(eta); w <- exp(eta)
  rc <- function(v) rev(cumsum(rev(v)))
  S0 <- rc(w); S1 <- apply(w * X, 2, rc); if (p == 1) S1 <- matrix(S1, ncol = 1)
  if (deriv) { XX <- X[, rep(seq_len(p), each = p), drop = FALSE] * X[, rep(seq_len(p), p), drop = FALSE]; S2 <- apply(w * XX, 2, rc); if (p * p == 1) S2 <- matrix(S2, ncol = 1) }
  ll <- 0; g <- numeric(p); I <- matrix(0, p, p)
  for (j in seq_along(P$ut)) {
    e <- P$eidx[[j]]; d <- length(e); i0 <- P$i0[j]; Xe <- X[e, , drop = FALSE]
    R0 <- S0[i0]; D0 <- sum(w[e])
    if (deriv) { R1 <- S1[i0, ]; D1 <- colSums(w[e] * Xe); R2 <- matrix(S2[i0, ], p, p); D2 <- crossprod(Xe * w[e], Xe) }
    ll <- ll + sum(eta[e])
    if (deriv) g <- g + colSums(Xe)
    fr <- if (ties == "efron") (seq_len(d) - 1) / d else rep(0, d)
    if (ties == "breslow") { ll <- ll - d * log(R0); if (deriv) { g <- g - d * R1 / R0; I <- I + d * (R2 / R0 - tcrossprod(R1 / R0)) } }
    else for (f in fr) { s0 <- R0 - f * D0; ll <- ll - log(s0)
      if (deriv) { s1 <- R1 - f * D1; s2 <- R2 - f * D2; g <- g - s1 / s0; I <- I + s2 / s0 - tcrossprod(s1 / s0) } }
  }
  list(ll = ll, grad = g, info = I)
}
.d_cox_fit <- function(P, ties, maxit = 50) {
  p <- P$p; b <- rep(0, p); f0 <- .d_cox_ll(b, P, ties); f <- f0; conv <- FALSE; it <- 0L
  for (it in seq_len(maxit)) {
    st <- tryCatch(solve(f$info, f$grad), error = function(e) NULL)
    if (is.null(st)) break
    h <- 0; nb <- b + st; fn <- .d_cox_ll(nb, P, ties)
    while ((!is.finite(fn$ll) || fn$ll < f$ll - 1e-10) && h < 12) { st <- st / 2; nb <- b + st; fn <- .d_cox_ll(nb, P, ties); h <- h + 1 }
    dl <- fn$ll - f$ll; b <- nb; f <- fn
    if (abs(dl) < 1e-10 * (abs(f$ll) + 0.1) && max(abs(st)) < 1e-6) { conv <- TRUE; break }
  }
  list(b = b, f = f, f0 = f0, iter = it, converged = conv)
}

.d_cox_code <- function(tv, sv, covs, cats, ref, ties, event_txt, ci) {
  evs <- trimws(unlist(strsplit(event_txt, ",")))
  c("# Cox orantılı hazlar regresyonu (SPSS: Analiz > Yaşam Çözümlemesi > Cox Regresyonu); kısmi olabilirlik + Newton-Raphson",
    sprintf("d <- na.omit(data[, c(%s)])", paste(.a_q(c(tv, sv, covs)), collapse = ", ")),
    sprintf("t <- d[[%s]]; ev <- as.integer(as.character(d[[%s]]) %%in%% %s)   # 1 = olay", .a_q(tv), .a_q(sv), .a_vec(evs)),
    unlist(lapply(cats, function(v) sprintf("d[[%s]] <- factor(d[[%s]]); d[[%s]] <- relevel(d[[%s]], ref = %s)   # gösterge kodlama: referans = %s",
      .a_q(v), .a_q(v), .a_q(v), .a_q(v), if (ref == "last") sprintf("levels(d[[%s]])[nlevels(d[[%s]])]", .a_q(v), .a_q(v)) else sprintf("levels(d[[%s]])[1]", .a_q(v)), if (ref == "last") "son kategori (SPSS varsayılanı)" else "ilk kategori"))),
    sprintf("x <- model.matrix(~ ., data = d[, %s, drop = FALSE])[, -1, drop = FALSE]   # kategorik değişkenler 0/1 göstergeye çevrilir", .a_vec(covs)),
    sprintf("p <- ncol(x); efron <- %s           # bağ (tie) düzeltmesi: Breslow (SPSS) ya da Efron", if (ties == "efron") "TRUE" else "FALSE"),
    "ut <- sort(unique(t[ev == 1]))",
    "cox_ll <- function(b) {                      # kısmi log-olabilirlik, gradyan, bilgi matrisi",
    "  w <- exp(drop(x %*% b)); ll <- 0; g <- numeric(p); I <- matrix(0, p, p)",
    "  for (u in ut) { r <- t >= u; e <- t == u & ev == 1; dd <- sum(e)",
    "    ll <- ll + sum(drop(x[e, , drop = FALSE] %*% b)); g <- g + colSums(x[e, , drop = FALSE])",
    "    for (l in 0:(dd - 1)) { fr <- if (efron) l / dd else 0",
    "      s0 <- sum(w[r]) - fr * sum(w[e]); s1 <- colSums(w[r] * x[r, , drop = FALSE]) - fr * colSums(w[e] * x[e, , drop = FALSE])",
    "      s2 <- crossprod(x[r, , drop = FALSE] * w[r], x[r, , drop = FALSE]) - fr * crossprod(x[e, , drop = FALSE] * w[e], x[e, , drop = FALSE])",
    "      ll <- ll - log(s0); g <- g - s1 / s0; I <- I + s2 / s0 - tcrossprod(s1 / s0) } }",
    "  list(ll = ll, g = g, I = I) }",
    "b <- rep(0, p); ll0 <- cox_ll(b)$ll          # başlangıç (modelsiz) log-olabilirlik",
    "for (it in 1:25) { f <- cox_ll(b); step <- solve(f$I, f$g); b <- b + step; if (max(abs(step)) < 1e-8) break }   # Newton-Raphson",
    "f <- cox_ll(b); se <- sqrt(diag(solve(f$I)))",
    "-2 * ll0; -2 * f$ll                          # -2 log olabilirlik: başlangıç ve model",
    "lr <- 2 * (f$ll - ll0); pchisq(lr, p, lower.tail = FALSE)      # olabilirlik oranı (omnibus) testi",
    sprintf("z <- qnorm(%s)", format(1 - (1 - ci / 100) / 2)),
    "tablo <- cbind(B = b, SH = se, Wald = (b / se)^2, p = pchisq((b / se)^2, 1, lower.tail = FALSE), ExpB = exp(b), Alt = exp(b - z * se), Ust = exp(b + z * se))",
    "round(tablo, 4)                              # Exp(B) = hazard oranı",
    "# survival paketi kuruluysa karşılaştırma: survival::coxph(survival::Surv(t, ev) ~ x)")
}

rders_cox <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    tv <- .a_slot(data, opts, "time", min = 1, max = 1, numeric = TRUE, label = "Süre")
    sv <- .a_slot(data, opts, "status", min = 1, max = 1, label = "Durum")
    covs <- .a_slot(data, opts, "covariates", min = 1, max = 20, label = "Ortak Değişkenler")
    if (anyDuplicated(c(tv, sv, covs))) rders_stop("BAD_OPTION", "Süre, durum ve ortak değişkenler farklı olmalı.", message = "duplicate variables")
    event_txt <- paste(unlist(rders_opt(opts, "event", "1")), collapse = ",")
    ties <- .a_enum(opts, "ties", "breslow", c("breslow", "efron")); ref <- .a_enum(opts, "ref", "last", c("last", "first"))
    ci <- .a_num(opts, "conf", 95, 50, 99.9); do_plot <- .a_bool(opts, "plot", FALSE)
    ctx <- .a_ctx()
    ok <- !is.na(data[[tv]]) & !is.na(data[[sv]]) & stats::complete.cases(data[, covs, drop = FALSE])
    .a_na_warn(ctx, sum(!ok), "Cox regresyonu")
    idx <- which(ok); t <- as.numeric(data[[tv]][idx]); N <- length(t)
    if (any(t < 0)) rders_stop("BAD_OPTION", sprintf("'%s' (süre) değişkeninde negatif değer var.", tv), message = "negative times")
    ev <- .d_event_vec(data[[sv]][idx], event_txt, sv)$ev
    nev <- sum(ev); if (nev < 2) rders_stop("TOO_FEW_OBS", sprintf("Cox regresyonu için en az 2 olay gerekir (şu an %d). 'Olay değeri' ayarını kontrol edin.", nev), message = "too few events")
    X <- NULL; cn <- character(); varof <- character(); cats <- character(); codings <- list(); catblocks <- list()
    for (v in covs) {
      x <- data[[v]][idx]
      if (is.numeric(x)) { if (stats::sd(x) == 0) rders_stop("CONSTANT", sprintf("'%s' değişkeni sabit (varyansı sıfır).", v), message = "zero variance")
        X <- cbind(X, as.numeric(x)); cn <- c(cn, v); varof <- c(varof, v) }
      else { f <- .a_factor(x); lv <- levels(f)
        if (length(lv) < 2) rders_stop("TOO_FEW_OBS", sprintf("'%s' kategorik değişkeninin en az 2 düzeyi olmalı.", v), message = "factor needs 2 levels")
        refl <- if (ref == "last") lv[length(lv)] else lv[1]; use <- setdiff(lv, refl); cats <- c(cats, v)
        for (l in use) { X <- cbind(X, as.numeric(f == l)); cn <- c(cn, sprintf("%s (%s)", v, l)); varof <- c(varof, v) }
        codings[[v]] <- list(lv = lv, ref = refl, use = use, n = as.numeric(table(f))[match(lv, lv)]) }
    }
    colnames(X) <- cn; p <- ncol(X)
    if (nev < 10 * p) .a_warn(ctx, "FEW_EVENTS", sprintf("Olay sayısı (%d) tahmin edilen katsayı sayısının (%d) 10 katından az; model aşırı uyum gösterebilir ve katsayılar kararsız olabilir.", nev, p))
    P <- .d_cox_prep(t, ev, X)
    fit <- .d_cox_fit(P, ties)
    if (!fit$converged) {
      sing <- tryCatch({ solve(fit$f$info); FALSE }, error = function(e) TRUE)
      if (sing) rders_stop("SINGULAR_FIT", "Cox modeli kurulamadı: bilgi matrisi tekil. Ortak değişkenlerden biri diğerlerinin doğrusal bileşimi ya da bir kategoride olay yok.", fix = "table(data[[durum]], data[[kategorik]])  # her kategoride olay var mı?", message = "singular information matrix")
      .a_warn(ctx, "COX_NOT_CONVERGED", "Newton-Raphson yinelemeleri yakınsamadı; katsayılar güvenilir olmayabilir (tam ayrışma olabilir: bir kategoride hiç olay yok gibi).") }
    b <- fit$b; V <- tryCatch(solve(fit$f$info), error = function(e) rders_stop("SINGULAR_FIT", "Bilgi matrisi tekil; modelde yinelenen/doğrusal bağımlı değişken var.", message = "singular"))
    se <- sqrt(diag(V)); if (any(abs(b) > 15)) .a_warn(ctx, "COX_SEPARATION", "Çok büyük katsayı var: bir değişken olayları neredeyse tam ayırıyor (ayrışma). Sonuçlara dikkatli yaklaşın.")
    z <- stats::qnorm(1 - (1 - ci / 100) / 2); wald <- (b / se)^2; pw <- .d_pchi(wald, 1)
    ll0 <- fit$f0$ll; ll1 <- fit$f$ll; lr <- 2 * (ll1 - ll0)
    sc <- tryCatch(drop(t(fit$f0$grad) %*% solve(fit$f0$info, fit$f0$grad)), error = function(e) NA_real_)
    wo <- drop(t(b) %*% solve(V, b))
    .a_heading(ctx, "Cox Regresyonu (Orantılı Hazlar)")
    .d_tab(ctx, "case_summary", "Gözlem İşleme Özeti", .d_df(a = c("Analizde: Olay", "Analizde: Sansürlü", "Analizde: Toplam", "Dışlanan: eksik değerli", "Toplam"), n = c(nev, N - nev, N, nrow(data) - N, nrow(data)),
          pc = 100 * c(nev, N - nev, N, nrow(data) - N, nrow(data)) / nrow(data)), list(list("a", "", "text"), list("n", "N", "integer"), list("pc", "Yüzde", "percent", 1)), apa = FALSE,
          footnotes = sprintf("Olay değeri: %s. Bağ düzeltmesi: %s.", event_txt, if (ties == "breslow") "Breslow (SPSS varsayılanı)" else "Efron"))
    if (length(cats)) {
      cd <- do.call(rbind, lapply(cats, function(v) { cdv <- codings[[v]]; df <- .d_df(`_group` = v, lv = paste0(cdv$lv, ifelse(cdv$lv == cdv$ref, " (referans)", "")), n = cdv$n)
        for (l in seq_along(cdv$use)) df[[paste0("k", l)]] <- as.numeric(cdv$lv == cdv$use[l]); df }))
      mx <- max(vapply(codings, function(z) length(z$use), 0L))
      for (l in seq_len(mx)) if (is.null(cd[[paste0("k", l)]])) cd[[paste0("k", l)]] <- NA_real_
      cd <- cd[, c("_group", "lv", "n", paste0("k", seq_len(mx))), drop = FALSE]
      .d_tab(ctx, "codings", "Kategorik Değişken Kodlamaları", cd, c(list(list("lv", "Kategori", "text"), list("n", "Sıklık", "integer")), lapply(seq_len(mx), function(l) list(paste0("k", l), sprintf("(%d)", l), "integer"))),
             list(.a_gm("", 2), .a_gm("Gösterge Kodlaması", mx)), footnotes = sprintf("Gösterge kodlaması; referans kategori %s.", if (ref == "last") "son kategoridir (SPSS varsayılanı)" else "ilk kategoridir"), apa = FALSE)
    }
    .d_tab(ctx, "model_fit", "Model Uyumu (-2 Log Olabilirlik)", .d_df(a = c("Başlangıç (modelsiz)", "Son model"), m2 = c(-2 * ll0, -2 * ll1)),
           list(list("a", "", "text"), list("m2", "-2 Log Olabilirlik", "number", 3)), apa = FALSE)
    .d_tab(ctx, "omnibus", "Model Katsayılarının Omnibus Testleri", .d_df(a = c("Olabilirlik oranı (LR)", "Skor", "Wald"), chi = c(lr, sc, wo), df = p, p = .d_pchi(c(lr, sc, wo), p)),
           list(list("a", "Test", "text"), list("chi", "Ki-kare", "number", 3), list("df", "sd", "integer"), list("p", "Anlamlılık", "pvalue")),
           footnotes = "Boş hipotez: tüm katsayılar sıfır (model yalnızca temel hazarddır).")
    eq <- list(); ri <- 0L
    for (v in covs) {
      cols <- which(varof == v)
      if (v %in% cats) { Vv <- V[cols, cols, drop = FALSE]; wv <- drop(t(b[cols]) %*% solve(Vv, b[cols])); eq[[length(eq) + 1]] <- .d_df(nm = v, b = NA_real_, se = NA_real_, w = wv, df = length(cols), p = .d_pchi(wv, length(cols)), e = NA_real_, lo = NA_real_, hi = NA_real_) }
      for (cc in cols) eq[[length(eq) + 1]] <- .d_df(nm = cn[cc], b = b[cc], se = se[cc], w = wald[cc], df = 1L, p = pw[cc], e = exp(b[cc]), lo = exp(b[cc] - z * se[cc]), hi = exp(b[cc] + z * se[cc]))
    }
    eqd <- do.call(rbind, eq)
    .d_tab(ctx, "equation", "Denklemdeki Değişkenler", eqd,
           list(list("nm", "Değişken", "text"), list("b", "B", "number", 3), list("se", "Std. Hata", "number", 3), list("w", "Wald", "number", 3), list("df", "sd", "integer"), list("p", "Anlamlılık", "pvalue"), list("e", "Exp(B)", "number", 3), list("lo", "Alt", "number", 3), list("hi", "Üst", "number", 3)),
           list(.a_gm("", 6), .a_gm("Exp(B)", 1), .a_gm(sprintf("Exp(B) için %%%s GA", format(ci)), 2)),
           footnotes = c("Exp(B) hazard oranıdır: ortak değişkenin 1 birim artışında (ya da kategorinin referansa göre) olay hazardının kaç katına çıktığı.", sprintf("Newton-Raphson, %d yinelemede %s.", fit$iter, if (fit$converged) "yakınsadı" else "yakınsamadı")))
    if (do_plot) {
      xbar <- colMeans(X); eta <- sum(b * xbar); Pn <- P; eb <- exp(drop(Pn$X %*% b)); S0 <- rev(cumsum(rev(eb)))[Pn$i0]
      dj <- vapply(Pn$eidx, length, 0L); H0 <- cumsum(dj / S0); Sx <- exp(-H0 * exp(eta))
      .a_plot(ctx, "cox_surv", "Ortalama Ortak Değişken Değerlerinde Sağkalım Fonksiyonu", "xy", list(series = list(list(name = "Sağkalım (Breslow tahmini)", x = rders_arr(c(0, Pn$ut)), y = rders_arr(c(1, Sx)), mode = "step"))), xLabel = tv, yLabel = "Kümülatif sağkalım")
    }
    mi <- which.min(pw); tn <- cn[mi]
    sig_phrase <- if (.d_pchi(lr, p) < .05) "anlamlı" else "anlamlı değil"
    parts <- vapply(seq_len(p), function(i) sprintf("%s: HR = %s, %%%s GA [%s, %s], %s", cn[i], rders_fmt(exp(b[i])), format(ci), rders_fmt(exp(b[i] - z * se[i])), rders_fmt(exp(b[i] + z * se[i])), .a_p(pw[i])), "")
    .a_text(ctx, "apa", sprintf("Cox orantılı hazlar modeli %s (olabilirlik oranı χ²(%d) = %s, %s; N = %d, olay = %d). %s.", sig_phrase, p, rders_fmt(lr), .a_p(.d_pchi(lr, p)), N, nev, paste(parts, collapse = "; ")))
    .a_text(ctx, "interpretation", paste0(
      "Omnibus testler, modeldeki ortak değişkenlerin birlikte olay hazardını açıklayıp açıklamadığını sınar. ",
      sprintf("Exp(B) hazard oranıdır: 1'den büyükse değişken arttıkça olay riski artar, 1'den küçükse azalır, güven aralığı 1'i içeriyorsa etki anlamlı değildir. Bu modelde en güçlü kanıt %s için (Exp(B) = %s, %s). ", tn, rders_fmt(exp(b[mi])), .a_p(pw[mi])),
      "Cox modeli orantılı hazlar varsayımına dayanır: hazard oranı zamanla değişmemelidir (Kaplan-Meier eğrileri birbirini kesiyorsa varsayım şüphelidir). ",
      if (ties == "breslow") "Aynı sürede çok sayıda olay varsa Efron bağ düzeltmesi daha doğru sonuç verir." else ""))
    ctx$code <- .d_cox_code(tv, sv, covs, cats, ref, ties, event_txt, ci)
    .a_done(ctx, "cox", "Cox Regresyonu")
  })
}

# ---- Yaşam tabloları (aktüeryal) ---------------------------------------------------------------
# Aralık i: [ (i-1)h, ih ). n: aralığa giren, w: sansürlü, d: olay, n' = n - w/2 (risk altında)
.d_actuarial <- function(t, ev, h, nint) {
  ix <- pmin(floor(t / h) + 1L, nint)
  n <- w <- d <- numeric(nint)
  for (i in seq_len(nint)) { n[i] <- sum(ix >= i); w[i] <- sum(ix == i & ev == 0); d[i] <- sum(ix == i & ev == 1) }
  ne <- n - w / 2; q <- ifelse(ne > 0, d / ne, NA_real_); pp <- 1 - q
  S <- cumprod(ifelse(is.na(pp), 1, pp)); Sprev <- c(1, S[-nint])
  sumt <- ifelse(is.na(q) | pp <= 0, NA_real_, q / (ne * pp)); cs <- cumsum(ifelse(is.na(sumt), 0, sumt)); csprev <- c(0, cs[-nint])
  seS <- S * sqrt(cs)
  f <- Sprev * q / h
  sef <- (Sprev / h) * sqrt(pmax(q^2 * csprev + q * pp / ne, 0))
  lam <- ifelse(ne - d / 2 > 0, d / (h * (ne - d / 2)), NA_real_)
  selam <- ifelse(d > 0, lam * sqrt(pmax(1 - (h * lam / 2)^2, 0)) / sqrt(d), NA_real_)
  data.frame(start = (seq_len(nint) - 1) * h, n = n, w = w, ne = ne, d = d, q = q, p = pp, S = S, seS = seS, f = f, sef = sef, lam = lam, selam = selam)
}
.d_lt_median <- function(lt, h) {
  j <- which(lt$S <= 0.5)[1]; if (is.na(j)) return(NA_real_)
  Sp <- if (j == 1) 1 else lt$S[j - 1]
  lt$start[j] + h * (Sp - 0.5) / (Sp - lt$S[j])
}
.d_lt_code <- function(tv, sv, fv, event_txt, h) {
  evs <- trimws(unlist(strsplit(event_txt, ",")))
  c("# Aktüeryal yaşam tablosu (SPSS: Analiz > Yaşam Çözümlemesi > Yaşam Tabloları)",
    sprintf("d <- na.omit(data[, c(%s)])", paste(.a_q(c(tv, if (nzchar(sv)) sv, fv)), collapse = ", ")),
    sprintf("t <- d[[%s]]", .a_q(tv)),
    if (nzchar(sv)) sprintf("ev <- as.integer(as.character(d[[%s]]) %%in%% %s)        # 1 = olay, 0 = sansürlü (çekilen)", .a_q(sv), .a_vec(evs)) else "ev <- rep(1L, length(t))                 # durum değişkeni yok: tüm gözlemler olay",
    sprintf("h <- %s                                  # aralık genişliği", format(h)),
    "k <- floor(t / h) + 1; nint <- max(k)                    # her gözlemin aralığı: [(i-1)h, ih)",
    "n <- sapply(1:nint, function(i) sum(k >= i))             # aralığa girenler",
    "w <- sapply(1:nint, function(i) sum(k == i & ev == 0))   # aralıkta sansürlü (çekilen)",
    "dd <- sapply(1:nint, function(i) sum(k == i & ev == 1))  # aralıktaki olaylar",
    "ne <- n - w / 2                                         # risk altında olanlar (sansürlüler yarım sayılır)",
    "q <- dd / ne; p <- 1 - q                                # aralıkta sonlanma / sağkalım oranı",
    "S <- cumprod(p)                                         # aralık sonunda kümülatif sağkalım",
    "se_S <- S * sqrt(cumsum(q / (ne * p)))                  # kümülatif sağkalımın std. hatası",
    "f <- c(1, S[-nint]) * q / h                             # olasılık yoğunluğu",
    "lam <- dd / (h * (ne - dd / 2))                         # hazard oranı",
    "data.frame(baslangic = (0:(nint - 1)) * h, giren = n, cekilen = w, risk = ne, olay = dd, q, p, S, se_S, f, lam)",
    "j <- which(S <= 0.5)[1]; (j - 1) * h + h * ((if (j == 1) 1 else S[j - 1]) - 0.5) / ((if (j == 1) 1 else S[j - 1]) - S[j])   # ortanca sağkalım (aralık içi doğrusal)")
}

rders_lifetable <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    tv <- .a_slot(data, opts, "time", min = 1, max = 1, numeric = TRUE, label = "Süre")
    svv <- .a_slot_opt(data, opts, "status", min = 0, max = 1, label = "Durum")
    fvv <- .a_slot_opt(data, opts, "factor", min = 0, max = 1, label = "Faktör")
    sv <- if (length(svv)) svv else ""; fv <- if (length(fvv)) fvv else NULL
    if (anyDuplicated(c(tv, svv, fv))) rders_stop("BAD_OPTION", "Süre, durum ve faktör farklı değişkenler olmalı.", message = "duplicate variables")
    h <- .a_num(opts, "width", 1, 1e-9, 1e9); event_txt <- paste(unlist(rders_opt(opts, "event", "1")), collapse = ",")
    plot <- .a_enum(opts, "plot", "survival", c("none", "survival", "hazard", "density"))
    ctx <- .a_ctx()
    ok <- !is.na(data[[tv]]) & (if (nzchar(sv)) !is.na(data[[sv]]) else TRUE) & (if (!is.null(fv)) !is.na(data[[fv]]) else TRUE)
    .a_na_warn(ctx, sum(!ok), "Yaşam tablosu"); idx <- which(ok); t <- as.numeric(data[[tv]][idx]); N <- length(t)
    if (N < 2) rders_stop("TOO_FEW_OBS", "Yaşam tablosu için en az 2 gözlem gerekir.", message = "too few observations")
    if (any(t < 0)) rders_stop("BAD_OPTION", sprintf("'%s' (süre) değişkeninde negatif değer var.", tv), message = "negative times")
    ev <- if (nzchar(sv)) .d_event_vec(data[[sv]][idx], event_txt, sv)$ev else rep(1L, N)
    nint <- floor(max(t) / h) + 1L
    if (nint > 200) rders_stop("BAD_OPTION", sprintf("Aralık sayısı %d: çok fazla. Aralık genişliğini artırın (en büyük süre %s).", nint, format(max(t))), message = "too many intervals")
    g <- if (!is.null(fv)) .a_factor(data[[fv]][idx]) else factor(rep("Tümü", N)); gl <- levels(g)
    .a_heading(ctx, "Yaşam Tabloları (Aktüeryal)")
    lts <- lapply(gl, function(l) .d_actuarial(t[g == l], ev[g == l], h, nint))
    if (length(gl) > 1) .d_tab(ctx, "case_summary", "Olay ve Sansür Özeti", .d_df(g = gl, n = as.numeric(table(g)), e = vapply(gl, function(l) sum(ev[g == l]), 0), c = vapply(gl, function(l) sum(ev[g == l] == 0), 0)),
      list(list("g", fv, "text"), list("n", "N", "integer"), list("e", "Olay", "integer"), list("c", "Sansürlü", "integer")), apa = FALSE)
    rows <- do.call(rbind, lapply(seq_along(gl), function(j) { lt <- lts[[j]]; lt <- lt[lt$n > 0, , drop = FALSE]; lt$`_group` <- gl[j]; lt }))
    if (length(gl) == 1) rows$`_group` <- NULL
    .d_tab(ctx, "life_table", "Yaşam Tablosu", rows,
           list(list("start", "Aralık Başlangıç Zamanı", "number", 3), list("n", "Aralığa Giren Sayısı", "integer"), list("w", "Aralıkta Çekilen (Sansürlü) Sayısı", "integer"), list("ne", "Risk Altındaki Sayı", "number", 1),
                list("d", "Terminal Olay Sayısı", "integer"), list("q", "Sonlanma Oranı", "number", 3), list("p", "Sağkalım Oranı", "number", 3), list("S", "Aralık Sonunda Kümülatif Sağkalım", "number", 3), list("seS", "Std. Hata", "number", 3),
                list("f", "Olasılık Yoğunluğu", "number", 4), list("sef", "Std. Hata", "number", 4), list("lam", "Hazard Oranı", "number", 4), list("selam", "Std. Hata", "number", 4)),
           list(.a_gm("", 5), .a_gm("Oranlar", 2), .a_gm("Kümülatif Sağkalım", 2), .a_gm("Olasılık Yoğunluğu", 2), .a_gm("Hazard", 2)),
           footnotes = c(sprintf("Aralık genişliği %s; aralıklar [başlangıç, başlangıç + genişlik) biçimindedir.", format(h)), "Risk altındaki sayı = aralığa girenler - sansürlüler / 2 (aktüeryal düzeltme).",
                         "Olasılık yoğunluğu ve hazard oranı aralık genişliği başına hesaplanmıştır."), apa = FALSE)
    meds <- vapply(lts, .d_lt_median, 0, h = h)
    .d_tab(ctx, "median", "Ortanca Sağkalım Süresi", .d_df(g = gl, m = meds), list(list("g", if (is.null(fv)) "" else fv, "text"), list("m", "Ortanca Sağkalım Süresi", "number", 3)),
           footnotes = "Ortanca, sağkalım eğrisinin 0,5'e indiği zamanı aralık içinde doğrusal ara değerlemeyle verir; eğri 0,5'in altına inmediyse boştur.")
    if (plot != "none") {
      ser <- lapply(seq_along(gl), function(j) { lt <- lts[[j]]; lt <- lt[lt$n > 0, , drop = FALSE]
        switch(plot, survival = list(name = gl[j], x = rders_arr(c(0, lt$start + h)), y = rders_arr(c(1, lt$S)), mode = "linepoints"),
                     hazard = list(name = gl[j], x = rders_arr(lt$start + h / 2), y = rders_arr(lt$lam), mode = "linepoints"),
                     density = list(name = gl[j], x = rders_arr(lt$start + h / 2), y = rders_arr(lt$f), mode = "linepoints")) })
      .a_plot(ctx, "lt_plot", c(survival = "Sağkalım Fonksiyonu", hazard = "Hazard Fonksiyonu", density = "Olasılık Yoğunluğu")[[plot]], "xy", list(series = ser), xLabel = tv, yLabel = c(survival = "Kümülatif sağkalım", hazard = "Hazard oranı", density = "Olasılık yoğunluğu")[[plot]])
    }
    S1 <- lts[[1]]; last <- S1[S1$n > 0, ]; lastS <- last$S[nrow(last)]
    .a_text(ctx, "apa", sprintf("Aktüeryal yaşam tablosu %d gözleme %s genişliğinde %d aralıkla uygulanmıştır%s. %s", N, format(h), nint, if (length(gl) > 1) sprintf(" (%s)", paste(gl, collapse = ", ")) else "",
      paste(sprintf("%s için ortanca sağkalım süresi %s.", gl, ifelse(is.na(meds), "tahmin edilemedi (eğri %50'nin altına inmedi)", rders_fmt(meds))), collapse = " ")))
    .a_text(ctx, "interpretation", paste0("Aktüeryal yöntem, izlem süresini aralıklara böler ve her aralıkta sansürlü gözlemleri yarım gözlem sayarak risk altındaki sayıyı hesaplar; çok sayıda gözlemde ve süreler aralıklı kaydedildiğinde Kaplan-Meier'e uygun bir alternatiftir. ",
      sprintf("'Aralık Sonunda Kümülatif Sağkalım' sütunu, o aralığın sonuna kadar olay yaşamayanların oranıdır (en son aralıkta %s). ", rders_fmt(lastS, 3)),
      "Hazard oranı, aralığın başında hayatta olanlar için aralık genişliği başına olay oranıdır; yükseliyorsa risk zamanla artıyordur."))
    ctx$code <- .d_lt_code(tv, sv, if (is.null(fv)) character() else fv, event_txt, h)
    .a_done(ctx, "lifetable", "Yaşam Tabloları (Aktüeryal)")
  })
}
