#!/usr/bin/env bash
# Each period starts a fresh R process and uses the same empty check path.
set -euo pipefail
# Both versions are 0.4.27. Pin both archives so all runners use the same inputs.
base=.github/check-archives/baseline/mfrmr_0.4.27.tar.gz
candidate=$MFRMR_CHECK_ARCHIVE
out=validation-results/release-check
series=validation-results/paired
mkdir -p "$series"
echo "9cb7e4d2deb6143c7c915eab8e2d859b7b9fca00f5563ac9572d8be449e38aec  $base" | sha256sum -c -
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
