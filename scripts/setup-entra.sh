#!/usr/bin/env bash
# Configures the Entra ID side of Identity Center sign-in. Run with `az login` as a
# Global Administrator and AWS credentials for the management account (Terraform state).
#
#   1. ensures the gallery app "AWS IAM Identity Center" exists in the tenant
#   2. sets each user's `mail` to their Identity Center username (guest UPNs never match)
#   3. applies entra/ (user assignments + NameID claims mapping policy)
#
# One step is console-only and cannot be scripted: AWS exposes no API to export its SAML
# metadata, so after first creating the app, download it from IAM Identity Center >
# Settings > Identity source > Actions > Edit identity source and upload the IdP metadata
# from the Entra app's SAML page (see README).
#
# Usage: scripts/setup-entra.sh
set -euo pipefail

TEMPLATE_ID="21ed01d2-ec13-4e9e-86c1-cd546719ebc4"   # AWS IAM Identity Center (successor to AWS SSO)
APP_NAME="AWS IAM Identity Center (successor to AWS Single Sign-On)"
# Entra user (UPN) => Identity Center username (what the NameID must equal)
declare -A USERS=(
  ["josephsims1_gmail.com#EXT#@josephsims1gmail.onmicrosoft.com"]="josephsims1@gmail.com"
  ["jwhiteaker@kubesoar.com"]="jwhiteaker@kubesoar.com"
)
cd "$(dirname "$0")/.."
log() { printf '==> %s\n' "$*"; }

az account show >/dev/null || { echo "run: az login" >&2; exit 1; }

sp=$(az ad sp list --display-name "$APP_NAME" --query '[0].id' -o tsv)
if [[ -z "$sp" ]]; then
  log "Creating gallery app from template"
  az rest --method post \
    --url "https://graph.microsoft.com/v1.0/applicationTemplates/${TEMPLATE_ID}/instantiate" \
    --headers Content-Type=application/json --body "{\"displayName\":\"${APP_NAME}\"}" >/dev/null
  sp=$(az ad sp list --display-name "$APP_NAME" --query '[0].id' -o tsv)
  echo "New app created: set entra/variables.tf service_principal_object_id = $sp, drop entra/imports.tf," >&2
  echo "and finish the SAML metadata exchange (README) before assigning users." >&2
else
  log "Gallery app present ($sp)"
fi

for upn in "${!USERS[@]}"; do
  mail="${USERS[$upn]}"
  current=$(az ad user show --id "$upn" --query mail -o tsv 2>/dev/null || true)
  if [[ "$current" != "$mail" ]]; then
    log "Setting mail for $upn -> $mail"
    az ad user update --id "$upn" --mail "$mail" 2>/dev/null \
      || az rest --method patch --url "https://graph.microsoft.com/v1.0/users/$(az ad user show --id "$upn" --query id -o tsv)" \
           --body "{\"mail\":\"$mail\"}"
  fi
done

log "terraform apply (entra/)"
terraform -chdir=entra init -input=false >/dev/null
terraform -chdir=entra apply -input=false
