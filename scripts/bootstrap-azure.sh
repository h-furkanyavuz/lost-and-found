#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# One-time Azure bootstrap (the "chicken and egg" resources Terraform needs
# before it can run). Run it from Git Bash / WSL / macOS / Linux after `az login`.
#
#   GITHUB_REPO=myuser/lost-and-found NAME_SUFFIX=abc123 BUDGET_EMAIL=me@example.com \
#     ./scripts/bootstrap-azure.sh
#
# Creates:
#   1. A USD 5 monthly budget alert on the subscription
#   2. Resource group + storage account + container for Terraform remote state
#   3. A user-assigned managed identity that GitHub Actions logs in as (OIDC,
#      federated credentials for the main branch and for pull requests)
#   4. Role assignments for that identity
# -----------------------------------------------------------------------------
set -euo pipefail

# On Windows (Git Bash) the az CLI prints CRLF line endings - strip them.
az() { command az "$@" | tr -d '\r'; }
trap 'rm -f .lostfound-budget.json' EXIT
export MSYS_NO_PATHCONV=1   # stop Git Bash rewriting "/subscriptions/..." into Windows paths

: "${GITHUB_REPO:?Set GITHUB_REPO=<github-user>/<repo-name>}"
: "${NAME_SUFFIX:?Set NAME_SUFFIX to 3-8 lowercase letters/digits, e.g. abc123}"
: "${BUDGET_EMAIL:?Set BUDGET_EMAIL to the address that receives budget alerts}"
LOCATION="${LOCATION:-northeurope}"
BUDGET_AMOUNT="${BUDGET_AMOUNT:-5}"

SUBSCRIPTION_ID=$(az account show --query id -o tsv)
TENANT_ID=$(az account show --query tenantId -o tsv)
STATE_RG="rg-lostfound-tfstate"
STATE_SA="stlftfstate${NAME_SUFFIX}"
IDENTITY="id-lostfound-github"

echo ">> Subscription: $(az account show --query name -o tsv) ($SUBSCRIPTION_ID)"

echo ">> Registering resource providers (first time only, takes a minute)"
for ns in Microsoft.Storage Microsoft.Web Microsoft.DocumentDB Microsoft.KeyVault \
          Microsoft.OperationalInsights Microsoft.Insights Microsoft.ManagedIdentity \
          Microsoft.Consumption Microsoft.CostManagement; do
  az provider register --namespace "$ns" --output none || true
done

echo ">> 1. Budget alert (USD ${BUDGET_AMOUNT}/month)"
START=$(date -u +%Y-%m-01T00:00:00Z)
cat > .lostfound-budget.json <<EOF
{
  "properties": {
    "category": "Cost",
    "amount": ${BUDGET_AMOUNT},
    "timeGrain": "Monthly",
    "timePeriod": { "startDate": "${START}" },
    "notifications": {
      "actual50":    { "enabled": true, "operator": "GreaterThan", "threshold": 50,  "thresholdType": "Actual",     "contactEmails": ["${BUDGET_EMAIL}"] },
      "actual100":   { "enabled": true, "operator": "GreaterThan", "threshold": 100, "thresholdType": "Actual",     "contactEmails": ["${BUDGET_EMAIL}"] },
      "forecast100": { "enabled": true, "operator": "GreaterThan", "threshold": 100, "thresholdType": "Forecasted", "contactEmails": ["${BUDGET_EMAIL}"] }
    }
  }
}
EOF
az rest --method put \
  --url "https://management.azure.com/subscriptions/${SUBSCRIPTION_ID}/providers/Microsoft.Consumption/budgets/lostfound-budget?api-version=2023-05-01" \
  --body @.lostfound-budget.json --output none \
  && echo "   budget created" \
  || echo "   !! Could not create the budget with the CLI - create it in the portal (Cost Management > Budgets)."

echo ">> 2. Terraform state storage"
az group create -n "$STATE_RG" -l "$LOCATION" --tags project=lost-and-found purpose=tfstate --output none
az storage account create -n "$STATE_SA" -g "$STATE_RG" -l "$LOCATION" \
  --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 \
  --allow-blob-public-access false --allow-shared-key-access false --output none
az storage account blob-service-properties update --account-name "$STATE_SA" -g "$STATE_RG" \
  --enable-versioning true --enable-delete-retention true --delete-retention-days 7 --output none
az storage container-rm create --storage-account "$STATE_SA" -g "$STATE_RG" -n tfstate --output none
STATE_SA_ID=$(az storage account show -n "$STATE_SA" -g "$STATE_RG" --query id -o tsv)

echo ">> 3. GitHub Actions identity (OIDC, no client secret)"
az identity create -n "$IDENTITY" -g "$STATE_RG" -l "$LOCATION" --output none
CLIENT_ID=$(az identity show -n "$IDENTITY" -g "$STATE_RG" --query clientId -o tsv)
PRINCIPAL_ID=$(az identity show -n "$IDENTITY" -g "$STATE_RG" --query principalId -o tsv)
for pair in "gh-main:repo:${GITHUB_REPO}:ref:refs/heads/main" "gh-pr:repo:${GITHUB_REPO}:pull_request"; do
  name="${pair%%:*}"; subject="${pair#*:}"
  az identity federated-credential create --name "$name" --identity-name "$IDENTITY" -g "$STATE_RG" \
    --issuer "https://token.actions.githubusercontent.com" --subject "$subject" \
    --audiences "api://AzureADTokenExchange" --output none 2>/dev/null \
    || echo "   federated credential $name already exists"
done

echo ">> 4. Role assignments (waiting 30s for the identity to replicate)"
sleep 30
assign() { # role scope principal type
  az role assignment create --role "$1" --scope "$2" --assignee-object-id "$3" \
    --assignee-principal-type "$4" --output none 2>/dev/null || echo "   ($1 already assigned)"
}
SUB_SCOPE="/subscriptions/${SUBSCRIPTION_ID}"
assign "Contributor"                              "$SUB_SCOPE"   "$PRINCIPAL_ID" ServicePrincipal
assign "Role Based Access Control Administrator"  "$SUB_SCOPE"   "$PRINCIPAL_ID" ServicePrincipal
assign "Storage Blob Data Contributor"            "$STATE_SA_ID" "$PRINCIPAL_ID" ServicePrincipal
# You (signed-in user) also need access to the state to run infra/entra locally.
ME=$(az ad signed-in-user show --query id -o tsv)
assign "Storage Blob Data Contributor"            "$STATE_SA_ID" "$ME" User

cat > "$(dirname "$0")/../infra/backend-azure.hcl" <<EOF
resource_group_name  = "${STATE_RG}"
storage_account_name = "${STATE_SA}"
container_name       = "tfstate"
use_azuread_auth     = true
EOF

cat <<EOF

=============================================================================
 Azure bootstrap done. Add these as GitHub *variables*
 (Settings > Secrets and variables > Actions > Variables tab):

   AZURE_CLIENT_ID          = ${CLIENT_ID}
   AZURE_TENANT_ID          = ${TENANT_ID}
   AZURE_SUBSCRIPTION_ID    = ${SUBSCRIPTION_ID}
   TFSTATE_RESOURCE_GROUP   = ${STATE_RG}
   TFSTATE_STORAGE_ACCOUNT  = ${STATE_SA}
   NAME_SUFFIX              = ${NAME_SUFFIX}

 infra/backend-azure.hcl was written for local runs (it is git-ignored).
=============================================================================
EOF

if command -v gh >/dev/null 2>&1 && [ "${SET_GH_VARS:-yes}" = "yes" ]; then
  echo ">> gh CLI found - setting the GitHub variables on ${GITHUB_REPO}"
  gh variable set AZURE_CLIENT_ID         -R "$GITHUB_REPO" -b "$CLIENT_ID"
  gh variable set AZURE_TENANT_ID         -R "$GITHUB_REPO" -b "$TENANT_ID"
  gh variable set AZURE_SUBSCRIPTION_ID   -R "$GITHUB_REPO" -b "$SUBSCRIPTION_ID"
  gh variable set TFSTATE_RESOURCE_GROUP  -R "$GITHUB_REPO" -b "$STATE_RG"
  gh variable set TFSTATE_STORAGE_ACCOUNT -R "$GITHUB_REPO" -b "$STATE_SA"
  gh variable set NAME_SUFFIX             -R "$GITHUB_REPO" -b "$NAME_SUFFIX"
fi
