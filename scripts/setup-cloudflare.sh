#!/usr/bin/env bash
# Creates the vanity hostname for the Identity Center access portal in Cloudflare
# (proxied CNAME + redirect rule, see cloudflare/main.tf).
#
# Needs CLOUDFLARE_API_TOKEN (Zone DNS:Edit and Zone Rulesets:Edit on the zone) and AWS
# credentials for the management account (Terraform state).
#
# Usage: scripts/setup-cloudflare.sh [--auto-approve]
set -euo pipefail
cd "$(dirname "$0")/.."
log() { printf '==> %s\n' "$*"; }

: "${CLOUDFLARE_API_TOKEN:?set CLOUDFLARE_API_TOKEN}"

ZONE="$(terraform -chdir=cloudflare console <<<'var.zone_name' 2>/dev/null | tr -d '"' || true)"
ZONE="${ZONE:-jwhiteaker22.com}"
curl -fsS -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
  "https://api.cloudflare.com/client/v4/zones?name=${ZONE}" \
  | python3 -c 'import sys,json; r=json.load(sys.stdin)["result"]; sys.exit(0 if r else "zone not found or token lacks access")'

log "terraform apply (cloudflare/)"
terraform -chdir=cloudflare init -input=false >/dev/null
if [[ "${1:-}" == "--auto-approve" ]]; then
  terraform -chdir=cloudflare apply -input=false -auto-approve
else
  terraform -chdir=cloudflare apply -input=false
fi

URL="$(terraform -chdir=cloudflare output -raw vanity_url)"
log "Checking $URL"
for _ in 1 2 3 4 5 6; do
  loc="$(curl -sS -o /dev/null -w '%{http_code} %{redirect_url}' "$URL" || true)"
  [[ "$loc" == 30* ]] && break
  sleep 5
done
echo "$URL -> $loc"
