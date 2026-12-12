#!/usr/bin/env bash
# Switch the drill site's availability check on or off:  ./scripts/drill-check.sh on|off
# It is off by default so only the real app is checked day to day; during a drill it checks every 5 minutes.
set -euo pipefail
source "$(dirname "$0")/lib-env.sh"
# Lesson from the 13 Dec drill: the alert closes only once failures leave its 15-minute window. So "off" refuses
# while the drill alert is still open, so a drill never ends with an open alert (use --force to skip).
if [[ "${1:-}" == "off" && "${2:-}" != "--force" ]]; then
  SUB=$(az account show --query id -o tsv)
  STATE=$(az rest --method get --url "https://management.azure.com/subscriptions/$SUB/providers/Microsoft.AlertsManagement/alerts?api-version=2019-05-05-preview&targetResourceGroup=$RG&timeRange=1d" \
    --query "value[?contains(properties.essentials.alertRule, '${PREFIX}-drill-site-down')] | [0].properties.essentials.monitorCondition" -o tsv 2>/dev/null || true)
  if [[ "$STATE" == "Fired" ]]; then echo "The drill alert is still open. Wait for it to resolve, then run this again (or add --force)." >&2; exit 1; fi
fi
case "${1:-}" in on) v=true; f=300 ;; off) v=false; f=900 ;; *) echo "Usage: $0 on|off" >&2; exit 1 ;; esac
az resource update -g "$RG" -n "${PREFIX}-drill-site" --resource-type Microsoft.Insights/webtests \
  --set properties.Enabled=$v properties.Frequency=$f -o none
echo "Drill site check is now $1 (every $((f / 60)) minutes)."
