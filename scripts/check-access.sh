#!/usr/bin/env bash
# Checks that the signed-in account can deploy the lab:
# roles on the resource group / subscription and registered resource providers.
#   ./scripts/check-access.sh [resource-group]
set -uo pipefail

RG="${1:-Ethical-Hacking-Project}"
SUB_ID="$(az account show --query id -o tsv)"
# Object id of the signed-in user, read from the ARM access token (no Microsoft
# Graph call, which conditional access in the school tenant may challenge).
ME="$(az account get-access-token --query accessToken -o tsv | python3 -c '
import sys, json, base64
p = sys.stdin.read().strip().split(".")[1]
print(json.loads(base64.urlsafe_b64decode(p + "=" * (-len(p) % 4)))["oid"])')"
ok=1

echo "Subscription: $(az account show --query name -o tsv)"
echo "Resource group: $RG"
echo

roles="$(az role assignment list --assignee "$ME" --all --include-inherited 2>/dev/null \
  --query "[].{role:roleDefinitionName, scope:scope}" -o tsv)"
echo "Your role assignments:"
echo "$roles" | sed 's/^/   /'
echo

if echo "$roles" | grep -qE "^(Owner)[[:space:]]+(/subscriptions/$SUB_ID(/resourceGroups/$RG)?|/)$"; then
  echo "[ok]   Owner on the resource group (role assignments and custom roles possible)"
else
  echo "[FAIL] Owner on the resource group is missing -> run scripts/owner-prereqs.sh as subscription owner"
  ok=0
fi

if echo "$roles" | grep -qE "^(Reader|Contributor|Owner)[[:space:]]+(/subscriptions/$SUB_ID|/)$"; then
  echo "[ok]   Read access on the subscription (Prowler)"
else
  echo "[warn] No read access on the subscription: audit tools will report partial results"
fi

echo
for ns in Microsoft.Compute Microsoft.Network Microsoft.Storage Microsoft.KeyVault \
          Microsoft.ManagedIdentity Microsoft.OperationalInsights Microsoft.Insights \
          Microsoft.AlertsManagement Microsoft.DevTestLab Microsoft.Consumption Microsoft.Sql; do
  state="$(az provider show --namespace "$ns" --query registrationState -o tsv 2>/dev/null)"
  if [[ "$state" == "Registered" ]]; then
    echo "[ok]   $ns"
  else
    echo "[FAIL] $ns is ${state:-unknown} -> must be registered by the subscription owner"
    ok=0
  fi
done

echo
if [[ $ok -eq 1 ]]; then echo "Ready to deploy."; else echo "Not ready: see FAIL lines above."; exit 1; fi
