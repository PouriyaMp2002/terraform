terraform {
  backend "s3" {
    bucket       = "terraform-governance-state-390402543916"
    key          = "live/dev/ec2/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

# To receive bucket name, use this command: 
# terraform output -raw state_bucket_name
