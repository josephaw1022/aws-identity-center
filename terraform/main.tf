terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "aws-identity-center-tfstate-407233961798"
    key          = "aws-identity-center/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Project   = "aws-identity-center"
      ManagedBy = "terraform"
    }
  }
}

data "aws_ssoadmin_instances" "this" {}

data "aws_organizations_organization" "this" {}

locals {
  instance_arn      = tolist(data.aws_ssoadmin_instances.this.arns)[0]
  identity_store_id = tolist(data.aws_ssoadmin_instances.this.identity_store_ids)[0]

  accounts = {
    for a in data.aws_organizations_organization.this.accounts : a.name => a.id
    if a.status == "ACTIVE"
  }

  # Flattened "user x permission set x account" assignments.
  user_assignments = merge([
    for user, grants in var.user_assignments : {
      for pair in setproduct(grants.permission_sets, contains(grants.accounts, "*") ? keys(local.accounts) : grants.accounts) :
      "${user}|${pair[0]}|${pair[1]}" => {
        user           = user
        permission_set = pair[0]
        account_id     = local.accounts[pair[1]]
      }
    }
  ]...)
}

resource "aws_ssoadmin_permission_set" "this" {
  for_each = var.permission_sets

  name             = each.key
  description      = each.value.description
  instance_arn     = local.instance_arn
  session_duration = each.value.session_duration
}

resource "aws_ssoadmin_managed_policy_attachment" "this" {
  for_each = var.permission_sets

  instance_arn       = local.instance_arn
  managed_policy_arn = each.value.managed_policy_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.key].arn
}

# Users are provisioned from Entra ID (SCIM), so they are looked up, never created here.
data "aws_identitystore_user" "this" {
  for_each          = var.user_assignments
  identity_store_id = local.identity_store_id

  alternate_identifier {
    unique_attribute {
      attribute_path  = "UserName"
      attribute_value = each.key
    }
  }
}

resource "aws_ssoadmin_account_assignment" "user" {
  for_each = local.user_assignments

  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.this[each.value.permission_set].arn
  principal_id       = data.aws_identitystore_user.this[each.value.user].user_id
  principal_type     = "USER"
  target_id          = each.value.account_id
  target_type        = "AWS_ACCOUNT"
}
