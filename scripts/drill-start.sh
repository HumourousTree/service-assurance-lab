#!/usr/bin/env bash
# Start an incident drill: take the DRILL SITE down (never the watched app) and record the time.
set -euo pipefail
source "$(dirname "$0")/lib-env.sh"
ON=$(az resource show -g "$RG" -n "${PREFIX}-drill-site" --resource-type Microsoft.Insights/webtests --query properties.Enabled -o tsv)
if [[ "$ON" != "true" ]]; then
  "$(dirname "$0")/drill-check.sh" on
  echo "Wait about 15 minutes for a few green checks (a baseline), then run this script again."; exit 0
fi
read -r -p "Take down the drill site $DRILL_URL? [y/N] " ok; [[ "$ok" == "y" ]] || exit 1
az storage blob delete --account-name "$STORAGE" -c '$web' -n index.html -o none 2>/dev/null || \
  az storage blob delete --account-name "$STORAGE" -c '$web' -n index.html --auth-mode login -o none
date -u +%Y-%m-%dT%H:%M:%SZ > .lab/outage-start
echo "Outage started at $(cat .lab/outage-start) UTC. Wait for the alert email, note when it arrives,"
echo "then fix it with ./scripts/drill-stop.sh"
