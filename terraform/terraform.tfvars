permission_sets = {
  AdministratorAccess = {
    description        = "Provides AWS full access permissions."
    managed_policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
    session_duration   = "PT1H"
  }
  PowerUserAccess = {
    description        = "Full access except IAM and Organizations management."
    managed_policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
  }
  ReadOnlyAccess = {
    description        = "Read-only access to all AWS services."
    managed_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
  }
}

user_assignments = {
  "josephsims1@gmail.com" = {
    permission_sets = ["AdministratorAccess"]
    accounts        = ["*"]
  }
}
