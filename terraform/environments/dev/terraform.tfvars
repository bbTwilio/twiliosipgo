# Development Environment Configuration
# Customize these values for your deployment

# AWS Configuration
aws_region = "us-east-1"

# Networking
vpc_cidr            = "10.0.0.0/16"
availability_zones  = ["us-east-1a", "us-east-1b"]
public_subnet_cidrs = ["10.0.1.0/24", "10.0.2.0/24"]

# Compute
instance_type = "t3.medium"

# Docker (leave empty to build from source)
docker_image    = "twiliosipgo:latest"
docker_registry = ""

# SIP Configuration
sip_enable_registration = true
sip_transport           = "udp"
sip_log_level           = "info"

# Optional: Set a fallback destination for unregistered users
# sip_fallback_destination = "sip:fallback@example.com:5060"

# Optional: Set a registration password for authentication
# sip_registration_password = "your-secure-password-here"

# Security
allowed_cidr_blocks = ["0.0.0.0/0"] # WARNING: Open for dev; restrict to known IPs in production
enable_ssh          = true
admin_cidr_blocks   = ["0.0.0.0/0"] # WARNING: Restrict to your IP address in production

# Optional: SSH key for EC2 access (create key in AWS console first)
# ssh_key_name = "my-keypair"
