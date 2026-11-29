data "aws_caller_identity" "current" {}
# This one retrieves information about our current AWS identity
# We can use it for the bucket name (because it must be unique)

locals {
  bucket_name = "${var.project_name}-state-${data.aws_caller_identity.current.account_id}"
}