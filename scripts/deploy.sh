#!/usr/bin/env bash
# Deploy the lab into its own resource group. Run in Azure Cloud Shell (bash), from the repo root:
#   ALERT_EMAIL=you@example.com ./scripts/deploy.sh
# Optional: WATCHED_URL (default: the crew allocation app on GitHub Pages), LOCATION, RG, PREFIX.
set -euo pipefail

: "${ALERT_EMAIL:?Set ALERT_EMAIL to the address that should receive alerts}"
WATCHED_URL="${WATCHED_URL:-https://humouroustree.github.io/crew-allocation/}"
LOCATION="${LOCATION:-australiaeast}"
RG="${RG:-rg-service-assurance-lab}"
PREFIX="${PREFIX:-salab}"
# Storage account names must be globally unique: add a short random suffix once and remember it.
mkdir -p .lab
if [[ -f .lab/storage-name ]]; then STORAGE=$(cat .lab/storage-name); else
  STORAGE="${PREFIX}drill$(od -An -N3 -tx1 /dev/urandom | tr -d ' \n')"; echo "$STORAGE" > .lab/storage-name; fi

echo "==> Resource group $RG in $LOCATION"
az group create -n "$RG" -l "$LOCATION" -o none

echo "==> Drill site: storage account $STORAGE with a static website"
az storage account create -n "$STORAGE" -g "$RG" -l "$LOCATION" --sku Standard_LRS --kind StorageV2 \
  --min-tls-version TLS1_2 --allow-blob-public-access false -o none
az storage blob service-properties update --account-name "$STORAGE" --auth-mode login \
  --static-website --index-document index.html --404-document missing.html -o none 2>/dev/null || \
az storage blob service-properties update --account-name "$STORAGE" \
  --static-website --index-document index.html --404-document missing.html -o none
az storage blob upload --account-name "$STORAGE" -c '$web' -f site/index.html -n index.html \
  --content-type 'text/html' --overwrite -o none
DRILL_URL=$(az storage account show -n "$STORAGE" -g "$RG" --query primaryEndpoints.web -o tsv)
echo "    Drill site: $DRILL_URL"

echo "==> Monitoring: Application Insights, availability tests, alerts"
az deployment group create -g "$RG" -n lab --template-file infra/main.bicep \
  --parameters prefix="$PREFIX" watchedAppUrl="$WATCHED_URL" drillSiteUrl="$DRILL_URL" alertEmail="$ALERT_EMAIL" \
  -o none

cat > .lab/env <<EOF
RG=$RG
STORAGE=$STORAGE
PREFIX=$PREFIX
DRILL_URL=$DRILL_URL
WATCHED_URL=$WATCHED_URL
EOF
echo
echo "Done. Checks start within 5 minutes. Open Application Insights '$PREFIX-insights' > Availability."
echo "Confirm the 'Azure Monitor alerts' email you receive so alert emails are delivered."
