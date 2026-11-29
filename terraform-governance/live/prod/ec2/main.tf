locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

module "networking" {
  source = "../../../modules/networking"

  name_prefix = local.name_prefix
  vpc_cidr    = var.vpc_cidr
  subnet_cidr = var.subnet_cidr
}

module "ec2" {
  source = "../../../modules/ec2"

  name_prefix   = local.name_prefix
  vpc_id        = module.networking.vpc_id
  subnet_id     = module.networking.subnet_id
  instance_type = var.instance_type
  volume_size   = var.volume_size
}