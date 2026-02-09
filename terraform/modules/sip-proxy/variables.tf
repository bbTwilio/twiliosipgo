# Variables for SIP Proxy Module

variable "vpc_id" {
  description = "ID of the VPC to deploy into"
  type        = string
}

variable "subnet_ids" {
  description = "List of subnet IDs for the load balancer and instance"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "At least 2 subnets must be specified for high availability."
  }
}

variable "instance_type" {
  description = "EC2 instance type for SIP proxy"
  type        = string
  default     = "t3.medium"
}

variable "ami_id" {
  description = "AMI ID for EC2 instance (defaults to latest Amazon Linux 2)"
  type        = string
  default     = ""
}

variable "docker_image" {
  description = "Docker image name for SIP proxy"
  type        = string
  default     = "twiliosipgo:latest"
}

variable "docker_registry" {
  description = "Docker registry URL (optional, e.g., registry.example.com)"
  type        = string
  default     = ""
}

variable "sip_enable_registration" {
  description = "Enable SIP REGISTER method handling"
  type        = bool
  default     = true
}

variable "sip_registration_password" {
  description = "Password for SIP registration authentication (optional)"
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

  validation {
    condition     = contains(["udp", "tcp", "tls", "ws"], var.sip_transport)
    error_message = "Transport must be one of: udp, tcp, tls, ws."
  }
}

variable "sip_log_level" {
  description = "Log level (debug, info, warn, error)"
  type        = string
  default     = "info"

  validation {
    condition     = contains(["debug", "info", "warn", "error"], var.sip_log_level)
    error_message = "Log level must be one of: debug, info, warn, error."
  }
}

variable "allowed_cidr_blocks" {
  description = "CIDR blocks allowed to send SIP traffic to the load balancer"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "enable_ssh" {
  description = "Enable SSH access to the EC2 instance"
  type        = bool
  default     = false
}

variable "ssh_key_name" {
  description = "SSH key name for EC2 access (required if enable_ssh is true)"
  type        = string
  default     = ""
}

variable "admin_cidr_blocks" {
  description = "CIDR blocks allowed for SSH access (only used if enable_ssh is true)"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "environment" {
  description = "Environment name (e.g., dev, staging, prod)"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.environment))
    error_message = "Environment must contain only lowercase letters, numbers, and hyphens."
  }
}

variable "tags" {
  description = "Common tags to apply to all resources"
  type        = map(string)
  default     = {}
}
