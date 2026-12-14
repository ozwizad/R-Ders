# Rscript tests/test_error_codes.R
file <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])
root <- dirname(dirname(normalizePath(file)))
for (f in sort(list.files(file.path(root, "R"), "\\.R$", full.names = TRUE))) source(f, encoding = "UTF-8")

d <- data.frame(y = rep(1:3, 6), x = rep(1:2, 9), one = factor(rep("A", 18)), many = 1:18)
check_error <- function(id, opts, expected) {
  result <- jsonlite::fromJSON(rders_run(id, d, opts), simplifyVector = FALSE)
  if (!identical(result$error$code, expected)) {
    stop("FAIL ", id, " ", deparse(opts), ": ", expected, " bekleniyordu, alınan: ", result$error$code)
  }
  cat("ok", id, expected, deparse(opts), "\n")
}

check_error("ordreg", list(dv = "y", ivs = "one"), "NOT_TWO_LEVELS")
check_error("ordreg", list(dv = "y", ivs = "y"), "BAD_OPTION")
check_error("ordreg", list(dv = "y"), "BAD_OPTION")
check_error("loglinear", list(factors = c("x", "one")), "NOT_TWO_LEVELS")
check_error("loglinear", list(factors = "x"), "BAD_OPTION")
check_error("loglinear", list(factors = c("x", "many")), "BAD_OPTION")
for (limit in c(50, 100)) check_error("ordreg", list(dv = "y", ivs = "x", conf = limit), "BAD_OPTION")
for (limit in c(0, 1)) check_error("loglinear", list(factors = c("x", "y"), alpha = limit), "BAD_OPTION")
