#!/usr/bin/env bash
# Switch the drill site's availability check on or off:  ./scripts/drill-check.sh on|off
# It is off by default so only the real app is checked day to day.
set -euo pipefail
source "$(dirname "$0")/lib-env.sh"
case "${1:-}" in on) v=true ;; off) v=false ;; *) echo "Usage: $0 on|off" >&2; exit 1 ;; esac
az resource update -g "$RG" -n "${PREFIX}-drill-site" --resource-type Microsoft.Insights/webtests \
  --set properties.Enabled=$v -o none
echo "Drill site check is now $1."
