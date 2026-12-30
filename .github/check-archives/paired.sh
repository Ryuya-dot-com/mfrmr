#!/usr/bin/env bash
# The two fresh R processes share one VM, toolchain and check directory.
set -euo pipefail
base=.github/check-archives/baseline/mfrmr_0.4.26.tar.gz
candidate=$MFRMR_CHECK_ARCHIVE
mkdir -p "$(dirname "$base")" validation-results
git show d5ea0f331a967b909df9eec5cd4175dfd09062a3:"$candidate" > "$base"
echo "0ff451f1df248609407c47fda2379269dd549bbde56b1a866543ca2fbec6f8f0  $base" | sha256sum -c -
out=validation-results/release-check
check_one() {
  local role=$1 archive=$2 code=0
  test ! -e "$out"
  echo "Pair $PAIR, $role"
  Rscript --vanilla -e 'x <- seq(-3,3,length.out=500000); t <- system.time(for(i in 1:60) z <- sum(exp(x))); cat(t[[1]], t[[2]], t[[3]], format(z,digits=14), "\n")' > "validation-results/$role-speed.txt"
  MFRMR_CHECK_ARCHIVE="$archive" Rscript --vanilla inst/validation/release-check-runner-0.2.4.R . "$out" || code=$?
  printf '%s,%s,%s\n' "$PAIR" "$role" "$code" >> validation-results/order.csv
  if [[ -d "$out" ]]; then mv "$out" "validation-results/$role"; fi
}
echo 'Pair,Role,Exit' > validation-results/order.csv
case "$PAIR" in
  1|4) check_one baseline "$base"; check_one candidate "$candidate" ;;
  2|3) check_one candidate "$candidate"; check_one baseline "$base" ;;
  *) exit 2 ;;
esac
mv validation-results/candidate "$out"
mkdir -p "$out/paired"
mv validation-results/{order.csv,*-speed.txt,baseline} "$out/paired/"
cat "$out/paired/order.csv"
# The old candidate can miss its 600 s target. Require a complete, clean
# baseline and keep the new candidate's existing timing gate unchanged.
Rscript --vanilla - <<'EOF'
d <- "validation-results/release-check/paired"
runs <- read.csv(file.path(d, "order.csv"))
old <- file.path(d, "baseline")
r <- readRDS(file.path(old, "release-check-receipt.rds"))
t <- readRDS(file.path(old, "check-timing.rds"))
stopifnot(r$CheckComplete, r$Errors == 0, r$Warnings == 0, r$Notes == 0,
          r$SourceTarballSHA256 == "0ff451f1df248609407c47fda2379269dd549bbde56b1a866543ca2fbec6f8f0",
          isTRUE(t$Timing$RequiredPhasesTimed), is.finite(t$Timing$CheckElapsedUpper),
          runs$Exit[runs$Role == "baseline"] == as.integer(!t$Timing$UnderTenMinutes),
          runs$Exit[runs$Role == "candidate"] == 0L)
EOF
