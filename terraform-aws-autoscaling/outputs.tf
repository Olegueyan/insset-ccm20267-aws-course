output "alb_dns_name" {
  description = "DNS name of the public Application Load Balancer"
  value       = aws_lb.public.dns_name
}

output "alb_url" {
  description = "HTTP URL of the public Application Load Balancer"
  value       = "http://${aws_lb.public.dns_name}"
}

output "netdata_url" {
  description = "Netdata monitoring dashboard URL via the public ALB"
  value       = "http://${aws_lb.public.dns_name}:${var.monitoring_port}"
}

output "alb_arn" {
  description = "ARN of the public Application Load Balancer"
  value       = aws_lb.public.arn
}

output "target_group_arn" {
  description = "ARN of the HTTP Target Group"
  value       = aws_lb_target_group.http.arn
}

output "monitoring_target_group_arn" {
  description = "ARN of the Netdata Monitoring Target Group"
  value       = aws_lb_target_group.monitoring.arn
}

output "asg_name" {
  description = "Name of the Auto Scaling Group"
  value       = aws_autoscaling_group.app.name
}

output "launch_template_id" {
  description = "ID of the EC2 Launch Template"
  value       = aws_launch_template.app.id
}

output "ami_id" {
  description = "AMI ID discovered for the Auto Scaling Group"
  value       = module.discovery.images_id[0]
}

output "vpc_id" {
  description = "VPC ID discovered via terraform-aws-discovery"
  value       = module.discovery.vpc_id
}

output "public_subnets" {
  description = "Public subnet IDs used by the ALB"
  value       = module.discovery.public_subnets
}

output "private_subnets" {
  description = "Private subnet IDs used by the ASG"
  value       = module.discovery.private_subnets
}
