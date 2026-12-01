# From the repository root, using the installed 0.4.0 formula candidate:
# Rscript inst/validation/check-rater-group-formula.R
library(mfrmr)
stopifnot("formula" %in% names(formals(fit_mfrm)))
for (package in c("mfrmr", "immer", "TAM")) cat(package, utils::packageDescription(package)$Version, "\n")
cat(R.version.string, R.version$platform, "\n")

d <- load_mfrmr_data("example_bias")
names(d)[names(d) == "Criterion"] <- "Task"
raters <- sort(unique(as.character(d$Rater)))
tasks <- sort(unique(as.character(d$Task)))
rater_basis <- contr.sum(raters)
task_basis <- contr.sum(tasks)
step_basis <- contr.sum(3L) # three adjacent steps on the 1--4 rubric
colnames(rater_basis) <- head(raters, -1L)
colnames(task_basis) <- head(tasks, -1L)
colnames(step_basis) <- c("Step1", "Step2")
delta_names <- paste0("AminusB_", colnames(rater_basis))

make_design <- function(dat) {
  # Each wide column is one observed rater/task/group combination. An NA is
  # an unassigned rating. All people retain the original 1--4 rubric.
  facets <- c("Rater", "Task", "Group")
  cells <- unique(dat[facets])
  people <- unique(dat$Person)
  key <- function(x) do.call(paste, x[facets])
  pos <- cbind(match(dat$Person, people), match(key(dat), key(cells)))
  stopifnot(!anyNA(pos), !anyDuplicated(as.data.frame(pos)), all(dat$Score %in% 1:4))
  y <- matrix(NA_integer_, length(people), nrow(cells), dimnames = list(people, key(cells)))
  y[pos] <- dat$Score - 1L
  r <- rater_basis[as.character(cells$Rater), , drop = FALSE]
  t <- task_basis[as.character(cells$Task), , drop = FALSE]
  # The last rater's contrast is minus the sum of the other contrasts.
  rg <- r * ifelse(cells$Group == "A", .5, -.5)
  colnames(rg) <- delta_names
  x <- cbind(r, t, rg)
  # At score k the category difficulty is k times the location plus the
  # sum of the first k centered steps. Row order is item, then category.
  index <- rep(seq_len(nrow(cells)), each = 3L)
  k <- rep(1:3, times = nrow(cells))
  W <- cbind(k * x[index, , drop = FALSE], apply(step_basis, 2L, cumsum)[k, , drop = FALSE])
  by_person <- model.matrix(~ 0 + factor(dat$Person))
  x_obs <- x[pos[, 2L], , drop = FALSE]
  list(y = y, W = W, k = k, conditional_rank = qr(cbind(by_person, x_obs))$rank - ncol(by_person),
       marginal_rank = qr(cbind(1, x_obs))$rank, locations = ncol(x))
}

fit_immer <- function(y, W) {
  # immer infers each maximum from its column. The zero-weight row declares
  # category 3 even when a sparse cell never received the highest rating.
  resp <- rbind(y, rubric = rep(3L, ncol(y)))
  weights <- c(rep(1, nrow(y)), 0)
  ref <- immer::immer_cml(resp, W = W, weights = weights, b_const = numeric(nrow(W)),
                          par_init = setNames(numeric(ncol(W)), colnames(W)), use_rcpp = TRUE,
                          control = list(reltol = 1e-13, maxit = 500L))
  stopifnot(ref$result_optim$convergence == 0L, all(ref$maxK == 3L),
            all(ref$b_const == 0), identical(ref$used_persons, seq_len(nrow(resp))),
            all(ref$item$sumwgt == colSums(!is.na(y))),
            all(ref$pars_info$item == rep(colnames(y), each = 3L)),
            identical(ref$pars_info$cat, rep(1:3, ncol(y))))
  ref
}

fit_tam <- function(y, W, k) {
  # TAM centers ability at zero. A free common difficulty shift is minus
  # the mfrmr cohort mean. Both models estimate the ability variance.
  W <- cbind(W, shift = k)
  A <- array(0, c(ncol(y), 4L, ncol(W)), dimnames = list(colnames(y), 0:3, colnames(W)))
  for (s in 1:3) A[, s + 1L, ] <- -W[k == s, , drop = FALSE]
  ref <- TAM::tam.mml(y, A = A, item.elim = FALSE, verbose = FALSE,
                      control = list(nodes = seq(-9, 9, by = .2), snodes = 0,
                                     maxiter = 1500L, conv = 1e-8, convD = 1e-9, fac.oldxsi = .5))
  stopifnot(ref$iter < ref$control$maxiter, all(ref$beta == 0), ref$nstud == nrow(y),
            identical(unname(ref$resp), unname(y)), identical(rownames(ref$xsi), colnames(W)))
  ref
}

# Joint observed information at the TAM optimum, including the common
# difficulty shift and population variance. tam.se() gives coordinatewise SEs.
tam_contrast_se <- function(ref, spec) {
  W <- cbind(spec$W, shift = spec$k)
  theta <- as.numeric(ref$theta)
  scores <- rowSums(spec$y, na.rm = TRUE)
  observed <- 1 * !is.na(spec$y)
  counts <- t(vapply(1:3, function(k) colSums(spec$y == k, na.rm = TRUE), numeric(ncol(spec$y))))
  nll <- function(par) {
    costs <- matrix(W %*% head(par, -1L), nrow = 3L)
    # Denominator of the four-category response probability at each node.
    den <- matrix(1, ncol(spec$y), length(theta))
    for (k in 1:3) den <- den + exp(outer(-costs[k, ], k * theta, "+"))
    lp <- outer(scores, theta) - observed %*% log(den)
    weights <- dnorm(theta, sd = exp(tail(par, 1L)))
    peaks <- apply(lp, 1L, max)
    sum(counts * costs) - sum(peaks + log(drop(exp(lp - peaks) %*% (weights / sum(weights)))))
  }
  at <- c(setNames(ref$xsi$xsi, rownames(ref$xsi)), log_sd = log(ref$variance[1L]) / 2)
  stopifnot(abs(nll(at) + as.numeric(logLik(ref))) < 1e-7)
  V <- chol2inv(chol(optimHess(at, nll)))
  idx <- match(delta_names, names(at))
  sqrt(diag(rater_basis %*% V[idx, idx] %*% t(rater_basis)))
}

native_fit <- function(dat, method, joint) {
  common <- list(data = dat, person = "Person", score = "Score", method = method,
                 rating_min = 1, rating_max = 4)
  design <- if (joint) list(formula = ~ Rater + Task + Rater:Group) else
    list(facets = c("Rater", "Task", "Group"), dummy_facets = "Group")
  do.call(fit_mfrm, c(common, design))
}

native_contrasts <- function(fit) {
  i <- fit$interactions
  a <- paste(raters, "A", sep = ":")
  b <- paste(raters, "B", sep = ":")
  cells <- setNames(i$Estimate, paste(i$LevelA, i$LevelB, sep = ":"))
  V <- vcov(fit, facet = "Rater:Group")
  list(estimate = unname(cells[a] - cells[b]),
       se = sqrt(unname(diag(V[a, a]) + diag(V[b, b]) - 2 * diag(V[a, b]))))
}

check_fits <- function(dat, spec, method) {
  is_cml <- method == "CML"
  fits <- lapply(c(FALSE, TRUE), function(joint) native_fit(dat, method, joint))
  refs <- lapply(c(FALSE, TRUE), function(joint) {
    W <- spec$W[, joint | !colnames(spec$W) %in% delta_names, drop = FALSE]
    if (is_cml) fit_immer(spec$y, W) else fit_tam(spec$y, W, spec$k)
  })
  ll <- function(models) vapply(models, function(m) as.numeric(logLik(m)), numeric(1))
  df <- function(models) vapply(models, function(m) as.numeric(attr(logLik(m), "df")), numeric(1))
  lr <- anova(fits[[1L]], fits[[2L]])$lrt
  stopifnot(all(vapply(fits, function(f) f$readiness$ready, logical(1))),
            identical(df(fits), df(refs)), is.data.frame(lr), nrow(lr) == 1L, lr$df == 3)
  native <- native_contrasts(fits[[2L]])
  ref <- refs[[2L]]
  pars <- if (is_cml) coef(ref) else setNames(ref$xsi$xsi, rownames(ref$xsi))
  contrast <- drop(rater_basis %*% pars[delta_names])
  errors <- c(logLik = max(abs(ll(fits) - ll(refs))), LR = abs(lr$ChiSq - 2 * diff(ll(refs))),
              contrast = max(abs(native$estimate - contrast)))
  if (is_cml) {
    V <- vcov(ref)[delta_names, delta_names, drop = FALSE]
    ref_se <- sqrt(diag(rater_basis %*% V %*% t(rater_basis)))
  } else {
    ref_se <- tam_contrast_se(ref, spec)
    errors["mean"] <- abs(fits[[2L]]$population$coefficients[[1L]] + pars[["shift"]])
    errors["variance"] <- abs(fits[[2L]]$population$variance - ref$variance[1L])
  }
  errors["SE"] <- max(abs(native$se - ref_se))
  cat(sprintf("  %s  LR(3) %.6f, p %.6f\n", method, lr$ChiSq, lr$pValue))
  print(data.frame(rater = raters, mfrmr_A_minus_B = native$estimate, external_A_minus_B = contrast,
                   mfrmr_SE = native$se, external_SE = ref_se), row.names = FALSE, digits = 8)
  print(errors)
  stopifnot(all(is.finite(errors)), all(errors < 1e-4))
}

target <- d$Group == "B" & d$Rater == "R01"
two_people <- head(sort(unique(d$Person[target])), 2L)
home <- (d$Rater %in% c("R01", "R02")) == (d$Group == "A")
panels <- list(balanced = d, sparse = d[!target | d$Person %in% two_people, ],
               empty_cell = d[!target, ], separate = d[home, ])
for (name in names(panels)) {
  dat <- panels[[name]]
  spec <- make_design(dat)
  shared <- sum(rowSums(table(dat$Rater, dat$Group) > 0) == 2L)
  cat(sprintf("%s: %d people, %d ratings, %d raters in both groups; CML location rank %d/%d, MML with mean %d/%d\n",
              name, nrow(spec$y), nrow(dat), shared, spec$conditional_rank, spec$locations,
              spec$marginal_rank, spec$locations + 1L))
  for (method in c("CML", "MML")) {
    estimable <- if (method == "CML") spec$conditional_rank == spec$locations else
      spec$marginal_rank == spec$locations + 1L
    expected <- name %in% c("balanced", "sparse") || (name == "empty_cell" && method == "MML")
    stopifnot(estimable == expected)
    if (estimable) {
      check_fits(dat, spec, method)
    } else {
      fit <- tryCatch(native_fit(dat, method, TRUE), error = identity)
      if (inherits(fit, "error")) {
        stopifnot(grepl("rank-deficient", conditionMessage(fit), fixed = TRUE))
      } else {
        intervals <- tryCatch(confint(fit, component = "interactions"), error = identity)
        stopifnot(!fit$readiness$ready, inherits(intervals, "error"),
                  grepl("not ready for intervals", conditionMessage(intervals), fixed = TRUE))
      }
      cat("  ", method, " full interaction unavailable\n", sep = "")
    }
  }
  # Allow group-specific ability means to check what identified the empty cell.
  if (name %in% c("balanced", "empty_cell")) {
    groups <- tryCatch(fit_mfrm(dat, person = "Person", score = "Score",
      formula = ~ Rater + Task + Rater:Group, population_formula = ~ Group,
      person_data = unique(dat[c("Person", "Group")]), rating_min = 1, rating_max = 4),
      error = identity)
    if (name == "balanced") stopifnot(groups$readiness$ready) else
      stopifnot(inherits(groups, "error"), grepl("rank 10 of 11", conditionMessage(groups), fixed = TRUE))
    cat("  MML with group means: ", if (name == "balanced") "ready" else "rank 10/11", "\n", sep = "")
  }
}
