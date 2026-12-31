#!/usr/bin/env bash
# Each period starts a fresh R process and uses the same empty check path.
set -euo pipefail
# Both packages are 0.4.27. Use the previous validation commit, verify it
# before the first period and keep identical archive names in every check.
base=.github/check-archives/baseline/mfrmr_0.4.27.tar.gz
mkdir -p "$(dirname "$base")"
git show 9f5bd5740e58fc48c3da9f0b2784829fd66bfe39:.github/check-archives/mfrmr_0.4.27.tar.gz > "$base"
candidate=$MFRMR_CHECK_ARCHIVE
out=validation-results/release-check
series=validation-results/paired
mkdir -p "$series"
echo "8ee7ac47ae106c37a7c8f9c1a68c14bbae9256787697538bd5bf450680b605ef  $base" | sha256sum -c -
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
roles=(baseline candidate candidate baseline)
first=2
for period in 1 2 3 4; do
  role=${roles[period-1]}
  archive=$base
  if [[ $role == candidate ]]; then archive=$candidate; fi
  check_one "$period" "$role" "$archive"
done
# Apply the same independent controls to the first new installation on every VM.
if [[ -d "$series/$first" ]]; then mv "$series/$first" "$out"; else mkdir -p "$out"; fi
mv "$series" "$out/paired"
cat "$out/paired/order.csv"
