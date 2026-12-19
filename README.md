# aws-identity-center

Terraform for IAM Identity Center in the management account (`407233961798`): permission sets and user-to-account assignments. Sign-in is handled by **Entra ID** (SAML), and users are provisioned into Identity Center from Entra (SCIM), so users are looked up here, never created.

## Seeing your accounts

Open the access portal (`https://d-906620a673.awsapps.com/start`, also under *IAM Identity Center > Dashboard*), sign in with Entra, and every account and permission set assigned to you is listed. From the CLI:

```bash
scripts/sso-profiles.sh https://d-906620a673.awsapps.com/start
```

That logs in and writes an AWS CLI profile for every account/role you can use.

## Vanity URL

`https://sso.jwhiteaker22.com` redirects to the access portal. Identity Center can't serve a custom domain itself, so `cloudflare/` (Terraform, `cloudflare` provider) creates a proxied CNAME to `d-906620a673.awsapps.com` plus a Cloudflare redirect rule; a bare CNAME would fail TLS because the awsapps.com certificate doesn't cover the hostname. Apply it locally with `scripts/setup-cloudflare.sh` (needs `CLOUDFLARE_API_TOKEN`). It only changes the URL you type: sign-in, SAML and the CLI's `sso_start_url` still use the AWS domain.

## Changing access

Edit `terraform/terraform.tfvars` (`permission_sets`, `user_assignments`). Pull requests run `plan`, pushes to `main` run `apply`. User names are the Entra UPNs as they appear in Identity Center.

## Pipeline auth

Run `scripts/bootstrap-aws.sh` (with management-account credentials) to create or update the state bucket, OIDC provider and both roles. It is safe to re-run.


GitHub Actions assumes `github-actions-aws-identity-center-plan` (pull requests and `main`, read-only plus state) or `github-actions-aws-identity-center-apply` (`main` only) over OIDC. State is in `aws-identity-center-tfstate-407233961798`.

## Entra ID side

Code lives in `entra/` (Terraform, `azuread` provider) and `scripts/setup-entra.sh`. It is applied locally with `az login` as a Global Administrator, not from CI, so the pipeline never holds Entra admin rights.

- `entra/` manages the user assignments on the enterprise app and the claims mapping policy that sends each user's `mail` as the SAML NameID. Guest UPNs (`name_gmail.com#EXT#@tenant`) never match an Identity Center username, so the NameID must be the mail address.
- `scripts/setup-entra.sh` creates the gallery app if it is missing, sets each user's `mail` to their Identity Center username, and runs `terraform apply` in `entra/`.

The enterprise app is `AWS IAM Identity Center (successor to AWS Single Sign-On)` (`d4de7cb6-1160-4806-871f-938226ff94d9`, SAML SSO).

**Console-only step (first-time setup only):** AWS has no API for its SAML metadata. In IAM Identity Center > Settings > Identity source > Actions > Edit identity source, download the service provider metadata and upload it in the Entra app under Single sign-on > Basic SAML Configuration; then upload the Entra IdP metadata back into AWS.

The tenant has no Entra P1 license, so group assignment and automatic SCIM provisioning are unavailable; users are assigned directly and a new user must also be added to Identity Center by hand.
