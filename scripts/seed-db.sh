#!/usr/bin/env bash
# Seeds the lab database appdb (tables + fictional rows + database user for id-web).
# Signs in with your Azure CLI account, which Terraform made the Entra admin of the
# SQL server, so it works in both modes (hardened mode allows Entra sign-in only).
#   ./scripts/seed-db.sh          (after make deploy)
# Needs go-sqlcmd: brew install sqlcmd
set -euo pipefail
cd "$(dirname "$0")/.."

command -v sqlcmd >/dev/null || { echo "sqlcmd not found: brew install sqlcmd"; exit 1; }

TF="terraform -chdir=terraform"
SERVER="$($TF output -raw sql_server_fqdn)"
DB="$($TF output -raw sql_database_name)"
ID_WEB_CLIENT_ID="$($TF output -json identities | python3 -c 'import sys,json; print(json.load(sys.stdin)["id_web"]["client_id"])')"

echo "Seeding $DB on $SERVER (the free-offer database may take up to a minute to resume)..."
# ActiveDirectoryDefault ends up using the Azure CLI sign-in (az login).
# A paused database answers error 40613 while it resumes: retry for ~2 minutes.
for attempt in 1 2 3 4 5 6; do
  if sqlcmd -S "$SERVER" -d "$DB" --authentication-method ActiveDirectoryDefault \
       -l 120 -b -v ID_WEB_CLIENT_ID="$ID_WEB_CLIENT_ID" \
       -i scripts/sql/seed-appdb.sql; then
    exit 0
  fi
  echo "attempt $attempt failed (database resuming?), retrying in 20 s..."
  sleep 20
done
echo "Seeding failed." >&2
exit 1
