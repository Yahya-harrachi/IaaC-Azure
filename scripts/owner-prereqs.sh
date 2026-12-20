#!/usr/bin/env bash
# One-time setup, to be run by the SUBSCRIPTION OWNER (not the student).
#
#   ./scripts/owner-prereqs.sh <student-upn> <subscription-id> [resource-group]
#
# It does three things the student cannot do with "Contributor on the RG":
#   1. registers the resource providers the lab uses (subscription-level action)
#   2. grants Owner on the lab resource group (needed for role assignments / custom roles)
#   3. grants Reader on the subscription (needed by Prowler)
set -euo pipefail

STUDENT_UPN="${1:?usage: $0 <student-upn> <subscription-id> [resource-group]}"
SUBSCRIPTION_ID="${2:?usage: $0 <student-upn> <subscription-id> [resource-group]}"
RG="${3:-Ethical-Hacking-Project}"

PROVIDERS=(
  Microsoft.Compute
  Microsoft.Network
  Microsoft.Storage
  Microsoft.KeyVault
  Microsoft.ManagedIdentity
  Microsoft.OperationalInsights
  Microsoft.Insights
  Microsoft.AlertsManagement
  Microsoft.DevTestLab
  Microsoft.Consumption
  Microsoft.Sql
)

az account set --subscription "$SUBSCRIPTION_ID"

echo "== 1/3 Registering resource providers"
for ns in "${PROVIDERS[@]}"; do
  az provider register --namespace "$ns" --output none
  echo "   requested: $ns"
done

echo "== 2/3 Granting roles to $STUDENT_UPN"
STUDENT_ID="$(az ad user show --id "$STUDENT_UPN" --query id -o tsv)"
az role assignment create \
  --assignee-object-id "$STUDENT_ID" --assignee-principal-type User \
  --role "Owner" \
  --scope "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/$RG" --output none
echo "   Owner on resource group $RG"
az role assignment create \
  --assignee-object-id "$STUDENT_ID" --assignee-principal-type User \
  --role "Reader" \
  --scope "/subscriptions/$SUBSCRIPTION_ID" --output none
echo "   Reader on subscription"

echo "== 3/3 Waiting for provider registration (can take a few minutes)"
for ns in "${PROVIDERS[@]}"; do
  until [[ "$(az provider show --namespace "$ns" --query registrationState -o tsv)" == "Registered" ]]; do
    sleep 10
  done
  echo "   registered: $ns"
done

echo "Done. The student can now run: make check && make deploy"
