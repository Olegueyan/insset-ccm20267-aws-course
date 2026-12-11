terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Dernière AMI Ubuntu 26.04 LTS (Resolute) officielle de Canonical
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-resolute-26.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

# VPC créé par terraform-aws-vpc (insset-ccm-vpc)
data "aws_vpc" "main" {
  filter {
    name   = "tag:Name"
    values = ["insset-ccm-vpc"]
  }
}

# Subnets publics du VPC insset-ccm-vpc
data "aws_subnets" "public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.main.id]
  }

  filter {
    name   = "tag:Tier"
    values = ["public"]
  }
}

# Security Group pour autoriser SSH (22) et HTTP (80 / 8080)
resource "aws_security_group" "web_ec2" {
  name        = "web-ec2-sg"
  description = "Allow SSH and HTTP (80, 8080) inbound traffic for web-ec2"
  vpc_id      = data.aws_vpc.main.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTP Nginx (8080)"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTP (80)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "web-ec2-sg"
  }
}

resource "aws_instance" "web" {
  ami                         = data.aws_ami.ubuntu.id
  subnet_id                   = sort(data.aws_subnets.public.ids)[0]
  vpc_security_group_ids      = [aws_security_group.web_ec2.id]
  associate_public_ip_address = true
  instance_type               = "t3.micro"
  key_name                    = "vockey"

  tags = {
    Name = "web-ec2"
  }
}

output "instance_id" {
  value = aws_instance.web.id
}

output "public_ip" {
  value = aws_instance.web.public_ip
}

output "vpc_id" {
  value = data.aws_vpc.main.id
}

output "subnet_id" {
  value = aws_instance.web.subnet_id
}

output "ami_id" {
  value = data.aws_ami.ubuntu.id
}
