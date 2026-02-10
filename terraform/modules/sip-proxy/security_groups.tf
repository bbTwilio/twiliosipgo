# Security Groups for SIP Proxy Infrastructure

# Security Group for SIP Proxy Instance
resource "aws_security_group" "sip_proxy_instance" {
  name        = "${var.environment}-sip-proxy-instance-sg"
  description = "Security group for SIP proxy EC2 instance"
  vpc_id      = var.vpc_id

  # SIP Signaling - UDP
  ingress {
    description = "SIP signaling UDP from anywhere"
    from_port   = 5060
    to_port     = 5060
    protocol    = "udp"
    cidr_blocks = var.allowed_cidr_blocks
  }

  # SIP Signaling - TCP
  ingress {
    description = "SIP signaling TCP from anywhere"
    from_port   = 5060
    to_port     = 5060
    protocol    = "tcp"
    cidr_blocks = var.allowed_cidr_blocks
  }

  # Health Check HTTP Endpoint
  ingress {
    description = "Health check HTTP endpoint"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.selected.cidr_block]
  }

  # SSH Access (optional, only if enabled)
  dynamic "ingress" {
    for_each = var.enable_ssh ? [1] : []
    content {
      description = "SSH access from admin CIDR blocks"
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = var.admin_cidr_blocks
    }
  }

  # Outbound - Allow all traffic (for SIP routing and external connections)
  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    var.tags,
    {
      Name        = "${var.environment}-sip-proxy-instance-sg"
      Environment = var.environment
    }
  )
}

# Security Group for Network Load Balancer
resource "aws_security_group" "nlb" {
  name        = "${var.environment}-sip-proxy-nlb-sg"
  description = "Security group for SIP proxy Network Load Balancer"
  vpc_id      = var.vpc_id

  # SIP Signaling - UDP
  ingress {
    description = "SIP signaling UDP"
    from_port   = 5060
    to_port     = 5060
    protocol    = "udp"
    cidr_blocks = var.allowed_cidr_blocks
  }

  # SIP Signaling - TCP
  ingress {
    description = "SIP signaling TCP"
    from_port   = 5060
    to_port     = 5060
    protocol    = "tcp"
    cidr_blocks = var.allowed_cidr_blocks
  }

  # Outbound - Allow all traffic to VPC
  egress {
    description = "Allow all outbound traffic to VPC"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [data.aws_vpc.selected.cidr_block]
  }

  tags = merge(
    var.tags,
    {
      Name        = "${var.environment}-sip-proxy-nlb-sg"
      Environment = var.environment
    }
  )
}

# Data source to get VPC CIDR block
data "aws_vpc" "selected" {
  id = var.vpc_id
}
