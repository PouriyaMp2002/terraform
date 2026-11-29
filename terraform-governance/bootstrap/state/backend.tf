terraform {
  backend "s3" {
    bucket       = "terraform-governance-state-390402543916"
    key          = "bootstrap/state/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}