# Parametrik olmayan testler (SPSS Legacy Dialogs): ki-kare uyum iyiliği, binom, runs, tek örneklem K-S.

# Kategori sayıları: faktörde düzey sırası, aksi halde sıralı benzersiz değerler
.np_counts <- function(x) {
  x <- x[!is.na(x)]
  if (is.factor(x)) { x <- droplevels(x); tb <- table(x); lab <- levels(x) }
  else { u <- sort(unique(x)); lab <- as.character(u); tb <- table(factor(x, levels = u)) }
  list(labels = lab, n = as.integer(tb), total = length(x))
}

# ---- Ki-kare uyum iyiliği ----------------------------------------------------------------
rders_chisq_gof <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vars <- rders_b_vars(opts, "vars")
  if (!length(vars)) rders_stop("UNKNOWN", "En az bir test değişkeni seçin.")
  rders_check_vars(data, vars)
  exp_txt <- rders_b_str(opts, "expected", "")
  est_par <- rders_b_num(opts, "est_params", 0)
  if (!is.finite(est_par) || est_par < 0 || est_par != round(est_par)) rders_stop("BAD_OPTION", "Veriden tahmin edilen parametre sayısı 0 ya da pozitif bir tamsayı olmalı.", message = "invalid est_params")
  blocks <- list(rders_block_heading("Ki-Kare Uyum İyiliği Testi")); warnings <- list()
  trows <- list(); apa <- character(); interp <- character(); foot <- character(); code <- c("# Ki-kare uyum iyiliği testi (SPSS: Parametrik Olmayan Testler > Ki-kare)")
  for (v in vars) {
    x <- data[[v]]; removed <- sum(is.na(x))
    if (removed) warnings <- c(warnings, list(rders_warning("NA_REMOVED", sprintf("'%s' değişkeninde %d eksik değer çıkarıldı.", v, removed))))
    cn <- .np_counts(x); k <- length(cn$n)
    if (k < 2) rders_stop("TOO_FEW_OBS", sprintf("'%s' değişkeninin en az 2 kategorisi olmalı.", v), message = "need two categories")
    prop <- rep(1 / k, k)
    if (nzchar(trimws(exp_txt))) {
      pv <- rders_b_parse_nums(exp_txt)
      if (length(pv) != k || any(pv <= 0)) rders_stop("BAD_OPTION",
        sprintf("Beklenen oranlar kategori sayısıyla (%d) aynı sayıda ve pozitif olmalı; sırayla: %s.", k, paste(cn$labels, collapse = ", ")), message = "invalid expected proportions")
      prop <- pv / sum(pv)
    }
    E <- cn$total * prop; O <- cn$n; res <- O - E
    df <- k - 1 - est_par
    if (df < 1) rders_stop("BAD_OPTION", sprintf("Serbestlik derecesi k - 1 - tahmin edilen parametre = %d - 1 - %d = %d; en az 1 olmalı (kategori sayısını artırın ya da tahmin edilen parametre sayısını azaltın).", k, as.integer(est_par), as.integer(df)), message = "non-positive degrees of freedom")
    chi <- sum((O - E)^2 / E); p <- stats::pchisq(chi, df, lower.tail = FALSE)
    fr <- rders_b_df(cat = c(cn$labels, "Toplam"), o = c(O, cn$total), e = c(E, sum(E)), r = c(res, NA))
    n_low <- sum(E < 5)
    blocks[[length(blocks) + 1]] <- rders_b_tbl(paste0("freq_", v), v, fr,
      list(list("cat", "Kategori", "text"), list("o", "Gözlenen N", "integer"), list("e", "Beklenen N", "number", 1), list("r", "Artık", "number", 1)))
    trows[[length(trows) + 1]] <- rders_b_df(v = v, chi = chi, df = df, p = p, minE = min(E), nlow = n_low, k = k)
    foot <- c(foot, sprintf("%s: %d hücrenin (%%%s) beklenen frekansı 5'ten küçük. En küçük beklenen hücre frekansı %s.", v, n_low, rders_fmt(100 * n_low / k, 1), rders_fmt(min(E), 1)))
    apa <- c(apa, sprintf("%s için gözlenen dağılım beklenen dağılımdan %s, χ²(%d, N = %d) = %s, %s.", v, if (p < .05) "anlamlı olarak farklıydı" else "anlamlı olarak farklı değildi", df, cn$total, rders_fmt(chi), rders_b_pp(p)))
    interp <- c(interp, sprintf("%s: gözlenen frekanslar %s dağılıma %s (p %s).", v, if (nzchar(trimws(exp_txt))) "belirtilen beklenen" else "eşit (her kategori için aynı)",
      if (p < .05) "uymuyor; fark tesadüfen açıklanamayacak kadar büyük" else "uyuyor; fark tesadüfi olabilir", rders_fmt_p(p)))
    if (n_low > 0) interp <- c(interp, sprintf("Dikkat: %s için beklenen frekansı 5'ten küçük hücre var; ki-kare yaklaşımı güvenilir olmayabilir.", v))
    code <- c(code, sprintf("tab <- table(data[[%s]])   # gözlenen frekanslar", rders_b_q(v)),
      if (nzchar(trimws(exp_txt))) sprintf("chisq.test(tab, p = c(%s) / sum(c(%s)))   # belirtilen beklenen oranlar", paste(rders_b_parse_nums(exp_txt), collapse = ", "), paste(rders_b_parse_nums(exp_txt), collapse = ", "))
      else "chisq.test(tab)   # eşit beklenen oranlar", "chisq.test(tab)$expected   # beklenen frekanslar",
      if (est_par > 0) c(sprintf("# %d parametre veriden tahmin edildi: serbestlik derecesi k - 1 - %d (chisq.test sd'yi k - 1 alır, p'yi düzeltmek gerekir)", as.integer(est_par), as.integer(est_par)),
        if (nzchar(trimws(exp_txt))) sprintf("p0 <- c(%s) / sum(c(%s))", paste(rders_b_parse_nums(exp_txt), collapse = ", "), paste(rders_b_parse_nums(exp_txt), collapse = ", ")) else "p0 <- rep(1 / length(tab), length(tab))",
        sprintf("ki <- sum((tab - sum(tab) * p0)^2 / (sum(tab) * p0)); pchisq(ki, length(tab) - 1 - %d, lower.tail = FALSE)   # p0 = beklenen oranlar", as.integer(est_par))))
  }
  td <- do.call(rbind, trows)
  blocks[[length(blocks) + 1]] <- rders_b_tbl("test_stats", "Test İstatistikleri", td[, c("v", "chi", "df", "p")],
    list(list("v", "Değişken", "text"), list("chi", "Ki-kare"), list("df", "sd", "integer"), list("p", "Asimp. Sig.", "pvalue")),
    footnotes = c(foot, if (est_par > 0) sprintf("sd = k - 1 - %d (veriden tahmin edilen parametre sayısı düşülmüştür).", as.integer(est_par)) else NULL), vertical = TRUE)
  rders_b_finish("chisq_gof", "Ki-Kare Uyum İyiliği", blocks, code[!vapply(code, is.null, TRUE)], warnings, paste(apa, collapse = " "), paste(interp, collapse = " "))
}

# ---- Binom testi --------------------------------------------------------------------------
rders_binomial <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vars <- rders_b_vars(opts, "vars"); if (!length(vars)) rders_stop("UNKNOWN", "En az bir test değişkeni seçin.")
  rders_check_vars(data, vars)
  p0 <- rders_b_num(opts, "p", 0.5)
  if (!is.finite(p0) || p0 <= 0 || p0 >= 1) rders_stop("BAD_OPTION", "Test oranı 0 ile 1 arasında olmalı.", message = "invalid test proportion")
  cut_txt <- rders_b_str(opts, "cut", ""); cutv <- suppressWarnings(as.numeric(gsub(",", ".", trimws(cut_txt))))
  blocks <- list(rders_block_heading("Binom Testi")); warnings <- list(); rows <- list(); apa <- character(); interp <- character()
  code <- "# Binom testi (SPSS: Parametrik Olmayan Testler > Binom)"; foot <- character()
  for (v in vars) {
    x <- data[[v]]; removed <- sum(is.na(x)); x <- x[!is.na(x)]
    if (removed) warnings <- c(warnings, list(rders_warning("NA_REMOVED", sprintf("'%s' değişkeninde %d eksik değer çıkarıldı.", v, removed))))
    if (nzchar(cut_txt) && is.finite(cutv) && is.numeric(x)) {
      g1 <- x <= cutv; lab <- c(paste0("<= ", format(cutv)), paste0("> ", format(cutv)))
      code <- c(code, sprintf("x <- na.omit(data[[%s]]); n1 <- sum(x <= %s); n <- length(x)   # kesim noktasına göre iki grup", rders_b_q(v), format(cutv)))
    } else {
      u <- unique(as.character(x))
      if (length(u) != 2) rders_stop("NOT_TWO_LEVELS", sprintf("'%s' değişkeni tam iki değer almalı (%d değer var). Sayısal değişkenlerde 'Kesim noktası' belirtin.", v, length(u)), message = "binomial test needs a dichotomy")
      first <- u[1]; g1 <- as.character(x) == first; lab <- c(first, setdiff(u, first))   # SPSS: ilk görülen değer = Grup 1
      code <- c(code, sprintf("x <- na.omit(data[[%s]]); n1 <- sum(x == x[1]); n <- length(x)   # Grup 1 = ilk görülen değer", rders_b_q(v)))
    }
    n1 <- sum(g1); n <- length(g1); n2 <- n - n1
    if (abs(p0 - 0.5) < 1e-12) { pv <- min(1, 2 * min(stats::pbinom(n1, n, p0), 1 - stats::pbinom(n1 - 1, n, p0))); tail <- 2; side <- "" }
    else if (n1 / n < p0) { pv <- stats::pbinom(n1, n, p0); tail <- 1; side <- "<" }
    else { pv <- 1 - stats::pbinom(n1 - 1, n, p0); tail <- 1; side <- ">" }
    code <- c(code, if (tail == 2) sprintf("binom.test(n1, n, p = %s)   # çift yönlü kesin p", format(p0)) else
      sprintf("pbinom(n1 %s, n, %s%s)   # tek yönlü kesin p (SPSS, p != .5)", if (side == "<") "" else "- 1", format(p0), if (side == "<") "" else ", lower.tail = FALSE"))
    rows[[length(rows) + 1]] <- rders_b_df(v = v, grp = c("Grup 1", "Grup 2", "Toplam"), cat = c(lab[1], lab[2], ""), n = c(n1, n2, n),
      prop = c(n1 / n, n2 / n, 1), test = c(p0, NA, NA), p = c(pv, NA, NA), `_group` = v)
    if (tail == 1) foot <- c(foot, sprintf("%s: Alternatif hipotez, ilk gruptaki olguların oranının %s %s olduğunu belirtir.", v, side, format(p0)))
    apa <- c(apa, sprintf("%s için gözlenen oran (%s = %s) test oranından (%s) %s, kesin binom testi %s.", v, lab[1], rders_fmt_nolead(n1 / n), rders_fmt_nolead(p0),
      if (pv < .05) "anlamlı olarak farklıydı" else "anlamlı olarak farklı değildi", rders_b_pp(pv)))
    interp <- c(interp, sprintf("%s: %s grubunun oranı %s; %s oranıyla karşılaştırıldığında fark %s (p %s).", v, lab[1], rders_fmt_nolead(n1 / n), rders_fmt_nolead(p0),
      if (pv < .05) "istatistiksel olarak anlamlı" else "anlamlı değil, tesadüfi olabilir", rders_fmt_p(pv)))
  }
  df <- do.call(rbind, rows)
  blocks[[length(blocks) + 1]] <- rders_b_tbl("binomial", "Binom Testi", df[, c("grp", "cat", "n", "prop", "test", "p", "_group")],
    list(list("grp", "", "text"), list("cat", "Kategori", "text"), list("n", "N", "integer"), list("prop", "Gözlenen Oran"), list("test", "Test Oranı"),
         list("p", if (abs(p0 - 0.5) < 1e-12) "Kesin Sig. (2 yönlü)" else "Kesin Sig. (1 yönlü)", "pvalue")), footnotes = foot)
  rders_b_finish("binomial", "Binom Testi", blocks, code, warnings, paste(apa, collapse = " "), paste(interp, collapse = " "))
}

# ---- Runs testi ---------------------------------------------------------------------------
rders_runs <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vars <- rders_b_vars(opts, "vars"); if (!length(vars)) rders_stop("UNKNOWN", "En az bir test değişkeni seçin.")
  rders_check_vars(data, vars)
  cutm <- rders_b_enum(opts, "cut", c("median", "mean", "mode", "custom"))
  cutv <- rders_b_num(opts, "cut_value", NA_real_)
  if (cutm == "custom" && !is.finite(cutv)) rders_stop("BAD_OPTION", "'Özel değer' kesim noktası seçildi; kesim değerini (sayı) girin.", message = "cut_value required")
  contin <- rders_b_bool(opts, "continuity", TRUE)
  warnings <- list(); rows <- list(); apa <- character(); interp <- character()
  code <- c("# Seriler (runs) testi (SPSS: Parametrik Olmayan Testler > Seriler)")
  for (v in vars) {
    x0 <- rders_b_numeric(data[[v]], v); removed <- sum(is.na(x0)); x <- x0[!is.na(x0)]
    if (removed) warnings <- c(warnings, list(rders_warning("NA_REMOVED", sprintf("'%s' değişkeninde %d eksik değer çıkarıldı.", v, removed))))
    tv <- switch(cutm, median = stats::median(x), mean = mean(x), custom = cutv, mode = { tb <- table(x); as.numeric(names(tb)[tb == max(tb)][1]) })
    if (cutm == "mode") { tb <- table(x); if (sum(tb == max(tb)) > 1) warnings <- c(warnings, list(rders_warning("MULTIPLE_MODES", sprintf("'%s' için birden fazla mod var; en küçük mod kullanıldı.", v)))) }
    hi <- x >= tv; n1 <- sum(!hi); n2 <- sum(hi); n <- length(x)
    R <- 1 + sum(hi[-1] != hi[-n])
    if (n1 == 0 || n2 == 0) { z <- NA_real_; p <- NA_real_ } else {
      mu <- 2 * n1 * n2 / n + 1; sg <- sqrt(2 * n1 * n2 * (2 * n1 * n2 - n) / (n^2 * (n - 1)))
      d <- R - mu; cc <- if (!contin) 0 else if (abs(d) < 0.5) -d else -0.5 * sign(d)
      z <- (d + cc) / sg; p <- 2 * stats::pnorm(-abs(z))
    }
    rows[[length(rows) + 1]] <- rders_b_df(v = v, tv = tv, lo = n1, hi = n2, n = n, runs = R, z = z, p = p)
    code <- c(code, sprintf("x <- na.omit(data[[%s]]); kesim <- %s", rders_b_q(v), switch(cutm, median = "median(x)", mean = "mean(x)", custom = format(cutv), mode = "as.numeric(names(which.max(table(x))))")),
      "y <- x >= kesim; n1 <- sum(!y); n2 <- sum(y); n <- length(y)",
      "R <- 1 + sum(y[-1] != y[-n])                                  # seri sayısı",
      "mu <- 2 * n1 * n2 / n + 1; s <- sqrt(2 * n1 * n2 * (2 * n1 * n2 - n) / (n^2 * (n - 1)))",
      if (contin) "d <- R - mu; z <- (d - 0.5 * sign(d)) / s                    # SPSS süreklilik düzeltmesi"
      else "d <- R - mu; z <- d / s                                  # düzeltmesiz normal yaklaşım (tseries::runs.test ile aynı)",
      "2 * pnorm(-abs(z))                                            # iki yönlü asimptotik p")
    apa <- c(apa, if (is.finite(p)) sprintf("%s değişkeninin gözlem sırası %s rastgele dağılmıyordu, seri sayısı R = %d, Z = %s, %s.", v, if (p < .05) "" else "", R, rders_fmt(z), rders_b_pp(p)) else sprintf("%s için test hesaplanamadı (tüm değerler aynı tarafta).", v))
    if (is.finite(p) && p >= .05) apa[length(apa)] <- sprintf("%s değişkeninin gözlem sırasının rastgeleliği reddedilemedi, R = %d, Z = %s, %s.", v, R, rders_fmt(z), rders_b_pp(p))
    if (is.finite(p) && p < .05) apa[length(apa)] <- sprintf("%s değişkeninin gözlem sırası rastgele değildi, R = %d, Z = %s, %s.", v, R, rders_fmt(z), rders_b_pp(p))
    interp <- c(interp, if (is.finite(p)) sprintf("%s: %d seri gözlendi. %s (p %s).", v, R, if (p < .05) "Değerlerin kesim noktasının altında/üstünde dizilişi rastgele değil (küme ya da düzenli dalgalanma var)" else "Dizilişin rastgele olduğu varsayımı reddedilemiyor", rders_fmt_p(p)) else sprintf("%s: test hesaplanamadı.", v))
  }
  df <- do.call(rbind, rows)
  tbl <- rders_b_tbl("runs", "Seriler Testi", df,
    list(list("v", "Değişken", "text"), list("tv", paste0("Test Değeri (", c(median = "Medyan", mean = "Ortalama", mode = "Mod", custom = "Özel")[[cutm]], ")")), list("lo", "Test Değerinden Küçük Olgular", "integer"),
         list("hi", "Test Değerine Eşit ya da Büyük Olgular", "integer"), list("n", "Toplam Olgular", "integer"), list("runs", "Seri Sayısı", "integer"),
         list("z", "Z"), list("p", "Asimp. Sig. (2 yönlü)", "pvalue")), vertical = TRUE)
  blocks <- list(rders_block_heading("Seriler Testi"), tbl)
  rders_b_finish("runs", "Seriler (Runs) Testi", blocks, code, warnings, paste(apa, collapse = " "), paste(interp, collapse = " "))
}

# ---- Tek örneklem Kolmogorov-Smirnov -------------------------------------------------------
.np_lillie_p <- function(D, n) {
  Kd <- D; nobs <- n
  if (n > 100) { Kd <- D * (n / 100)^0.49; nobs <- 100 }
  p <- exp(-7.01256 * Kd^2 * (nobs + 2.78019) + 2.99587 * Kd * sqrt(nobs + 2.78019) - 0.122119 + 0.974598 / sqrt(nobs) + 1.67997 / nobs)
  if (p > 0.1) {
    kk <- (sqrt(n) - 0.01 + 0.85 / sqrt(n)) * D
    p <- if (kk <= 0.302) 1 else if (kk <= 0.5) 2.76773 - 19.828315 * kk + 80.709644 * kk^2 - 138.55152 * kk^3 + 81.218052 * kk^4
      else if (kk <= 0.9) -4.901232 + 40.662806 * kk - 97.490286 * kk^2 + 94.029866 * kk^3 - 32.355711 * kk^4
      else if (kk <= 1.31) 6.198765 - 19.558097 * kk + 23.186922 * kk^2 - 12.234627 * kk^3 + 2.423045 * kk^4 else 0
  }
  min(1, max(0, p))
}
.np_ks1 <- function(x, cdf) {
  n <- length(x); ux <- sort(unique(x)); cnt <- as.integer(table(match(x, ux)))
  Fn <- cumsum(cnt) / n; Fm <- Fn - cnt / n; F0 <- cdf(ux)
  pos <- max(Fn - F0); neg <- -max(F0 - Fm)
  list(pos = pos, neg = neg, abs = max(abs(pos), abs(neg)))
}

rders_ks_one <- function(data, opts = list()) {
  data <- rders_prepare_df(data)
  vars <- rders_b_vars(opts, "vars"); if (!length(vars)) rders_stop("UNKNOWN", "En az bir test değişkeni seçin.")
  rders_check_vars(data, vars)
  dist <- rders_b_enum(opts, "dist", c("normal", "uniform", "poisson", "exponential"))
  prm_txt <- rders_b_str(opts, "params", ""); prm <- rders_b_parse_nums(prm_txt); given <- length(prm) > 0
  need <- c(normal = 2, uniform = 2, poisson = 1, exponential = 1)[[dist]]
  if (given && length(prm) != need) rders_stop("BAD_OPTION", sprintf("'%s' dağılımı için %d parametre gerekir (%s); %d değer girildi.", dist, need,
    c(normal = "ortalama, std. sapma", uniform = "minimum, maksimum", poisson = "λ", exponential = "oran")[[dist]], length(prm)), message = "wrong number of parameters")
  if (given && ((dist == "normal" && prm[2] <= 0) || (dist == "uniform" && prm[1] >= prm[2]) || (dist %in% c("poisson", "exponential") && prm[1] <= 0)))
    rders_stop("BAD_OPTION", "Parametre değerleri geçersiz (std. sapma, λ ve oran pozitif; minimum < maksimum olmalı).", message = "invalid parameters")
  lil <- rders_b_bool(opts, "lilliefors", TRUE) && dist == "normal" && !given
  do_cvm <- rders_b_bool(opts, "cvm", FALSE); cvr <- list()
  warnings <- list(); rows <- list(); apa <- character(); interp <- character()
  code <- c("# Tek örneklem Kolmogorov-Smirnov (SPSS: Parametrik Olmayan Testler > 1-Örneklem K-S)")
  for (v in vars) {
    x <- rders_b_numeric(data[[v]], v, FALSE); removed <- sum(is.na(x)); x <- x[!is.na(x)]
    if (removed) warnings <- c(warnings, list(rders_warning("NA_REMOVED", sprintf("'%s' değişkeninde %d eksik değer çıkarıldı.", v, removed))))
    n <- length(x); if (n < 3) rders_stop("TOO_FEW_OBS", sprintf("'%s' için gözlem sayısı yetersiz.", v), message = "not enough 'x' observations")
    m <- mean(x); s <- stats::sd(x)
    if (given) {
      if (dist == "normal") { cdf <- function(q) stats::pnorm(q, prm[1], prm[2]); p1 <- prm[1]; p2 <- prm[2] }
      else if (dist == "uniform") { cdf <- function(q) stats::punif(q, prm[1], prm[2]); p1 <- prm[1]; p2 <- prm[2] }
      else if (dist == "poisson") { if (any(x < 0) || any(x != round(x))) rders_stop("BAD_OPTION", sprintf("Poisson dağılımı için '%s' değişkeni negatif olmayan tamsayılardan oluşmalı.", v), message = "Poisson needs non-negative integers")
        cdf <- function(q) stats::ppois(q, prm[1]); p1 <- prm[1]; p2 <- NA_real_ }
      else { cdf <- function(q) stats::pexp(q, prm[1]); p1 <- prm[1]; p2 <- NA_real_ }
    }
    else if (dist == "normal") { if (s == 0) rders_stop("UNKNOWN", sprintf("'%s' değişkeninin varyansı sıfır.", v)); cdf <- function(q) stats::pnorm(q, m, s); p1 <- m; p2 <- s }
    else if (dist == "uniform") { a <- min(x); b <- max(x); cdf <- function(q) stats::punif(q, a, b); p1 <- a; p2 <- b }
    else if (dist == "poisson") {
      if (any(x < 0) || any(x != round(x))) rders_stop("BAD_OPTION", sprintf("Poisson dağılımı için '%s' değişkeni negatif olmayan tamsayılardan oluşmalı.", v), message = "Poisson needs non-negative integers")
      cdf <- function(q) stats::ppois(q, m); p1 <- m; p2 <- NA_real_ }
    else { if (any(x < 0)) rders_stop("BAD_OPTION", sprintf("Üstel dağılım için '%s' değişkeni negatif olamaz.", v), message = "exponential needs non-negative values")
      cdf <- function(q) stats::pexp(q, 1 / m); p1 <- m; p2 <- NA_real_ }
    k <- .np_ks1(x, cdf)
    p <- if (lil) .np_lillie_p(k$abs, n) else rders_b_pkolm(k$abs * sqrt(n))
    if (given) {   # parametreler verilmiş: R ks.test ile birebir (n < 100 ve bağ yoksa kesin p)
      kt <- suppressWarnings(switch(dist, normal = stats::ks.test(x, "pnorm", prm[1], prm[2]), uniform = stats::ks.test(x, "punif", prm[1], prm[2]),
        poisson = stats::ks.test(x, "ppois", prm[1]), exponential = stats::ks.test(x, "pexp", prm[1])))
      p <- kt$p.value; k$abs <- unname(kt$statistic)
    }
    if (do_cvm) { w2 <- .np_cvm_stat(cdf(x)); cvr[[length(cvr) + 1]] <- rders_b_df(v = v, n = n, w2 = w2, p = .np_cvm_p(w2, n)) }
    rows[[length(rows) + 1]] <- rders_b_df(v = v, n = n, p1 = p1, p2 = p2, abs = k$abs, pos = k$pos, neg = k$neg, stat = k$abs, p = p)
    dn <- c(normal = "normal", uniform = "düzgün", poisson = "Poisson", exponential = "üstel")[[dist]]
    apa <- c(apa, sprintf("%s değişkeni %s dağılımdan %s, D(%d) = %s, %s.", v, dn, if (p < .05) "anlamlı olarak sapmıştır" else "anlamlı olarak sapmamıştır", n, rders_fmt_nolead(k$abs), rders_b_pp(p)))
    interp <- c(interp, sprintf("%s: gözlenen dağılım ile kuramsal %s dağılım arasındaki en büyük fark D = %s. %s (p %s).", v, dn, rders_fmt_nolead(k$abs),
      if (p < .05) sprintf("Anlamlı: veri %s dağılıma uymuyor", dn) else sprintf("Anlamlı değil: veri %s dağılıma uyuyor sayılabilir", dn), rders_fmt_p(p)))
    code <- c(code, sprintf("x <- na.omit(data[[%s]])", rders_b_q(v)), if (given) switch(dist,
      normal = sprintf("ks.test(x, \"pnorm\", %s, %s)   # parametreler verilmiş: n < 100 ve bağ yoksa kesin p", format(prm[1]), format(prm[2])),
      uniform = sprintf("ks.test(x, \"punif\", %s, %s)   # parametreler verilmiş: n < 100 ve bağ yoksa kesin p", format(prm[1]), format(prm[2])),
      poisson = sprintf("ks.test(x, \"ppois\", %s)", format(prm[1])), exponential = sprintf("ks.test(x, \"pexp\", %s)   # oran", format(prm[1]))) else switch(dist,
      normal = c("ks.test(x, \"pnorm\", mean(x), sd(x))   # D istatistiği (parametreler veriden: p değeri muhafazakardır)",
                 if (lil) "# Lilliefors p değeri için Dallal-Wilkinson yaklaşımı gerekir (base R'da hazır fonksiyon yok); D yine aynıdır." else NULL),
      uniform = "ks.test(x, \"punif\", min(x), max(x))", poisson = "ks.test(x, \"ppois\", mean(x))   # eşit değerler nedeniyle uyarı verebilir",
      exponential = "ks.test(x, \"pexp\", 1 / mean(x))"),
      if (do_cvm) c("# Cramér-von Mises: W2 = 1/(12n) + sum((sort(u) - (2 * seq_along(u) - 1) / (2n))^2), u = kuramsal dağılım fonksiyonu(x)",
                    "# p değeri için goftest::cvm.test(x, ...) kullanılabilir (Csörgő-Faraway düzeltmesi + asimptotik dağılım)"))
  }
  df <- do.call(rbind, rows)
  pl <- switch(dist, normal = c("Ortalama", "Std. Sapma"), uniform = c("Minimum", "Maksimum"), poisson = c("Ortalama", NA), exponential = c("Ortalama", NA))
  spec <- list(list("v", "Değişken", "text"), list("n", "N", "integer"), list("p1", pl[1]))
  if (!is.na(pl[2])) spec <- c(spec, list(list("p2", pl[2])))
  spec <- c(spec, list(list("abs", "Mutlak"), list("pos", "Pozitif"), list("neg", "Negatif"), list("stat", "Test İstatistiği"), list("p", "Asimp. Sig. (2 yönlü)", "pvalue")))
  df <- df[, c(vapply(spec, `[[`, "", 1))]
  pg <- c(normal = "Normal Parametreler", uniform = "Düzgün Parametreler", poisson = "Poisson Parametresi", exponential = "Üstel Parametre")[[dist]]
  vgr <- list(p1 = pg, p2 = pg, abs = "En Uç Farklar", pos = "En Uç Farklar", neg = "En Uç Farklar")   # SPSS dikey düzeni (satır grupları)
  blocks <- list(rders_block_heading("Tek Örneklem Kolmogorov-Smirnov Testi"),
    rders_b_tbl("ks_one", "Tek Örneklem Kolmogorov-Smirnov Testi", df, spec, vertical = TRUE, vgroups = vgr,
      footnotes = c(sprintf("a. Test dağılımı: %s.", c(normal = "Normal", uniform = "Düzgün", poisson = "Poisson", exponential = "Üstel")[[dist]]), if (given) "b. Parametreler kullanıcı tarafından verilmiştir; p: R ks.test (n < 100 ve bağ yoksa kesin, aksi halde asimptotik)." else "b. Parametreler verilerden hesaplanmıştır.",
                    if (lil) "c. Lilliefors anlamlılık düzeltmesi (Dallal-Wilkinson yaklaşımı)." else NULL)))
  if (length(cvr)) blocks[[length(blocks) + 1]] <- rders_b_tbl("cvm", "Cramér-von Mises Testi", do.call(rbind, cvr),
    list(list("v", "Değişken", "text"), list("n", "N", "integer"), list("w2", "W²", "number", 4), list("p", "Sig.", "pvalue")),
    footnotes = c("W² istatistiği; p: Csörgő-Faraway sonlu örneklem düzeltmeli Anderson-Darling asimptotik dağılımı (goftest::cvm.test ile uyumlu).",
                  if (!given) "Parametreler veriden tahmin edildiğinde p değeri yaklaşıktır (Braun/Lilliefors tarzı düzeltme yapılmadı)." else NULL))
  rders_b_finish("ks_one", "Tek Örneklem Kolmogorov-Smirnov", blocks, code[!vapply(code, is.null, TRUE)], warnings, paste(apa, collapse = " "), paste(interp, collapse = " "))
}
