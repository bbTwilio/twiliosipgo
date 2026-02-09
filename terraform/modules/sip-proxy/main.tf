# SIP Proxy Module - EC2 Instance, Network Load Balancer, and IAM Roles
# Deploys the SIP proxy with high availability and monitoring

# Data source to get latest Amazon Linux 2 AMI
data "aws_ami" "amazon_linux_2" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# CloudWatch Log Group for Application Logs
resource "aws_cloudwatch_log_group" "sip_proxy" {
  name              = "/aws/sip-proxy/${var.environment}"
  retention_in_days = 7

  tags = merge(
    var.tags,
    {
      Environment = var.environment
    }
  )
}

# IAM Role for EC2 Instance
resource "aws_iam_role" "sip_proxy" {
  name = "${var.environment}-sip-proxy-instance-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = merge(
    var.tags,
    {
      Environment = var.environment
    }
  )
}

# IAM Policy for CloudWatch Logs
resource "aws_iam_role_policy" "cloudwatch_logs" {
  name = "${var.environment}-sip-proxy-cloudwatch-logs"
  role = aws_iam_role.sip_proxy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogGroups",
          "logs:DescribeLogStreams"
        ]
        Resource = [
          "${aws_cloudwatch_log_group.sip_proxy.arn}",
          "${aws_cloudwatch_log_group.sip_proxy.arn}:*"
        ]
      }
    ]
  })
}

# IAM Policy for SSM Parameter Store (optional, for future use)
resource "aws_iam_role_policy" "ssm_parameters" {
  name = "${var.environment}-sip-proxy-ssm-parameters"
  role = aws_iam_role.sip_proxy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:GetParametersByPath"
        ]
        Resource = "arn:aws:ssm:*:*:parameter/${var.environment}/sip-proxy/*"
      }
    ]
  })
}

# IAM Instance Profile
resource "aws_iam_instance_profile" "sip_proxy" {
  name = "${var.environment}-sip-proxy-instance-profile"
  role = aws_iam_role.sip_proxy.name

  tags = merge(
    var.tags,
    {
      Environment = var.environment
    }
  )
}

# Elastic IP for Static Addressing
resource "aws_eip" "sip_proxy" {
  domain = "vpc"

  tags = merge(
    var.tags,
    {
      Name        = "${var.environment}-sip-proxy-eip"
      Environment = var.environment
    }
  )
}

# EC2 Instance
resource "aws_instance" "sip_proxy" {
  ami                    = var.ami_id != "" ? var.ami_id : data.aws_ami.amazon_linux_2.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_ids[0]
  vpc_security_group_ids = [aws_security_group.sip_proxy_instance.id]
  iam_instance_profile   = aws_iam_instance_profile.sip_proxy.name
  key_name               = var.enable_ssh ? var.ssh_key_name : null

  user_data = templatefile("${path.module}/user_data.sh", {
    docker_image              = var.docker_image
    docker_registry           = var.docker_registry
    sip_listen_address        = "0.0.0.0:5060"
    sip_transport             = var.sip_transport
    sip_log_level             = var.sip_log_level
    sip_enable_registration   = var.sip_enable_registration
    sip_registration_password = var.sip_registration_password
    sip_fallback_destination  = var.sip_fallback_destination
    sip_health_port           = "8080"
    cloudwatch_log_group      = aws_cloudwatch_log_group.sip_proxy.name
    aws_region                = data.aws_region.current.name
  })

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true

    tags = merge(
      var.tags,
      {
        Name        = "${var.environment}-sip-proxy-root"
        Environment = var.environment
      }
    )
  }

  tags = merge(
    var.tags,
    {
      Name        = "${var.environment}-sip-proxy-instance"
      Environment = var.environment
    }
  )

  lifecycle {
    ignore_changes = [ami]
  }
}

# Associate Elastic IP with Instance
resource "aws_eip_association" "sip_proxy" {
  instance_id   = aws_instance.sip_proxy.id
  allocation_id = aws_eip.sip_proxy.id
}

# Network Load Balancer
resource "aws_lb" "sip_proxy" {
  name               = "${var.environment}-sip-proxy-nlb"
  internal           = false
  load_balancer_type = "network"
  subnets            = var.subnet_ids

  enable_cross_zone_load_balancing = true

  tags = merge(
    var.tags,
    {
      Name        = "${var.environment}-sip-proxy-nlb"
      Environment = var.environment
    }
  )
}

# Target Group for SIP (UDP)
resource "aws_lb_target_group" "sip_udp" {
  name     = "${var.environment}-sip-udp-tg"
  port     = 5060
  protocol = "UDP"
  vpc_id   = var.vpc_id

  health_check {
    enabled             = true
    protocol            = "HTTP"
    path                = "/health"
    port                = "8080"
    interval            = 30
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = merge(
    var.tags,
    {
      Name        = "${var.environment}-sip-udp-tg"
      Environment = var.environment
    }
  )
}

# Target Group for SIP (TCP)
resource "aws_lb_target_group" "sip_tcp" {
  name     = "${var.environment}-sip-tcp-tg"
  port     = 5060
  protocol = "TCP"
  vpc_id   = var.vpc_id

  health_check {
    enabled             = true
    protocol            = "HTTP"
    path                = "/health"
    port                = "8080"
    interval            = 30
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = merge(
    var.tags,
    {
      Name        = "${var.environment}-sip-tcp-tg"
      Environment = var.environment
    }
  )
}

# Register Instance with Target Groups
resource "aws_lb_target_group_attachment" "sip_udp" {
  target_group_arn = aws_lb_target_group.sip_udp.arn
  target_id        = aws_instance.sip_proxy.id
  port             = 5060
}

resource "aws_lb_target_group_attachment" "sip_tcp" {
  target_group_arn = aws_lb_target_group.sip_tcp.arn
  target_id        = aws_instance.sip_proxy.id
  port             = 5060
}

# NLB Listener for SIP UDP
resource "aws_lb_listener" "sip_udp" {
  load_balancer_arn = aws_lb.sip_proxy.arn
  port              = 5060
  protocol          = "UDP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.sip_udp.arn
  }
}

# NLB Listener for SIP TCP
resource "aws_lb_listener" "sip_tcp" {
  load_balancer_arn = aws_lb.sip_proxy.arn
  port              = 5060
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.sip_tcp.arn
  }
}

# Data source for current AWS region
data "aws_region" "current" {}
