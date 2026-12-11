variable "aws_region" {
  type        = string
  default     = "us-east-1"
  description = "AWS Region"
}

variable "vpc_name" {
  type        = string
  default     = "insset-ccm"
  description = "Name prefix of the VPC created with terraform-aws-vpc (without -vpc suffix)"
}

variable "app_name" {
  type        = string
  default     = "restaurant"
  description = "Application name used as prefix for ALB, Target Group, Security Groups, and ASG resources"
}

variable "app_port" {
  type        = number
  default     = 8080
  description = "Port on which the application listens on EC2 instances"
}

variable "monitoring_port" {
  type        = number
  default     = 19999
  description = "Port on which Netdata monitoring listens on EC2 instances"
}

variable "ami_name_pattern" {
  type        = string
  default     = "restaurant-landingpage-ubuntu26-*"
  description = "AMI name pattern discovered via terraform-aws-discovery"
}

variable "ami_owner" {
  type        = string
  default     = "self"
  description = "AWS account ID or 'self' owning the AMI"
}

variable "instance_type" {
  type        = string
  default     = "t3.micro"
  description = "EC2 instance type for the Auto Scaling Group"
}

variable "key_name" {
  type        = string
  default     = "vockey"
  description = "EC2 SSH key pair name"
}

variable "asg_min_size" {
  type        = number
  default     = 1
  description = "Minimum number of instances in the Auto Scaling Group"
}

variable "asg_max_size" {
  type        = number
  default     = 2
  description = "Maximum number of instances in the Auto Scaling Group"
}

variable "asg_desired_capacity" {
  type        = number
  default     = 1
  description = "Desired number of instances in the Auto Scaling Group"
}
