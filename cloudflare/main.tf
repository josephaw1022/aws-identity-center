# Vanity hostname for the Identity Center access portal.
#
# IAM Identity Center cannot serve a custom domain itself, so the hostname is a proxied
# CNAME to the AWS portal plus a Cloudflare redirect rule. (A bare, unproxied CNAME would
# fail TLS: the awsapps.com certificate does not cover this hostname.)
#
# Applied locally with CLOUDFLARE_API_TOKEN set (Zone DNS:Edit + Zone Rulesets:Edit).
terraform {
  required_version = ">= 1.10"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket       = "aws-identity-center-tfstate-407233961798"
    key          = "cloudflare/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "cloudflare" {}

data "cloudflare_zone" "this" {
  filter = {
    name = var.zone_name
  }
}

locals {
  hostname   = "${var.subdomain}.${var.zone_name}"
  portal_url = "https://${var.portal_host}/start"
}

resource "cloudflare_dns_record" "portal" {
  zone_id = data.cloudflare_zone.this.zone_id
  name    = local.hostname
  type    = "CNAME"
  content = var.portal_host
  ttl     = 1 # automatic (required when proxied)
  proxied = true
  comment = "Identity Center access portal vanity hostname (managed by Terraform)"
}

# Note: a zone has a single entrypoint ruleset per phase; if another redirect ruleset is
# ever added to this zone, merge its rules in here.
resource "cloudflare_ruleset" "portal_redirect" {
  zone_id     = data.cloudflare_zone.this.zone_id
  name        = "identity-center-portal-redirect"
  description = "Send ${local.hostname} to the AWS access portal"
  kind        = "zone"
  phase       = "http_request_dynamic_redirect"

  rules = [{
    action      = "redirect"
    description = "Redirect ${local.hostname} to the AWS access portal"
    enabled     = true
    expression  = "(http.host eq \"${local.hostname}\")"

    action_parameters = {
      from_value = {
        status_code           = 302
        preserve_query_string = false
        target_url = {
          value = local.portal_url
        }
      }
    }
  }]
}
