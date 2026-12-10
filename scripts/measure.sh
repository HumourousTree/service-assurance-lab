#!/usr/bin/env bash
# Measure the drill and the last 7 days of uptime from Application Insights data.
#   Time to detect  = first failed check after the outage started  - outage start
#   Alert time      = when the alert fired (from Azure Monitor)    - outage start
#   Time to recover = first passing check after the fix            - outage start
set -euo pipefail
source "$(dirname "$0")/lib-env.sh"
START=$(cat .lab/outage-start)
APP="${PREFIX}-insights"

q() { az monitor app-insights query -a "$APP" -g "$RG" --analytics-query "$1" \
        --query 'tables[0].rows' -o tsv; }

echo "Outage started:        $START"
echo "First failed check:    $(q "availabilityResults | where name == 'Drill site' and timestamp >= datetime($START) and tolong(success) == 0 | summarize min(timestamp)")"
echo "First passing check:   $(q "availabilityResults | where name == 'Drill site' and timestamp >= datetime($START) | order by timestamp asc | serialize | extend prevFail = tolong(prev(success)) == 0 | where tolong(success) == 1 and prevFail | summarize min(timestamp)")"
ALERT=$(az rest --method get --url "https://management.azure.com/subscriptions/$(az account show --query id -o tsv)/providers/Microsoft.AlertsManagement/alerts?api-version=2019-05-05-preview&targetResourceGroup=$RG&timeRange=1d" \
        --query "value[?contains(properties.essentials.alertRule, '${PREFIX}-drill-site-down')] | [0].properties.essentials.startDateTime" -o tsv 2>/dev/null || true)
echo "Alert fired:           ${ALERT:-check the alert email time}"
echo
echo "Uptime over the last 7 days (per test):"
q "availabilityResults | where timestamp > ago(7d) | summarize checks = count(), uptime_pct = round(100.0 * avg(todouble(tolong(success))), 3) by name" | column -t -s $'\t'
echo
echo "Copy these into docs/post-incident-review.md."
echo "When you are done, switch the drill check off again: ./scripts/drill-check.sh off"
