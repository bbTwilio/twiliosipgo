# Variables for Development Environment

variable "aws_region" {
  description = "AWS region to deploy to"
  type        = string
  default     = "us-east-1"
}

# Networking Configuration
variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Availability zones to use"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

# Compute Configuration
variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.medium"
}

variable "ami_id" {
  description = "AMI ID for EC2 instance (defaults to latest Amazon Linux 2)"
  type        = string
  default     = ""
}

# Docker Configuration
variable "docker_image" {
  description = "Docker image for SIP proxy"
  type        = string
  default     = "twiliosipgo:latest"
}

variable "docker_registry" {
  description = "Docker registry URL (optional)"
  type        = string
  default     = ""
}

# SIP Configuration
variable "sip_enable_registration" {
  description = "Enable SIP registration"
  type        = bool
  default     = true
}

variable "sip_registration_password" {
  description = "Password for SIP registration (optional)"
  type        = string
  sensitive   = true
  default     = ""
}

variable "sip_fallback_destination" {
  description = "Fallback destination for unregistered users (SIP URI)"
  type        = string
  default     = ""
}

variable "sip_transport" {
  description = "SIP transport protocol (udp, tcp, tls, ws)"
  type        = string
  default     = "udp"
}

variable "sip_log_level" {
  description = "Log level (debug, info, warn, error)"
  type        = string
  default     = "info"
}

# Security Configuration
variable "allowed_cidr_blocks" {
  description = "CIDR blocks allowed to send SIP traffic"
  type        = list(string)
  default     = ["0.0.0.0/0"] # WARNING: Open for dev; restrict in production
}

variable "enable_ssh" {
  description = "Enable SSH access to instance"
  type        = bool
  default     = true
}

variable "ssh_key_name" {
  description = "SSH key name for EC2 access"
  type        = string
  default     = ""
}

variable "admin_cidr_blocks" {
  description = "CIDR blocks allowed for SSH access"
  type        = list(string)
  default     = ["0.0.0.0/0"] # WARNING: Restrict to your IP in production
}
