### Provider definition

provider "aws" {
  region = var.aws_region
}

### Discovery Module

module "discovery" {
  source         = "github.com/Lowess/terraform-aws-discovery"
  aws_region     = var.aws_region
  vpc_name       = var.vpc_name
  ec2_ami_names  = [var.ami_name_pattern]
  ec2_ami_owners = var.ami_owner
}
