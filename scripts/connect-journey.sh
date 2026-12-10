#!/usr/bin/env bash
# Give the GitHub Actions user-journey check somewhere to report: stores the Application Insights
# connection string as a repo secret, then starts one run. Needs `gh auth login` first.
set -euo pipefail
source "$(dirname "$0")/lib-env.sh"
REPO="${REPO:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
CS=$(az resource show -g "$RG" -n "${PREFIX}-insights" --resource-type Microsoft.Insights/components \
  --query properties.ConnectionString -o tsv)
gh secret set APPINSIGHTS_CONNECTION_STRING -R "$REPO" --body "$CS"
gh workflow run user-journey.yml -R "$REPO"
echo "Secret set and a run started. Watch it with: gh run watch -R $REPO"
