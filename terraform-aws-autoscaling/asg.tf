### 2. Auto Scaling Group (ASG)

# Security Group for ASG EC2 instances
resource "aws_security_group" "asg" {
  name        = var.app_name
  description = "Security group for ${var.app_name} ASG instances"
  vpc_id      = module.discovery.vpc_id

  tags = {
    Name = var.app_name
  }
}

# Allow inbound traffic on app_port (8080) only from the ALB Security Group
resource "aws_security_group_rule" "asg_ingress_from_alb" {
  type                     = "ingress"
  description              = "Allow traffic from ALB on port ${var.app_port}"
  from_port                = var.app_port
  to_port                  = var.app_port
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.alb.id
  security_group_id        = aws_security_group.asg.id
}

# Allow inbound Netdata monitoring traffic (19999) only from the ALB Security Group
resource "aws_security_group_rule" "asg_ingress_monitoring_from_alb" {
  type                     = "ingress"
  description              = "Allow Netdata monitoring traffic from ALB on port ${var.monitoring_port}"
  from_port                = var.monitoring_port
  to_port                  = var.monitoring_port
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.alb.id
  security_group_id        = aws_security_group.asg.id
}

# Allow all outbound traffic from ASG instances (via NAT Gateway)
resource "aws_security_group_rule" "asg_egress_all" {
  type              = "egress"
  description       = "Allow all outbound traffic"
  from_port         = 0
  to_port           = 0
  protocol          = "-1"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.asg.id
}

# Launch Template using the custom restaurant-landingpage + Netdata AMI
resource "aws_launch_template" "app" {
  name_prefix            = "${var.app_name}-lt-"
  image_id               = module.discovery.images_id[0]
  instance_type          = var.instance_type
  key_name               = var.key_name
  vpc_security_group_ids = [aws_security_group.asg.id]

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "${var.app_name}-asg-instance"
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

# Auto Scaling Group deployed across private subnets
# Naming includes launch_template.latest_version + create_before_destroy
# to perform zero-downtime rolling/blue-green updates without autoscaling:StartInstanceRefresh (blocked by SCP on AWS Academy)
resource "aws_autoscaling_group" "app" {
  name                      = "${var.app_name}-asg-v${aws_launch_template.app.latest_version}"
  vpc_zone_identifier       = module.discovery.private_subnets
  min_size                  = var.asg_min_size
  max_size                  = var.asg_max_size
  desired_capacity          = var.asg_desired_capacity
  target_group_arns         = [aws_lb_target_group.http.arn, aws_lb_target_group.monitoring.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 120
  wait_for_capacity_timeout = "10m"

  launch_template {
    id      = aws_launch_template.app.id
    version = aws_launch_template.app.latest_version
  }

  tag {
    key                 = "Name"
    value               = "${var.app_name}-asg-v${aws_launch_template.app.latest_version}"
    propagate_at_launch = true
  }

  lifecycle {
    create_before_destroy = true
  }
}

### 3. [BONUS] Auto Scaling Policies & CloudWatch Alarms

# Scale Out Policy (+1 instance)
resource "aws_autoscaling_policy" "scale_out" {
  name                   = "${var.app_name}-scale-out"
  autoscaling_group_name = aws_autoscaling_group.app.name
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = 1
  cooldown               = 300
}

# CloudWatch Alarm triggering Scale Out when CPU >= 70%
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "${var.app_name}-cpu-high"
  alarm_description   = "Scale out ${var.app_name} ASG when average CPU utilization >= 70%"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = 70

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.app.name
  }

  alarm_actions = [aws_autoscaling_policy.scale_out.arn]
}

# Scale In Policy (-1 instance)
resource "aws_autoscaling_policy" "scale_in" {
  name                   = "${var.app_name}-scale-in"
  autoscaling_group_name = aws_autoscaling_group.app.name
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = -1
  cooldown               = 300
}

# CloudWatch Alarm triggering Scale In when CPU <= 20%
resource "aws_cloudwatch_metric_alarm" "cpu_low" {
  alarm_name          = "${var.app_name}-cpu-low"
  alarm_description   = "Scale in ${var.app_name} ASG when average CPU utilization <= 20%"
  comparison_operator = "LessThanOrEqualToThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = 20

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.app.name
  }

  alarm_actions = [aws_autoscaling_policy.scale_in.arn]
}
