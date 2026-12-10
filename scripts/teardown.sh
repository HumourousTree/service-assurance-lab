#!/usr/bin/env bash
# Delete everything the lab created (one resource group). Stops all checks and charges.
set -euo pipefail
source "$(dirname "$0")/lib-env.sh"
read -r -p "Delete resource group $RG and everything in it? [y/N] " ok; [[ "$ok" == "y" ]] || exit 1
az group delete -n "$RG" --yes --no-wait
echo "Deleting $RG in the background."
