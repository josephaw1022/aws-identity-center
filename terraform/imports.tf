# Adopt resources that were created by hand before this repo existed.

import {
  to = aws_ssoadmin_permission_set.this["AdministratorAccess"]
  id = "arn:aws:sso:::permissionSet/ssoins-7223a4ad26b66965/ps-23bc74eb52a319e7,arn:aws:sso:::instance/ssoins-7223a4ad26b66965"
}

import {
  to = aws_ssoadmin_managed_policy_attachment.this["AdministratorAccess"]
  id = "arn:aws:iam::aws:policy/AdministratorAccess,arn:aws:sso:::permissionSet/ssoins-7223a4ad26b66965/ps-23bc74eb52a319e7,arn:aws:sso:::instance/ssoins-7223a4ad26b66965"
}

import {
  to = aws_ssoadmin_account_assignment.user["josephsims1@gmail.com|AdministratorAccess|personal-aws-josephaw1022"]
  id = "34d8c418-6091-7044-5dc6-5e3d5638be5b,USER,407233961798,AWS_ACCOUNT,arn:aws:sso:::permissionSet/ssoins-7223a4ad26b66965/ps-23bc74eb52a319e7,arn:aws:sso:::instance/ssoins-7223a4ad26b66965"
}
