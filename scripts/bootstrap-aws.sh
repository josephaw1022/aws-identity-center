#!/usr/bin/env bash
# Creates (or updates) the AWS resources GitHub Actions needs, in the management account:
#   - S3 bucket for Terraform state
#   - GitHub OIDC identity provider
#   - github-actions-aws-identity-center-plan   (pull requests + main: read-only + state)
#   - github-actions-aws-identity-center-apply  (main only: can change Identity Center)
# Safe to re-run; run it with credentials for the management account.
#
# Usage: scripts/bootstrap-aws.sh [owner/repo]   (default: the current gh repo)
set -euo pipefail
export AWS_PAGER=""

REPO="${1:-$(gh repo view --json nameWithOwner -q .nameWithOwner)}"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
REGION="us-east-1"
BUCKET="aws-identity-center-tfstate-${ACCOUNT_ID}"
PLAN_ROLE="github-actions-aws-identity-center-plan"
APPLY_ROLE="github-actions-aws-identity-center-apply"
OIDC_URL="token.actions.githubusercontent.com"
OIDC_ARN="arn:aws:iam::${ACCOUNT_ID}:oidc-provider/${OIDC_URL}"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

log() { printf '==> %s\n' "$*"; }

[[ "$(aws organizations describe-organization --query Organization.MasterAccountId --output text)" == "$ACCOUNT_ID" ]] \
  || { echo "Run this against the organization management account." >&2; exit 1; }

# Repos can use immutable OIDC subjects (owner/repo IDs); read whichever form this repo uses.
SUB_PREFIX="$(gh api "repos/${REPO}/actions/oidc/customization/sub" -q '.sub_claim_prefix // empty' 2>/dev/null || true)"
SUB_PREFIX="${SUB_PREFIX:-repo:${REPO}}"
log "Subject prefix: ${SUB_PREFIX}"

log "State bucket ${BUCKET}"
if ! aws s3api head-bucket --bucket "$BUCKET" >/dev/null 2>&1; then
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" >/dev/null
fi
aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket "$BUCKET" --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'

log "GitHub OIDC provider"
if ! aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$OIDC_ARN" >/dev/null 2>&1; then
  aws iam create-open-id-connect-provider --url "https://${OIDC_URL}" --client-id-list sts.amazonaws.com \
    --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1 >/dev/null
fi

trust_policy() { # $1 = JSON list of allowed subjects
  cat <<JSON
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Federated":"${OIDC_ARN}"},"Action":"sts:AssumeRoleWithWebIdentity","Condition":{"StringEquals":{"${OIDC_URL}:aud":"sts.amazonaws.com"},"StringLike":{"${OIDC_URL}:sub":$1}}}]}
JSON
}

ensure_role() { # $1 name, $2 trust file
  if aws iam get-role --role-name "$1" >/dev/null 2>&1; then
    aws iam update-assume-role-policy --role-name "$1" --policy-document "file://$2"
  else
    aws iam create-role --role-name "$1" --assume-role-policy-document "file://$2" >/dev/null
  fi
}

cat > "$TMP/state.json" <<JSON
{"Version":"2012-10-17","Statement":[{"Sid":"State","Effect":"Allow","Action":["s3:ListBucket","s3:GetObject","s3:PutObject","s3:DeleteObject"],"Resource":["arn:aws:s3:::${BUCKET}","arn:aws:s3:::${BUCKET}/*"]}]}
JSON

cat > "$TMP/read.json" <<'JSON'
{"Version":"2012-10-17","Statement":[{"Sid":"ReadIdentityCenter","Effect":"Allow","Action":["sso:Describe*","sso:Get*","sso:List*","identitystore:Describe*","identitystore:List*","identitystore:Get*","organizations:Describe*","organizations:List*","iam:GetRole","iam:ListAttachedRolePolicies","iam:GetPolicy"],"Resource":"*"}]}
JSON

cat > "$TMP/write.json" <<'JSON'
{"Version":"2012-10-17","Statement":[
{"Sid":"ManageIdentityCenter","Effect":"Allow","Action":["sso:CreatePermissionSet","sso:UpdatePermissionSet","sso:DeletePermissionSet","sso:ProvisionPermissionSet","sso:AttachManagedPolicyToPermissionSet","sso:DetachManagedPolicyFromPermissionSet","sso:PutInlinePolicyToPermissionSet","sso:DeleteInlinePolicyFromPermissionSet","sso:CreateAccountAssignment","sso:DeleteAccountAssignment","sso:TagResource","sso:UntagResource"],"Resource":"*"},
{"Sid":"SsoServiceLinkedRole","Effect":"Allow","Action":["iam:CreateServiceLinkedRole","iam:AttachRolePolicy","iam:PutRolePolicy","iam:UpdateRoleDescription"],"Resource":"arn:aws:iam::*:role/aws-service-role/sso.amazonaws.com/*"},
{"Sid":"ManageReservedSsoRoles","Effect":"Allow","Action":["iam:CreateRole","iam:UpdateRole","iam:DeleteRole","iam:GetRole","iam:UpdateAssumeRolePolicy","iam:AttachRolePolicy","iam:DetachRolePolicy","iam:PutRolePolicy","iam:DeleteRolePolicy","iam:GetRolePolicy","iam:ListRolePolicies","iam:ListAttachedRolePolicies","iam:TagRole","iam:UntagRole","iam:ListRoleTags"],"Resource":"arn:aws:iam::*:role/aws-reserved/sso.amazonaws.com/*"},
{"Sid":"SamlProviders","Effect":"Allow","Action":["iam:CreateSAMLProvider","iam:UpdateSAMLProvider","iam:GetSAMLProvider","iam:ListSAMLProviders"],"Resource":"*"}]}
JSON

log "Role ${PLAN_ROLE}"
trust_policy "[\"${SUB_PREFIX}:pull_request\",\"${SUB_PREFIX}:ref:refs/heads/main\"]" > "$TMP/trust-plan.json"
ensure_role "$PLAN_ROLE" "$TMP/trust-plan.json"
aws iam put-role-policy --role-name "$PLAN_ROLE" --policy-name state --policy-document "file://$TMP/state.json"
aws iam put-role-policy --role-name "$PLAN_ROLE" --policy-name read-identity-center --policy-document "file://$TMP/read.json"

log "Role ${APPLY_ROLE}"
trust_policy "[\"${SUB_PREFIX}:ref:refs/heads/main\"]" > "$TMP/trust-apply.json"
ensure_role "$APPLY_ROLE" "$TMP/trust-apply.json"
aws iam put-role-policy --role-name "$APPLY_ROLE" --policy-name state --policy-document "file://$TMP/state.json"
aws iam put-role-policy --role-name "$APPLY_ROLE" --policy-name read-identity-center --policy-document "file://$TMP/read.json"
aws iam put-role-policy --role-name "$APPLY_ROLE" --policy-name write-identity-center --policy-document "file://$TMP/write.json"
aws iam delete-role-policy --role-name "$APPLY_ROLE" --policy-name manage-reserved-sso-roles 2>/dev/null || true

echo
log "Done. Workflow role ARNs:"
echo "  arn:aws:iam::${ACCOUNT_ID}:role/${PLAN_ROLE}"
echo "  arn:aws:iam::${ACCOUNT_ID}:role/${APPLY_ROLE}"
