# Security Policy

## Reporting a vulnerability

Report suspected vulnerabilities privately by email to the maintainer,
Ryuya Komuro, at ryuya.komuro.c4@tohoku.ac.jp. Keep sensitive details out
of public issues, pull requests and discussion threads.

Use a minimal synthetic example. Omit identifiable ratings, raw score
files, saved calibrations, reports and unredacted logs.

Please include:

- affected function(s) and package version,
- reproducible steps or proof-of-concept,
- impact assessment,
- suggested mitigation (if available).

We aim to acknowledge reports within 7 days and provide a remediation plan after triage.

## Versions and distribution channels

Please report suspected problems in any version. Include the output of
`packageVersion("mfrmr")` and the installation source (CRAN, R-universe,
GitHub or a local build). For a development build, include the commit
if known. We assess which releases are affected during triage.

The [GitHub releases](https://github.com/Ryuya-dot-com/mfrmr/releases)
list published versions. Security fixes target the latest CRAN and GitHub
releases; earlier series are not actively maintained. Contact the maintainer
about the availability of fixes for a specific release.
