# Independent free calibration of one positive-variance complete panel.
source("inst/validation/testlet-rsm/fit.R")
source("inst/validation/rater-inference/rating-generators.R")
d <- halo_ratings("RSM", "complete", .8, 4200001L)
cells <- unique(d[c("Rater", "Criterion")])
item <- paste(d$Rater, d$Criterion)
item_names <- paste(cells$Rater, cells$Criterion)
y <- matrix(NA_integer_, length(unique(d$Person)), nrow(cells),
            dimnames = list(NULL, item_names))
y[cbind(d$Person, match(item, item_names))] <- d$Score
stopifnot(!anyNA(y))
terms <- c("R2_minus_R1", "C1", "C2", "step1", "step2")
A <- array(0, c(ncol(y), 3L, length(terms)),
           dimnames = list(item_names, paste0("Cat", 0:2), terms))
r <- ifelse(cells$Rater == "R2", .5, -.5)
criterion <- contr.sum(3)[match(cells$Criterion, c("C1", "C2", "C3")), , drop = FALSE]
for (k in 1:2) {
  A[, k+1L, 1:3] <- -k*cbind(r, criterion)
  A[, k+1L, 4L] <- -1
  A[, k+1L, 5L] <- -(k == 2L)
}
Q <- cbind(ability = 1L, R1 = cells$Rater == "R1", R2 = cells$Rater == "R2")
common_local <- function(variance) {
  v <- diag(variance)
  diag(c(v[1], rep(mean(v[2:3]), 2)))
}
tam <- TAM::tam.mml(y, A = A, Q = Q, ndim = 3L, userfct.variance = common_local,
                    variance.Npars = 2L, verbose = FALSE,
                    control = list(nodes = seq(-6.4, 6.4, by = .8), snodes = 0L,
                                   conv = 1e-7, convD = 1e-8, maxiter = 700L))
stopifnot(tam$iter < 700L, all(abs(tam$beta) < 1e-12),
          max(abs(tam$variance - common_local(tam$variance))) < 1e-10)
f <- fit_testlet_rsm(d, "Person", "Score", "Rater", c("Rater", "Criterion"), 0:2)
stopifnot(f$checks$NumericalReady, f$checks$InformationPositive)
x <- tam$xsi$xsi
stopifnot(identical(rownames(tam$xsi), terms))
actual <- c(unname(diff(f$facets$Rater)), unname(f$facets$Criterion[1:2]),
            f$steps - f$population_mean, f$person_variance, f$testlet_variance, f$loglik)
reference <- c(x, tam$variance[1,1], tam$variance[2,2], -tam$deviance/2)
result <- data.frame(parameter = c(terms, "person_variance", "local_variance", "loglik"),
                     mfrmr = actual, TAM = reference, difference = actual - reference,
                     TAM_iterations = tam$iter, TAM_version = as.character(packageVersion("TAM")))
print(result, row.names = FALSE, digits = 8)
stopifnot(all(abs(result$difference) < .002))
write.csv(result, "inst/validation/testlet-rsm/tam-comparison.csv", row.names = FALSE)
