# From this folder with mfrmr 0.4.26 installed, run Rscript --vanilla example.R
library(mfrmr)
source("gmfrm-bias.R")
example_study <- function() {
  set.seed(94700001L)
  ability <- rnorm(192L)
  d <- expand.grid(Person = 1:192, Rater = LETTERS[1:3], Task = paste0("T", 1:4),
                   stringsAsFactors = FALSE)
  d <- d[match(d$Rater, LETTERS[1:3]) != (d$Person - 1L) %% 3L + 1L, ]
  r <- match(d$Rater, LETTERS[1:3])
  t <- match(d$Task, paste0("T", 1:4))
  slopes <- c(.72, 1.40, 1/(.72 * 1.40))
  steps <- c(-1.90, -1.35, -.85, -.30, .30, .85, 1.35, 1.90)
  eta <- ability[d$Person] - c(-.40, .55, -.15)[r] - c(-.30, .10, .30, -.10)[t]
  weight <- matrix(1, nrow(d), 9)
  for (k in 1:8) weight[, k+1] <- weight[, k] * exp(slopes[r] * (eta - steps[k]))
  cumulative <- t(apply(weight, 1, cumsum)) / rowSums(weight)
  d$Grade <- 1L + rowSums(cumulative[, 1:8] < runif(nrow(d)))
  d <- d[(t - 1L - (d$Person - 1L) %/% 3L) %% 4L < 2L, ]
  fit <- fit_mfrm(d, "Person", c("Rater", "Task"), "Grade", rating_min = 1, rating_max = 9,
                  model = "GMFRM", method = "JML", step_facet = "Common", slope_facet = "Rater",
                  spec = list(slope_type = "full_predictor"), control = list(xtreme = 0),
                  direction = list(construct = "Perceived accentedness",
                                   low_label = "No perceived accent",
                                   high_label = "Strong perceived accent", decision = "none"))
  a <- gmfrm_bias_study(fit, c("A", "B"))
  stopifnot(a$persons == 192, a$shared == 64, a$retained == 768, nrow(a$estimates) == 12,
            identical(a$direction, fit$direction), abs(a$estimates$Adjusted[1] - .7572187) < 1e-5,
            a$estimates$Upper[1] < .95, a$estimates$FamilyUpper[1] > .95)
  a
}
result <- example_study()
cat(result$scope, "\n")
print(result$estimates, digits = 4, row.names = FALSE)
cat("The simulated location difference is 0.95. The individual interval misses it in this sample.\n")
