locals {
  ci_roles = {
    dev-plan = {
      environment        = "dev"
      operation          = "plan"
      github_environment = "dev-plan"
    }

    dev-apply = {
      environment        = "dev"
      operation          = "apply"
      github_environment = "development"
    }

    prod-plan = {
      environment        = "prod"
      operation          = "plan"
      github_environment = "prod-plan"
    }

    prod-apply = {
      environment        = "prod"
      operation          = "apply"
      github_environment = "production"
    }
  }
}

# Create trust policy
data "aws_iam_policy_document" "github_trust" {
  for_each = local.ci_roles # One trust policy for each role

  statement {
    effect = "Allow"

    actions = [
      "sts:AssumeRoleWithWebIdentity"
    ]

    principals {
      type = "Federated" # Identifies an external provider

      identifiers = [
        aws_iam_openid_connect_provider.github.arn
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"

      values = [
        "sts.amazonaws.com"
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"

      values = [
        "${var.github_subject_prefix}:environment:${each.value.github_environment}"
      ]
    }
  }
}

resource "aws_iam_role" "terraform_ci" {
  for_each = local.ci_roles

  name = "terraform-${each.key}"

  assume_role_policy = data.aws_iam_policy_document.github_trust[each.key].json

  max_session_duration = 3600

  tags = {
    Name        = "terraform-${each.key}"
    Environment = each.value.environment
    Operation   = each.value.operation
  }
}