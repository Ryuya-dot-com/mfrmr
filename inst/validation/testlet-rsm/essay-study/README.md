# Predicting the four ratings on another essay

When variation shared by ratings of the same essay was appreciable, the testlet RSM gave better predictions for the student's next essay in the same genre. At smaller variance, the extra parameter yielded little predictive benefit. The testlet model also gave a more accurate mean rater contrast at the reference variance. Individual ability point estimates showed no corresponding improvement in these runs.

Each of three conditions used 100 independent pairs of simulated cohorts. In each replication, both models were calibrated on 67 students and tested on a separate 67. Each student wrote to three known prompts in one genre. Two raters each scored two criteria per essay. To predict the four scores on the third essay, both models observed only the first two essays for that test student. Prompt difficulty, rater severity, criterion difficulty and the ability population were estimated from the training cohort. [Source parameters, design and prespecified outcomes](protocol.md)

| True essay variance (logit²) | Mean estimate | Estimates at zero / 100 | AIC favored testlet / 100 | BIC favored testlet / 100 | Mean joint log score gain per held-out student [95% Monte Carlo interval] |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | 0.023 | 58 | 2 | 0 | −0.00008 [−0.00115, 0.00099] |
| 0.059 | 0.064 | 37 | 19 | 5 | +0.00004 [−0.00205, 0.00214] |
| 0.312 | 0.297 | 3 | 86 | 74 | +0.02939 [0.02274, 0.03604] |

A positive log score gain means a higher probability for the observed four-score pattern. At variance 0.312, the geometric mean probability ratio was 1.030. Eighty-two of the 100 cohort pairs showed a gain and three tied within numerical tolerance. At variance 0.059, the interval includes zero even though AIC favored adding the shared effect in 19 replications. These frequencies describe this one assessment design. [Full results, including uncertainty in selection frequencies](summary.csv)

At variance 0.312, the mean severity contrast (true difference 0.8 logit) was 0.735 under the ordinary RSM and 0.798 under the testlet RSM. The two-essay EAP RMSE was 0.577 and 0.582, respectively. The mean conditional posterior SD was 0.477 and 0.563. Modelling dependence increased reported uncertainty and improved the joint prediction without reducing the observed ability point error. The SDs hold calibration fixed. The study did not measure person-interval coverage or decision errors at a cut.

The shared effect here belongs to one essay across raters. Wang and Wilson's variance estimates concern a different effect, a person's particular rating by a rater. Their variance-to-ability ratios informed the magnitudes, and the zero condition served as a control. The study provides a sensitivity analysis for essay dependence. A new genre, an uncalibrated prompt, raters who score different sets of students, or a second source of dependence would change the prediction problem.

## Numerical evidence and reproduction

Of the 600 primary calibrations, 594 passed the numerical and information checks. The six unresolved optimizations ended with L-BFGS-B status 52 despite small gradients. A targeted diagnostic replay used the prototype's usual optimizer stopping setting on the same six datasets and models. All six passed the same gradient, quadrature and information thresholds, yielding 300 complete prediction pairs. The original 98, 97 and 99 usable pairs gave gains of −0.00008, +0.00035 and +0.02932. The likelihood for the zero-variance fit was also checked against the package's ordinary RSM in each condition. Enumerating all 81 possible outcomes of a third essay with the same observed history gave total probability one, under both zero and positive essay variance. [Primary attempts](primary-attempts.csv) · [Primary results](primary-summary.csv) · [Diagnostic rechecks](rechecks.csv) · [Probability check](check-prediction.R)

From the repository root, with the development build and statmod installed, run the following. Each completed condition and seed is checkpointed in the local validation-results directory. The summary script reads the completed primary runs and rechecks only the unresolved fits. [Environment and source identifiers](environment.txt)

```sh
export VECLIB_MAXIMUM_THREADS=1 OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
Rscript --vanilla inst/validation/testlet-rsm/essay-study/check-prediction.R
Rscript --vanilla inst/validation/testlet-rsm/essay-study/simulate.R 1 100 8
Rscript --vanilla inst/validation/testlet-rsm/essay-study/summarize.R
```
