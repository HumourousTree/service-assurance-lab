#!/usr/bin/env bash
# End the drill: restore the drill site and record the fix time.
set -euo pipefail
source "$(dirname "$0")/lib-env.sh"
az storage blob upload --account-name "$STORAGE" -c '$web' -f site/index.html -n index.html \
  --content-type 'text/html' --overwrite -o none 2>/dev/null || \
  az storage blob upload --account-name "$STORAGE" -c '$web' -f site/index.html -n index.html \
  --content-type 'text/html' --overwrite --auth-mode login -o none
date -u +%Y-%m-%dT%H:%M:%SZ > .lab/fix-applied
echo "Fix applied at $(cat .lab/fix-applied) UTC. Wait ~10 minutes for checks to go green,"
echo "then run ./scripts/measure.sh to get detection and recovery times."
