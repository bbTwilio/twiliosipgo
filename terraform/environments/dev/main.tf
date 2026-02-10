# Development Environment Configuration
# Deploys SIP proxy infrastructure to AWS using reusable modules

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Environment = "dev"
      Project     = "TwilioSIPGo"
      ManagedBy   = "Terraform"
    }
  }
}

# Networking Module - VPC, Subnets, Internet Gateway
module "networking" {
  source = "../../modules/networking"

  vpc_cidr            = var.vpc_cidr
  availability_zones  = var.availability_zones
  public_subnet_cidrs = var.public_subnet_cidrs
  environment         = "dev"

  tags = {
    Environment = "dev"
    Project     = "TwilioSIPGo"
    ManagedBy   = "Terraform"
  }
}

# SIP Proxy Module - EC2, NLB, CloudWatch
module "sip_proxy" {
  source = "../../modules/sip-proxy"

  vpc_id                    = module.networking.vpc_id
  subnet_ids                = module.networking.public_subnet_ids
  instance_type             = var.instance_type
  ami_id                    = var.ami_id
  docker_image              = var.docker_image
  docker_registry           = var.docker_registry
  sip_enable_registration   = var.sip_enable_registration
  sip_registration_password = var.sip_registration_password
  sip_fallback_destination  = var.sip_fallback_destination
  sip_transport             = var.sip_transport
  sip_log_level             = var.sip_log_level
  allowed_cidr_blocks       = var.allowed_cidr_blocks
  enable_ssh                = var.enable_ssh
  ssh_key_name              = var.ssh_key_name
  admin_cidr_blocks         = var.admin_cidr_blocks
  environment               = "dev"

  tags = {
    Environment = "dev"
    Project     = "TwilioSIPGo"
    ManagedBy   = "Terraform"
  }
}
