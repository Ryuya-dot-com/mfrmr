# Independent item-only calibrations. See README.md for estimands and criteria.
suppressPackageStartupMessages({
  library(mfrmr)
  library(mirt)
})
stopifnot(requireNamespace("eRm", quietly = TRUE), requireNamespace("TAM", quietly = TRUE))

items <- paste0("I", 1:8)
location <- seq(-1.35, 1.35, length.out = 8)
slope <- seq(.65, 1.55, length.out = 8)
ladder <- .55 + .12 * (1:8)
models <- c("Rasch", "RSM", "PCM", "2PL", "GPCM")
draw <- function(id, model) {
  set.seed(4262000L + id)
  theta <- rnorm(500L)
  u <- matrix(runif(4000L), 500L)
  a <- if (model %in% c("2PL", "GPCM")) slope else rep(1, 8)
  binary <- model %in% c("Rasch", "2PL")
  X <- vapply(seq_along(items), function(i) {
    h <- a[i] * (theta - location[i])
    if (binary) return(as.integer(u[, i] > plogis(-h)))
    delta <- a[i] * if (model == "RSM") 1 else ladder[i]
    # Cumulative logits from the adjacent steps (-d, 0, d).
    mass <- cbind(1, exp(h + delta), exp(2*h + delta), exp(3*h))
    t <- u[, i] * rowSums(mass)
    as.integer((t > 1) + (t > 1 + mass[,2]) + (t > 1 + mass[,2] + mass[,3]))
  }, integer(500))
  dimnames(X) <- list(sprintf("P%03d",1:500), items)
  X
}

calibrate <- function(X, model, method) {
  family <- switch(model, Rasch = "RSM", "2PL" = "GPCM", model)
  free <- family == "GPCM"
  d <- expand.grid(Person = rownames(X), Item = items, stringsAsFactors = FALSE)
  d$Score <- c(X)
  fit_mfrm(d, "Person", "Item", "Score", model = family, method = method,
    rating_min = 0L, rating_max = if (model %in% c("Rasch","2PL")) 1L else 3L,
    step_facet = if (family != "RSM") "Item", slope_facet = if (free) "Item",
    population_sd = if (free) 1,
    spec = if (free) list(noncenter_facet = "Item", gpcm_mml_identification = "unconstrained_slopes"),
    control = list(reltol = 1e-11, maxit = 2000L, quad_points = if (free) 61L else 31L))
}

# Return thresholds including the item location and use the mfrmr origin.
reference <- function(X, model, method, f) {
  if (method == "CML") {
    e <- getExportedValue("eRm", if (model == "Rasch") "RM" else model)(X)
    if (!e$convergence %in% 1:2) stop("eRm convergence code ", e$convergence)
    z <- if (model == "Rasch") matrix(-e$betapar, ncol = 1) else {
      t <- eRm::thresholds(e)$threshtable[[1]]
      stopifnot(identical(rownames(t), items))
      t[, -1, drop = FALSE]
    }
    return(list(z = z - mean(z), ll = e$loglik))
  }
  if (model %in% c("2PL","GPCM")) {
    ref <- mirt::mirt(X, 1, itemtype = if (model == "2PL") "2PL" else "gpcm",
                      verbose = FALSE, TOL = 1e-8, quadpts = 121L, technical = list(NCYCLES = 1500))
    if (!mirt::extract.mirt(ref, "converged")) stop("mirt did not converge")
    pars <- coef(ref, simplify = TRUE, IRTpars = TRUE)$items
    stopifnot(identical(rownames(pars), items))
    if (any(pars[, "a"] <= 0)) stop("nonpositive mirt slope outside the matched model")
    eap <- mirt::fscores(ref, method = "EAP", quadpts = 121, theta_lim = c(-7,7), full.scores = TRUE)
    return(list(z = pars[, grepl("^b", colnames(pars)), drop = FALSE], a = pars[, "a"],
                eap = eap[,1], ll = as.numeric(logLik(ref))))
  }
  ref <- TAM::tam.mml(X, irtmodel = if (model == "RSM") "RSM" else "PCM", verbose = FALSE,
                      control = list(nodes = seq(-9,9,by=.1), maxiter = 1500L, conv = 1e-9, convD = 1e-10))
  if (ref$iter >= 1500L) stop("TAM iteration limit")
  stopifnot(identical(as.character(ref$item$item), items), all(ref$person$score == rowSums(X)))
  mu <- unname(f$population$coefficients[1])
  z <- ref$AXsi_[,-1, drop=FALSE] - ref$AXsi_[,-ncol(ref$AXsi_), drop=FALSE]
  list(z = z + mu, eap = ref$person$EAP + mu, ll = -ref$deviance/2)
}

discrepancy <- function(f, ref) {
  step <- f$steps
  b <- f$facets$Estimate
  z <- if (step$StepFacet[1] == "Common") matrix(step$Estimate, 8, nrow(step), byrow = TRUE) else
    do.call(rbind, lapply(items, function(i) step$Estimate[step$ScaleLevel == i]))
  stopifnot(identical(f$facets$Level, items), all(dim(z) == dim(ref$z)))
  if (!is.null(ref$a)) stopifnot(identical(f$slopes$Level, items))
  gap <- function(x, y) {
    if (is.null(y)) return(NA_real_)
    stopifnot(length(x) == length(y), all(is.finite(x)), all(is.finite(y)))
    max(abs(x - y))
  }
  c(b = gap(b, rowMeans(ref$z)), threshold = gap(z + b, ref$z), a = gap(f$slopes$Estimate, ref$a),
    EAP = gap(f$person$EAP, ref$eap), ll = gap(as.numeric(logLik(f)), ref$ll))
}

intervals <- function(f, model) {
  j <- c(1,5)
  tab <- function(component, keys, truth) {
    ci <- matrix(NA_real_, length(keys), 2L)
    value <- rep(NA_real_, length(keys))
    if (!inherits(f, "error")) {
      ci <- tryCatch(confint(f, component = component)[keys, , drop = FALSE], error = function(e) {
        warning(conditionMessage(e))
        ci
      })
      value <- coef(f, type = component)[keys]
    }
    data.frame(target = paste0(component, ".", keys), truth = truth, estimate = unname(value),
               lower = ci[,1], upper = ci[,2], row.names = NULL)
  }
  rbind(tab("facets", paste0("Item:",items[j]), location[j]),
        if (model %in% c("2PL","GPCM")) tab("slopes", paste0("Item:",items[j]), slope[j]),
        if (model == "RSM") tab("steps", "Common:Step_3", 1),
        if (model %in% c("PCM","GPCM")) tab("steps", paste0(items[j],":Step_3"), ladder[j]))
}

trial <- function(id, X, model, method, compare = id <= 200L) {
  msg <- character()
  capture <- function(expr) tryCatch(withCallingHandlers(expr, warning = function(w) {
    msg <<- c(msg,conditionMessage(w))
    invokeRestart("muffleWarning")
  }), error = identity)
  f <- capture(calibrate(X, model, method))
  failed <- inherits(f, "error")
  ready <- !failed && isTRUE(f$readiness$ready)
  status <- if (failed) conditionMessage(f) else if (ready) "ready" else
    paste(f$readiness$reason_codes, collapse = "/")
  ints <- capture(intervals(f, model))
  if (inherits(ints, "error")) stop(ints)
  K <- if (model %in% c("2PL","Rasch")) 2L else 4L
  support <- min(vapply(seq_len(ncol(X)),function(j) min(tabulate(1L+X[,j],nbins=K)), integer(1)))
  dif <- c(b=NA_real_, threshold=NA_real_, a=NA_real_, EAP=NA_real_, ll=NA_real_)
  check <- if (!compare) "not scheduled" else if (!ready) "mfrmr unavailable" else if (!support)
    "category absent" else {
      stopifnot(identical(f$person$Person, rownames(X)))
      delta <- capture(discrepancy(f, reference(X, model, method, f)))
      if (inherits(delta, "error")) conditionMessage(delta) else {
        dif <- delta
        if (max(dif, na.rm=TRUE) > .001) "flag" else "match"
      }
    }
  fit <- data.frame(id=id, seed=4262000L+id, n=nrow(X), model=model, method=method,
                    minCount=support, converged=!failed && isTRUE(f$converged), ready=ready,
                    status=status, check=check, as.list(dif), note=paste(unique(msg),collapse=" / "))
  list(fit=fit, ci=cbind(fit[c("id","n","model","method")][rep(1,nrow(ints)), ],ints))
}
