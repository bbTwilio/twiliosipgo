# Networking Module

This module creates a VPC with public subnets, an Internet Gateway, and routing infrastructure for the SIP proxy deployment.

## Architecture

```
Internet
   |
   | (0.0.0.0/0)
   |
Internet Gateway
   |
   |--- Route Table (Public)
   |
   +--- Public Subnet (AZ-1) - 10.0.1.0/24
   |
   +--- Public Subnet (AZ-2) - 10.0.2.0/24
```

## Features

- VPC with configurable CIDR block
- Multiple public subnets across availability zones
- Internet Gateway with default routing
- VPC Flow Logs for security auditing
- DNS hostname and DNS support enabled

## Usage

```hcl
module "networking" {
  source = "../../modules/networking"

  vpc_cidr             = "10.0.0.0/16"
  availability_zones   = ["us-east-1a", "us-east-1b"]
  public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]
  environment          = "dev"

  tags = {
    Environment = "dev"
    Project     = "TwilioSIPGo"
    ManagedBy   = "Terraform"
  }
}
```

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|----------|
| vpc_cidr | CIDR block for VPC | string | "10.0.0.0/16" | no |
| availability_zones | List of availability zones | list(string) | ["us-east-1a", "us-east-1b"] | no |
| public_subnet_cidrs | CIDR blocks for public subnets | list(string) | ["10.0.1.0/24", "10.0.2.0/24"] | no |
| environment | Environment name (e.g., dev, staging, prod) | string | - | yes |
| tags | Common tags to apply to all resources | map(string) | {} | no |

## Outputs

| Name | Description |
|------|-------------|
| vpc_id | ID of the VPC |
| vpc_cidr_block | CIDR block of the VPC |
| public_subnet_ids | List of public subnet IDs |
| public_subnet_cidrs | List of public subnet CIDR blocks |
| internet_gateway_id | ID of the Internet Gateway |
| availability_zones | List of availability zones used |
| public_route_table_id | ID of the public route table |

## Security Considerations

- VPC Flow Logs capture all network traffic for security auditing
- Flow logs are retained for 7 days (configurable in code)
- Public subnets have auto-assign public IP enabled for instances
- DNS resolution enabled for private and public hostnames

## Future Enhancements

- Private subnets with NAT Gateway
- VPC peering support
- Network ACLs for additional security
- VPN Gateway for hybrid connectivity
