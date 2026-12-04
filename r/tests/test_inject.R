# Y2 (denetim): değişken adından R kodu enjeksiyonu. KATALOGDAKİ HER analiz, kötü niyetli adlı sütunlarla çalıştırılır;
# yan etki (global ortamda .pw oluşması) ASLA olmamalı ve analiz geçerli çıktı vermeli.
# Çalıştırma: cd r && LC_ALL=C.UTF-8 Rscript tests/test_inject.R   (jsonlite yalnızca katalog/çıktı okumak için)
args <- commandArgs(FALSE)
here <- dirname(normalizePath(sub("^--file=", "", args[grep("^--file=", args)][1])))
root <- dirname(here)
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("test için jsonlite gerekli")
cat_ <- jsonlite::fromJSON(file.path(dirname(root), "shared", "katalog.json"), simplifyVector = FALSE)

pass <- 0; fail <- 0
check <- function(cond, label) {
  if (isTRUE(cond)) { pass <<- pass + 1; cat("  ok   ", label, "\n") }
  else { fail <<- fail + 1; cat("  FAIL ", label, "\n") }
}

# Denetimin PoC adı + başka enjeksiyon girişimleri (her biri .pw atar)
poc <- "a`+{assign('.pw',TRUE,globalenv());0}+`c"
evil <- c(
  poc,
  "x`; assign('.pw', TRUE, globalenv()); `y",
  "b\"); assign('.pw', TRUE, globalenv()); (\"",
  "c\\`+assign('.pw',TRUE,globalenv())+`",
  "d$e",
  "f~g",
  "h' + assign('.pw', TRUE, globalenv()) + '",
  "(assign('.pw',TRUE,globalenv()))",
  "k\\",
  "m n",
  "q:r"
)

set.seed(3)
n <- 60
mk <- function(nms) {
  k <- length(nms)
  d <- list()
  # ilk 7 ad ölçek (sayısal), sonraki 4 ad kategorik
  for (i in seq_len(k)) {
    if (i <= 7) d[[nms[i]]] <- rnorm(n) + (if (i > 1) 0.4 * d[[1]] else 0)
    else d[[nms[i]]] <- factor(sample(c("A", "B", "C")[seq_len(if (i == 8) 2 else 3)], n, TRUE))
  }
  structure(d, class = "data.frame", row.names = .set_row_names(n))
}
dat <- mk(evil)
num_nm <- evil[1:7]; cat_nm <- evil[8:11]
dat[["a"]] <- rnorm(n); dat[["c"]] <- rnorm(n)                          # PoC'nin ters tırnak kırıntıları (a + {..} + c) bunları çözümler
dat[[cat_nm[1]]] <- factor(rep(c("A", "B"), length.out = n))            # 2 düzeyli
dat[[cat_nm[2]]] <- factor(rep(c("A", "B", "C"), length.out = n))       # 3 düzeyli

# Her analiz için slotları doldur; çoklu seçenekleri olabildiğince AÇIK yap
REV <- FALSE
slot_pick <- function(s, used) {
  m <- unlist(s$measure)
  pool <- if (identical(m, "any")) c(num_nm, cat_nm) else if ("scale" %in% m && !any(c("nominal", "ordinal") %in% m)) num_nm
          else if (any(c("nominal", "ordinal") %in% m) && !"scale" %in% m) cat_nm else c(num_nm, cat_nm)
  pool <- setdiff(pool, used)
  if (REV) pool <- rev(pool)
  k <- min(s$max, max(s$min, if (s$min == 0) 1 else s$min, 2), length(pool))
  if (s$min == 0 && s$max >= 1) k <- min(1, length(pool))
  # faktör düzeyi 2 gereken grup yuvaları için ilk kategorik
  pool[seq_len(k)]
}
opts_for <- function(a, all_multi) {
  used <- character(); o <- list()
  for (s in a$slots) {
    v <- slot_pick(s, used); if (!length(v)) next
    used <- c(used, v); o[[s$id]] <- v
  }
  for (op in a$options) {
    if (all_multi && identical(op$type, "multi")) o[[op$id]] <- vapply(op$choices, function(z) z[[1]], "")
    if (all_multi && identical(op$type, "bool")) o[[op$id]] <- TRUE
  }
  o
}

# analiz özel ayarlar (iki düzeyli grup, binom kesim vb.)
fix_opts <- function(id, o) {
  if (id %in% c("ttest_ind", "np_two_independent") ) o$group <- cat_nm[1]
  if (id %in% c("np_k_independent", "anova_oneway", "means")) { if (!is.null(o$group)) o$group <- cat_nm[2]; if (!is.null(o$factor)) o$factor <- cat_nm[2] }
  if (id == "logreg") { o$dv <- cat_nm[1]; o$ivs <- c(poc, "a", "c", num_nm[3]) }
  if (id == "linreg") { o$dv <- num_nm[6]; o$ivs <- c(poc, "a", "c", num_nm[3]) }
  if (id == "ttest_paired" || id == "np_two_related") o$pairs <- num_nm[1:2]
  if (id == "binomial") { o$vars <- cat_nm[1] }
  if (id == "chisq_gof") { o$vars <- cat_nm[2] }
  if (id == "runs") { o$vars <- num_nm[1] }
  if (id == "crosstabs") { o$row <- cat_nm[1]; o$col <- cat_nm[2]; o$layer <- NULL }
  o
}

cat("\n[enjeksiyon: katalogdaki her analiz]\n")
if (exists(".pw", envir = globalenv())) rm(".pw", envir = globalenv())
ids <- names(cat_$analyses)
for (id in ids) for (all_multi in c(FALSE, TRUE)) for (REV in c(FALSE, TRUE)) {
  a <- cat_$analyses[[id]]
  o <- fix_opts(id, opts_for(a, all_multi))
  js <- tryCatch(rders_run(id, dat, o), error = function(e) paste0("{\"rcrash\":\"", conditionMessage(e), "\"}"))
  r <- tryCatch(jsonlite::fromJSON(js, simplifyVector = FALSE), error = function(e) NULL)
  tag <- sprintf("%s%s%s", id, if (all_multi) " (tüm seçenekler)" else "", if (REV) " [ters sıra]" else "")
  check(!exists(".pw", envir = globalenv()), paste(tag, "- yan etki YOK"))
  if (exists(".pw", envir = globalenv())) rm(".pw", envir = globalenv())
  ok_json <- !is.null(r) && is.null(r$rcrash) && (!is.null(r$blocks) || !is.null(r$error))
  check(ok_json, paste(tag, "- geçerli JSON"))
  # hata varsa kullanıcı hatası olmalı (kod enjeksiyonu / ayrıştırma hatası DEĞİL)
  if (!is.null(r$error)) {
    msg <- paste(r$error$message, r$error$code)
    check(!grepl("unexpected|object '|could not find function|invalid use of|bad option", msg) || identical(r$error$code, "BAD_OPTION"), paste(tag, "- hata beklenmeyen ayrıştırma hatası değil:", substr(msg, 1, 90)))
  }
  # çıktı ad içeriyorsa JSON'a düzgün kaçışlanmış olmalı (ayrıştırma başarılıysa tamam); üretilen kod yalnızca METİN
  if (!is.null(r) && !is.null(r$code)) check(is.character(r$code), paste(tag, "- code alanı metin"))
}
cat("\n[linreg / logreg: PoC adı bağımsız değişkende, tüm yöntemler -> geçerli sonuç + yan etki yok]\n")
dat2 <- data.frame(y = dat[[num_nm[6]]] + dat[[poc]], a = dat$a, c = dat$c, z = dat[[num_nm[3]]])
dat2[[poc]] <- dat[[poc]]; dat2$g <- dat[[cat_nm[1]]]
for (m in c("enter", "forward", "backward", "stepwise")) {
  r <- jsonlite::fromJSON(rders_run("linreg", dat2, list(dv = "y", ivs = c(poc, "a", "c", "z"), method = m)), simplifyVector = FALSE)
  check(!exists(".pw", envir = globalenv()), paste("linreg", m, "- yan etki YOK"))
  check(is.null(r$error) && length(r$blocks) > 3, paste("linreg", m, "- geçerli çıktı"))
}
dat2$yb <- factor(ifelse(dat2[[poc]] + 0.8 * rnorm(n) > 0, "B", "A"))
for (m in c("enter", "forward", "backward")) {
  r <- jsonlite::fromJSON(rders_run("logreg", dat2, list(dv = "yb", ivs = c(poc, "a", "c", "z"), method = m)), simplifyVector = FALSE)
  check(!exists(".pw", envir = globalenv()), paste("logreg", m, "- yan etki YOK"))
  if (!is.null(r$error)) cat("      hata:", r$error$code, substr(r$error$message, 1, 100), "\n")
  check(is.null(r$error) && length(r$blocks) > 3, paste("logreg", m, "- geçerli çıktı"))
}
r <- jsonlite::fromJSON(rders_run("linreg", dat2, list(dv = "y", ivs = c(poc, "a", "c"))), simplifyVector = FALSE)
cf <- Filter(function(b) identical(b$id, "coefficients"), r$blocks)[[1]]
check(any(vapply(cf$rows, function(z) identical(z$term, poc), TRUE)), "çıktıda görünen ad GERÇEK ad (iç ad .v1 sızmıyor)")
check(!grepl("\\.v[0-9]", paste(unlist(r$blocks), collapse = " ")), "çıktıda iç ad (.v1) yok")
code_lines <- strsplit(r$code, "\n")[[1]]
mdl <- grep("^model <- lm\\(", code_lines, value = TRUE)[1]
fm <- parse(text = sub(", data = d.*$", "", sub("^model <- lm\\(", "", mdl)))[[1]]
check(inherits(fm, "call") && identical(as.character(fm[[1]]), "~") && !exists(".pw", envir = globalenv()), "teaching kodundaki formül ayrışıyor, adlar tek simge")

cat("\n[rders_bt]\n")
check(rders_bt("abc") == "abc", "geçerli ad olduğu gibi")
check(rders_bt("a b") == "`a b`", "boşluklu ad ters tırnakla")
check(rders_bt("a`b") == "`a\\`b`", "ters tırnak kaçışlanır")
check(rders_bt("a\\b") == "`a\\\\b`", "ters bölü kaçışlanır")
check(rders_bt(poc) == paste0("`", gsub("`", "\\\\`", poc), "`"), "PoC adı tek bir ters tırnaklı simge")
# Kaçışlanmış simge GERÇEKTEN tek bir isim olarak ayrıştırılır (kod değil)
e <- parse(text = rders_bt(poc))[[1]]
check(is.name(e) && identical(as.character(e), poc), "parse(rders_bt(PoC)) tek bir sembol")
e2 <- parse(text = rders_bt("a\\b"))[[1]]
check(is.name(e2) && identical(as.character(e2), "a\\b"), "parse(rders_bt('a\\\\b')) tek sembol")

cat(sprintf("\nSonuç: %d geçti, %d kaldı\n", pass, fail))
quit(status = if (fail) 1 else 0)
