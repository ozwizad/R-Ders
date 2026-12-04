# R hata mesajı -> Türkçe açıklama + tek tıkla düzeltme önerisi tablosu.
# `tr` ve `fix` içinde \\1, \\2 ... yakalama gruplarıyla değiştirilir.
# Yeni girdi eklemek için listeye bir satır ekleyin; sıra önemlidir (ilk eşleşme kazanır).

rders_error_table <- list(
  list(pattern = "there is no package called .?([A-Za-z0-9._]+).?", code = "MISSING_PACKAGE",
       tr = "'\\1' paketi yüklü değil.",
       fix = "install.packages('\\1')"),
  list(pattern = "could not find function \"([^\"]+)\"", code = "UNKNOWN",
       tr = "'\\1' adlı fonksiyon bulunamadı. Fonksiyonun paketini yüklemeyi (library) unutmuş olabilirsiniz ya da adı yanlış yazılmış.",
       fix = "# Paketi yükleyin, ör: library(paket_adı)"),
  list(pattern = "object '([^']+)' not found", code = "UNKNOWN",
       tr = "'\\1' adlı nesne/değişken bulunamadı. Adı yanlış yazılmış olabilir (büyük-küçük harf önemlidir) ya da veri yüklenmemiş.",
       fix = "names(data)  # mevcut değişken adlarını listeler"),
  list(pattern = "non-numeric argument to binary operator", code = "NON_NUMERIC",
       tr = "Sayısal olmayan bir değişkenle aritmetik işlem yapılmaya çalışıldı (ör. metin + sayı).",
       fix = "str(data)  # değişken türlerini kontrol edin; gerekirse as.numeric(x)"),
  list(pattern = "non-numeric argument to mathematical function", code = "NON_NUMERIC",
       tr = "Matematiksel bir fonksiyon (log, sqrt vb.) sayısal olmayan bir değişkene uygulandı.",
       fix = "x <- as.numeric(as.character(x))"),
  list(pattern = "argument is not numeric or logical", code = "NON_NUMERIC",
       tr = "Ortalama gibi işlemler yalnızca sayısal (veya mantıksal) değişkenlerde yapılabilir; seçilen değişken metin ya da faktör.",
       fix = "x <- as.numeric(as.character(x))  # ya da Değişken Görünümü'nde ölçeği 'Scale' yapın"),
  list(pattern = "invalid 'type' \\((character|list)\\) of argument", code = "NON_NUMERIC",
       tr = "Sayısal bir işlem için \\1 türünde bir değişken verildi. Değişkenin ölçeğini kontrol edin.",
       fix = "x <- as.numeric(as.character(x))"),
  list(pattern = "'(x|y)' must be numeric", code = "NON_NUMERIC",
       tr = "'\\1' sayısal olmalı; seçilen değişken sayısal değil.",
       fix = "x <- as.numeric(as.character(x))"),
  list(pattern = "contrasts can be applied only to factors with 2 or more levels", code = "UNKNOWN",
       tr = "Modeldeki bir kategorik değişkenin yalnızca tek düzeyi (kategorisi) var; en az 2 düzey gerekir. Eksik veri çıkarıldıktan sonra tek düzey kalmış olabilir.",
       fix = "sapply(data, function(x) if (is.factor(x)) nlevels(droplevels(x)) else NA)"),
  list(pattern = "0 \\(non-NA\\) cases", code = "ALL_NA",
       tr = "Seçilen değişkenlerde eksik olmayan hiç gözlem yok (hepsi NA). Eksik değer kodlarını ve değişken seçimini kontrol edin.",
       fix = "colSums(!is.na(data))  # her değişkende kaç geçerli değer var"),
  list(pattern = "(sample size must be between 3 and 5000|not enough ('x' )?observations|not enough finite observations)", code = "TOO_FEW_OBS",
       tr = "Bu analiz için gözlem sayısı yetersiz (ya da Shapiro-Wilk için 3–5000 aralığı dışında).",
       fix = "nrow(na.omit(data))  # analizde kullanılabilecek gözlem sayısı"),
  list(pattern = "(system is computationally singular|singular fit|prediction from.*rank-deficient|aliased coefficients)", code = "SINGULAR_FIT",
       tr = "Bağımsız değişkenler arasında tam doğrusal bağımlılık (çoklu bağlantı) var; model tahmin edilemiyor. Birbirinin kopyası ya da türevi değişkenleri çıkarın.",
       fix = "cor(data[sapply(data, is.numeric)], use = 'complete.obs')"),
  list(pattern = "subscript out of bounds", code = "UNKNOWN",
       tr = "Var olmayan bir satır/sütun/öğe numarasına erişildi (indeks sınırların dışında).",
       fix = "dim(data)  # satır ve sütun sayısını kontrol edin"),
  list(pattern = "undefined columns selected", code = "UNKNOWN",
       tr = "Veride olmayan bir sütun adı seçildi. Adı yanlış yazılmış olabilir.",
       fix = "names(data)"),
  list(pattern = "unexpected (symbol|string constant|numeric constant|'[^']*'|end of input|input)", code = "UNKNOWN",
       tr = "Kodda sözdizimi hatası var: beklenmeyen bir ifade (\\1). Virgül, parantez veya tırnak eksik/fazla olabilir; iki ifade arasında operatör unutulmuş olabilir.",
       fix = "# Hatalı satırdaki virgül, parantez ve tırnakları kontrol edin"),
  list(pattern = "incorrect number of dimensions", code = "UNKNOWN",
       tr = "Tek boyutlu bir nesneye veri tablosu gibi [satır, sütun] ile erişildi.",
       fix = "str(data)  # nesnenin yapısını kontrol edin"),
  list(pattern = "(arguments imply differing number of rows|variable lengths differ|replacement has [0-9]+ rows?, data has [0-9]+)", code = "UNKNOWN",
       tr = "Birleştirilen/atanan değişkenlerin uzunlukları (gözlem sayıları) birbirinden farklı.",
       fix = "sapply(data, length)"),
  list(pattern = "(cannot open file|No such file or directory|cannot open the connection)", code = "UNKNOWN",
       tr = "Dosya açılamadı: yol yanlış olabilir ya da dosya yüklenmemiş.",
       fix = "# Dosyayı Veri > Aç menüsünden yeniden yükleyin"),
  list(pattern = "missing value where TRUE/FALSE needed", code = "UNKNOWN",
       tr = "Bir koşulda (if/while) eksik değer (NA) var; koşul doğru/yanlış olarak değerlendirilemedi.",
       fix = "# Eksik değerleri önce çıkarın: x <- na.omit(x)"),
  list(pattern = "NA/NaN/Inf in '([xy])'", code = "UNKNOWN",
       tr = "Modelde '\\1' içinde eksik (NA), tanımsız (NaN) veya sonsuz (Inf) değer var.",
       fix = "data <- data[complete.cases(data), ]"),
  list(pattern = "unused argument", code = "UNKNOWN",
       tr = "Fonksiyona tanımadığı bir argüman verildi; argüman adı yanlış yazılmış olabilir.",
       fix = "# ?fonksiyon_adı ile geçerli argümanlara bakın"),
  list(pattern = "object of type 'closure' is not subsettable", code = "UNKNOWN",
       tr = "Bir fonksiyon, veri tablosuymuş gibi kullanıldı ('data' adı başka bir fonksiyonla çakışıyor olabilir).",
       fix = "# Veri nesnesine farklı bir ad verin, ör: veri <- data")
)

# Bir R hata mesajını çevirir. Dönüş: list(code, trMessage, fix, matched)
rders_translate_error <- function(msg) {
  msg <- paste(msg, collapse = " ")
  for (ent in rders_error_table) {
    m <- regexec(ent$pattern, msg, perl = FALSE)
    g <- regmatches(msg, m)[[1]]
    if (length(g) > 0) {
      sub_groups <- function(s) {
        if (length(g) > 1) {
          for (i in seq_along(g)[-1]) s <- gsub(paste0("\\", i - 1), g[i], s, fixed = TRUE)
        }
        s
      }
      return(list(code = ent$code, trMessage = sub_groups(ent$tr),
                  fix = sub_groups(ent$fix), matched = TRUE))
    }
  }
  list(code = "UNKNOWN",
       trMessage = paste0("Beklenmeyen bir hata oluştu: ", msg),
       fix = "", matched = FALSE)
}
