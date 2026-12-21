#!/usr/bin/env bash
# Automated configuration audit of the lab with Prowler (Azure provider).
# Scope: the lab resource group only (--azure-resource-group) plus the
# subscription-level settings Prowler checks (Defender, activity log, RBAC).
# The "entra" service is EXCLUDED: the school's Entra ID directory is out of
# scope, and those checks would enumerate every user of the school tenant
# (tens of thousands of other people's accounts) whatever the resource-group filter.
#
#   ./scripts/audit-prowler.sh            mode read from Terraform (vulnerable/hardened)
#   ./scripts/audit-prowler.sh hardened   force the label
#
# scripts/prowler-config.yaml    Prowler defaults + our approved VM size
# scripts/prowler-mutelist.yaml  findings we cannot fix (subscription-level or
#                                paid services), shown as MUTED, each with its reason
#
# Output: reports/<mode>/prowler/<timestamp>/
#   prowler-*.csv / .ocsf.json / .html     all findings (PASS + FAIL)
#   compliance/*.csv                       CIS Azure 4.0 and MITRE ATT&CK mappings
#   prowler.log                            run log
#   summary.md                             FAIL findings table (scripts/prowler-summary.py)
set -euo pipefail
cd "$(dirname "$0")/.."

command -v prowler >/dev/null || { echo "prowler not found: brew install prowler"; exit 1; }

MODE="${1:-$(terraform -chdir=terraform output -raw security_mode)}"
RG="$(terraform -chdir=terraform output -raw resource_group_name 2>/dev/null || echo Ethical-Hacking-Project)"
SUB_ID="$(az account show --query id -o tsv)"
STAMP="$(date +%Y%m%d-%H%M%S)"
OUT="reports/$MODE/prowler/$STAMP"
mkdir -p "$OUT"

echo "Prowler $(prowler --version | head -1 | awk '{print $2}') · mode=$MODE · rg=$RG"
echo "Output: $OUT"

# Exit code 3 only means "some checks failed", which is expected here.
prowler azure \
  --az-cli-auth \
  --subscription-id "$SUB_ID" \
  --azure-resource-group "$RG" \
  --excluded-service entra \
  --config-file scripts/prowler-config.yaml \
  --mutelist-file scripts/prowler-mutelist.yaml \
  --output-formats csv json-ocsf html \
  --output-directory "$OUT" \
  --output-filename "prowler-$MODE" \
  --log-file "$OUT/prowler.log" --log-level WARNING \
  --ignore-exit-code-3 --no-banner --no-color

# Compliance reports. Prowler only writes them for a full run, which we don't
# do (entra excluded), so each framework gets its own --compliance pass.
for FW in cis_4.0_azure mitre_attack_azure; do
  echo "Compliance pass: $FW"
  prowler azure --az-cli-auth --subscription-id "$SUB_ID" \
    --azure-resource-group "$RG" --excluded-service entra \
    --config-file scripts/prowler-config.yaml --mutelist-file scripts/prowler-mutelist.yaml \
    --compliance "$FW" --output-formats csv \
    --output-directory "$OUT/.compliance-$FW" --output-filename "prowler-$MODE" \
    --log-level CRITICAL --ignore-exit-code-3 --no-banner --no-color >/dev/null
  mkdir -p "$OUT/compliance"
  mv "$OUT/.compliance-$FW/compliance/"*.csv "$OUT/compliance/"
  rm -rf "$OUT/.compliance-$FW"
done

python3 scripts/prowler-summary.py "$OUT/prowler-$MODE.ocsf.json" "$MODE" "$OUT/compliance" > "$OUT/summary.md"
ln -sfn "$STAMP" "reports/$MODE/prowler/latest"
# Guard: no finding may come from the Entra directory.
if grep -q ';entra;' "$OUT/prowler-$MODE.csv"; then echo "WARNING: Entra findings present, check scope" >&2; fi
echo "Summary: $OUT/summary.md"
