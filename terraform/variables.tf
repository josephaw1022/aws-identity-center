variable "permission_sets" {
  description = "Permission sets to define in IAM Identity Center, each backed by one AWS managed policy."
  type = map(object({
    description        = string
    managed_policy_arn = string
    session_duration   = optional(string, "PT8H")
  }))
}

variable "user_assignments" {
  description = "Identity Center user name (Entra UPN synced via SCIM) => permission sets and account names (use [\"*\"] for every active org account)."
  type = map(object({
    permission_sets = list(string)
    accounts        = list(string)
  }))
}
