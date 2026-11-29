# Define local values
locals {
  ec2_arn_prefix = "arn:aws:ec2:${var.aws_region}:${data.aws_caller_identity.current.account_id}"

  managed_resource_types = [
    "vpc",
    "subnet",
    "route-table",
    "security-group",
    "instance",
    "volume"
  ]

  managed_resource_arns = [
    for resource_type in local.managed_resource_types :
    "${local.ec2_arn_prefix}:${resource_type}/*"
  ]
}

# Infrastructure permission policies.

data "aws_iam_policy_document" "infrastructure_write" {
  for_each = local.apply_roles

  # 1. Create tagged networking resources
  statement {
    sid    = "CreateNetworkingResources"
    effect = "Allow"

    actions = [
      "ec2:CreateVpc",
      "ec2:CreateSubnet",
      "ec2:CreateRouteTable",
      "ec2:CreateSecurityGroup"
    ]

    resources = [
      "${local.ec2_arn_prefix}:vpc/*",
      "${local.ec2_arn_prefix}:subnet/*",
      "${local.ec2_arn_prefix}:route-table/*",
      "${local.ec2_arn_prefix}:security-group/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = [each.value.environment]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = [var.project_name]
    }
  }

  # 2. Use an existing VPC when creating resources
  statement {
    sid    = "UseEnvironmentVPC"
    effect = "Allow"

    actions = [
      "ec2:CreateSubnet",
      "ec2:CreateRouteTable",
      "ec2:CreateSecurityGroup"
    ]

    resources = [
      "${local.ec2_arn_prefix}:vpc/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = [each.value.environment]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = [var.project_name]
    }
  }

  # 3. Launch tagged EC2 instances and volumes
  statement {
    sid    = "LaunchTaggedInstances"
    effect = "Allow"

    actions = [
      "ec2:RunInstances"
    ]

    resources = [
      "${local.ec2_arn_prefix}:instance/*",
      "${local.ec2_arn_prefix}:volume/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = [each.value.environment]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = [var.project_name]
    }
  }

  # 4. Use environment-specific networking
  statement {
    sid    = "LaunchInEnvironmentNetwork"
    effect = "Allow"

    actions = [
      "ec2:RunInstances"
    ]

    resources = [
      "${local.ec2_arn_prefix}:subnet/*",
      "${local.ec2_arn_prefix}:security-group/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = [each.value.environment]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = [var.project_name]
    }
  }

  # 5. Supporting resources for EC2 launches
  statement {
    sid    = "LaunchSupportingResources"
    effect = "Allow"

    actions = [
      "ec2:RunInstances"
    ]

    resources = [
      "arn:aws:ec2:${var.aws_region}::image/*",
      "${local.ec2_arn_prefix}:network-interface/*"
    ]
  }

  # 6. Allow tagging during resource creation
  statement {
    sid    = "TagResourcesOnCreation"
    effect = "Allow"

    actions = [
      "ec2:CreateTags"
    ]

    resources = local.managed_resource_arns

    condition {
      test     = "StringEquals"
      variable = "ec2:CreateAction"

      values = [
        "CreateVpc",
        "CreateSubnet",
        "CreateRouteTable",
        "CreateSecurityGroup",
        "RunInstances"
      ]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Environment"
      values   = [each.value.environment]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Project"
      values   = [var.project_name]
    }
  }

  # 7. Manage existing environment resources
  statement {
    sid    = "ManageEnvironmentResources"
    effect = "Allow"

    actions = [
      "ec2:ModifyVpcAttribute",
      "ec2:ModifySubnetAttribute",

      "ec2:AssociateRouteTable",
      "ec2:DisassociateRouteTable",
      "ec2:ReplaceRouteTableAssociation",

      "ec2:AuthorizeSecurityGroupIngress",
      "ec2:AuthorizeSecurityGroupEgress",
      "ec2:RevokeSecurityGroupIngress",
      "ec2:RevokeSecurityGroupEgress",

      "ec2:ModifyInstanceAttribute",
      "ec2:ModifyInstanceMetadataOptions",
      "ec2:StartInstances",
      "ec2:StopInstances",
      "ec2:TerminateInstances",

      "ec2:ModifyVolume",
      "ec2:ModifyVolumeAttribute",

      "ec2:DeleteSecurityGroup",
      "ec2:DeleteRouteTable",
      "ec2:DeleteSubnet",
      "ec2:DeleteVpc"
    ]

    resources = local.managed_resource_arns

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = [each.value.environment]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = [var.project_name]
    }
  }
  statement {
    sid    = "ModifyNonSecurityTags"
    effect = "Allow"

    actions = [
      "ec2:CreateTags",
      "ec2:DeleteTags"
    ]

    resources = local.managed_resource_arns

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = [each.value.environment]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Project"
      values   = [var.project_name]
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "aws:TagKeys"

      values = [
        "Name",
        "LockTest",
        "Owner",
        "CostCenter",
        "ManagedBy"
      ]
    }

    condition {
      test     = "Null"
      variable = "aws:TagKeys"
      values   = ["false"]
    }
  }
}

resource "aws_iam_role_policy" "infrastructure_write" {
  for_each = local.apply_roles

  name = "terraform-${each.key}-infrastructure-write"

  role = aws_iam_role.terraform_ci[each.key].name

  policy = data.aws_iam_policy_document.infrastructure_write[each.key].json
}