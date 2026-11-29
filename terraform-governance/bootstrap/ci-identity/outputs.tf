output "oidc_provider_arn" {
  description = "ARN of the GitHub OIDC provider"

  value = aws_iam_openid_connect_provider.github.arn
}

output "ci_role_arns" {
  description = "ARNs of Terraform CI/CD IAM roles"

  value = {
    for name, role in aws_iam_role.terraform_ci :
    name => role.arn
  }
}