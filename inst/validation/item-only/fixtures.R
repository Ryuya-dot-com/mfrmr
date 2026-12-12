# Recreate small external reference data for the installed-package tests.
# Run from the package root. No mfrmr fit is used to produce these values.
source("inst/validation/item-only/calibrate.R")
cases <- lapply(models, function(model) {
  X <- draw(1L,model)[1:150, ]
  # Keep TAM on its original population-mean-zero scale.
  base <- list(population=list(coefficients=0))
  list(X=X, MML=reference(X, model, "MML", base),
       CML=if (!model %in% c("2PL","GPCM")) reference(X, model, "CML", base))
})
names(cases) <- models
versions <- sapply(c("mirt","eRm","TAM"), function(p) as.character(packageVersion(p)))
saveRDS(list(seed=4262001L, versions=versions, cases=cases, weak=draw(609L,"2PL")[1:150,]),
        "tests/testthat/fixtures/item-only.rds", version=2)
