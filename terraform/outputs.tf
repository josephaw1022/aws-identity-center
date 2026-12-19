output "access_portal" {
  description = "Where users sign in (via Entra ID) to see every account and role they can use."
  value       = "Open the AWS access portal URL shown in IAM Identity Center > Settings (https://<alias>.awsapps.com/start)."
}

output "accounts" {
  value = local.accounts
}

output "permission_sets" {
  value = { for k, v in aws_ssoadmin_permission_set.this : k => v.arn }
}
