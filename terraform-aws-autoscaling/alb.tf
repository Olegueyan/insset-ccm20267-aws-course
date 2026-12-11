### 1. Application Load Balancer (ALB)

# Security Group for the public ALB
resource "aws_security_group" "alb" {
  name        = "${var.app_name}-alb"
  description = "Security group for ${var.app_name} public ALB"
  vpc_id      = module.discovery.vpc_id

  tags = {
    Name = "${var.app_name}-alb"
  }
}

# Allow inbound HTTP (80) from Internet to ALB
resource "aws_security_group_rule" "alb_ingress_http" {
  type              = "ingress"
  description       = "Allow HTTP traffic from Internet"
  from_port         = 80
  to_port           = 80
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.alb.id
}

# Allow inbound Netdata monitoring (19999) from Internet to ALB
resource "aws_security_group_rule" "alb_ingress_monitoring" {
  type              = "ingress"
  description       = "Allow Netdata monitoring traffic from Internet"
  from_port         = var.monitoring_port
  to_port           = var.monitoring_port
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.alb.id
}

# Allow outbound traffic from ALB to ASG instances on app_port (8080)
resource "aws_security_group_rule" "alb_egress_to_asg" {
  type                     = "egress"
  description              = "Allow ALB to forward traffic to ASG instances on port ${var.app_port}"
  from_port                = var.app_port
  to_port                  = var.app_port
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.asg.id
  security_group_id        = aws_security_group.alb.id
}

# Allow outbound traffic from ALB to ASG instances on monitoring_port (19999)
resource "aws_security_group_rule" "alb_egress_monitoring_to_asg" {
  type                     = "egress"
  description              = "Allow ALB to forward Netdata monitoring traffic to ASG instances on port ${var.monitoring_port}"
  from_port                = var.monitoring_port
  to_port                  = var.monitoring_port
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.asg.id
  security_group_id        = aws_security_group.alb.id
}

# Public Application Load Balancer across public subnets
resource "aws_lb" "public" {
  name               = "${var.app_name}-alb-public"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = module.discovery.public_subnets

  tags = {
    Name = "${var.app_name}-alb-public"
    Tier = "public"
  }
}

# Target Group forwarding HTTP traffic to port 8080 on EC2 instances
resource "aws_lb_target_group" "http" {
  name        = "${var.app_name}-alb-http"
  port        = var.app_port
  protocol    = "HTTP"
  vpc_id      = module.discovery.vpc_id
  target_type = "instance"

  health_check {
    enabled             = true
    path                = "/"
    port                = "traffic-port"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = {
    Name = "${var.app_name}-alb-http"
  }
}

# HTTP Listener on port 80 forwarding to Target Group (port 8080)
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.public.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.http.arn
  }
}

# Target Group forwarding Netdata monitoring traffic to port 19999 on EC2 instances
resource "aws_lb_target_group" "monitoring" {
  name        = "${var.app_name}-alb-netdata"
  port        = var.monitoring_port
  protocol    = "HTTP"
  vpc_id      = module.discovery.vpc_id
  target_type = "instance"

  health_check {
    enabled             = true
    path                = "/api/v1/info"
    port                = "traffic-port"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = {
    Name = "${var.app_name}-alb-netdata"
  }
}

# Monitoring Listener on port 19999 forwarding to Netdata Target Group
resource "aws_lb_listener" "monitoring" {
  load_balancer_arn = aws_lb.public.arn
  port              = var.monitoring_port
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.monitoring.arn
  }
}
