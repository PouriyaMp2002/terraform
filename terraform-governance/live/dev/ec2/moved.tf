# Networking resources

moved {
  from = aws_vpc.main
  to   = module.networking.aws_vpc.main
}

moved {
  from = aws_subnet.private
  to   = module.networking.aws_subnet.private
}

moved {
  from = aws_route_table.private
  to   = module.networking.aws_route_table.private
}

moved {
  from = aws_route_table_association.private
  to   = module.networking.aws_route_table_association.private
}

# Compute resources

moved {
  from = aws_security_group.ec2
  to   = module.ec2.aws_security_group.ec2
}

moved {
  from = aws_instance.main
  to   = module.ec2.aws_instance.main
}

# Terraform then understands that the resources have changed addresses, not that they need to be replaced.
# If you use module at first, you don't need to make this file.
