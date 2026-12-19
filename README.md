# aws-identity-center

Terraform for IAM Identity Center in the management account (`407233961798`): permission sets and user-to-account assignments. Sign-in is handled by **Entra ID** (SAML), and users are provisioned into Identity Center from Entra (SCIM), so users are looked up here, never created.

## Seeing your accounts

Open the access portal (`https://d-906620a673.awsapps.com/start`, also under *IAM Identity Center > Dashboard*), sign in with Entra, and every account and permission set assigned to you is listed. From the CLI:

```bash
scripts/sso-profiles.sh https://d-906620a673.awsapps.com/start
```

That logs in and writes an AWS CLI profile for every account/role you can use.

## Changing access

Edit `terraform/terraform.tfvars` (`permission_sets`, `user_assignments`). Pull requests run `plan`, pushes to `main` run `apply`. User names are the Entra UPNs as they appear in Identity Center.

## Pipeline auth

Run `scripts/bootstrap-aws.sh` (with management-account credentials) to create or update the state bucket, OIDC provider and both roles. It is safe to re-run.


GitHub Actions assumes `github-actions-aws-identity-center-plan` (pull requests and `main`, read-only plus state) or `github-actions-aws-identity-center-apply` (`main` only) over OIDC. State is in `aws-identity-center-tfstate-407233961798`.

## Entra ID side

The enterprise app `AWS IAM Identity Center (successor to AWS Single Sign-On)` (`d4de7cb6-1160-4806-871f-938226ff94d9`) is configured for SAML SSO and users are assigned to it directly. The tenant has no Entra P1 license, so group assignment and automatic provisioning are unavailable; add a new user to the app and Identity Center by hand.
