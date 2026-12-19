# aws-identity-center

IAM Identity Center for the homelab AWS organization (management account `407233961798`), managed as code. Users sign in with Entra ID and reach every account they're assigned from `https://aws-accounts.jwhiteaker22.com` (redirects to `https://d-906620a673.awsapps.com/start`).

| Path | What it does | Applied by |
| --- | --- | --- |
| `terraform/` | Permission sets and user-to-account assignments | GitHub Actions |
| `entra/` | Entra app user assignments and the NameID claims policy | you, locally |
| `cloudflare/` | `aws-accounts.jwhiteaker22.com` redirect to the portal | you, locally |
| `scripts/` | Bootstrap and setup helpers | you, locally |

Entra and Cloudflare are applied locally so CI never holds Entra admin rights or a Cloudflare token.

## Prerequisites

`aws` (management account credentials), `az` (`az login` as Global Administrator), `gh`, Terraform >= 1.10, and `CLOUDFLARE_API_TOKEN` (Zone DNS:Edit and Zone Rulesets:Edit).

## Setup, in order

### 1. AWS pipeline

```bash
scripts/bootstrap-aws.sh
```

Creates the Terraform state bucket, the GitHub OIDC provider and two roles: `github-actions-aws-identity-center-plan` (pull requests and `main`, read-only) and `-apply` (`main` only). Re-runnable. After that, pull requests run `plan` and pushes to `main` run `apply`.

### 2. Entra ID

```bash
scripts/setup-entra.sh
```

Creates the gallery app *AWS IAM Identity Center (successor to AWS Single Sign-On)* if it's missing, sets each user's `mail` to their Identity Center username, and applies `entra/`. Edit the users in `entra/variables.tf` and the map in the script.

Why `mail`: guest UPNs look like `name_gmail.com#EXT#@tenant.onmicrosoft.com` and never match an Identity Center username, so `entra/` sends `mail` as the SAML NameID.

**First-time only, console steps** (AWS has no API for SAML metadata, I checked the CLI and current SDK models):

1. AWS: IAM Identity Center > Settings > Identity source > Actions > Change identity source > External identity provider. Download the service provider metadata.
2. Entra: the app > Single sign-on > SAML > upload that metadata, then download the *Federation Metadata XML*.
3. AWS: upload that XML as the IdP metadata and finish.
4. Entra: add each user under Users and groups (done by `entra/` afterwards).

Switching the identity source deletes users created in the Identity Center directory, so do it before assigning access. The tenant has no Entra P1, so there is no group assignment or SCIM sync: add new users to the Entra app and to Identity Center by hand.

### 3. Vanity URL

```bash
scripts/setup-cloudflare.sh
```

Applies `cloudflare/`: a proxied CNAME `aws-accounts` -> `d-906620a673.awsapps.com` and a 302 redirect rule to the portal. A bare CNAME would fail TLS, since the awsapps.com certificate doesn't cover your hostname. This only changes the URL you type; SAML and the CLI still use the AWS domain. Cloudflare allows one redirect ruleset per zone, so add future redirects to `cloudflare/main.tf`.

To change the subdomain or zone, edit `cloudflare/variables.tf`.

## Day to day

- **Change access:** edit `terraform/terraform.tfvars` (`permission_sets`, `user_assignments`; user names are the Identity Center usernames) and open a pull request.
- **See your accounts:** open the portal, or run `scripts/sso-profiles.sh` to write an AWS CLI profile for every account and role you can use.
- **"No access" when opening an account:** the account is running an outdated permission set (Terraform won't re-push one after a failed provisioning). The pipeline now runs `scripts/sync-permission-sets.sh` after every apply, which re-provisions outdated accounts and fails if any remain. Run it by hand if needed; `--check` only reports.
