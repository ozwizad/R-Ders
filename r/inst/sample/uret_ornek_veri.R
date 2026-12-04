# ornek-veri.csv üreticisi (Rscript inst/sample/uret_ornek_veri.R)
set.seed(367)
n <- 100
ders_calisma_saati <- round(pmin(pmax(rnorm(n, 10, 3), 1), 25), 1)
devamsizlik        <- pmin(rpois(n, 4), 14)
onceki_not         <- round(pmin(pmax(rnorm(n, 60, 12), 20), 100), 1)
cinsiyet <- sample(c("Kadın", "Erkek"), n, replace = TRUE)
bolum    <- sample(c("İstatistik", "Matematik", "Fizik"), n, replace = TRUE, prob = c(.4, .35, .25))
bolum_etki <- c("İstatistik" = 3, "Matematik" = 0, "Fizik" = -2)[bolum]
final_notu <- 20 + 2.2 * ders_calisma_saati - 1.4 * devamsizlik + 0.38 * onceki_not +
  2 * (cinsiyet == "Kadın") + bolum_etki + rnorm(n, 0, 6)
final_notu <- round(pmin(pmax(final_notu, 0), 100), 1)

# ---- Ek sütunlar (v1.0): tek veri kümesiyle 31 analizin hepsi denenebilsin ----
# Not: ilk 6 sütunun rastgele sayı dizisi değişmesin diye ek sütunlar EN SONDA üretilir.
# Tekrarlı ölçüm (aynı kişiler: ön test -> son test -> izleme)
on_test  <- round(pmin(pmax(0.55 * onceki_not + 0.35 * final_notu + rnorm(n, 4, 7), 0), 100), 1)
son_test <- round(pmin(pmax(on_test + 6 + 0.1 * ders_calisma_saati + rnorm(n, 0, 5), 0), 100), 1)
takip    <- round(pmin(pmax(son_test - 2.5 + rnorm(n, 0, 5), 0), 100), 1)
# İkili sonuç: dersi geçti mi? (0 = Kaldı, 1 = Geçti)
gecti <- as.integer(final_notu >= 55)
# 5 maddelik Likert ölçeği (1-5): ortak gizil özellik + madde hatası -> güvenilirlik ve faktör analizi için
gizil <- as.numeric(scale(0.7 * ders_calisma_saati - 0.3 * devamsizlik + rnorm(n, 0, 2.2)))
likert <- function(yuk) as.integer(pmin(pmax(round(3 + yuk * gizil + rnorm(n, 0, 0.8)), 1), 5))
madde1 <- likert(0.9); madde2 <- likert(0.8); madde3 <- likert(0.7); madde4 <- likert(0.6); madde5 <- likert(0.5)
# Sıralı (ordinal) memnuniyet: 1 = Çok düşük ... 5 = Çok yüksek
memnuniyet <- as.integer(pmin(pmax(round(3 + 0.9 * gizil + rnorm(n, 0, 0.9)), 1), 5))

d <- data.frame(ders_calisma_saati, devamsizlik, onceki_not, final_notu, cinsiyet, bolum,
                on_test, son_test, takip, gecti, madde1, madde2, madde3, madde4, madde5, memnuniyet)
d$onceki_not[c(7, 41, 88)] <- NA   # eksik veri uyarısını denemek için
write.csv(d, "inst/sample/ornek-veri.csv", row.names = FALSE, na = "", fileEncoding = "UTF-8")

# ---- Üst veri (CSV etiket/ölçek taşıyamaz): uygulama örnek veriyi açarken bunu uygular ----
# Biçim: { "variables": { ad: { label, measure, valueLabels: [{value, label}] } } }
q <- function(x) paste0('"', gsub('"', '\\\\"', x), '"')
vl <- function(v, l) paste0("[", paste0('{"value": ', v, ', "label": ', q(l), "}", collapse = ", "), "]")
meta <- c(
  ders_calisma_saati = '{"label": "Haftalık ders çalışma saati", "measure": "scale"}',
  devamsizlik = '{"label": "Devamsızlık (ders sayısı)", "measure": "scale"}',
  onceki_not = '{"label": "Önceki dönem not ortalaması", "measure": "scale"}',
  final_notu = '{"label": "Final notu (0-100)", "measure": "scale"}',
  on_test = '{"label": "Ön test puanı", "measure": "scale"}',
  son_test = '{"label": "Son test puanı", "measure": "scale"}',
  takip = '{"label": "İzleme testi puanı", "measure": "scale"}',
  gecti = paste0('{"label": "Dersi geçti mi?", "measure": "nominal", "valueLabels": ', vl(0:1, c("Kaldı", "Geçti")), "}"),
  memnuniyet = paste0('{"label": "Ders memnuniyeti", "measure": "ordinal", "valueLabels": ',
                      vl(1:5, c("Çok düşük", "Düşük", "Orta", "Yüksek", "Çok yüksek")), "}"))
for (i in 1:5) meta[paste0("madde", i)] <- paste0('{"label": "Madde ', i, ' (1 = Hiç katılmıyorum ... 5 = Tamamen katılıyorum)", "measure": "ordinal"}')
writeLines(c('{"variables": {', paste0("  ", q(names(meta)), ": ", meta, c(rep(",", length(meta) - 1), "")), "}}"),
           "inst/sample/ornek-veri.meta.json", useBytes = TRUE)
