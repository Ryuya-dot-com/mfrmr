#!/usr/bin/env bash
# Each period starts a fresh R process and uses the same empty check path.
set -euo pipefail
base=.github/check-archives/baseline/mfrmr_0.4.26.tar.gz
candidate=$MFRMR_CHECK_ARCHIVE
out=validation-results/release-check
series=validation-results/paired
mkdir -p "$(dirname "$base")" "$series"
git show 8286a0512589f3a61da010e8e43fd8630b695e5a:"$candidate" > "$base"
echo "7c9d8401d401c69b34e449d66dd2cb831a0aa0069a689d3e64235d1e67b2e126  $base" | sha256sum -c -
echo 'Pair,Period,Role,Exit' > "$series/order.csv"
check_one() {
  local period=$1 role=$2 archive=$3 code=0
  test ! -e "$out"
  echo "Machine $PAIR, period $period, $role"
  Rscript --vanilla -e 'x <- seq(-3,3,length.out=500000); t <- system.time(for(i in 1:60) z <- sum(exp(x))); cat(t[[1]], t[[2]], t[[3]], format(z,digits=14), "\n")' > "$series/$period-speed.txt"
  MFRMR_CHECK_ARCHIVE="$archive" Rscript --vanilla inst/validation/release-check-runner-0.2.4.R . "$out" || code=$?
  printf '%s,%s,%s,%s\n' "$PAIR" "$period" "$role" "$code" >> "$series/order.csv"
  if [[ -d "$out" ]]; then mv "$out" "$series/$period"; fi
}
check_one 1 baseline "$base"
check_one 2 candidate "$candidate"
check_one 3 candidate "$candidate"
check_one 4 baseline "$base"
# Keep period 2 in the standard location for the independent controls.
# Evaluate all four exit codes after the controls and artifact upload.
if [[ -d "$series/2" ]]; then mv "$series/2" "$out"; else mkdir -p "$out"; fi
mv "$series" "$out/paired"
cat "$out/paired/order.csv"
