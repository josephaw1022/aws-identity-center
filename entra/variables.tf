variable "tenant_id" {
  description = "Entra tenant ID."
  type        = string
  default     = "cbba7299-bd72-49e3-9abf-7d88aaf531c3"
}

variable "service_principal_object_id" {
  description = "Object ID of the AWS IAM Identity Center enterprise application."
  type        = string
  default     = "d65ddfc7-ad1d-4802-b04f-77855434e8e0"
}

variable "users" {
  description = "Entra UPNs that may sign in to AWS."
  type        = list(string)
  default = [
    "josephsims1_gmail.com#EXT#@josephsims1gmail.onmicrosoft.com",
    "jwhiteaker@kubesoar.com",
  ]
}
