# Sınıflandır > K-Ortalamalar Kümeleme (SPSS QUICK CLUSTER) ve Hiyerarşik Kümeleme (SPSS CLUSTER)

# ---- K-ortalamalar yardımcıları ----------------------------------------------
.d_rowdist <- function(M, x) sqrt(rowSums(sweep(M, 2, x)^2))
.d_pdist <- function(A, B) { D <- outer(rowSums(A^2), rowSums(B^2), "+") - 2 * A %*% t(B); D[D < 0] <- 0; sqrt(D) }

# SPSS başlangıç merkezleri: ilk k gözlem; sonraki gözlem, merkezlerden en yakınına olan uzaklığı
# merkezler arası en küçük uzaklıktan büyükse en yakın iki merkezden ona yakın olanın yerini alır;
# değilse en yakın merkezin diğer merkezlere en küçük uzaklığından büyükse en yakın merkezin yerini alır.
.d_km_init_spss <- function(X, k) {
  cen <- X[seq_len(k), , drop = FALSE]
  dcc <- as.matrix(stats::dist(cen)); diag(dcc) <- Inf
  if (nrow(X) > k) for (i in (k + 1):nrow(X)) {
    x <- X[i, ]; dx <- .d_rowdist(cen, x); m <- which.min(dx); dmin <- min(dcc)
    rep_i <- 0L
    if (dx[m] > dmin) {
      ab <- which(dcc == dmin, arr.ind = TRUE)[1, ]
      rep_i <- if (dx[ab[1]] <= dx[ab[2]]) ab[1] else ab[2]
    } else if (dx[m] > min(dcc[m, ])) rep_i <- m
    if (rep_i > 0L) {
      cen[rep_i, ] <- x
      dn <- .d_rowdist(cen, x); dcc[rep_i, ] <- dn; dcc[, rep_i] <- dn; dcc[rep_i, rep_i] <- Inf
    }
  }
  cen
}

# Toplu (batch) k-ortalamalar: SPSS gibi her yinelemede tüm gözlemler sınıflanır, sonra merkezler güncellenir.
.d_km_run <- function(X, cen0, maxit = 10, conv = 0) {
  k <- nrow(cen0); cen <- cen0
  dcc0 <- as.matrix(stats::dist(cen0)); mind <- min(dcc0[upper.tri(dcc0)])
  hist <- matrix(NA_real_, 0, k); converged <- FALSE; it <- 0L
  repeat {
    it <- it + 1L
    cl <- max.col(-.d_pdist(X, cen), ties.method = "first")
    nc <- cen
    for (j in seq_len(k)) if (any(cl == j)) nc[j, ] <- colMeans(X[cl == j, , drop = FALSE])
    ch <- sqrt(rowSums((nc - cen)^2)); hist <- rbind(hist, ch); cen <- nc
    if (max(ch) <= conv * mind) { converged <- TRUE; break }
    if (it >= maxit) break
  }
  cl <- max.col(-.d_pdist(X, cen), ties.method = "first")
  d <- sqrt(rowSums((X - cen[cl, , drop = FALSE])^2))
  list(centers = cen, cluster = cl, dist = d, history = hist, iter = it, converged = converged, mind = mind, maxchange = max(ch))
}

.d_km_code <- function(vars, k, maxit, conv, init, seed, standardize, init_cen, save) {
  v <- .a_vec(vars)
  c(sprintf("# K-ortalamalar kümeleme (SPSS: Analiz > Sınıflandır > K-Ortalamalar Kümeleme)"),
    sprintf("vars <- %s", v),
    "x <- na.omit(data[, vars])            # liste bazında eksik değer silme",
    if (standardize) "x <- as.data.frame(scale(x))     # z puanı: değişkenler aynı ölçeğe getirilir" else NULL,
    "x <- as.matrix(x)",
    sprintf("k <- %d", k),
    switch(init,
      first = "centers0 <- x[!duplicated(x), ][1:k, ]   # ilk k farklı gözlem başlangıç merkezi",
      random = c(sprintf("set.seed(%s)                       # rasgele tohum: sonuç tekrarlanabilir olsun", format(seed)),
                 "ux <- x[!duplicated(x), ]; centers0 <- ux[sample(nrow(ux), k), ]"),
      spss = c("# SPSS başlangıç merkezleri (algoritma uzun olduğundan hesaplanmış sayılar olarak verildi)",
               sprintf("centers0 <- matrix(%s, nrow = k, byrow = TRUE)", .d_num_lit(t(init_cen))))),
    "centers0",
    sprintf("# Lloyd = SPSS gibi toplu güncelleme (varsayılan Hartigan-Wong tek tek taşır ve biraz farklı sonuç verebilir)"),
    sprintf("km <- kmeans(x, centers = centers0, iter.max = %d, algorithm = \"Lloyd\")", maxit),
    "km$centers                              # son küme merkezleri",
    "km$size                                 # kümelerdeki gözlem sayısı",
    "dist(km$centers)                        # kümeler arası uzaklıklar",
    "# Her değişken için ANOVA (yalnızca betimsel amaçlı: kümeler farkı en çok kılmak için seçildi)",
    "for (j in colnames(x)) print(summary(aov(x[, j] ~ factor(km$cluster))))",
    "d <- sqrt(rowSums((x - km$centers[km$cluster, ])^2))   # gözlemin küme merkezine uzaklığı",
    if (length(save)) "# km$cluster = küme üyeliği, d = merkeze uzaklık (veriye eklemek için data$kume <- ...)" else NULL)
}

rders_kmeans <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    vars <- .a_slot(data, opts, "vars", min = 1, max = 50, numeric = TRUE, label = "Değişkenler")
    k <- as.integer(.a_num(opts, "k", 3, 2, 50)); maxit <- as.integer(.a_num(opts, "maxit", 10, 1, 1000))
    conv <- .a_num(opts, "conv", 0, 0, 1); init <- .a_enum(opts, "init", "spss", c("spss", "first", "random"))
    seed <- .a_num(opts, "seed", 1); std <- .a_enum(opts, "standardize", "none", c("none", "z")) == "z"
    save <- .a_multi(opts, "save", character(), c("cluster", "dist")); do_mem <- .a_bool(opts, "membership", FALSE)
    do_plot <- .a_bool(opts, "plot", TRUE)
    ctx <- .a_ctx()
    m <- .d_matrix(data, vars, ctx, "K-ortalamalar kümeleme", min_n = k)
    X0 <- m$X; n <- nrow(X0); p <- length(vars)
    if (n < k) rders_stop("TOO_FEW_OBS", sprintf("Küme sayısı (%d) gözlem sayısından (%d) büyük olamaz.", k, n), message = "k > n")
    X <- if (std) scale(X0) else X0
    cen0 <- switch(init,
      spss = .d_km_init_spss(X, k),
      first = { u <- X[!duplicated(X), , drop = FALSE]
                if (nrow(u) < k) rders_stop("TOO_FEW_OBS", sprintf("Birbirinden farklı gözlem sayısı (%d) küme sayısından (%d) az.", nrow(u), k), message = "too few distinct rows"); u[seq_len(k), , drop = FALSE] },
      random = { u <- X[!duplicated(X), , drop = FALSE]
                 if (nrow(u) < k) rders_stop("TOO_FEW_OBS", sprintf("Birbirinden farklı gözlem sayısı (%d) küme sayısından (%d) az.", nrow(u), k), message = "too few distinct rows")
                 old <- if (exists(".Random.seed", envir = globalenv())) get(".Random.seed", envir = globalenv()) else NULL
                 set.seed(seed); sel <- sample(nrow(u), k)
                 if (!is.null(old)) assign(".Random.seed", old, envir = globalenv())
                 u[sel, , drop = FALSE] })
    if (min(stats::dist(cen0)) == 0) rders_stop("BAD_OPTION", "Başlangıç merkezlerinden en az ikisi aynı. Küme sayısını azaltın ya da başlangıç yöntemini değiştirin.", message = "identical initial centers")
    r <- .d_km_run(X, cen0, maxit, conv)
    cl <- r$cluster; cen <- r$centers; nk <- tabulate(cl, k)
    if (any(nk == 0)) .a_warn(ctx, "EMPTY_CLUSTER", "Bir ya da daha fazla küme boş kaldı. Küme sayısını azaltmayı deneyin.")
    if (!std) { sdr <- apply(X0, 2, stats::sd); if (max(sdr) / min(sdr) > 3)
      .a_warn(ctx, "SCALE_DIFF", "Değişkenlerin standart sapmaları çok farklı; büyük ölçekli değişken kümelemeyi belirler. 'Standartlaştır (z)' seçeneğini düşünün.") }
    cn <- as.character(seq_len(k))
    scale_note <- if (std) "Değişkenler z puanına çevrilmiştir; merkezler z birimindedir." else NULL
    .a_heading(ctx, "K-Ortalamalar Kümeleme")
    mk_cent <- function(M) { df <- .d_df(v = vars); for (j in seq_len(k)) df[[paste0("c", j)]] <- M[j, ]; df }
    cspec <- c(list(list("v", "Değişken", "text")), lapply(seq_len(k), function(j) list(paste0("c", j), cn[j], "number", 3)))
    cgrp <- list(.a_gm("", 1), .a_gm("Küme", k))
    .d_tab(ctx, "initial_centers", "Başlangıç Küme Merkezleri", mk_cent(cen0), cspec, cgrp,
           footnotes = c(switch(init, spss = "Başlangıç merkezleri SPSS yöntemiyle seçildi (ilk k gözlem, uzak gözlemlerle değiştirilerek).",
                                first = "Başlangıç merkezleri ilk k farklı gözlemdir.", random = sprintf("Başlangıç merkezleri rasgele (tohum = %s) seçilen k farklı gözlemdir.", format(seed))), scale_note), apa = FALSE)
    h <- r$history
    hd <- .d_df(it = as.character(seq_len(nrow(h)))); for (j in seq_len(k)) hd[[paste0("c", j)]] <- h[, j]
    hfoot <- if (r$converged) sprintf("a. Küme merkezlerinde değişme olmadığı ya da çok az olduğu için yakınsama sağlandı. Merkezlerdeki en büyük mutlak koordinat değişimi %s. Geçerli yineleme %d. Başlangıç merkezleri arası en küçük uzaklık %s.", rders_fmt(r$maxchange, 3), r$iter, rders_fmt(r$mind, 3))
             else sprintf("a. En çok yineleme sayısına (%d) ulaşıldığı için yinelemeler durduruldu. Merkezlerdeki en büyük mutlak koordinat değişimi %s. Başlangıç merkezleri arası en küçük uzaklık %s.", maxit, rders_fmt(r$maxchange, 3), rders_fmt(r$mind, 3))
    .d_tab(ctx, "iterations", "Yineleme Geçmişi", hd, c(list(list("it", "Yineleme", "text")), lapply(seq_len(k), function(j) list(paste0("c", j), cn[j], "number", 3))),
           list(.a_gm("", 1), .a_gm("Küme Merkezlerindeki Değişim", k)), footnotes = hfoot, apa = FALSE)
    if (!r$converged) .a_warn(ctx, "KM_NOT_CONVERGED", sprintf("%d yinelemede yakınsama sağlanamadı; 'En çok yineleme' sayısını artırın.", maxit))
    # kümelerin gerçek ortalamaları (yakınsadıysa merkezlerle aynıdır)
    cm <- cen; for (j in seq_len(k)) if (nk[j] > 0) cm[j, ] <- colMeans(X[cl == j, , drop = FALSE])
    if (do_mem && n <= 200) {
      lb <- .d_lbl(data, opts, "labels", m$idx)
      .d_tab(ctx, "membership", "Küme Üyeliği", .d_df(case = m$idx, lab = lb, cl = cl, d = r$dist),
             list(list("case", "Gözlem No", "integer"), list("lab", "Etiket", "text"), list("cl", "Küme", "integer"), list("d", "Uzaklık", "number", 3)), apa = FALSE)
    } else if (do_mem) .a_warn(ctx, "MEMBERSHIP_SKIPPED", "Küme üyeliği tablosu 200'den fazla gözlemde gösterilmez; 'Veriye kaydet' seçeneğini kullanın.")
    .d_tab(ctx, "final_centers", "Son Küme Merkezleri", mk_cent(cm), cspec, cgrp, footnotes = scale_note)
    dm <- as.matrix(stats::dist(cm)); dm[base::row(dm) == base::col(dm)] <- NA
    dd <- .d_df(cl = cn); for (j in seq_len(k)) dd[[paste0("c", j)]] <- dm[, j]
    .d_tab(ctx, "center_distances", "Son Küme Merkezleri Arasındaki Uzaklıklar", dd,
           c(list(list("cl", "Küme", "text")), lapply(seq_len(k), function(j) list(paste0("c", j), cn[j], "number", 3))), list(.a_gm("", 1), .a_gm("Küme", k)))
    # ANOVA (betimsel)
    gm <- colMeans(X); ssb <- ssw <- numeric(p)
    for (j in seq_len(k)) if (nk[j] > 0) { ssb <- ssb + nk[j] * (cm[j, ] - gm)^2; ssw <- ssw + colSums(sweep(X[cl == j, , drop = FALSE], 2, cm[j, ])^2) }
    dfb <- k - 1; dfe <- n - k; msb <- ssb / dfb; mse <- ssw / dfe; Fv <- msb / mse; pv <- .d_pf(Fv, dfb, dfe)
    .d_tab(ctx, "anova", "ANOVA", .d_df(v = vars, msb = msb, dfb = dfb, mse = mse, dfe = dfe, F = Fv, p = pv),
           list(list("v", "Değişken", "text"), list("msb", "Ortalama Kare"), list("dfb", "sd", "integer"), list("mse", "Ortalama Kare"), list("dfe", "sd", "integer"), list("F", "F", "number", 3), list("p", "Anlamlılık", "pvalue")),
           list(.a_gm("", 1), .a_gm("Küme", 2), .a_gm("Hata", 2), .a_gm("", 2)),
           footnotes = "F testleri yalnızca betimsel amaçlıdır; çünkü kümeler farklılıkları en çok kılacak biçimde seçilmiştir. Gözlenen anlamlılık düzeyleri bu bilgiye göre düzeltilmediğinden küme ortalamalarının eşitliği hipotezini sınamak için kullanılamaz.")
    .d_tab(ctx, "cluster_sizes", "Her Kümedeki Gözlem Sayısı", .d_df(cl = c(cn, "Geçerli", "Eksik"), n = c(nk, n, m$nt - n)),
           list(list("cl", "Küme", "text"), list("n", "N", "integer")), apa = FALSE)
    if (do_plot && p >= 2) {
      ti <- .d_thin(n)
      ser <- lapply(seq_len(k), function(j) { w <- intersect(which(cl == j), ti)
        list(name = paste("Küme", j), x = rders_arr(X0[w, 1]), y = rders_arr(X0[w, 2])) })
      .a_plot(ctx, "cluster_plot", "Kümelerin Dağılımı (ilk iki değişken)", "scatter", list(series = ser, fit = NULL), xLabel = vars[1], yLabel = vars[2])
    }
    # metinler
    topv <- vars[which.max(Fv)]
    sz <- paste(nk, collapse = ", ")
    .a_text(ctx, "apa", sprintf("K-ortalamalar kümeleme analizi (k = %d, %s) %d gözleme uygulanmış; kümeler sırasıyla %s gözlemden oluşmuştur. Kümeleri en çok ayıran değişken %s olmuştur, F(%d, %d) = %s (betimsel).",
      k, if (std) "z puanlarıyla" else "ham puanlarla", n, sz, topv, dfb, dfe, rders_fmt(max(Fv))))
    .a_text(ctx, "interpretation", paste0(
      sprintf("Gözlemler birbirine benzeyen %d gruba ayrıldı. 'Son Küme Merkezleri' tablosundaki her satır, o kümedeki gözlemlerin değişken ortalamalarıdır; kümeleri bu değerlere bakarak adlandırabilirsiniz. ", k),
      sprintf("ANOVA tablosunda F değeri en büyük değişken (%s) kümeleri en çok ayıran değişkendir. Bu F ve p değerleri hipotez testi değildir: kümeler zaten farkı büyütecek biçimde kuruldu. ", topv),
      if (min(nk) < max(2, 0.05 * n)) "Çok küçük bir küme var; uç gözlemler kümeleme sonucunu etkiliyor olabilir. " else "",
      "K-ortalamalar sonucu başlangıç merkezlerine bağlı olabilir; farklı başlangıçlarla (rasgele tohum) sonucun kararlı olup olmadığını kontrol edin."))
    saved <- NULL
    if (length(save)) { cols <- list()
      if ("cluster" %in% save) cols[[length(cols) + 1]] <- .d_saved("QCL_1", "Küme üyeliği (K-ortalamalar)", .d_full(m$idx, m$nt, cl), "nominal")
      if ("dist" %in% save) cols[[length(cols) + 1]] <- .d_saved("QCL_2", "Küme merkezine uzaklık", .d_full(m$idx, m$nt, r$dist))
      saved <- list(columns = cols) }
    ctx$code <- .d_km_code(vars, k, maxit, conv, init, seed, std, cen0, save)
    .a_done(ctx, "kmeans", "K-Ortalamalar Kümeleme", saved)
  })
}

# ---- Hiyerarşik kümeleme -----------------------------------------------------
.d_hc_dist <- function(X, measure) {
  switch(measure,
    euclid = stats::dist(X, "euclidean"),
    sqeuclid = stats::dist(X, "euclidean")^2,
    manhattan = stats::dist(X, "manhattan"),
    pearson = stats::as.dist(1 - stats::cor(t(X))))
}
.d_hc_method <- function(link) switch(link, single = "single", complete = "complete", average = "average",
                                      ward = "ward.D", centroid = "centroid", median = "median")

# SPSS birleşme çizelgesi: hclust'tan aşama, birleşen kümeler (küme = içindeki en küçük gözlem no),
# katsayı, kümenin ilk göründüğü aşama, sonraki aşama.
.d_hc_schedule <- function(hc, link, measure) {
  mg <- hc$merge; ns <- nrow(mg); n <- ns + 1L
  mem <- vector("list", ns); id <- integer(ns); first <- matrix(0L, ns, 2); cl1 <- cl2 <- integer(ns)
  nxt <- integer(ns)
  getm <- function(a) if (a < 0) -a else mem[[a]]
  for (s in seq_len(ns)) {
    a <- mg[s, 1]; b <- mg[s, 2]
    ma <- getm(a); mb <- getm(b); ia <- min(ma); ib <- min(mb)
    mem[[s]] <- c(ma, mb); id[s] <- min(ia, ib)
    o <- order(c(ia, ib)); ids <- c(ia, ib)[o]; fs <- c(if (a > 0) a else 0L, if (b > 0) b else 0L)[o]
    cl1[s] <- ids[1]; cl2[s] <- ids[2]; first[s, ] <- fs
    for (z in c(a, b)) if (z > 0) nxt[z] <- s
  }
  h <- hc$height
  coef <- if (link == "ward") cumsum(h) / 2 else if (measure == "pearson" && link %in% c("single", "complete", "average")) 1 - h else h
  data.frame(stage = seq_len(ns), c1 = cl1, c2 = cl2, coef = coef, f1 = first[, 1], f2 = first[, 2], nxt = nxt)
}

.d_hc_code <- function(vars, link, measure, std, members, k1, k2, save) {
  m <- .d_hc_method(link)
  c("# Hiyerarşik kümeleme (SPSS: Analiz > Sınıflandır > Hiyerarşik Kümeleme)",
    sprintf("vars <- %s", .a_vec(vars)),
    "x <- na.omit(data[, vars])            # liste bazında eksik değer silme",
    if (std) "x <- scale(x)                        # z puanı" else NULL,
    "x <- as.matrix(x)",
    switch(measure,
      euclid = "d <- dist(x, method = \"euclidean\")",
      sqeuclid = "d <- dist(x, method = \"euclidean\")^2     # kare Öklid (SPSS'in Ward için önerdiği ölçü)",
      manhattan = "d <- dist(x, method = \"manhattan\")",
      pearson = "d <- as.dist(1 - cor(t(x)))                  # Pearson benzerliği 1 - r uzaklığına çevrildi"),
    sprintf("hc <- hclust(d, method = \"%s\")%s", m, switch(link,
      average = "   # gruplar arası bağlantı (UPGMA)",
      ward = "   # SPSS Ward = ward.D (kare Öklid uzaklığı üzerinde); ward.D2 Öklid uzaklığıyla aynı sonucu verir",
      centroid = "   # SPSS gibi seçilen uzaklık üzerinde (kare Öklid önerilir)", median = "   # SPSS gibi seçilen uzaklık üzerinde (kare Öklid önerilir)", "")),
    "cbind(aşama = 1:nrow(hc$merge), hc$merge, katsayı = hc$height)   # birleşme çizelgesi: negatif = gözlem, pozitif = önceki aşama",
    if (link == "ward") "cumsum(hc$height) / 2                      # SPSS Ward katsayısı: birikimli kareler toplamı artışı" else NULL,
    if (members == "single") sprintf("kume <- cutree(hc, k = %d)               # %d kümeli çözüm", k1, k1)
    else if (members == "range") sprintf("kume <- cutree(hc, k = %d:%d)           # küme üyelikleri (her sütun bir çözüm)", k1, k2) else NULL,
    "plot(hc, hang = -1)                     # dendrogram")
}

rders_hcluster <- function(data, opts = list()) {
  rders_safe({
    data <- rders_prepare_df(data)
    vars <- .a_slot(data, opts, "vars", min = 1, max = 50, numeric = TRUE, label = "Değişkenler")
    link <- .a_enum(opts, "link", "average", c("single", "complete", "average", "ward", "centroid", "median"))
    measure <- .a_enum(opts, "measure", "sqeuclid", c("euclid", "sqeuclid", "manhattan", "pearson"))
    std <- .a_enum(opts, "standardize", "none", c("none", "z")) == "z"
    members <- .a_enum(opts, "members", "single", c("none", "single", "range"))
    k1 <- as.integer(.a_num(opts, "k1", 3, 2, 200)); k2 <- as.integer(.a_num(opts, "k2", k1, 2, 200))
    do_prox <- .a_bool(opts, "proximity", FALSE); do_dend <- .a_bool(opts, "dendrogram", TRUE); do_save <- .a_bool(opts, "save", FALSE)
    ctx <- .a_ctx()
    m <- .d_matrix(data, vars, ctx, "Hiyerarşik kümeleme", min_n = 3, check_const = std)
    X0 <- m$X; n <- nrow(X0)
    if (n > 1500) rders_stop("BAD_OPTION", sprintf("Hiyerarşik kümeleme en çok 1500 gözlemle yapılır (şu an %d); uzaklık matrisi bellekte çok yer kaplar.", n),
      fix = "# Daha az gözlem seçin ya da önce K-ortalamalar kullanın", message = "too many observations")
    if (measure == "pearson" && length(vars) < 3) rders_stop("BAD_OPTION", "Pearson uzaklığı için en az 3 değişken gerekir (gözlemler arası korelasyon).", message = "pearson needs >= 3 variables")
    if (k2 < k1) { tmp <- k1; k1 <- k2; k2 <- tmp }
    if (members != "none" && k2 > n) rders_stop("BAD_OPTION", "Küme sayısı gözlem sayısından büyük olamaz.", message = "k > n")
    X <- if (std) scale(X0) else X0
    d <- .d_hc_dist(X, measure)
    if (any(!is.finite(d))) rders_stop("BAD_OPTION", "Uzaklıklar hesaplanamadı (sabit satır olabilir; Pearson için gözlem içi değerler aynı olmamalı).", message = "non-finite distances")
    hc <- stats::hclust(d, .d_hc_method(link))
    if (link == "ward" && measure != "sqeuclid") .a_warn(ctx, "WARD_MEASURE", "Ward yöntemi kare Öklid uzaklığıyla kullanılmak üzere tasarlanmıştır (SPSS de böyle önerir); seçtiğiniz uzaklıkla sonuç yorumlanması güç olabilir.")
    if (link %in% c("centroid", "median") && measure != "sqeuclid") .a_warn(ctx, "CENTROID_MEASURE", "Merkez ve medyan yöntemleri kare Öklid uzaklığıyla anlamlıdır; seçtiğiniz uzaklıkla ağaçta ters dönmeler (inversion) olabilir.")
    lb <- .d_lbl(data, opts, "labels", m$idx)
    sch <- .d_hc_schedule(hc, link, measure)
    .a_heading(ctx, "Hiyerarşik Kümeleme")
    mname <- c(single = "Tek bağlantı (en yakın komşu)", complete = "Tam bağlantı (en uzak komşu)", average = "Gruplar arası bağlantı", ward = "Ward yöntemi", centroid = "Merkez (centroid) bağlantısı", median = "Medyan bağlantısı")[[link]]
    dname <- c(euclid = "Öklid uzaklığı", sqeuclid = "Kare Öklid uzaklığı", manhattan = "Manhattan (blok) uzaklığı", pearson = "Pearson korelasyonu")[[measure]]
    .d_tab(ctx, "case_summary", "Gözlem İşleme Özeti", .d_df(a = c("Geçerli", "Eksik", "Toplam"), n = c(n, m$nt - n, m$nt)),
           list(list("a", "", "text"), list("n", "N", "integer")),
           footnotes = c(sprintf("Bağlantı yöntemi: %s. Uzaklık ölçüsü: %s.", mname, dname), if (std) "Değişkenler z puanına çevrildi." else NULL), apa = FALSE)
    cf_note <- if (link == "ward") "Ward katsayısı birikimli küme içi kareler toplamıdır (son aşamada toplam kareler toplamına eşittir)."
               else if (measure == "pearson" && link %in% c("single", "complete", "average")) "Katsayı, birleşen kümeler arasındaki Pearson korelasyonudur."
               else if (measure == "pearson") "Pearson için katsayı 1 - r (uzaklık) ölçeğindedir; SPSS benzerlik (r) gösterir."
               else NULL
    ns <- nrow(sch)
    if (ns <= 500) .d_tab(ctx, "agglomeration", "Birleşme Çizelgesi (Agglomeration Schedule)", sch,
           list(list("stage", "Aşama", "integer"), list("c1", "Küme 1", "integer"), list("c2", "Küme 2", "integer"), list("coef", "Katsayılar", "number", 3),
                list("f1", "Küme 1", "integer"), list("f2", "Küme 2", "integer"), list("nxt", "Sonraki Aşama", "integer")),
           list(.a_gm("", 1), .a_gm("Birleşen Kümeler", 2), .a_gm("", 1), .a_gm("Kümenin İlk Göründüğü Aşama", 2), .a_gm("", 1)),
           footnotes = c("Küme numarası, kümedeki en küçük gözlem numarasıdır; 'ilk göründüğü aşama' 0 ise küme tek gözlemdir.", cf_note))
    else .a_warn(ctx, "SCHEDULE_SKIPPED", "Birleşme çizelgesi 500'den fazla aşamada gösterilmez.")
    if (do_prox) {
      if (n <= 30) {
        pm <- as.matrix(d)
        if (measure == "pearson") pm <- 1 - pm
        pd <- .d_df(a = lb); for (j in seq_len(n)) pd[[paste0("v", j)]] <- pm[, j]
        .d_tab(ctx, "proximity", sprintf("Yakınlık Matrisi (%s)", dname), pd,
               c(list(list("a", "Gözlem", "text")), lapply(seq_len(n), function(j) list(paste0("v", j), lb[j], "number", 3))), apa = FALSE,
               footnotes = if (measure == "sqeuclid") "Bu bir uzaklık (benzemezlik) matrisidir." else NULL)
      } else .a_warn(ctx, "PROXIMITY_SKIPPED", "Yakınlık matrisi yalnızca 30 ya da daha az gözlemde gösterilir.")
    }
    saved <- NULL
    if (members != "none") {
      ks <- if (members == "single") k1 else k1:k2
      cm <- stats::cutree(hc, k = ks); if (length(ks) == 1) cm <- matrix(cm, ncol = 1)
      if (n <= 300) { md <- .d_df(case = m$idx, lab = lb); for (j in seq_along(ks)) md[[paste0("k", ks[j])]] <- cm[, j]
        .d_tab(ctx, "membership", "Küme Üyeliği", md,
               c(list(list("case", "Gözlem No", "integer"), list("lab", "Etiket", "text")), lapply(ks, function(kk) list(paste0("k", kk), as.character(kk), "integer"))),
               list(.a_gm("", 2), .a_gm("Küme Sayısı", length(ks))), apa = FALSE)
      } else .a_warn(ctx, "MEMBERSHIP_SKIPPED", "Küme üyeliği tablosu 300'den fazla gözlemde gösterilmez; 'Veriye kaydet' seçeneğini kullanın.")
      if (do_save) saved <- list(columns = lapply(seq_along(ks), function(j) .d_saved(sprintf("CLU%d_1", ks[j]), sprintf("%d kümeli çözüm (hiyerarşik)", ks[j]), .d_full(m$idx, m$nt, cm[, j]), "nominal")))
    }
    if (do_dend) {
      if (n <= 300) .a_plot(ctx, "dendrogram", "Dendrogram", "dendrogram",
        list(labels = I(as.character(lb)), merge = lapply(seq_len(ns), function(i) I(as.integer(hc$merge[i, ]))),
             height = rders_arr(hc$height), order = I(as.integer(hc$order))), xLabel = "Gözlem", yLabel = if (link == "ward") "Birleşme uzaklığı (ward.D)" else "Birleşme uzaklığı")
      else .a_warn(ctx, "DENDROGRAM_SKIPPED", "Dendrogram 300'den fazla gözlemde çizilmez (okunamaz); küme üyeliğini kaydedip K-ortalamalarla birlikte kullanın.")
    }
    jump <- diff(hc$height); big <- which.max(jump)
    apa <- sprintf("%d gözleme %s ve %s ile hiyerarşik kümeleme uygulanmıştır.", n, tolower(mname), tolower(dname))
    if (members != "none") apa <- paste(apa, sprintf("%s kümeli çözüm incelenmiştir.", paste(if (members == "single") k1 else k1:k2, collapse = ", ")))
    .a_text(ctx, "apa", apa)
    .a_text(ctx, "interpretation", paste0(
      "Birleşme çizelgesi, her aşamada hangi iki kümenin birleştiğini ve birleşme katsayısını gösterir. Katsayıdaki büyük sıçramalar, birbirine uzak kümelerin zorla birleştirildiğini gösterir; sıçramadan hemen önceki aşamada durmak uygun küme sayısını verir. ",
      sprintf("Bu veride en büyük sıçrama %d. aşamadan %d. aşamaya geçişte (%d kümeden %d kümeye inerken) görülüyor; %d küme iyi bir aday olabilir. ", big, big + 1L, n - big, n - big - 1L, n - big),
      "Dendrogramda dikey çizgilerin uzun olduğu yerler kümeler arasındaki büyük farkları gösterir."))
    ctx$code <- .d_hc_code(vars, link, measure, std, members, k1, k2, saved)
    .a_done(ctx, "hcluster", "Hiyerarşik Kümeleme", saved)
  })
}
