aws_region    = "us-east-1"
project_name  = "terraform-governance"
environment   = "dev"
vpc_cidr      = "10.10.0.0/16"
subnet_cidr   = "10.10.1.0/24"
instance_type = "t3.micro"
volume_size   = 30
# This file should NOT push to git, because it has variables. 
# Instead of this file, you can push variable.tf