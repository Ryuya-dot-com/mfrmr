# Paired-Score Agreement, Response Codes, and Rater Model Requirements

When double-scored responses contain an original score and a second
score on a subset of scripts, descriptive agreement tables locate
discrepancies directly without fitting a latent-trait model. Calibrating
individual rater severities requires additional structural
identifiers—specifically, unique rater IDs and connected
cross-assignments across examinees.

Large-scale international assessment reliability files illustrate this
distinction. Chapter 2 of the [TIMSS 2019 International Database User
Guide](https://timss2019.org/international-database/downloads/TIMSS-2019-User-Guide-for-the-International-Database-2nd-Ed.pdf)
documents two-digit diagnostic response codes paired with awarded point
values. The example below uses **synthetic observations only** that
follow that coding structure; it contains no IEA student records, items,
or official summary reproductions.

## Separating point agreement from diagnostic response-code agreement

In two-digit diagnostic schemes, distinct codes can award the same
number of points: here codes `10` and `11` both award `1` point
(representing different correct strategies), codes `20:29` award `2`
points, and codes `70:79` award `0` points. Omitted responses (`99`),
not-reached items (`96`), and structurally unassigned records (`NA`)
remain distinct from zero-point responses and are excluded from the
valid-pair agreement denominator in this descriptive audit:

``` r

paired <- data.frame(
  Answer       = paste0("answer", 1:12),
  Item         = rep(c("item_a", "item_b"), each = 6),
  OriginalCode = c(10, 10, 70, 20, 99, NA, 70, 10, 20, 96, 10, 70),
  SecondCode   = c(10, 11, 10, 20, 10, 70, 79, 70, 20, 10, 99, 70)
)
stopifnot(!anyDuplicated(paired[c("Answer", "Item")]))

score_codes <- c(70:79, 10:19, 20:29)
score_points <- rep(0:2, each = 10)
observed_codes <- c(paired$OriginalCode, paired$SecondCode)
stopifnot(all(is.na(observed_codes) | observed_codes %in% c(score_codes, 96, 99)))

paired$OriginalScore <- score_points[match(paired$OriginalCode, score_codes)]
paired$SecondScore   <- score_points[match(paired$SecondCode, score_codes)]
paired$ValidPair     <- !is.na(paired$OriginalScore) & !is.na(paired$SecondScore)

knitr::kable(paired, caption = "Synthetic paired observations retaining diagnostic codes alongside mapped point scores.")
```

| Answer   | Item   | OriginalCode | SecondCode | OriginalScore | SecondScore | ValidPair |
|:---------|:-------|-------------:|-----------:|--------------:|------------:|:----------|
| answer1  | item_a |           10 |         10 |             1 |           1 | TRUE      |
| answer2  | item_a |           10 |         11 |             1 |           1 | TRUE      |
| answer3  | item_a |           70 |         10 |             0 |           1 | TRUE      |
| answer4  | item_a |           20 |         20 |             2 |           2 | TRUE      |
| answer5  | item_a |           99 |         10 |            NA |           1 | FALSE     |
| answer6  | item_a |           NA |         70 |            NA |           0 | FALSE     |
| answer7  | item_b |           70 |         79 |             0 |           0 | TRUE      |
| answer8  | item_b |           10 |         70 |             1 |           0 | TRUE      |
| answer9  | item_b |           20 |         20 |             2 |           2 | TRUE      |
| answer10 | item_b |           96 |         10 |            NA |           1 | FALSE     |
| answer11 | item_b |           10 |         99 |             1 |          NA | FALSE     |
| answer12 | item_b |           70 |         70 |             0 |           0 | TRUE      |

Synthetic paired observations retaining diagnostic codes alongside
mapped point scores. {.table}

## Explicit valid-pair denominators by item

Always report total pairs, valid scored pairs, and excluded
missing/off-scale pairs alongside agreement proportions so rates are not
distorted by hidden denominator changes:

``` r

agreement <- do.call(rbind, lapply(split(paired, paired$Item), function(x) {
  valid <- x[x$ValidPair, , drop = FALSE]
  n <- nrow(valid)
  data.frame(
    Item           = x$Item[1],
    Pairs          = nrow(x),
    ValidPairs     = n,
    ExcludedPairs  = nrow(x) - n,
    CodeAgreement  = if (n > 0) sum(valid$OriginalCode == valid$SecondCode) / n else NA_real_,
    ScoreAgreement = if (n > 0) sum(valid$OriginalScore == valid$SecondScore) / n else NA_real_,
    SecondHigher   = sum(valid$SecondScore > valid$OriginalScore),
    SecondLower    = sum(valid$SecondScore < valid$OriginalScore)
  )
}))
rownames(agreement) <- NULL

knitr::kable(agreement, digits = 2)
```

| Item | Pairs | ValidPairs | ExcludedPairs | CodeAgreement | ScoreAgreement | SecondHigher | SecondLower |
|:---|---:|---:|---:|---:|---:|---:|---:|
| item_a | 6 | 4 | 2 | 0.5 | 0.75 | 1 | 0 |
| item_b | 6 | 4 | 2 | 0.5 | 0.75 | 0 | 1 |

Each item retains `4` valid pairs out of `6` records. Point-level
agreement is `0.75` (`3/4`) on both items, whereas exact diagnostic-code
agreement is `0.50` (`2/4`) because `10` vs `11` on `item_a` and `70` vs
`79` on `item_b` award identical points under different diagnostic
codes. Inspect discrepant scripts and rubric rules directly before
attributing disagreements to individual raters; note also that the
original score is a baseline operational rating rather than an external
gold standard (`interrater_agreement(..., reference = ...)` addresses
comparisons against an independent expert key).

## Design requirements for rater severity and generalizability models

Before moving from descriptive agreement to a measurement or
variance-component model in `mfrmr`, verify that the dataset contains
the identifiers required by the target estimand:

| Target question | Minimum design and identifier requirements |
|----|----|
| Which items or diagnostic categories show frequent scoring discrepancies? | Paired scores, raw diagnostic codes, and explicit missing-data denominators ([`interrater_agreement()`](https://ryuya-dot-com.github.io/mfrmr/reference/interrater_agreement.md) or the item table above). |
| Does second scoring differ systematically from original scoring as an operational role? | Role indicators (`Original` vs `Second`), assignment records, and dependence handling for two ratings of the same script. Role contrasts do not identify individual judges. |
| Which individual raters are stricter or exhibit local criterion bias? | Persistent individual rater IDs, connected overlap across examinees and criteria ([`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)), supported score categories, and an identifiable [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md) specification. |
| How many raters or tasks are needed to reach a target dependability (`G` or `Phi`)? | Individual rater/task identifiers and an assignment structure that identifies variance components under the intended generalization universe ([`mfrm_g_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md)). |

In public TIMSS 2019 Grade 4 reliability schemas (including the Japanese
`ASR` file), individual scorer IDs are not released—the variable
`IDGRADER` records the student’s *grade level*, not the human grader.
Treating the `Original` and `Second` columns as two single pseudo-raters
across an entire national sample would misrepresent scores produced by
many rotating examiners. When true individual rater IDs and linked
assignments are available, proceed to [Get
Started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.md)
and [Rater Diagnostics, FACETS Alignment, and Model
Selection](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.md).
