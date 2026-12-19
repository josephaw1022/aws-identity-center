#!/usr/bin/env bash
# Signs in through the Identity Center access portal (Entra ID login) and writes an
# AWS CLI profile for every account/role you can use, then prints them.
#
# Usage: scripts/sso-profiles.sh https://<alias>.awsapps.com/start
set -euo pipefail

START_URL="${1:-${SSO_START_URL:-https://d-906620a673.awsapps.com/start}}"
[[ -n "$START_URL" ]] || { echo "usage: $0 <sso-start-url>" >&2; exit 1; }
REGION="us-east-1"
SESSION="homelab"
CONFIG="$HOME/.aws/config"
export AWS_PAGER=""

mkdir -p "$HOME/.aws"; touch "$CONFIG"
if ! grep -q "^\[sso-session $SESSION\]" "$CONFIG"; then
  printf '\n[sso-session %s]\nsso_start_url = %s\nsso_region = %s\nsso_registration_scopes = sso:account:access\n' \
    "$SESSION" "$START_URL" "$REGION" >> "$CONFIG"
fi

aws sso login --sso-session "$SESSION"

TOKEN=$(python3 - <<PY
import glob, json, os
best = None
for f in glob.glob(os.path.expanduser("~/.aws/sso/cache/*.json")):
    d = json.load(open(f))
    if d.get("accessToken") and d.get("startUrl", "").rstrip("/#") == "$START_URL".rstrip("/#"):
        if best is None or d["expiresAt"] > best["expiresAt"]:
            best = d
print(best["accessToken"])
PY
)

printf '\n%-14s %-30s %s\n' ACCOUNT NAME ROLE
while IFS=$'\t' read -r id name; do
  for role in $(aws sso list-account-roles --access-token "$TOKEN" --region "$REGION" --account-id "$id" --query 'roleList[].roleName' --output text); do
    printf '%-14s %-30s %s\n' "$id" "$name" "$role"
    profile="$(echo "$name" | tr '[:upper:] _' '[:lower:]--')-$(echo "$role" | tr '[:upper:]' '[:lower:]')"
    if ! grep -q "^\[profile $profile\]" "$CONFIG"; then
      printf '\n[profile %s]\nsso_session = %s\nsso_account_id = %s\nsso_role_name = %s\nregion = %s\n' \
        "$profile" "$SESSION" "$id" "$role" "$REGION" >> "$CONFIG"
    fi
  done
done < <(aws sso list-accounts --access-token "$TOKEN" --region "$REGION" --query 'accountList[].[accountId,accountName]' --output text)

echo; echo "Use a profile with: aws --profile <name> sts get-caller-identity"
