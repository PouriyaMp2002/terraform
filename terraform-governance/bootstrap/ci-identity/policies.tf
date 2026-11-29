# Local values

data "aws_caller_identity" "current" {}

locals {
  state_bucket_arn = "arn:aws:s3:::${var.state_bucket_name}"

  state_keys = {
    dev  = "live/dev/ec2/terraform.tfstate"
    prod = "live/prod/ec2/terraform.tfstate"
  }

  apply_roles = {
    for name, config in local.ci_roles :
    name => config
    if config.operation == "apply"
  }
}

# S3 state permission policies
data "aws_iam_policy_document" "state_access" {
  for_each = local.ci_roles

  statement {
    sid    = "ListStatePath"
    effect = "Allow"

    actions = [
      "s3:ListBucket"
    ]

    resources = [
      local.state_bucket_arn
    ]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"

      values = [
        "live/${each.value.environment}/ec2/*",
        "env:/"
      ]
    }
  }

  statement {
    sid    = "AccessTerraformState"
    effect = "Allow"

    actions = each.value.operation == "apply" ? [
      "s3:GetObject",
      "s3:PutObject"
      ] : [
      "s3:GetObject"
    ]

    resources = [
      "${local.state_bucket_arn}/${local.state_keys[each.value.environment]}"
    ]
  }

  statement {
    sid    = "ManageStateLock"
    effect = "Allow"

    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject"
    ]

    resources = [
      "${local.state_bucket_arn}/${local.state_keys[each.value.environment]}.tflock"
    ]
  }
}

# Attach state policies to IAM roles.
resource "aws_iam_role_policy" "state_access" {
  for_each = local.ci_roles

  name = "terraform-${each.key}-state-access"

  role = aws_iam_role.terraform_ci[each.key].name

  policy = data.aws_iam_policy_document.state_access[each.key].json
}


# Both plan and apply roles need to inspect existing AWS infrastructure.
data "aws_iam_policy_document" "infrastructure_read" {

  statement {
    sid    = "ReadEC2Infrastructure"
    effect = "Allow"

    actions = [
      "ec2:Describe*"
    ]

    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid    = "ReadAmazonLinuxAMI"
    effect = "Allow"

    actions = [
      "ssm:GetParameter"
    ]

    resources = [
      "arn:aws:ssm:${var.aws_region}::parameter/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
    ]
  }
}

resource "aws_iam_role_policy" "infrastructure_read" {
  for_each = local.ci_roles

  name = "terraform-${each.key}-infrastructure-read"

  role = aws_iam_role.terraform_ci[each.key].name

  policy = data.aws_iam_policy_document.infrastructure_read.json
}

# Apply permissions
# Tag-based permission policy

data "aws_iam_policy_document" "instance_tag_update" {
  for_each = local.apply_roles

  statement {
    sid    = "ManageEnvironmentLockTestTag"
    effect = "Allow"

    actions = [
      "ec2:CreateTags",
      "ec2:DeleteTags"
    ]

    resources = [
      "arn:aws:ec2:${var.aws_region}:${data.aws_caller_identity.current.account_id}:instance/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"

      values = [
        each.value.environment
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"

      values = [
        var.project_name
      ]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"

      values = [
        "LockTest"
      ]
    }
  }
}

# Attach the permissions only to apply roles
resource "aws_iam_role_policy" "instance_tag_update" {
  for_each = local.apply_roles

  name = "terraform-${each.key}-instance-tag-update"

  role = aws_iam_role.terraform_ci[each.key].name

  policy = data.aws_iam_policy_document.instance_tag_update[each.key].json
}