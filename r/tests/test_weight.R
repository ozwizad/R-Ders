# Olguları Ağırlıklandır ve Dosyayı Böl (sözleşme v0.3). Çalıştırma: cd r && LC_ALL=C.UTF-8 Rscript tests/test_weight.R
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("test için jsonlite gerekli")
pass <- 0; fail <- 0
check <- function(cond, label) {
  if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") }
  else { fail <<- fail + 1; cat("  FAIL ", label, "\n") }
}
J <- function(js) jsonlite::fromJSON(js, simplifyVector = FALSE)
run <- function(id, data, opts) J(rders_run(id, data, opts))
# aynı blok içeriği (kod ve uyarılar hariç)
same_blocks <- function(a, b) isTRUE(all.equal(a$blocks, b$blocks))
wcodes <- function(o) vapply(o$warnings, function(w) w$code, "")
unroll <- function(d, w) { out <- d[rep(seq_len(nrow(d)), d[[w]]), , drop = FALSE]; rownames(out) <- NULL; out }

# ---- veri: SPSS tarzı frekans tabloları (hocanın 2x2 McNemar örneği gibi) ----------------
set.seed(7)
tab <- data.frame(onceki = factor(rep(c("Evet", "Hayır"), each = 2), levels = c("Evet", "Hayır")),
                  sonraki = factor(rep(c("Evet", "Hayır"), 2), levels = c("Evet", "Hayır")),
                  f = c(30, 11, 20, 52))
tab_u <- unroll(tab, "f")

cat("\n[rders_apply_weight]\n")
a <- rders_apply_weight(tab, list(.weight = "f"))
check(nrow(a) == 113 && sum(tab$f) == 113, "satırlar ağırlık kadar çoğalır (113 olgu)")
check(identical(unname(as.matrix(table(a$onceki, a$sonraki))), unname(as.matrix(table(tab_u$onceki, tab_u$sonraki)))), "çoğaltılmış tablo elle açılmışla aynı")
check(is.null(rders_apply_weight(tab, list()) |> attr("rders_notes")) && nrow(rders_apply_weight(tab, list())) == 4, "ağırlık yoksa veri aynen döner")
check(is.factor(a$onceki) && identical(levels(a$onceki), levels(tab$onceki)), "faktör düzeyleri korunur")
d <- data.frame(x = 1:5, w = c(2.4, 0, NA, -1, 1))
a <- rders_apply_weight(d, list(.weight = "w"))
check(identical(a$x, c(1L, 1L, 5L)), "NA, 0 ve negatif ağırlıklı satırlar düşer; 2.4 -> 2")
cd <- vapply(attr(a, "rders_notes")$warnings, function(w) w$code, "")
check(all(c("WEIGHT_ROUNDED", "WEIGHT_DROPPED") %in% cd), "WEIGHT_ROUNDED ve WEIGHT_DROPPED uyarıları")
a <- rders_apply_weight(data.frame(x = 1:3, w = c(1, 2, 3)), list(.weight = "w"))
check(length(attr(a, "rders_notes")$warnings) == 0, "tamsayı ağırlıkta uyarı yok")
e <- J(rders_run("frequencies", data.frame(g = factor(c("a", "b")), w = factor(c("1", "2"))), list(vars = "g", .weight = "w")))$error
check(!is.null(e) && e$code == "BAD_OPTION", "ağırlık değişkeni sayısal değilse BAD_OPTION")
e <- J(rders_run("frequencies", tab, list(vars = "onceki", .weight = "yok")))$error
check(!is.null(e) && e$code == "BAD_OPTION", "ağırlık değişkeni yoksa BAD_OPTION")
big <- data.frame(g = factor("a"), w = 6e6)
e <- J(rders_run("frequencies", big, list(vars = "g", .weight = "w")))$error
check(!is.null(e) && e$code == "BAD_OPTION", "aşırı büyük ağırlıklı N reddedilir")
evil <- 'a"); system("x'
dv <- data.frame(g = factor(c("a", "b")), 1:2); names(dv)[2] <- evil
o <- run("frequencies", dv, list(vars = "g", .weight = evil))
check(is.null(o$error) && grepl('a\\"); system', o$code, fixed = TRUE), "ağırlık adı kod metnine kaçışlı girer, çalıştırılmaz")

cat("\n[ağırlıklı analiz = elle açılmış veri]\n")
o_w <- run("frequencies", tab, list(vars = "onceki", .weight = "f")); o_u <- run("frequencies", tab_u, list(vars = "onceki"))
check(is.null(o_w$error) && same_blocks(o_w, o_u), "frekans tablosu aynı")
check(grepl("rep(seq_len(nrow(data))", o_w$code, fixed = TRUE), "üretilen kodda rep() satırı var")
o_w <- run("crosstabs", tab, list(row = "onceki", col = "sonraki", .weight = "f", cells = c("observed", "row_pct", "expected")))
o_u <- run("crosstabs", tab_u, list(row = "onceki", col = "sonraki", cells = c("observed", "row_pct", "expected")))
check(is.null(o_w$error) && same_blocks(o_w, o_u), "çapraz tablo + ki-kare aynı")
ki <- chisq.test(table(tab_u$onceki, tab_u$sonraki), correct = FALSE)
chi <- Filter(function(b) identical(b$type, "table") && grepl("Ki-Kare", b$title), o_w$blocks)
check(length(chi) > 0, "ki-kare tablosu bulundu")
v <- unlist(lapply(chi[[1]]$rows, function(r) r$value))
check(any(abs(v - unname(ki$statistic)) < 1e-9), "ki-kare istatistiği R'ın chisq.test'iyle aynı")
# Wilcoxon (eşleşmiş) ve Mann-Whitney / t: sayısal ağırlıklı veri
nd <- data.frame(a = c(5, 7, 9, 4, 8, 6), b = c(6, 9, 8, 7, 12, 5), grp = factor(c("x", "x", "x", "y", "y", "y")), w = c(2, 1, 3, 1, 2, 2))
nd_u <- unroll(nd, "w")
o_w <- run("np_two_related", nd, list(pairs = c("a", "b"), tests = "wilcoxon", .weight = "w"))
o_u <- run("np_two_related", nd_u, list(pairs = c("a", "b"), tests = "wilcoxon"))
check(is.null(o_w$error) && same_blocks(o_w, o_u), "Wilcoxon aynı")
o_w <- run("np_two_independent", nd, list(dv = "a", group = "grp", .weight = "w"))
o_u <- run("np_two_independent", nd_u, list(dv = "a", group = "grp"))
check(is.null(o_w$error) && same_blocks(o_w, o_u), "Mann-Whitney aynı")
o_w <- run("ttest_ind", nd, list(dv = "a", group = "grp", .weight = "w")); o_u <- run("ttest_ind", nd_u, list(dv = "a", group = "grp"))
check(is.null(o_w$error) && same_blocks(o_w, o_u), "bağımsız örneklem t aynı")
o_w <- run("descriptives", nd, list(vars = "a", .weight = "w")); o_u <- run("descriptives", nd_u, list(vars = "a"))
r <- Filter(function(b) identical(b$id, "descriptives"), o_w$blocks)[[1]]$rows[[1]]
check(same_blocks(o_w, o_u) && r$n == nrow(nd_u) && abs(r$mean - mean(nd_u$a)) < 1e-12, "betimsel: N ve ortalama ağırlıklı")
o <- run("descriptives", nd, list(vars = "a", save_z = TRUE, .weight = "w"))
check(is.null(o$saved) && "WEIGHT_SAVED_DROPPED" %in% wcodes(o), "ağırlık açıkken saved düşer + uyarı")
nw <- data.frame(a = c(5, 7, 9), w = c(1, 1, 1))
o <- run("descriptives", nw, list(vars = "a", save_z = TRUE, .weight = "w"))
check(!is.null(o$saved), "ağırlıklar hep 1 ise saved korunur")
o <- run("descriptives", nd, list(vars = "a", .weight = "w"))
check(identical(o$warnings, list()), "uyarı yoksa warnings boş dizi")

cat("\n[ağırlık yokken davranış değişmez]\n")
check(identical(rders_run("frequencies", tab_u, list(vars = "onceki")), rders_frequencies(tab_u, list(vars = "onceki"))), "rders_run = doğrudan çağrı (bayt bayt)")
check(identical(.rders_state$list_mode, FALSE), "list_mode her zaman kapatılır")
invisible(rders_run("frequencies", tab, list(vars = "onceki", .weight = "yok")))
check(identical(.rders_state$list_mode, FALSE), "hata sonrası da list_mode kapalı")

cat("\n[dosyayı böl]\n")
sd <- data.frame(cins = factor(rep(c("Kadın", "Erkek"), c(6, 5)), levels = c("Kadın", "Erkek")),
                 sinif = factor(c(1, 1, 2, 2, 2, 1, 1, 2, 2, 1, 2)),
                 x = c(5, 7, 9, 4, 8, 6, 3, 7, 5, 9, 2))
o <- run("descriptives", sd, list(vars = "x", .split = "cins"))
hd <- vapply(Filter(function(b) identical(b$type, "heading"), o$blocks), function(b) b$text, "")
check(identical(hd[grepl("cins", hd)], c("cins = Kadın", "cins = Erkek")), "grup başlıkları 'cins = Kadın', 'cins = Erkek' (düzey sırasıyla)")
for (g in c("Kadın", "Erkek")) {
  s <- run("descriptives", sd[sd$cins == g, ], list(vars = "x"))
  tg <- Filter(function(b) identical(b$id, "descriptives"), o$blocks)
  i <- if (g == "Kadın") 1 else 2
  check(isTRUE(all.equal(tg[[i]]$rows, Filter(function(b) identical(b$id, "descriptives"), s$blocks)[[1]]$rows)), paste("grup", g, "= alt veride ayrı analiz"))
}
check(length(Filter(function(b) identical(b$id, "descriptives"), o$blocks)) == 2, "organize: iki grup, iki tablo")
o2 <- run("descriptives", sd, list(vars = "x", .split = "cins", .split_mode = "compare"))
ttl <- vapply(Filter(function(b) identical(b$type, "table"), o2$blocks), function(b) b$title, "")
check(length(ttl) == 2 && all(grepl("\\[cins = ", ttl)), "compare: tablolar art arda, başlıkta grup")
o3 <- run("descriptives", sd, list(vars = "x", .split = c("cins", "sinif")))
hd <- vapply(Filter(function(b) identical(b$type, "heading"), o3$blocks), function(b) b$text, "")
check(sum(grepl("cins = .*, sinif = ", hd)) == 4, "iki bölme değişkeni: 4 grup başlığı")
sd2 <- sd; sd2$cins[3] <- NA
o4 <- run("descriptives", sd2, list(vars = "x", .split = "cins"))
check("SPLIT_MISSING" %in% wcodes(o4), "bölme değişkeninde eksik: SPLIT_MISSING uyarısı")
tb <- Filter(function(b) identical(b$id, "descriptives"), o4$blocks)
check(tb[[1]]$rows[[1]]$n == 5 && tb[[2]]$rows[[1]]$n == 5, "eksik bölme değeri olan gözlem hiçbir gruba girmez")
# bir grupta analiz yapılamazsa diğerleri sürer
sd3 <- data.frame(g = factor(c("a", "a", "a", "b", "b", "b")), x = c(1, 2, 3, NA, NA, NA))
o5 <- run("descriptives", sd3, list(vars = "x", .split = "g"))
check(is.null(o5$error) && "SPLIT_GROUP_FAILED" %in% wcodes(o5), "bir grup başarısız: uyarı, diğer grup çıktısı korunur")
check(any(vapply(o5$blocks, function(b) identical(b$type, "text") && grepl("yapılamadı", b$text), TRUE)), "başarısız grup için 'yapılamadı' notu")
sd4 <- data.frame(g = factor(c("a", "a", "b", "b")), x = c(NA, NA, NA, NA))
e <- run("descriptives", sd4, list(vars = "x", .split = "g"))$error
check(!is.null(e), "tüm gruplar başarısızsa hata döner")
e <- run("descriptives", sd, list(vars = "x", .split = "yok"))$error
check(!is.null(e) && e$code == "BAD_OPTION", "olmayan bölme değişkeni -> BAD_OPTION")
e <- run("descriptives", sd, list(vars = "x", .split = c("cins", "sinif", "x", "cins")))$error
check(!is.null(e) && e$code == "BAD_OPTION", "3'ten fazla bölme değişkeni reddedilir")
# saved: özgün satır sırasına yerleşir
oz <- run("descriptives", sd, list(vars = "x", save_z = TRUE, .split = "cins"))
z <- unlist(lapply(oz$saved$columns[[1]]$values, function(v) if (is.null(v)) NA else v))
zk <- as.numeric(scale(sd$x[sd$cins == "Kadın"])); ze <- as.numeric(scale(sd$x[sd$cins == "Erkek"]))
check(length(z) == nrow(sd) && max(abs(z[sd$cins == "Kadın"] - zk)) < 1e-12 && max(abs(z[sd$cins == "Erkek"] - ze)) < 1e-12, "saved z-puanları grup içinde hesaplanır, satır sırasına yerleşir")
# ağırlık + bölme
wd <- data.frame(g = factor(c("a", "a", "b", "b")), h = factor(c("x", "y", "x", "y")), f = c(3, 2, 1, 4))
ow <- run("frequencies", wd, list(vars = "h", .split = "g", .weight = "f"))
ou <- run("frequencies", unroll(wd, "f"), list(vars = "h", .split = "g"))
check(is.null(ow$error) && same_blocks(ow, ou), "ağırlık + bölme = elle açılmış + bölme")
check(grepl("Dosya bölündü", ow$code) && grepl("Olguları ağırlıklandır", ow$code), "kod: ağırlık ve bölme açıklamaları")

cat(sprintf("\nSONUÇ: %d geçti, %d kaldı\n", pass, fail))
quit(status = if (fail > 0) 1 else 0)
