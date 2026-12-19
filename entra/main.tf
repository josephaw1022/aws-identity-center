# Entra ID side of the Identity Center sign-in. Applied locally (`az login` as a
# Global Administrator), not from CI, so the pipeline never holds Entra admin rights.
terraform {
  required_version = ">= 1.10"

  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
  }

  backend "s3" {
    bucket       = "aws-identity-center-tfstate-407233961798"
    key          = "entra/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "azuread" {
  tenant_id = var.tenant_id
}

# The gallery app "AWS IAM Identity Center (successor to AWS Single Sign-On)" is created
# from the Entra gallery and its SAML metadata is exchanged with AWS by
# scripts/setup-entra.sh; Terraform adopts the resulting service principal.
data "azuread_service_principal" "aws" {
  object_id = var.service_principal_object_id
}

data "azuread_user" "this" {
  for_each            = toset(var.users)
  user_principal_name = each.key
}

# Direct user assignment (group assignment needs Entra ID P1).
resource "azuread_app_role_assignment" "user" {
  for_each = data.azuread_user.this

  app_role_id         = "8774f594-1d59-4279-b9d9-59ef09a23530" # "User"
  principal_object_id = each.value.object_id
  resource_object_id  = data.azuread_service_principal.aws.object_id
}

# Identity Center matches users by username, which is the user's mail address.
# Guest UPNs (name_gmail.com#EXT#@tenant) never match, so send `mail` as the NameID.
resource "azuread_claims_mapping_policy" "nameid_mail" {
  display_name = "aws-identity-center-nameid-mail"

  definition = [
    jsonencode({
      ClaimsMappingPolicy = {
        Version              = 1
        IncludeBasicClaimSet = "true"
        ClaimsSchema = [{
          Source        = "user"
          ID            = "mail"
          SamlClaimType = "http://schemas.xmlsoap.org/ws/2005/05/identity/claims/nameidentifier"
        }]
      }
    })
  ]
}

resource "azuread_service_principal_claims_mapping_policy_assignment" "nameid_mail" {
  service_principal_id     = data.azuread_service_principal.aws.id
  claims_mapping_policy_id = azuread_claims_mapping_policy.nameid_mail.id
}
