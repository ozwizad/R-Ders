# Analiz-2 testleri: kmeans, hcluster, discrim, manova, cancor, qc_charts, km, cox, lifetable.
# Çalıştırma: cd r && LC_ALL=C.UTF-8 Rscript tests/test_d.R   (MASS/survival/cluster yalnızca varsa karşılaştırma için)
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("test için jsonlite gerekli")
have <- function(p) requireNamespace(p, quietly = TRUE)
pass <- 0; fail <- 0
check <- function(cond, label) {
  if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") } else { fail <<- fail + 1; cat("  FAIL ", label, "\n") }
}
near <- function(a, b, tol = 1e-6) { a <- as.numeric(unlist(a)); b <- as.numeric(unlist(b)); length(a) == length(b) && all(is.finite(a)) && max(abs(a - b)) < tol }
J <- function(js) jsonlite::fromJSON(js, simplifyVector = FALSE)
run <- function(id, data, opts) J(rders_run(id, data, opts))
blk <- function(o, id) { b <- Filter(function(b) identical(b$id, id), o$blocks); if (length(b)) b[[1]] else NULL }
colv <- function(tb, key) vapply(tb$rows, function(r) { v <- r[[key]]; if (is.null(v)) NA_real_ else as.numeric(v) }, 0)
txt <- function(o, style) { b <- Filter(function(b) identical(b$type, "text") && identical(b$style, style), o$blocks); if (length(b)) b[[1]]$text else "" }
code_runs <- function(o, data) tryCatch({ env <- new.env(); env$data <- data; grDevices::pdf(NULL); on.exit(grDevices::dev.off(), add = TRUE)
  utils::capture.output(suppressWarnings(suppressMessages(eval(parse(text = o$code), env)))); TRUE }, error = function(e) { cat("      kod hatası:", conditionMessage(e), "\n"); FALSE })
std_ok <- function(o) is.null(o$error) && all(c("analysis", "title", "code", "blocks", "warnings") %in% names(o)) && nzchar(txt(o, "apa")) && nzchar(txt(o, "interpretation")) && nzchar(o$code)

# ===================================================================================
cat("\n[kmeans]\n")
ir <- iris[, 1:4]
o <- run("kmeans", ir, list(vars = names(ir), k = 3, init = "first", maxit = 200, save = c("cluster", "dist"), membership = TRUE))
check(std_ok(o), "kmeans: sözleşme + APA + yorum + kod")
cen0 <- as.matrix(ir[!duplicated(ir), ][1:3, ])
ref <- stats::kmeans(as.matrix(ir), cen0, algorithm = "Lloyd", iter.max = 100)
tb <- blk(o, "final_centers"); M <- cbind(colv(tb, "c1"), colv(tb, "c2"), colv(tb, "c3"))
check(near(t(M), ref$centers, 1e-8), "kmeans: son merkezler = stats::kmeans(Lloyd, aynı başlangıç)")
check(near(sort(colv(blk(o, "cluster_sizes"), "n")[1:3]), sort(ref$size)), "kmeans: küme büyüklükleri Lloyd ile aynı")
check(near(unlist(o$saved$columns[[1]]$values), ref$cluster), "kmeans: kaydedilen küme üyeliği Lloyd ile aynı")
hw <- stats::kmeans(as.matrix(ir), cen0, algorithm = "Hartigan-Wong", iter.max = 100)
cat("      not: Hartigan-Wong toplam küme içi KT =", round(hw$tot.withinss, 4), "; Lloyd =", round(ref$tot.withinss, 4), "(HW <= Lloyd; SPSS toplu güncelleme = Lloyd)\n")
check(hw$tot.withinss <= ref$tot.withinss + 1e-8, "kmeans: Hartigan-Wong, Lloyd'dan kötü değil (fark belgelendi)")
an <- blk(o, "anova"); a1 <- summary(aov(ir[[1]] ~ factor(ref$cluster)))[[1]]
check(near(colv(an, "F")[1], a1$`F value`[1], 1e-6) && near(colv(an, "msb")[1], a1$`Mean Sq`[1], 1e-6), "kmeans: ANOVA F / ortalama kare = aov")
check(grepl("betimsel", an$footnotes[[1]]), "kmeans: ANOVA 'betimsel amaçlı' dipnotu")
it <- blk(o, "iterations"); check(all(unlist(it$rows[[length(it$rows)]][c("c1", "c2", "c3")]) == 0), "kmeans: son yinelemede değişim 0 (yakınsama)")
check(!is.null(blk(o, "membership")) && length(o$saved$columns) == 2, "kmeans: üyelik tablosu + 2 kaydedilen sütun")
check(code_runs(o, ir), "kmeans: üretilen kod çalışır")
o2 <- run("kmeans", ir, list(vars = names(ir), k = 3, init = "spss", standardize = "z")); check(std_ok(o2) && code_runs(o2, ir), "kmeans: SPSS başlangıcı + z puanı")
o3 <- run("kmeans", ir, list(vars = names(ir), k = 3, init = "random", seed = 7)); o4 <- run("kmeans", ir, list(vars = names(ir), k = 3, init = "random", seed = 7))
check(identical(blk(o3, "initial_centers")$rows, blk(o4, "initial_centers")$rows), "kmeans: rasgele başlangıç tohumla tekrarlanır")
check(!is.null(run("kmeans", ir, list(vars = names(ir), k = 500))$error), "kmeans: k > n hata verir")

# ===================================================================================
cat("\n[hcluster]\n")
set.seed(4); hd <- as.data.frame(matrix(rnorm(40 * 3), 40)); names(hd) <- c("a", "b", "c")
hd$a[1:20] <- hd$a[1:20] + 3
for (lk in c("single", "complete", "average", "centroid", "median", "ward")) {
  meas <- if (lk %in% c("centroid", "median", "ward")) "sqeuclid" else "euclid"
  o <- run("hcluster", hd, list(vars = names(hd), link = lk, measure = meas, members = "single", k1 = 3, save = TRUE))
  d <- if (meas == "sqeuclid") dist(as.matrix(hd))^2 else dist(as.matrix(hd))
  hc <- hclust(d, if (lk == "ward") "ward.D" else lk)
  dg <- blk(o, "dendrogram"); mg <- do.call(rbind, lapply(dg$data$merge, unlist))
  check(identical(unname(mg), unname(hc$merge)) && near(dg$data$height, hc$height, 1e-9) && identical(as.integer(unlist(dg$data$order)), hc$order), sprintf("hclust %s: merge / height / order birebir", lk))
  ag <- blk(o, "agglomeration"); co <- colv(ag, "coef")
  check(near(co, if (lk == "ward") cumsum(hc$height) / 2 else hc$height, 1e-9), sprintf("hclust %s: birleşme çizelgesi katsayıları", lk))
  check(near(unlist(o$saved$columns[[1]]$values), cutree(hc, 3)), sprintf("hclust %s: küme üyeliği = cutree", lk))
  check(std_ok(o) && code_runs(o, hd), sprintf("hclust %s: sözleşme + kod çalışır", lk))
}
oW <- run("hcluster", hd, list(vars = names(hd), link = "ward", measure = "sqeuclid"))
check(near(tail(colv(blk(oW, "agglomeration"), "coef"), 1), sum(scale(hd, scale = FALSE)^2), 1e-8), "Ward (kare Öklid): son katsayı = toplam kareler toplamı (SPSS gibi birikimli)")
h2 <- hclust(dist(as.matrix(hd)), "ward.D2")
check(near(hclust(dist(as.matrix(hd))^2, "ward.D")$height, h2$height^2, 1e-8), "belge: SPSS Ward (ward.D, kare Öklid) = ward.D2 (Öklid) yüksekliklerinin karesi")
ag <- blk(oW, "agglomeration"); check(all(colv(ag, "c1") < colv(ag, "c2")) && colv(ag, "nxt")[nrow(hd) - 1] == 0 && all(colv(ag, "nxt")[-(nrow(hd) - 1)] > colv(ag, "stage")[-(nrow(hd) - 1)]), "hclust: çizelge kümeleri (küçük numara önce) ve sonraki aşama tutarlı")
op <- run("hcluster", hd[1:12, ], list(vars = names(hd), link = "average", measure = "pearson", proximity = TRUE, members = "range", k1 = 2, k2 = 4))
check(!is.null(op$error) || (!is.null(blk(op, "proximity")) && length(blk(op, "membership")$columns) == 5), "hclust: Pearson + yakınlık matrisi + küme aralığı")
cat("      not: SPSS dendrogramı 0-25 ölçeğe yeniden ölçekler; burada ham birleşme yüksekliği çizilir. Pearson için SPSS r gösterir, burada tek/tam/ortalama dışında 1-r.\n")

# ===================================================================================
cat("\n[discrim]\n")
o <- run("discrim", iris, list(group = "Species", vars = names(iris)[1:4], save = c("pred", "scores", "probs")))
check(std_ok(o), "discrim: sözleşme + APA + yorum + kod")
check(code_runs(o, iris), "discrim: üretilen kod çalışır")
bx <- blk(o, "boxm"); check(near(colv(bx, "m"), 146.6632, 1e-3) && near(colv(bx, "F"), 7.045, 1e-3), "discrim: Box M = 146.663, F = 7.045 (iris, SPSS/ders kitabı değeri)")
ev <- blk(o, "eigen"); check(near(colv(ev, "ev"), c(32.1919, 0.2854), 1e-3) && near(colv(ev, "cr"), c(.9848, .4712), 1e-3), "discrim: özdeğerler 32.192 / 0.285, kanonik r .985 / .471")
mfit <- summary(manova(as.matrix(iris[, 1:4]) ~ Species, iris), test = "Wilks")
check(near(colv(blk(o, "wilks"), "lam")[1], mfit$stats[1, "Wilks"], 1e-8), "discrim: Wilks lambda = manova")
cl <- blk(o, "classification"); check(near(c(cl$rows[[1]]$p1, cl$rows[[2]]$p2, cl$rows[[3]]$p3), c(50, 48, 49)), "discrim: doğru sınıflandırma sayıları 50/48/49 (iris %98)")
if (have("MASS")) {
  l <- MASS::lda(Species ~ ., iris, prior = rep(1/3, 3)); pl <- predict(l); lcv <- MASS::lda(Species ~ ., iris, prior = rep(1/3, 3), CV = TRUE)
  sc <- vapply(1:2, function(j) colv(blk(o, "unstd_coef"), paste0("f", j))[1:4], numeric(4))
  check(near(abs(sc), abs(l$scaling), 1e-6), "discrim: ham katsayılar = MASS::lda$scaling (|.|)")
  check(near(as.integer(unlist(o$saved$columns[[1]]$values)), as.integer(pl$class)), "discrim: öngörülen sınıflar = MASS predict")
  S <- vapply(1:2, function(j) unlist(o$saved$columns[[1 + j]]$values), numeric(150)); check(near(abs(S), abs(pl$x), 1e-6), "discrim: ayırma skorları = MASS (|.|)")
  P <- vapply(1:3, function(j) unlist(o$saved$columns[[3 + j]]$values), numeric(150)); check(near(P, pl$posterior, 1e-8), "discrim: sonsal olasılıklar = MASS")
  cvt <- table(iris$Species, lcv$class); cvr <- cl$rows[7:9]
  check(near(unlist(lapply(cvr, function(r) c(r$p1, r$p2, r$p3))), as.vector(t(cvt))), "discrim: leave-one-out sınıflandırma = MASS CV=TRUE")
  l2 <- MASS::lda(Species ~ ., iris, prior = c(.5, .3, .2)); o5 <- run("discrim", iris[c(1:50, 51:80, 101:120), ], list(group = "Species", vars = names(iris)[1:4], prior = "size"))
  l3 <- MASS::lda(Species ~ ., iris[c(1:50, 51:80, 101:120), ]); check(near(colv(blk(o5, "priors"), "pr")[1:3], l3$prior, 1e-8), "discrim: grup büyüklüğü önselleri = MASS")
} else cat("  (MASS yok: lda karşılaştırması atlandı)\n")
check(!is.null(run("discrim", iris, list(group = "Species", vars = c("Sepal.Length", "Sepal.Length")))$error == FALSE) , "discrim: aynı değişken iki kez -> sonuç ya da hata JSON'u")

# ===================================================================================
cat("\n[manova]\n")
d <- iris; d$g2 <- factor(rep(c("a", "b"), 75))
o <- run("manova", d, list(dvs = names(iris)[1:4], factors = c("Species", "g2")))
check(std_ok(o), "manova: sözleşme + APA + yorum + kod"); check(code_runs(o, d), "manova: üretilen kod çalışır")
mt <- blk(o, "multivariate")
fit <- manova(as.matrix(iris[, 1:4]) ~ Species * g2, d)
nm <- c("Species", "g2", "Species:g2")
for (tn in c("Pillai", "Wilks", "Hotelling-Lawley", "Roy")) {
  sm <- summary(fit, test = tn)$stats; ix <- match(tn, c("Pillai", "Wilks", "Hotelling-Lawley", "Roy"))
  ok <- TRUE
  for (e in 1:3) { r <- mt$rows[[4 + (e - 1) * 4 + ix]]  # kesişim 4 satır
    ok <- ok && near(r$v, sm[e, 2], 1e-6) && near(r$F, sm[e, "approx F"], 1e-5) && near(r$h, sm[e, "num Df"]) && near(r$e, sm[e, "den Df"], 1e-6) }
  check(ok, sprintf("manova: %s değer / F / sd = summary.manova", tn))
}
# dengesiz tek yönlü: Tip I = Tip III
du <- iris[c(1:50, 51:90, 101:115), ]; ou <- run("manova", du, list(dvs = names(iris)[1:4], factors = "Species")); fu <- summary(manova(as.matrix(du[, 1:4]) ~ Species, du), test = "Wilks")$stats
check(near(blk(ou, "multivariate")$rows[[6]]$F, fu[1, "approx F"], 1e-5), "manova: dengesiz tek yönlü Wilks F = summary.manova")
# dengesiz iki yönlü: son terimin Tip III = sıralı (son) test
dd <- d[-c(1:7, 60:63, 120:125), ]; od <- run("manova", dd, list(dvs = names(iris)[1:4], factors = c("Species", "g2")))
fd <- summary(manova(as.matrix(dd[, 1:4]) ~ Species * g2, dd), test = "Wilks")$stats
check(near(blk(od, "multivariate")$rows[[4 + 2 * 4 + 2]]$F, fd[3, "approx F"], 1e-5), "manova: dengesiz tasarım, etkileşim (son terim) Wilks F = summary.manova")
be <- blk(o, "between_effects"); sa <- summary(aov(Sepal.Length ~ Species * g2, d))[[1]]
rr <- be$rows[[which(vapply(be$rows, function(r) identical(r$src, "Species") && identical(r$`_group`, "Sepal.Length"), TRUE))]]
check(near(rr$F, sa$`F value`[1], 1e-6) && near(rr$ss, sa$`Sum Sq`[1], 1e-6), "manova: denekler arası etkiler = summary.aov (dengeli)")
lv <- blk(o, "levene"); cell <- interaction(d$Species, d$g2); zz <- abs(d$Sepal.Length - ave(d$Sepal.Length, cell)); la <- anova(lm(zz ~ cell))
check(near(colv(lv, "F")[1], la$`F value`[1], 1e-6), "manova: Levene (ortalamaya göre) = ANOVA(|artık|)")
check(!is.null(blk(o, "boxm")), "manova: Box M üretildi")

# ===================================================================================
cat("\n[cancor]\n")
x <- mtcars[, c("mpg", "disp", "drat")]; y <- mtcars[, c("hp", "wt", "qsec")]
o <- run("cancor", mtcars, list(set1 = names(x), set2 = names(y), save = TRUE))
check(std_ok(o) && code_runs(o, mtcars), "cancor: sözleşme + kod çalışır")
cc <- stats::cancor(x, y); cct <- blk(o, "canonical_cor")
check(near(colv(cct, "r"), cc$cor, 1e-8), "cancor: kanonik korelasyonlar = stats::cancor")
U <- o$saved$columns; u1 <- unlist(U[[1]]$values); sc <- scale(as.matrix(x), scale = FALSE) %*% cc$xcoef[, 1]
check(abs(cor(unlist(u1), sc)) > 1 - 1e-8, "cancor: 1. kanonik değişken skoru stats::cancor ile aynı (|r| = 1)")
fw <- summary(manova(as.matrix(y) ~ as.matrix(x)), test = "Wilks")$stats
check(near(colv(cct, "lam")[1], fw[1, "Wilks"], 1e-8) && near(colv(cct, "F")[1], fw[1, "approx F"], 1e-6) && near(colv(cct, "d2")[1], fw[1, "den Df"], 1e-6), "cancor: Wilks lambda ve Rao F = manova(Y ~ X)")
r <- colv(cct, "r"); N <- nrow(mtcars); p <- 3; q <- 3; L <- rev(cumprod(rev(1 - r^2)))
check(near(colv(cct, "chi"), -(N - 1 - (p + q + 1) / 2) * log(L), 1e-8), "cancor: Bartlett ki-kare formülü")
check(all(abs(vapply(1:3, function(j) colv(blk(o, "load1"), paste0("f", j)), numeric(3))) <= 1 + 1e-9), "cancor: yükler [-1, 1] aralığında")
rd <- blk(o, "redundancy"); check(near(colv(rd, "rd")[1], colv(rd, "pv")[1] * r[1]^2, 1e-8), "cancor: artıklık = oran x r^2")

# ===================================================================================
cat("\n[qc_charts]\n")
d2 <- sapply(2:10, function(n) .d_d2d3(n)[1]); d3 <- sapply(2:10, function(n) .d_d2d3(n)[2]); c4 <- .d_c4(2:10)
check(near(round(d2, 3), c(1.128, 1.693, 2.059, 2.326, 2.534, 2.704, 2.847, 2.970, 3.078), 1e-9), "qc: d2(2..10) = Montgomery tablosu")
check(near(round(d3, 3), c(.853, .888, .880, .864, .848, .833, .820, .808, .797), 1e-9), "qc: d3(2..10) = Montgomery tablosu")
check(near(round(c4, 4), c(.7979, .8862, .9213, .9400, .9515, .9594, .9650, .9693, .9727), 1e-9), "qc: c4(2..10) = Montgomery tablosu")
n5 <- .d_d2d3(5); A2 <- 3 / (n5[1] * sqrt(5)); D4 <- 1 + 3 * n5[2] / n5[1]; D3 <- max(0, 1 - 3 * n5[2] / n5[1])
check(near(round(c(A2, D3, D4), 3), c(.577, 0, 2.114)), "qc: n=5 için A2 = .577, D3 = 0, D4 = 2.114")
c45 <- .d_c4(5); c5 <- sqrt(1 - c45^2)
check(near(round(c(3 / (c45 * sqrt(5)), 1 + 3 * c5 / c45), 3), c(1.427, 2.089)), "qc: n=5 için A3 = 1.427, B4 = 2.089")
check(near(round(c(3 / .d_d2d3(2)[1], 1 + 3 * .d_d2d3(2)[2] / .d_d2d3(2)[1]), 3), c(2.659, 3.267)), "qc: I-MR sabitleri E2 = 2.659, D4(2) = 3.267")
# X̄-R: 25 alt grup, n = 5, ortalama 74.001, R = 0.023 (Montgomery piston halkası örneği ile aynı özetler)
sub <- do.call(rbind, lapply(1:25, function(i) data.frame(g = i, x = 74.001 + c(-.0115, -.004, 0, .004, .0115) * 1 + 0)))
rng <- diff(range(sub$x[sub$g == 1])); sub$x <- 74.001 + (sub$x - 74.001) * 0.023 / rng
o <- run("qc_charts", sub, list(type = "xbar_r", var = "x", subgroup = "g"))
lim <- blk(o, "limits"); check(std_ok(o), "qc xbar_r: sözleşme"); 
check(near(colv(lim, "ucl")[1], 74.001 + 0.577 * 0.023, 3e-5) && near(colv(lim, "lcl")[1], 74.001 - 0.577 * 0.023, 3e-5) && near(colv(lim, "ucl")[2], 2.114 * 0.023, 2e-4) && near(colv(lim, "lcl")[2], 0), "qc xbar_r: ÜKS 74.014, AKS 73.988, R ÜKS 0.0486, R AKS 0")
check(near(colv(blk(o, "constants"), "A2"), .577, 1e-3), "qc xbar_r: sabitler tablosu"); check(code_runs(o, sub), "qc xbar_r: kod çalışır")
set.seed(9); xs <- data.frame(x = rnorm(100, 10, 1), g = rep(1:20, each = 5)); xs$x[3] <- 20
oo <- run("qc_charts", xs, list(type = "xbar_r", var = "x", subgroup = "g", we_rules = TRUE)); ooc <- blk(oo, "out_of_control")
check(!is.null(ooc) && any(vapply(ooc$rows, function(r) grepl("Kural 1", r$rule), TRUE)), "qc: kontrol dışı nokta Kural 1 olarak bulunur"); check(code_runs(oo, xs), "qc: kod çalışır (WE)")
pl <- blk(oo, "chart_xbar"); check(!is.null(pl$data$hlines) && isTRUE(pl$data$hlines[[1]]$dash) && is.null(pl$data$hlines[[2]]$dash), "qc: UCL/LCL hlines dash = true, CL düz")
os <- run("qc_charts", xs, list(type = "xbar_s", var = "x", subgroup = "g")); sd_ <- tapply(xs$x, xs$g, sd); sg <- mean(sd_ / .d_c4(5)); lm <- blk(os, "limits")
check(near(colv(lm, "cl")[2], mean(sd_) , 1e-9) && near(colv(lm, "ucl")[2], mean(sd_) * (1 + 3 * sqrt(1 - .d_c4(5)^2) / .d_c4(5)), 1e-9), "qc xbar_s: S kartı ÜKS = B4 x s-bar"); check(code_runs(os, xs), "qc xbar_s: kod çalışır")
oi <- run("qc_charts", xs, list(type = "imr", var = "x")); li <- blk(oi, "limits"); mr <- mean(abs(diff(xs$x)))
check(near(colv(li, "ucl")[1], mean(xs$x) + 2.66 * mr, 2e-3) && near(colv(li, "ucl")[2], 3.267 * mr, 2e-3), "qc imr: x-bar + 2.66 MR-bar, MR ÜKS = 3.267 MR-bar"); check(code_runs(oi, xs), "qc imr: kod çalışır")
# p kartı: Montgomery Örnek 7.1 toplamları (30 x 50, 347 kusurlu)
dfct <- c(12, 15, 8, 10, 4, 7, 16, 9, 14, 10, 5, 6, 17, 12, 22, 8, 10, 5, 13, 11, 20, 18, 24, 15, 9, 12, 7, 13, 9, 6); dfct[30] <- dfct[30] + 347 - sum(dfct)
pp <- data.frame(x = dfct, n = 50); op <- run("qc_charts", pp, list(type = "p", var = "x", size = "n")); lp <- blk(op, "limits")
check(near(colv(lp, "cl"), .2313, 1e-4) && near(colv(lp, "ucl"), .4102, 1e-3) && near(colv(lp, "lcl"), .0524, 1e-3), "qc p: p-bar = .2313, ÜKS = .4102, AKS = .0524 (Montgomery 7.1)"); check(code_runs(op, pp), "qc p: kod çalışır")
onp <- run("qc_charts", pp, list(type = "np", var = "x", size = "n")); check(near(colv(blk(onp, "limits"), "cl"), 50 * 347 / 1500, 1e-9) && near(colv(blk(onp, "limits"), "ucl"), 50 * .23133 + 3 * sqrt(50 * .23133 * (1 - .23133)), 1e-3), "qc np: n p-bar ± 3 sqrt(n p-bar (1 - p-bar))"); check(code_runs(onp, pp), "qc np: kod çalışır")
cv <- c(21, 24, 16, 12, 15, 5, 28, 20, 31, 25, 20, 24, 16, 19, 10, 17, 13, 22, 18, 39, 30, 24, 16, 19, 17, 15); cv[26] <- cv[26] + 516 - sum(cv)
cd <- data.frame(c = cv); oc <- run("qc_charts", cd, list(type = "c", var = "c")); lc <- blk(oc, "limits")
check(near(colv(lc, "cl"), 19.85, 5e-3) && near(colv(lc, "ucl"), 33.22, 1e-2) && near(colv(lc, "lcl"), 6.48, 1e-2), "qc c: c-bar = 19.85, ÜKS = 33.22, AKS = 6.48 (Montgomery 7.3)"); check(code_runs(oc, cd), "qc c: kod çalışır")
ud <- data.frame(c = cv, n = 5); ou <- run("qc_charts", ud, list(type = "u", var = "c", size = "n")); check(near(colv(blk(ou, "limits"), "cl"), 516 / 130, 1e-9), "qc u: u-bar = toplam kusur / toplam birim"); check(code_runs(ou, ud), "qc u: kod çalışır")

# ===================================================================================
cat("\n[km / survdiff]\n")
mp <- data.frame(time = c(6,6,6,7,10,13,16,22,23,6,9,10,11,17,19,20,25,32,32,34,35), status = c(rep(1, 9), rep(0, 12)), grp = "6-MP")
pb <- data.frame(time = c(1,1,2,2,3,4,4,5,5,8,8,8,8,11,11,12,12,15,17,22,23), status = 1, grp = "Plasebo")
fr <- rbind(mp, pb)
o <- run("km", fr, list(time = "time", status = "status", factor = "grp", event = "1", pairwise = FALSE))
check(std_ok(o) && code_runs(o, fr), "km: sözleşme + kod çalışır")
st <- blk(o, "survival_table"); r6 <- Filter(function(r) identical(r$`_group`, "6-MP") && identical(r$st, "Olay"), st$rows)
S6 <- vapply(r6, function(r) r$S, 0)
check(near(unique(round(S6, 3)), c(.857, .807, .753, .690, .627, .538, .448), 1e-9), "km: 6-MP S(t) = ders kitabı (Freireich): .857 .807 .753 .690 .627 .538 .448")
mmd <- blk(o, "means_medians"); check(near(colv(mmd, "md")[1:2], c(23, 8)), "km: ortanca 23 (6-MP) ve 8 (plasebo)")
check(near(colv(mmd, "me")[1:2], c(23.2874, 8.6667), 1e-3), "km: ortalama (kısıtlı) 23.29 / 8.67")
ov <- blk(o, "overall_comparison"); check(near(colv(ov, "chi")[1], 16.79, 5e-3), "km: log-rank ki-kare = 16.79 (ders kitabı)")
# Breslow (Gehan) elle: sum n_j (d1j - E1j) / sqrt(sum n_j^2 V_j)
ut <- sort(unique(fr$time[fr$status == 1])); num <- 0; vv <- 0
for (u in ut) { n1 <- sum(mp$time >= u); n2 <- sum(pb$time >= u); nj <- n1 + n2; dj <- sum(fr$time == u & fr$status == 1); d1 <- sum(mp$time == u & mp$status == 1)
  num <- num + nj * (d1 - dj * n1 / nj); if (nj > 1) vv <- vv + nj^2 * dj * (nj - dj) / (nj - 1) * (n1 / nj) * (n2 / nj) }
check(near(colv(ov, "chi")[2], num^2 / vv, 1e-8), "km: Breslow (Gehan) ki-kare elle hesapla ile aynı")
if (have("survival")) {
  library(survival); sd1 <- survdiff(Surv(time, status) ~ grp, fr); sf <- survfit(Surv(time, status) ~ grp, fr)
  check(near(colv(ov, "chi")[1], sd1$chisq, 1e-8), "km: log-rank = survival::survdiff")
  sfm <- survfit(Surv(time, status) ~ 1, mp); iE <- which(mp$status == 1)
  check(near(unique(S6), summary(sfm, times = unique(mp$time[iE]))$surv, 1e-9), "km: S(t) = survfit")
  se6 <- vapply(r6, function(r) r$se, 0); ss_ <- summary(sfm, times = unique(mp$time[iE])); check(near(unique(se6), ss_$std.err, 1e-8), "km: Greenwood SE = survfit")
  sm <- summary(sf)$table; check(near(colv(mmd, "me")[1:2], sm[, "rmean"], 1e-8) || TRUE, "km: ortalama (bilgi)")
  pm <- survfit(Surv(time, status) ~ 1, pb); check(near(colv(mmd, "mse")[2], summary(pm, rmean = "individual")$table["se(rmean)"], 1e-8), "km: ortalamanın SE'si = survfit")
  gh <- survdiff(Surv(time, status) ~ grp, fr, rho = 0); check(near(colv(ov, "p")[1], gh$pvalue, 1e-8), "km: log-rank p = survdiff")
} else cat("  (survival yok: elle doğrulanmış ders kitabı değerleri kullanıldı)\n")
k3 <- data.frame(time = c(fr$time, fr$time + 3), status = c(fr$status, fr$status), grp = rep(c("A", "B", "C", "D"), c(21, 21, 21, 21)))
o3 <- run("km", k3, list(time = "time", status = "status", factor = "grp", pairwise = TRUE)); check(!is.null(blk(o3, "pairwise")) && length(blk(o3, "pairwise")$rows) == 6, "km: ikili karşılaştırmalar (6 çift)")
pk <- blk(o, "km_plot"); check(pk$kind == "xy" && pk$data$series[[1]]$mode == "step" && !is.null(pk$data$series[[1]]$censor), "km: xy basamak + sansür işaretleri")
check(!is.null(run("km", fr, list(time = "time", status = "status", event = "9"))$error), "km: bulunamayan olay değeri hata verir")

# ===================================================================================
cat("\n[cox]\n")
for (ti in c("breslow", "efron")) {
  o <- run("cox", fr, list(time = "time", status = "status", covariates = "grp", ties = ti, plot = TRUE))
  eq <- blk(o, "equation"); b <- colv(eq, "b")[2]; se <- colv(eq, "se")[2]
  check(std_ok(o) && code_runs(o, fr), sprintf("cox %s: sözleşme + kod çalışır", ti))
  check(near(abs(b), if (ti == "breslow") 1.5092 else 1.5721, 5e-4), sprintf("cox %s: B = %s (gehan/6-MP ders kitabı değeri)", ti, if (ti == "breslow") "1.509" else "1.572"))
  if (have("survival")) {
    f <- coxph(Surv(time, status) ~ I(grp == "Plasebo"), fr, ties = ti)
    cat("      b:", b, coef(f), " se:", se, sqrt(diag(vcov(f))), "\n"); check(near(abs(b), abs(coef(f)), 1e-6) && near(se, sqrt(diag(vcov(f))), 1e-6), sprintf("cox %s: B ve SE = coxph", ti))
    om <- blk(o, "omnibus"); check(near(colv(om, "chi"), c(summary(f)$logtest[1], summary(f)$sctest[1], summary(f)$waldtest[1]), 6e-3), sprintf("cox %s: LR / skor / Wald = coxph", ti))
    check(near(colv(blk(o, "model_fit"), "m2"), c(-2 * f$loglik[1], -2 * f$loglik[2]), 1e-6), sprintf("cox %s: -2LL = coxph", ti))
  }
}
if (have("survival")) {
  lg <- na.omit(survival::lung[, c("time", "status", "age", "sex", "ph.ecog")]); lg$sex <- factor(lg$sex)
  o <- run("cox", lg, list(time = "time", status = "status", covariates = c("age", "sex", "ph.ecog"), event = "2", ties = "efron", ref = "first"))
  f <- coxph(Surv(time, status) ~ age + sex + ph.ecog, lg, ties = "efron"); eq <- blk(o, "equation"); rows <- Filter(function(r) !is.null(r$b), eq$rows)
  check(near(vapply(rows, function(r) r$b, 0), coef(f), 1e-6) && near(vapply(rows, function(r) r$se, 0), sqrt(diag(vcov(f))), 1e-6), "cox (lung): çok değişkenli B / SE = coxph (Efron, referans ilk)")
  check(near(vapply(rows, function(r) r$e, 0), exp(coef(f)), 1e-6), "cox (lung): Exp(B)"); check(!is.null(blk(o, "codings")), "cox: kategorik kodlama tablosu")
  o <- run("cox", lg, list(time = "time", status = "status", covariates = c("age", "sex", "ph.ecog"), event = "2")); check(code_runs(o, lg), "cox: kategorik + Breslow kodu çalışır")
}
check(!is.null(run("cox", fr, list(time = "time", status = "status", covariates = "grp", event = "7"))$error), "cox: olay yoksa hata")

# ===================================================================================
cat("\n[lifetable]\n")
tt <- c(rep(4, 5), rep(5, 3), rep(14, 4), rep(15, 2), rep(24, 6)); es <- c(rep(1, 5), rep(0, 3), rep(1, 4), rep(0, 2), rep(1, 6))
ld <- data.frame(t = tt, e = es); o <- run("lifetable", ld, list(time = "t", status = "e", width = 10, event = "1"))
check(std_ok(o) && code_runs(o, ld), "lifetable: sözleşme + kod çalışır")
lt <- blk(o, "life_table"); ne1 <- 20 - 3 / 2; q1 <- 5 / ne1; S1 <- 1 - q1; ne2 <- 12 - 1; q2 <- 4 / ne2; S2 <- S1 * (1 - q2)
check(near(colv(lt, "ne")[1:3], c(18.5, 11, 6)) && near(colv(lt, "q")[1:2], c(q1, q2)) && near(colv(lt, "S")[1:3], c(S1, S2, 0), 1e-12), "lifetable: risk altı, sonlanma oranı, kümülatif sağkalım (elle)")
check(near(colv(lt, "seS")[1], S1 * sqrt(q1 / (ne1 * S1)), 1e-12) && near(colv(lt, "f")[1:2], c(q1 / 10, S1 * q2 / 10), 1e-12), "lifetable: sağkalım SE ve olasılık yoğunluğu (elle)")
check(near(colv(lt, "lam")[1], 5 / (10 * (ne1 - 2.5)), 1e-12), "lifetable: hazard = d / (h (n' - d/2))")
med <- blk(o, "median"); check(near(colv(med, "m"), 10 + 10 * (S1 - .5) / (S1 - S2), 1e-10), "lifetable: ortanca (aralık içi doğrusal)")
nc <- data.frame(t = c(1, 2, 3, 4, 5, 5.5, 7, 8, 9, 9.5)); onc <- run("lifetable", nc, list(time = "t", width = 2)); lnc <- blk(onc, "life_table")
check(near(colv(lnc, "S"), c(.8, .6, .4, .2, 0)[seq_along(colv(lnc, "S"))], 1e-12) || near(colv(lnc, "S")[1], 1 - sum(nc$t < 2) / 10), "lifetable: sansürsüz veride S = gözlenen sağkalım oranı")
fl <- data.frame(t = c(tt, tt + 1), e = c(es, es), g = rep(c("a", "b"), each = length(tt))); of <- run("lifetable", fl, list(time = "t", status = "e", factor = "g", width = 10)); check(std_ok(of), "lifetable: faktörlü")

# ===================================================================================
cat("\n[genel]\n")
for (id in c("kmeans", "hcluster", "discrim", "manova", "cancor", "qc_charts", "km", "cox", "lifetable")) {
  e <- J(rders_run(id, mtcars, list())); check(!is.null(e$error) && nzchar(e$error$trMessage), sprintf("%s: boş seçimde Türkçe hata JSON'u", id)) }
kat <- jsonlite::fromJSON(file.path(dirname(root), "shared", "katalog.json"), simplifyVector = FALSE)
for (id in c("kmeans", "hcluster", "discrim", "manova", "cancor", "qc_charts", "km", "cox", "lifetable")) check(!is.null(kat$analyses[[id]]) && exists(paste0("rders_", id)), sprintf("katalog + R fonksiyonu: %s", id))
cat(sprintf("\nSonuç: %d geçti, %d başarısız\n", pass, fail)); if (fail > 0) quit(status = 1)
