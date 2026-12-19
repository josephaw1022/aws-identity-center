variable "zone_name" {
  description = "Cloudflare zone that holds the vanity hostname."
  type        = string
  default     = "jwhiteaker22.com"
}

variable "subdomain" {
  description = "Subdomain that redirects to the access portal."
  type        = string
  default     = "aws-accounts"
}

variable "portal_host" {
  description = "Host of the AWS access portal (Identity Center dashboard > AWS access portal URLs)."
  type        = string
  default     = "d-906620a673.awsapps.com"
}
