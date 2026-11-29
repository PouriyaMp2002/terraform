terraform {
  backend "s3" {
    bucket       = "terraform-governance-state-390402543916"
    key          = "live/prod/ec2/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}