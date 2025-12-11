  GNU nano 7.2                                                                                                                                                                                                                                                                                                                                                main.tf
###########################################
# PROVIDER
###########################################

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

###########################################
# VPC + SUBNETS
###########################################

resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"

  tags = {
    Name = "nosey-vpc"
  }
}

resource "aws_subnet" "public_a" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = "us-east-1a"
  map_public_ip_on_launch = true

  tags = {
    Name = "public-a"
    Type = "public"
  }
}

resource "aws_subnet" "public_b" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.0.2.0/24"
  availability_zone       = "us-east-1b"
  map_public_ip_on_launch = true

  tags = {
    Name = "public-b"
    Type = "public"
  }
}

resource "aws_subnet" "private_a" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.3.0/24"
  availability_zone = "us-east-1a"

  tags = {
    Name = "private-a"
    Type = "private"
  }
}

resource "aws_subnet" "private_b" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.4.0/24"
  availability_zone = "us-east-1b"

  tags = {
    Name = "private-b"
    Type = "private"
  }
}

###########################################
# INTERNET GATEWAY + PUBLIC ROUTE TABLE
###########################################

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "nosey-igw"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "public-rt"
  }
}

resource "aws_route_table_association" "public_a_assoc" {
  subnet_id      = aws_subnet.public_a.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "public_b_assoc" {
  subnet_id      = aws_subnet.public_b.id
  route_table_id = aws_route_table.public.id
}

###########################################
# SECURITY GROUPS
###########################################

resource "aws_security_group" "alb_sg" {
  name        = "alb-sg"
  description = "Managed by Terraform"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "Allow HTTP from anywhere"
    protocol    = "tcp"
    from_port   = 80
    to_port     = 80
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "alb-sg"
  }
}

resource "aws_security_group" "ec2_sg" {
  name        = "ec2-sg"
  description = "Managed by Terraform"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "Allow HTTP from ALB"
    protocol        = "tcp"
    from_port       = 80
    to_port         = 80
    security_groups = [aws_security_group.alb_sg.id]
  }

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "ec2-sg"
  }
}

###########################################
# LOAD BALANCER + TARGET GROUP + LISTENER
###########################################

resource "aws_lb" "alb" {
  name               = "nosey-alb"
  internal           = false
  load_balancer_type = "application"
  subnets            = [aws_subnet.public_a.id, aws_subnet.public_b.id]
  security_groups    = [aws_security_group.alb_sg.id]

  tags = {
    Name = "nosey-alb"
  }
}

resource "aws_lb_target_group" "tg" {
  name     = "nosey-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id

  health_check {
    enabled             = true
    interval            = 30
    path                = "/"
    port                = "80"
    healthy_threshold   = 3
    unhealthy_threshold = 3
  }

  tags = {
    Name = "nosey-tg"
  }
}

resource "aws_lb_listener" "listener" {
  load_balancer_arn = aws_lb.alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg.arn
  }
}

###########################################
# LAUNCH TEMPLATE (UBUNTU + APACHE)
###########################################

resource "aws_launch_template" "web" {
  name = "nosey-web"

  image_id      = "ami-0fc5d935ebf8bc3bc"
  instance_type = "t2.micro"

  vpc_security_group_ids = [aws_security_group.ec2_sg.id]

  user_data = base64encode(<<EOF
#!/bin/bash
apt update -y
apt install -y apache2
echo "Nosey App Server" > /var/www/html/index.html
systemctl enable apache2
systemctl start apache2
EOF
  )

  metadata_options {
    http_tokens = "optional"
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "nosey-web-instance"
    }
  }
}

###########################################
# AUTOSCALING GROUP (STAGE 3 – FIXED)
###########################################

resource "aws_autoscaling_group" "nosey_asg" {
  name              = "nosey-asg"
  min_size          = 1
  max_size          = 3
  desired_capacity  = 2
  health_check_type = "ELB"
  vpc_zone_identifier = [
    aws_subnet.public_a.id,
    aws_subnet.public_b.id
  ]

  target_group_arns = [
    aws_lb_target_group.tg.arn
  ]

  launch_template {
    id      = aws_launch_template.web.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "nosey-asg-instance"
    propagate_at_launch = true
  }
}
###########################################
# STAGE 4 — AUTO SCALING POLICIES
###########################################

# SCALE OUT when CPU > 70%
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "nosey-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = 70
  alarm_description   = "Scale OUT when CPU > 70%"
  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.nosey_asg.name
  }
  alarm_actions = [aws_autoscaling_policy.scale_out.arn]
}

# SCALE IN when CPU < 30%
resource "aws_cloudwatch_metric_alarm" "cpu_low" {
  alarm_name          = "nosey-cpu-low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = 30
  alarm_description   = "Scale IN when CPU < 30%"
  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.nosey_asg.name
  }
  alarm_actions = [aws_autoscaling_policy.scale_in.arn]
}

# POLICY: SCALE OUT (+1)
resource "aws_autoscaling_policy" "scale_out" {
  name                   = "nosey-scale-out"
  autoscaling_group_name = aws_autoscaling_group.nosey_asg.name
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = 1
  cooldown               = 120
}

# POLICY: SCALE IN (-1)
resource "aws_autoscaling_policy" "scale_in" {
  name                   = "nosey-scale-in"
  autoscaling_group_name = aws_autoscaling_group.nosey_asg.name
  adjustment_type        = "ChangeInCapacity"
  scaling_adjustment     = -1
  cooldown               = 120
}
###########################################
# STAGE 5 — OBSERVABILITY
###########################################

# Log group for Nosey app (future EC2/app logs can go here)
resource "aws_cloudwatch_log_group" "nosey_app" {
  name              = "/nosey/app"
  retention_in_days = 14

  tags = {
    Name = "nosey-app-log-group"
  }
}

# CloudWatch Dashboard for ASG + ALB
resource "aws_cloudwatch_dashboard" "nosey_dashboard" {
  dashboard_name = "nosey-observability"

  dashboard_body = jsonencode({
    widgets = [
      {
        "type" : "metric",
        "x" : 0,
        "y" : 0,
        "width" : 12,
        "height" : 6,
        "properties" : {
          "title" : "ASG Capacity (nosey-asg)",
          "metrics" : [
            [ "AWS/AutoScaling", "GroupDesiredCapacity", "AutoScalingGroupName", aws_autoscaling_group.nosey_asg.name ],
            [ "AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", aws_autoscaling_group.nosey_asg.name ]
          ],
          "view" : "timeSeries",
          "stacked" : false,
          "region" : "us-east-1",
          "stat" : "Average",
          "period" : 60
        }
      },
      {
        "type" : "metric",
        "x" : 12,
        "y" : 0,
        "width" : 12,
        "height" : 6,
        "properties" : {
          "title" : "ALB Request Count (nosey-alb)",
          "metrics" : [
            [ "AWS/ApplicationELB", "RequestCount", "LoadBalancer", aws_lb.alb.arn_suffix ]
          ],
          "view" : "timeSeries",
          "stacked" : false,
          "region" : "us-east-1",
          "stat" : "Sum",
          "period" : 60
        }
      }
    ]
  })
}




