# Terraform Infrastructure for TwilioSIPGo

This directory contains Terraform configurations for deploying the TwilioSIPGo SIP proxy server to AWS.

## Overview

The infrastructure deploys a production-ready SIP proxy with:

- **VPC Networking**: Isolated network with public subnets across multiple availability zones
- **Network Load Balancer**: Layer 4 load balancing for SIP UDP and TCP traffic
- **EC2 Instance**: Amazon Linux 2 instance running the SIP proxy in Docker
- **CloudWatch Monitoring**: Application logs and system metrics
- **Security**: Security groups, IAM roles, encrypted storage
- **High Availability**: Multi-AZ support with health checks

## Quick Start

```bash
# Navigate to dev environment
cd environments/dev

# Initialize Terraform
terraform init

# Deploy infrastructure
terraform apply

# View outputs (NLB DNS, instance IP, health URLs)
terraform output
```

See [AWS Terraform Deployment Guide](../docs/deployment/aws-terraform.md) for detailed instructions.

## Prerequisites

- **Terraform** >= 1.5.0
- **AWS CLI** configured with credentials
- **AWS Account** with permissions for VPC, EC2, NLB, IAM, CloudWatch

## Directory Structure

```
terraform/
├── README.md                    # This file
├── modules/
│   ├── networking/             # VPC, subnets, routing
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   └── README.md
│   └── sip-proxy/              # SIP proxy infrastructure
│       ├── main.tf
│       ├── variables.tf
│       ├── outputs.tf
│       ├── security_groups.tf
│       ├── user_data.sh
│       └── README.md
└── environments/
    └── dev/                    # Development environment
        ├── main.tf
        ├── variables.tf
        ├── terraform.tfvars
        ├── outputs.tf
        ├── backend.tf
        └── README.md
```

## Modules

### Networking Module

Creates VPC infrastructure with public subnets, Internet Gateway, and routing.

**Features:**
- VPC with configurable CIDR
- Public subnets across multiple AZs
- Internet Gateway with default routing
- VPC Flow Logs for security auditing

**Usage:**
```hcl
module "networking" {
  source = "../../modules/networking"

  vpc_cidr            = "10.0.0.0/16"
  availability_zones  = ["us-east-1a", "us-east-1b"]
  public_subnet_cidrs = ["10.0.1.0/24", "10.0.2.0/24"]
  environment         = "dev"
}
```

See [networking module README](modules/networking/README.md) for details.

### SIP Proxy Module

Deploys SIP proxy with EC2, Network Load Balancer, and CloudWatch monitoring.

**Features:**
- EC2 instance with auto-bootstrap
- Network Load Balancer (UDP + TCP)
- Health checks on HTTP endpoint
- CloudWatch Logs and Metrics
- IAM roles with least privilege
- Security groups with configurable rules
- Elastic IP for static addressing

**Usage:**
```hcl
module "sip_proxy" {
  source = "../../modules/sip-proxy"

  vpc_id                    = module.networking.vpc_id
  subnet_ids                = module.networking.public_subnet_ids
  instance_type             = "t3.medium"
  sip_enable_registration   = true
  sip_registration_password = "secure-password"
  environment               = "dev"
}
```

See [sip-proxy module README](modules/sip-proxy/README.md) for details.

## Environments

### Development (dev)

Configured for development and testing:
- Single EC2 instance (t3.medium)
- Open security groups (restrict for production!)
- SSH access enabled
- Cost: ~$50-60/month

Deploy:
```bash
cd environments/dev
terraform init
terraform apply
```

See [dev environment README](environments/dev/README.md) for details.

### Future Environments

Create additional environments by copying the dev configuration:

```bash
# Create staging environment
cp -r environments/dev environments/staging

# Edit staging/terraform.tfvars
# Update environment references in staging/main.tf
```

## Configuration

### Basic Configuration

Edit `terraform.tfvars` in your environment:

```hcl
# AWS region
aws_region = "us-east-1"

# Instance size
instance_type = "t3.medium"

# SIP settings
sip_enable_registration = true
sip_transport          = "udp"
sip_log_level          = "info"
```

### Security Configuration

**For production, restrict CIDR blocks:**

```hcl
# Only allow SIP traffic from known sources
allowed_cidr_blocks = ["203.0.113.0/24", "198.51.100.0/24"]

# Restrict SSH to your office IP
admin_cidr_blocks = ["198.51.100.50/32"]
```

### Registration Authentication

Enable password authentication:

```hcl
sip_enable_registration   = true
sip_registration_password = "your-secure-password"
```

### Fallback Destination

Route unregistered users to a fallback:

```hcl
sip_fallback_destination = "sip:fallback@example.com:5060"
```

## Remote State Management

For team collaboration, use S3 backend:

```bash
# Create S3 bucket
aws s3 mb s3://twiliosipgo-terraform-state

# Enable versioning
aws s3api put-bucket-versioning \
  --bucket twiliosipgo-terraform-state \
  --versioning-configuration Status=Enabled

# Create DynamoDB table for locking
aws dynamodb create-table \
  --table-name twiliosipgo-terraform-locks \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --provisioned-throughput ReadCapacityUnits=1,WriteCapacityUnits=1
```

Then uncomment backend configuration in `backend.tf` and run:

```bash
terraform init -migrate-state
```

## Deployment Workflow

### Initial Deployment

```bash
cd environments/dev
terraform init       # Download providers and modules
terraform validate   # Check configuration syntax
terraform plan       # Preview changes
terraform apply      # Deploy infrastructure
```

### Updates

```bash
terraform plan       # Review changes
terraform apply      # Apply updates
```

### Destruction

```bash
terraform destroy    # Remove all resources
```

## Testing

After deployment, verify the infrastructure:

```bash
# Get outputs
terraform output

# Test health endpoint
curl http://$(terraform output -raw instance_public_ip):8080/health

# View status
curl http://$(terraform output -raw instance_public_ip):8080/status

# Check registry
curl http://$(terraform output -raw instance_public_ip):8080/registry
```

## Monitoring

### Health Endpoints

- `/health` - Returns "Alive"
- `/status` - JSON with metrics
- `/registry` - Registered users
- `/metrics` - Prometheus metrics

### CloudWatch

**Logs:**
- Log Group: `/aws/sip-proxy/{environment}`
- Contains Docker container logs

**Metrics:**
- CPU usage
- Disk usage
- Memory usage
- Network statistics

View logs:
```bash
aws logs tail /aws/sip-proxy/dev --follow
```

## Cost Estimation

Estimated monthly costs (us-east-1):

| Resource | Dev Cost |
|----------|----------|
| EC2 (t3.medium) | ~$30 |
| Network Load Balancer | ~$16 + traffic |
| EBS Storage (20GB) | ~$2 |
| CloudWatch Logs | ~$1-5 |
| **Total** | **~$50-60** |

Cost optimization:
- Use t3.small for lower traffic (~$15/month)
- Destroy dev environment when not in use
- Reduce CloudWatch log retention

## Troubleshooting

### Common Issues

**Issue**: Health check failing
```bash
# SSH to instance
ssh -i ~/.ssh/key.pem ec2-user@<instance-ip>

# Check container
docker ps -a
docker logs sip-proxy

# Check bootstrap logs
sudo cat /var/log/cloud-init-output.log
```

**Issue**: No logs in CloudWatch
```bash
# Check CloudWatch agent status
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a query -m ec2 -c default -s
```

**Issue**: Terraform errors
```bash
# Re-initialize
rm -rf .terraform .terraform.lock.hcl
terraform init

# Validate
terraform validate
```

See [Troubleshooting Guide](../docs/operations/troubleshooting.md) for more details.

## Security Best Practices

1. **Restrict CIDR Blocks**: Don't use 0.0.0.0/0 in production
2. **Use SSH Keys**: Always use key pairs for SSH access
3. **Enable Encryption**: EBS volumes encrypted by default
4. **Least Privilege IAM**: Instance role has minimal permissions
5. **Regular Updates**: Keep AMI and Docker images updated
6. **Audit Logs**: Review VPC Flow Logs and CloudWatch Logs
7. **Secrets Management**: Use AWS Secrets Manager for passwords (future enhancement)

## Future Enhancements

- Auto Scaling Group for horizontal scaling
- Application Load Balancer for HTTP endpoints
- RDS or DynamoDB for persistent registry
- CloudWatch Dashboard with SIP metrics
- CloudWatch Alarms for critical conditions
- Multi-region deployment
- Blue-green deployment support
- Kubernetes/ECS support

## Resources

- [AWS Terraform Deployment Guide](../docs/deployment/aws-terraform.md)
- [Troubleshooting Guide](../docs/operations/troubleshooting.md)
- [Networking Module README](modules/networking/README.md)
- [SIP Proxy Module README](modules/sip-proxy/README.md)
- [Dev Environment README](environments/dev/README.md)

## Support

For issues or questions:
- Review documentation in `docs/` directory
- Check AWS Console for resource status
- Review CloudWatch Logs for application errors
- Open GitHub issue for bugs or feature requests
