#!/usr/bin/env bash
# Makes sure every account runs the latest version of every permission set.
#
# Terraform updates a permission set but does not push it to accounts again if an earlier
# provisioning attempt failed (the next plan shows no diff), which leaves sign-in broken
# with "No access". This finds outdated accounts, re-provisions them, waits, and exits
# non-zero if any account is still behind.
#
# Usage: scripts/sync-permission-sets.sh [--check]   (--check only reports, never changes)
set -euo pipefail
export AWS_PAGER=""
CHECK_ONLY=false; [[ "${1:-}" == "--check" ]] && CHECK_ONLY=true

INSTANCE_ARN="$(aws sso-admin list-instances --query 'Instances[0].InstanceArn' --output text)"

outdated() { # prints "permission-set-arn account-id" for every outdated pair
  local ps acct
  for ps in $(aws sso-admin list-permission-sets --instance-arn "$INSTANCE_ARN" --query 'PermissionSets[]' --output text); do
    for acct in $(aws sso-admin list-accounts-for-provisioned-permission-set --instance-arn "$INSTANCE_ARN" \
        --permission-set-arn "$ps" --provisioning-status LATEST_PERMISSION_SET_NOT_PROVISIONED \
        --query 'AccountIds[]' --output text); do
      echo "$ps $acct"
    done
  done
}

pending="$(outdated)"
if [[ -z "$pending" ]]; then
  echo "All permission sets are up to date in every account."
  exit 0
fi

echo "Outdated permission sets:"; echo "$pending" | sed 's#arn:aws:sso:::permissionSet/[^/]*/##'
$CHECK_ONLY && exit 1

while read -r ps _; do echo "$ps"; done <<<"$pending" | sort -u | while read -r ps; do
  echo "Provisioning ${ps##*/}"
  req="$(aws sso-admin provision-permission-set --instance-arn "$INSTANCE_ARN" --permission-set-arn "$ps" \
    --target-type ALL_PROVISIONED_ACCOUNTS --query 'PermissionSetProvisioningStatus.RequestId' --output text)"
  for _ in $(seq 1 60); do
    status="$(aws sso-admin describe-permission-set-provisioning-status --instance-arn "$INSTANCE_ARN" \
      --provision-permission-set-request-id "$req" --query 'PermissionSetProvisioningStatus.[Status,FailureReason]' --output text)"
    case "$status" in
      SUCCEEDED*) break ;;
      FAILED*) echo "Provisioning failed: $status" >&2; exit 1 ;;
    esac
    sleep 5
  done
done

remaining="$(outdated)"
if [[ -n "$remaining" ]]; then
  echo "Still outdated after provisioning:" >&2; echo "$remaining" >&2
  exit 1
fi
echo "All permission sets are up to date in every account."
