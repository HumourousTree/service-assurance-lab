# Loads .lab/env. Cloud Shell without storage forgets files between sessions,
# so if .lab/env is missing, rebuild it from what is deployed in Azure.
RG="${RG:-rg-service-assurance-lab}"
if [[ ! -f .lab/env ]]; then
  mkdir -p .lab
  STORAGE=$(az storage account list -g "$RG" --query "[?starts_with(name,'salabdrill')].name | [0]" -o tsv)
  [[ -n "$STORAGE" ]] || { echo "No lab found in $RG. Run ./scripts/deploy.sh first." >&2; exit 1; }
  echo "$STORAGE" > .lab/storage-name
  cat > .lab/env <<EOT
RG=$RG
STORAGE=$STORAGE
PREFIX=salab
DRILL_URL=$(az storage account show -n "$STORAGE" -g "$RG" --query primaryEndpoints.web -o tsv)
WATCHED_URL=https://humouroustree.github.io/crew-allocation/
EOT
  echo "(Rebuilt .lab/env from Azure)" >&2
fi
source .lab/env
