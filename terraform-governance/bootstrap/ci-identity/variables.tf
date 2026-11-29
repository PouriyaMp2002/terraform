variable "aws_region" {
  description = "AWS deployment region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "terraform-governance"
}

variable "github_subject_prefix" {
  description = "GitHub repository OIDC subject prefix"
  type        = string
}

variable "state_bucket_name" {
  description = "Name of the Terraform state bucket"
  type        = string
}