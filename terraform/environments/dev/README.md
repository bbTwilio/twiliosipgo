# Development Environment

This directory contains Terraform configuration for deploying the SIP proxy to a development environment on AWS.

## Quick Start

```bash
# Navigate to this directory
cd terraform/environments/dev

# Initialize Terraform
terraform init

# Review the deployment plan
terraform plan

# Deploy the infrastructure
terraform apply

# View outputs (NLB DNS, instance IP, health check URL)
terraform output
```

## Prerequisites

1. **Terraform** >= 1.5.0 installed
2. **AWS CLI** configured with valid credentials
3. **AWS Account** with permissions to create:
   - VPC, Subnets, Internet Gateway, Route Tables
   - EC2 instances, Elastic IPs, Security Groups
   - Network Load Balancer, Target Groups
   - IAM Roles and Policies
   - CloudWatch Log Groups

4. **(Optional) SSH Key Pair** created in AWS for instance access

## Configuration

### Required Changes

Before deploying, review and customize `terraform.tfvars`:

1. **SSH Access**: If you want SSH access, create an EC2 key pair first:
   ```bash
   aws ec2 create-key-pair --key-name my-sip-proxy-key --query 'KeyMaterial' --output text > ~/.ssh/my-sip-proxy-key.pem
   chmod 400 ~/.ssh/my-sip-proxy-key.pem
   ```
   Then set `ssh_key_name = "my-sip-proxy-key"` in `terraform.tfvars`

2. **Security**: Restrict CIDR blocks for production deployments:
   ```hcl
   allowed_cidr_blocks = ["203.0.113.0/24"]  # Your SIP clients
   admin_cidr_blocks   = ["198.51.100.50/32"] # Your office IP
   ```

3. **Registration Password**: For authentication, set a secure password:
   ```hcl
   sip_registration_password = "your-secure-password-here"
   ```

### Optional: Remote State

For team collaboration, configure S3 backend:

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

# Uncomment backend configuration in backend.tf
# Then migrate state
terraform init -migrate-state
```

## Deployment

### First Deployment

```bash
# Initialize (download providers and modules)
terraform init

# Validate configuration
terraform validate

# Preview changes
terraform plan

# Deploy (will prompt for confirmation)
terraform apply

# Or deploy without confirmation (use carefully!)
terraform apply -auto-approve
```

### Outputs

After deployment, you'll see:

```
Outputs:

nlb_dns_name = "dev-sip-proxy-nlb-1234567890.elb.us-east-1.amazonaws.com"
instance_public_ip = "54.123.45.67"
health_check_url = "http://54.123.45.67:8080/health"
registry_debug_url = "http://54.123.45.67:8080/registry"
```

## Testing the Deployment

### 1. Wait for Instance to be Healthy

It takes 2-3 minutes for the instance to bootstrap. Monitor health:

```bash
# Get instance IP
INSTANCE_IP=$(terraform output -raw instance_public_ip)

# Check health endpoint (wait for "Alive")
while ! curl -f http://$INSTANCE_IP:8080/health 2>/dev/null; do
  echo "Waiting for instance to be healthy..."
  sleep 10
done
echo "Instance is healthy!"
```

### 2. Verify Health Endpoints

```bash
# Health check
curl http://$INSTANCE_IP:8080/health

# Status (shows metrics)
curl http://$INSTANCE_IP:8080/status

# Registry (shows registered users)
curl http://$INSTANCE_IP:8080/registry

# Metrics (Prometheus format)
curl http://$INSTANCE_IP:8080/metrics
```

### 3. Configure SIP Client

Use a SIP client like Linphone or Zoiper:

**Configuration:**
- **SIP Server**: Use NLB DNS name from outputs
- **Port**: 5060
- **Transport**: UDP
- **Username**: Any username (e.g., "alice")
- **Password**: Value from `sip_registration_password` (if set)

**Test Commands:**
```bash
# Get NLB DNS name
NLB_DNS=$(terraform output -raw nlb_dns_name)

# Send SIP OPTIONS (replace with your SIP client)
sip-simple-client --sip-address="$NLB_DNS:5060" --method=OPTIONS
```

### 4. View Logs

```bash
# CloudWatch log group name
LOG_GROUP=$(terraform output -raw cloudwatch_log_group)

# View recent logs (requires AWS CLI)
aws logs tail $LOG_GROUP --follow

# Or SSH to instance (if enabled)
ssh -i ~/.ssh/my-sip-proxy-key.pem ec2-user@$INSTANCE_IP
docker logs sip-proxy
```

## Updating the Deployment

```bash
# Modify terraform.tfvars or variables
# Then apply changes
terraform plan
terraform apply
```

**Note**: Some changes (like instance type) require instance replacement. Terraform will show this in the plan.

## Destroying the Infrastructure

```bash
# Preview what will be destroyed
terraform plan -destroy

# Destroy all resources
terraform destroy

# Or without confirmation
terraform destroy -auto-approve
```

**WARNING**: This will delete all resources and data. Make sure you have backups if needed.

## Cost Estimation

Estimated monthly costs for this dev environment:

| Resource | Estimated Cost |
|----------|----------------|
| EC2 (t3.medium) | ~$30/month |
| Network Load Balancer | ~$16/month base + $0.006/LCU-hour |
| Elastic IP | Free (while attached) |
| EBS Storage (20GB gp3) | ~$2/month |
| CloudWatch Logs | ~$1-5/month (depends on traffic) |
| Data Transfer | Variable (depends on SIP traffic) |
| **Total** | **~$50-60/month** |

To reduce costs:
- Use `t3.small` instead of `t3.medium` (cuts instance cost in half)
- Delete resources when not in use: `terraform destroy`
- Set shorter CloudWatch log retention

## Troubleshooting

### Health Check Failing

```bash
# SSH to instance
ssh -i ~/.ssh/my-sip-proxy-key.pem ec2-user@$INSTANCE_IP

# Check Docker container
docker ps -a
docker logs sip-proxy

# View bootstrap logs
sudo cat /var/log/cloud-init-output.log

# Check if ports are listening
sudo netstat -tulpn | grep -E '5060|8080'
```

### No Logs in CloudWatch

```bash
# Check CloudWatch agent status
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a query -m ec2 -c default -s

# View agent logs
sudo cat /opt/aws/amazon-cloudwatch-agent/logs/amazon-cloudwatch-agent.log
```

### SIP Registration Failing

```bash
# Check if registration is enabled
curl http://$INSTANCE_IP:8080/status | jq .

# View registry
curl http://$INSTANCE_IP:8080/registry

# Check Docker logs for errors
docker logs sip-proxy | grep -i register
```

### Terraform Errors

```bash
# Re-initialize if provider issues
rm -rf .terraform .terraform.lock.hcl
terraform init

# Refresh state if out of sync
terraform refresh

# Fix formatting
terraform fmt

# Validate configuration
terraform validate
```

## Next Steps

- Review [AWS Terraform Deployment Guide](../../../docs/deployment/aws-terraform.md) for detailed instructions
- Set up CloudWatch alarms for monitoring
- Configure Route53 for custom domain
- Add staging environment: `cp -r dev ../staging`
- Set up CI/CD pipeline for automated deployments

## Support

For issues or questions:
- Check [Troubleshooting Guide](../../../docs/operations/troubleshooting.md)
- Review CloudWatch logs for errors
- Check AWS Console for resource status
- Open GitHub issue if problem persists
