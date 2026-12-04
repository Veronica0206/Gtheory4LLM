# Print how this R session reads the decimal literal that
# tests/package-discrete-backend.R compared exactly in 1.0.0, beside the
# penalty constant the installed package carries, which was parsed when the
# package was installed. Run natively and under valgrind; evidence only.
library_path <- commandArgs(trailingOnly = TRUE)[[1L]]
suppressMessages(library(Gtheory4LLM, lib.loc = library_path))
constants <- function(e) {
  if (is.numeric(e)) return(e)
  if (is.call(e) || is.pairlist(e) || is.expression(e)) return(unlist(lapply(as.list(e), constants)))
  NULL
}
mode <- get(".gt_d_dense_mode", envir = asNamespace("Gtheory4LLM"), inherits = FALSE)
installed <- unique(Filter(function(v) is.finite(v) && v > 1e99, constants(body(mode))))
stopifnot(length(installed) == 1L)
parsed <- eval(parse(text = "1e100")[[1L]])
cat(R.version.string, "|", R.version$platform, "| long double:", capabilities("long.double"),
    "| significand digits:", .Machine$longdouble.digits, "\n")
cat("literal 1e100 parsed in this session:", sprintf("%a", parsed), "\n")
cat("penalty constant of the installed package:", sprintf("%a", installed), "\n")
cat("identical:", identical(parsed, installed), "| ratio minus one:",
    format(parsed / installed - 1, digits = 3), "\n")
