\name{mfrmr-package}
\alias{mfrmr}
\alias{mfrmr-package}
\docType{package}
\title{Start a Rating Study with mfrmr}
\description{
How much of a score reflects the performance, the rater or the task?
Start with one row per rating. Run \code{example(mfrmr)} to fit a
many-facet Rasch model, check the result and read a rater table.
For a complete worked example, open
\code{vignette("mfrmr-get-started", package = "mfrmr")}.
}
\section{Choose a starting point}{
\describe{
  \item{I have a spreadsheet.}{
    Compare the first rows with \code{\link{load_mfrmr_data}()}.
    Use \code{\link{describe_mfrm_data}} to find unrecorded assignments
    and \code{\link{check_mfrm_connectivity}} to check who rated the
    same work. Supply the full rubric, including unused grades.
  }
  \item{I want a rater table and a report.}{
    \code{\link{mfrm_analysis}} runs the workflow. Start with
    \code{\link{glance}} for status, \code{\link{tidy}} for estimates
    and \code{\link{augment}} for individual rating rows.
    See \code{\link{plot.tidymfrm}} for graphs and
    \code{\link{render_mfrm_report}} for reports. Use
    \code{\link{format_mfrm_table}} or \code{\link{export_facets_tables}}
    for individual tables.
  }
  \item{I want to control each step.}{
    Begin with \code{\link{mfrm_workflow}}, then call
    \code{\link{step_mfrm_measure}}, \code{\link{step_mfrm_diagnose}}
    and, if needed, \code{\link{step_mfrm_gtheory}}. See
    \code{\link{tidymfrm-s3-methods}} for updating a workflow.
  }
  \item{I only need the fitted model.}{
    Use \code{\link{fit_mfrm}}. The default rating scale model shares
    category steps and estimates the ability distribution by marginal
    maximum likelihood. Compare alternative models with
    \code{\link{compare_mfrm}}. See \code{\link{mfrmr-s3-methods}}
    for estimates, covariance, intervals and predictions and
    \code{\link{plot.mfrm_fit}} for calibration plots.
  }
}
}
\section{Read the result before acting}{
A larger rater location means stricter grading under the usual
orientation. A logit is a unit of the model scale. A one-logit
difference in severity does not imply a one-point loss on the rubric.
The default person estimate is a posterior mean (EAP), which can
shrink towards the population mean.

Check calibration status and individual interval status separately.
A connected graph and a converged fit do not guarantee an estimable
contrast. A missing interval is not evidence of no difference.
See \code{\link{mfrmr_messages}} for the next checks.
\describe{
  \item{Are judges interchangeable?}{
    \code{\link{interrater_agreement}} describes agreement on shared
    work. \code{\link{mfrm_contrasts}} estimates an adjusted difference
    with its uncertainty. Use \code{\link{diagnose_mfrm}} to inspect
    unexpected ratings and \code{\link{compute_person_fit_indices}}
    to examine a person's response pattern.
  }
  \item{Does the difference depend on the group?}{
    \code{\link{estimate_bias}} examines combinations of facet levels.
    \code{\link{analyze_dff}} checks whether a facet functions
    differently across groups. To compare group means on the latent
    scale, use \code{\link{mfrm_group_contrasts}}.
  }
  \item{What does a score mean?}{
    See \code{\link{mfrm_step_thresholds}} for transitions between
    grades and \code{\link{fair_average_table}} for expected grades.
    For decisions, specify \code{cut_scores = list(fair = 2.5)} in a
    workflow for a rubric cut. For an ability cut of zero logits, use
    \code{cut_scores = list(logit = 0)} in
    \code{\link{classification_table}}. These are different questions.
  }
}
}
\section{Adapt the design or reuse a calibration}{
\describe{
  \item{Shared judgments and change over time.}{
    Use \code{\link{check_mfrm_testlet_design}} before
    \code{\link{fit_mfrm_testlet}} for dependent ratings.
    Use \code{\link{fit_mfrm_drift}} for severity over waves.
    For two occasions start with \code{\link{mfrm_change_design}}
    before interpreting \code{\link{mfrm_change_estimates}}.
  }
  \item{Keep a common scale.}{
    Use \code{\link{make_anchor_table}} and
    \code{\link{anchor_to_baseline}} to link calibrations. Check the
    choice of anchors with \code{\link{mfrm_anchor_sensitivity}} and
    \code{\link{detect_anchor_drift}}. To keep the whole calibration
    fixed for new work, use \code{\link{mfrm_calibration_bundle}}
    and \code{\link{score_mfrm_bundle}}.
  }
  \item{Plan the next assessment.}{
    Estimate variance components with \code{\link{mfrm_g_study}}.
    Project reliability for other staffing plans with
    \code{\link{mfrm_d_study}}. For precision across ability levels
    use \code{\link{compute_information}}. See
    \code{\link{mfrm_plan_comparison}} for rating plan comparisons.
  }
  \item{Simulate and refit.}{
    Start with \code{\link{simulate_mfrm_ratings}}. For multiple fits
    see \code{\link{mfrm_batch_fit}} and
    \code{\link{mfrm_testlet_batch_fit}}.
  }
  \item{Reopen an earlier analysis.}{
    See \code{\link{mfrmr_migration}} before reproducing an old
    \code{\link{tidymfrm}} call or replacing
    \code{\link{apply_empirical_bayes_shrinkage}}.
  }
}
}
\examples{
ratings <- load_mfrmr_data("example_core")
wf <- mfrm_analysis(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM", method = "MML", rating_min = 1, rating_max = 4
)
# Check whether the calibration is ready before reading the rater table.
glance(wf)[c("connected", "converged", "inference_status", "person_interval_status")]
# The rater calibration is ready. Check the assignment records before
# reporting individual intervals. The example sheet alone cannot verify them.
wf$fit$person_intervals$checks
# Compare locations in logits. Infit near one indicates residual
# variation near its model expectation. A flag calls for review.
tidy(wf, "raters")[c("term", "estimate", "std.error", "fit_basis", "infit_mnsq")]
# Keep these details with the original ratings for a methods section.
summary(wf)$methods_specification
}
