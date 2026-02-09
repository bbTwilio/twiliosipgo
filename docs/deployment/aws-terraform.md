# AWS Terraform Deployment Guide

This guide walks through deploying the TwilioSIPGo SIP proxy server to AWS using Terraform infrastructure-as-code.

## Table of Contents

1. [Prerequisites](#prerequisites)
2. [Initial Setup](#initial-setup)
3. [Configuration](#configuration)
4. [Deployment Steps](#deployment-steps)
5. [Testing the Deployment](#testing-the-deployment)
6. [Updating Infrastructure](#updating-infrastructure)
7. [Destroying Infrastructure](#destroying-infrastructure)
8. [Cost Estimation](#cost-estimation)
9. [Troubleshooting](#troubleshooting)

## Prerequisites

### Required Software

- **Terraform** >= 1.5.0
  ```bash
  # Install on macOS
  brew install terraform

  # Install on Linux
  wget https://releases.hashicorp.com/terraform/1.5.0/terraform_1.5.0_linux_amd64.zip
  unzip terraform_1.5.0_linux_amd64.zip
  sudo mv terraform /usr/local/bin/

  # Verify installation
  terraform version
  ```

- **AWS CLI** >= 2.0
  ```bash
  # Install on macOS
  brew install awscli

  # Install on Linux
  curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
  unzip awscliv2.zip
  sudo ./aws/install

  # Verify installation
  aws --version
  ```

### AWS Account Setup

1. **Create AWS Account** (if you don't have one)
   - Visit https://aws.amazon.com
   - Follow signup process

2. **Create IAM User with Programmatic Access**
   ```bash
   # Using AWS Console:
   # 1. Navigate to IAM > Users > Add User
   # 2. Username: terraform-user
   # 3. Access type: Programmatic access
   # 4. Attach policies (see below)
   # 5. Save Access Key ID and Secret Access Key
   ```

3. **Required IAM Permissions**

   Attach these AWS managed policies to your IAM user:
   - `AmazonEC2FullAccess`
   - `AmazonVPCFullAccess`
   - `ElasticLoadBalancingFullAccess`
   - `CloudWatchLogsFullAccess`
   - `IAMFullAccess` (for creating instance roles)

   Or create a custom policy:
   ```json
   {
     "Version": "2012-10-17",
     "Statement": [
       {
         "Effect": "Allow",
         "Action": [
           "ec2:*",
           "elasticloadbalancing:*",
           "logs:*",
           "iam:CreateRole",
           "iam:PutRolePolicy",
           "iam:GetRole",
           "iam:DeleteRole",
           "iam:DeleteRolePolicy",
           "iam:CreateInstanceProfile",
           "iam:AddRoleToInstanceProfile",
           "iam:RemoveRoleFromInstanceProfile",
           "iam:DeleteInstanceProfile",
           "iam:GetInstanceProfile",
           "iam:PassRole"
         ],
         "Resource": "*"
       }
     ]
   }
   ```

4. **Configure AWS CLI**
   ```bash
   aws configure
   # AWS Access Key ID: <your-access-key>
   # AWS Secret Access Key: <your-secret-key>
   # Default region name: us-east-1
   # Default output format: json

   # Verify configuration
   aws sts get-caller-identity
   ```

### Optional: SSH Key Pair

Create an SSH key pair for instance access:

```bash
# Create key pair in AWS
aws ec2 create-key-pair \
  --key-name sip-proxy-key \
  --query 'KeyMaterial' \
  --output text > ~/.ssh/sip-proxy-key.pem

# Set permissions
chmod 400 ~/.ssh/sip-proxy-key.pem

# Verify key was created
aws ec2 describe-key-pairs --key-names sip-proxy-key
```

## Initial Setup

### 1. Clone Repository

```bash
git clone https://github.com/yourusername/twiliosipgo.git
cd twiliosipgo
```

### 2. Navigate to Dev Environment

```bash
cd terraform/environments/dev
```

### 3. Review Configuration Files

```bash
# List files
ls -la

# main.tf         - Main Terraform configuration
# variables.tf    - Variable definitions
# terraform.tfvars - Variable values (customize this!)
# outputs.tf      - Output definitions
# backend.tf      - Backend configuration (optional)
# README.md       - Environment documentation
```

### 4. (Optional) Configure Remote State

For team collaboration or production use, configure S3 backend:

```bash
# Create S3 bucket for state
aws s3 mb s3://twiliosipgo-terraform-state --region us-east-1

# Enable versioning
aws s3api put-bucket-versioning \
  --bucket twiliosipgo-terraform-state \
  --versioning-configuration Status=Enabled

# Enable encryption
aws s3api put-bucket-encryption \
  --bucket twiliosipgo-terraform-state \
  --server-side-encryption-configuration '{
    "Rules": [{
      "ApplyServerSideEncryptionByDefault": {
        "SSEAlgorithm": "AES256"
      }
    }]
  }'

# Create DynamoDB table for state locking
aws dynamodb create-table \
  --table-name twiliosipgo-terraform-locks \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --provisioned-throughput ReadCapacityUnits=1,WriteCapacityUnits=1 \
  --region us-east-1

# Uncomment backend configuration in backend.tf
# Then initialize with backend
terraform init -migrate-state
```

## Configuration

### Customize terraform.tfvars

Edit `terraform.tfvars` to customize your deployment:

```hcl
# terraform.tfvars

# AWS Configuration
aws_region = "us-east-1"  # Change to your preferred region

# Networking
vpc_cidr            = "10.0.0.0/16"
availability_zones  = ["us-east-1a", "us-east-1b"]
public_subnet_cidrs = ["10.0.1.0/24", "10.0.2.0/24"]

# Compute
instance_type = "t3.medium"  # Or t3.small for lower cost

# Docker Configuration
docker_image    = "twiliosipgo:latest"
docker_registry = ""  # Leave empty to build from source

# SIP Configuration
sip_enable_registration = true
sip_transport           = "udp"
sip_log_level           = "info"

# Optional: Fallback destination for unregistered users
# sip_fallback_destination = "sip:fallback@example.com:5060"

# Optional: Registration password for authentication
# sip_registration_password = "your-secure-password-here"

# Security Configuration
allowed_cidr_blocks = ["0.0.0.0/0"]  # WARNING: Restrict in production!
enable_ssh          = true
admin_cidr_blocks   = ["0.0.0.0/0"]  # WARNING: Restrict to your IP!

# SSH Key (if enable_ssh is true)
ssh_key_name = "sip-proxy-key"  # Name of your EC2 key pair
```

### Security Hardening for Production

**IMPORTANT**: For production deployments, restrict CIDR blocks:

```hcl
# Only allow SIP traffic from known sources
allowed_cidr_blocks = [
  "203.0.113.0/24",   # Your SIP client network
  "198.51.100.0/24"   # Partner network
]

# Only allow SSH from your office IP
admin_cidr_blocks = ["198.51.100.50/32"]  # Your office IP

# Enable registration password
sip_registration_password = "use-a-strong-password-here"
```

### Configuration Options Explained

| Variable | Description | Default | Production Recommendation |
|----------|-------------|---------|---------------------------|
| `aws_region` | AWS region to deploy to | `us-east-1` | Choose closest to your users |
| `instance_type` | EC2 instance size | `t3.medium` | t3.medium or larger for production |
| `sip_enable_registration` | Enable SIP REGISTER | `true` | `true` for user registration |
| `sip_registration_password` | Auth password | (empty) | Set strong password for production |
| `sip_transport` | Transport protocol | `udp` | `udp` (most compatible) |
| `sip_log_level` | Logging verbosity | `info` | `info` or `warn` for production |
| `allowed_cidr_blocks` | Who can send SIP traffic | `0.0.0.0/0` | Restrict to known networks |
| `enable_ssh` | Enable SSH access | `true` | `false` or restrict heavily |
| `admin_cidr_blocks` | Who can SSH | `0.0.0.0/0` | Your office IP only |

## Deployment Steps

### 1. Initialize Terraform

Download providers and modules:

```bash
cd terraform/environments/dev
terraform init
```

Expected output:
```
Initializing modules...
Initializing the backend...
Initializing provider plugins...
- Finding hashicorp/aws versions matching "~> 5.0"...
- Installing hashicorp/aws v5.x.x...

Terraform has been successfully initialized!
```

### 2. Validate Configuration

Check for syntax errors:

```bash
terraform validate
```

Expected output:
```
Success! The configuration is valid.
```

### 3. Format Code (Optional)

Format Terraform files consistently:

```bash
terraform fmt -recursive
```

### 4. Review Deployment Plan

Preview what will be created:

```bash
terraform plan
```

Review the output carefully. You should see:
- VPC and networking resources
- EC2 instance
- Network Load Balancer
- Security groups
- IAM roles
- CloudWatch log groups

Expected resource count: ~25-30 resources

### 5. Deploy Infrastructure

Apply the configuration:

```bash
terraform apply
```

Terraform will prompt for confirmation:
```
Do you want to perform these actions?
  Terraform will perform the actions described above.
  Only 'yes' will be accepted to approve.

  Enter a value: yes
```

Type `yes` and press Enter.

Deployment takes approximately 3-5 minutes.

### 6. Save Outputs

After deployment completes, Terraform will display outputs:

```
Outputs:

nlb_dns_name = "dev-sip-proxy-nlb-1234567890.elb.us-east-1.amazonaws.com"
instance_public_ip = "54.123.45.67"
instance_id = "i-0123456789abcdef0"
health_check_url = "http://54.123.45.67:8080/health"
registry_debug_url = "http://54.123.45.67:8080/registry"
ssh_command = "ssh -i ~/.ssh/sip-proxy-key.pem ec2-user@54.123.45.67"
```

Save these values for testing and access.

## Testing the Deployment

### 1. Wait for Instance Bootstrap

The instance needs 2-3 minutes to:
- Install Docker
- Pull/build SIP proxy image
- Start container
- Install CloudWatch agent

Monitor bootstrap progress:

```bash
# Get instance IP
INSTANCE_IP=$(terraform output -raw instance_public_ip)

# Poll health endpoint (Ctrl+C to stop)
while true; do
  if curl -f http://$INSTANCE_IP:8080/health 2>/dev/null; then
    echo -e "\n✓ Instance is healthy!"
    break
  else
    echo -n "."
    sleep 10
  fi
done
```

### 2. Verify Health Endpoints

```bash
# Health check (should return "Alive")
curl http://$INSTANCE_IP:8080/health

# Status endpoint (JSON with metrics)
curl http://$INSTANCE_IP:8080/status | jq .

# Registry endpoint (empty initially)
curl http://$INSTANCE_IP:8080/registry | jq .

# Metrics endpoint (Prometheus format)
curl http://$INSTANCE_IP:8080/metrics
```

Expected `/status` response:
```json
{
  "status": "healthy",
  "registered_users": 0,
  "uptime_seconds": 120,
  "version": "1.0.0"
}
```

### 3. Check Load Balancer Health

Verify NLB target health:

```bash
# Get target group ARN
TG_ARN=$(aws elbv2 describe-target-groups \
  --names dev-sip-udp-tg \
  --query 'TargetGroups[0].TargetGroupArn' \
  --output text)

# Check target health
aws elbv2 describe-target-health \
  --target-group-arn $TG_ARN

# Should show:
# "TargetHealth": {
#   "State": "healthy"
# }
```

### 4. Configure SIP Client

Use a SIP softphone like **Linphone** or **Zoiper**:

**Server Configuration:**
```
SIP Server: <nlb-dns-name-from-output>
Port: 5060
Transport: UDP
Username: alice  (or any username)
Password: <sip_registration_password-if-set>
```

**Example with Linphone (GUI):**
1. Open Linphone
2. Preferences > Manage SIP Accounts > Add
3. Username: `alice`
4. SIP Domain: `<nlb-dns-name>`
5. Password: `<your-password>` (if set)
6. Transport: UDP
7. Save and register

### 5. Test SIP Registration

```bash
# View registered users
curl http://$INSTANCE_IP:8080/registry | jq .

# Should show your registered user:
# [
#   {
#     "username": "alice",
#     "contact": "sip:alice@client-ip:port",
#     "expires": "2024-01-01T12:00:00Z"
#   }
# ]
```

### 6. View Logs

**CloudWatch Logs:**
```bash
# Get log group name
LOG_GROUP=$(terraform output -raw cloudwatch_log_group)

# Tail logs in real-time
aws logs tail $LOG_GROUP --follow --format short

# Or view in AWS Console:
# https://console.aws.amazon.com/cloudwatch/home?region=us-east-1#logsV2:log-groups
```

**SSH to Instance (if enabled):**
```bash
# Use SSH command from output
ssh -i ~/.ssh/sip-proxy-key.pem ec2-user@$INSTANCE_IP

# View Docker logs
docker logs sip-proxy

# View bootstrap logs
sudo cat /var/log/cloud-init-output.log

# Exit SSH
exit
```

### 7. Performance Test (Optional)

Send test SIP traffic:

```bash
# Install SIPp (SIP testing tool)
# macOS: brew install sipp
# Linux: apt-get install sipp

# Get NLB DNS name
NLB_DNS=$(terraform output -raw nlb_dns_name)

# Send 10 SIP OPTIONS requests
sipp -sn uac \
  -s alice \
  -r 1 \
  -m 10 \
  $NLB_DNS:5060
```

## Updating Infrastructure

### Modify Configuration

1. Edit `terraform.tfvars`:
   ```hcl
   # Change instance type
   instance_type = "t3.large"

   # Update log level
   sip_log_level = "debug"
   ```

2. Review changes:
   ```bash
   terraform plan
   ```

3. Apply changes:
   ```bash
   terraform apply
   ```

### Important Notes on Updates

- **Instance Type Changes**: Requires instance replacement (downtime)
- **Security Group Changes**: Applied without downtime
- **User Data Changes**: Requires instance replacement
- **Configuration Variables**: May require container restart

### Rolling Back Changes

```bash
# View previous state versions (if using remote backend)
terraform state list

# Roll back by reverting terraform.tfvars and re-applying
git checkout HEAD~1 terraform.tfvars
terraform apply
```

## Destroying Infrastructure

### Clean Teardown

Remove all resources:

```bash
# Preview what will be destroyed
terraform plan -destroy

# Destroy infrastructure
terraform destroy
```

Terraform will prompt for confirmation:
```
Do you really want to destroy all resources?
  Terraform will destroy all your managed infrastructure, as shown above.
  There is no undo. Only 'yes' will be accepted to confirm.

  Enter a value: yes
```

Type `yes` to confirm.

### Verify Cleanup

```bash
# Check VPCs
aws ec2 describe-vpcs --filters "Name=tag:Project,Values=TwilioSIPGo"

# Check instances
aws ec2 describe-instances --filters "Name=tag:Project,Values=TwilioSIPGo"

# Check load balancers
aws elbv2 describe-load-balancers --query 'LoadBalancers[?contains(LoadBalancerName, `sip-proxy`)]'

# All should return empty results
```

### Troubleshooting Destroy Failures

If destroy fails:

```bash
# Identify stuck resources
terraform show

# Manually delete stuck resources in AWS Console

# Retry destroy
terraform destroy

# Force remove from state (last resort)
terraform state rm <resource-address>
```

## Cost Estimation

### Monthly Costs (us-east-1)

**Development Environment:**

| Resource | Configuration | Monthly Cost |
|----------|---------------|--------------|
| EC2 Instance | t3.medium (2 vCPU, 4 GB) | $30.37 |
| Network Load Balancer | Base cost | $16.20 |
| NLB Data Processing | 1 GB/hour (~730 GB/month) | $4.38 |
| Elastic IP | Attached to instance | $0.00 |
| EBS Volume | 20 GB gp3 | $1.60 |
| CloudWatch Logs | 5 GB ingested, 7 days retention | $2.50 |
| CloudWatch Metrics | Custom metrics | $0.30 |
| Data Transfer | 10 GB outbound | $0.90 |
| **Subtotal** | | **$56.25** |
| **Estimated Total** | With buffer | **$60-70/month** |

**Production Environment (estimate):**

| Resource | Configuration | Monthly Cost |
|----------|---------------|--------------|
| EC2 Instances | 2x t3.large (2 vCPU, 8 GB) | $121.47 |
| Network Load Balancer | Base + higher traffic | $25.00 |
| EBS Volumes | 2x 30 GB gp3 | $4.80 |
| CloudWatch | Higher volume | $10.00 |
| Data Transfer | 100 GB outbound | $9.00 |
| **Estimated Total** | | **$170-200/month** |

### Cost Optimization Tips

1. **Use Smaller Instance**:
   - t3.small: ~$15/month (50% savings)
   - Suitable for low-traffic dev/test

2. **Reserved Instances** (production):
   - 1-year: 40% savings
   - 3-year: 60% savings

3. **Destroy When Idle**:
   ```bash
   # Stop dev environment after work
   terraform destroy

   # Recreate next day
   terraform apply
   ```

4. **Reduce CloudWatch Retention**:
   - Change from 7 days to 1 day
   - Edit `retention_in_days` in modules

5. **Use Spot Instances** (advanced):
   - 70% discount for non-critical workloads
   - Requires additional Terraform configuration

### Cost Monitoring

Set up billing alerts:

```bash
# Create SNS topic for alerts
aws sns create-topic --name billing-alerts

# Subscribe email
aws sns subscribe \
  --topic-arn arn:aws:sns:us-east-1:ACCOUNT-ID:billing-alerts \
  --protocol email \
  --notification-endpoint your-email@example.com

# Create billing alarm (requires us-east-1 region)
aws cloudwatch put-metric-alarm \
  --alarm-name sip-proxy-billing-alert \
  --alarm-description "Alert when monthly charges exceed $100" \
  --metric-name EstimatedCharges \
  --namespace AWS/Billing \
  --statistic Maximum \
  --period 21600 \
  --evaluation-periods 1 \
  --threshold 100 \
  --comparison-operator GreaterThanThreshold \
  --alarm-actions arn:aws:sns:us-east-1:ACCOUNT-ID:billing-alerts
```

## Troubleshooting

### Terraform Errors

**Error: Provider configuration not found**
```bash
# Solution: Re-initialize
rm -rf .terraform .terraform.lock.hcl
terraform init
```

**Error: Insufficient IAM permissions**
```bash
# Solution: Check IAM policy attached to user
aws iam list-attached-user-policies --user-name terraform-user

# Add required policies in AWS Console
```

**Error: Resource already exists**
```bash
# Solution: Import existing resource
terraform import <resource-type>.<resource-name> <resource-id>

# Example:
terraform import aws_vpc.main vpc-1234567890
```

### Deployment Issues

**Health check failing after 10 minutes**
```bash
# SSH to instance
ssh -i ~/.ssh/sip-proxy-key.pem ec2-user@$INSTANCE_IP

# Check bootstrap logs
sudo cat /var/log/cloud-init-output.log

# Check Docker container
docker ps -a
docker logs sip-proxy

# Common issues:
# - Docker image failed to pull/build
# - Port 5060 or 8080 already in use
# - Application crashed on startup
```

**No logs in CloudWatch**
```bash
# Check CloudWatch agent status
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a query -m ec2 -c default -s

# If not running, check agent logs
sudo cat /opt/aws/amazon-cloudwatch-agent/logs/amazon-cloudwatch-agent.log

# Restart agent
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config \
  -m ec2 \
  -s \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/config.json
```

**SIP clients can't connect**
```bash
# Check security group rules
aws ec2 describe-security-groups \
  --filters "Name=tag:Environment,Values=dev" \
  --query 'SecurityGroups[*].[GroupId,GroupName,IpPermissions]'

# Verify NLB listeners
aws elbv2 describe-listeners \
  --load-balancer-arn $(terraform output -raw nlb_arn)

# Test connectivity from client
nc -vuz <nlb-dns> 5060  # UDP test
nc -vz <nlb-dns> 5060   # TCP test
```

See [Troubleshooting Guide](../operations/troubleshooting.md) for more issues and solutions.

## Next Steps

1. **Set Up Monitoring**:
   - Create CloudWatch Dashboard
   - Configure CloudWatch Alarms
   - Set up Slack/PagerDuty notifications

2. **Configure Custom Domain**:
   ```bash
   # Create Route53 hosted zone
   aws route53 create-hosted-zone --name sip.example.com

   # Add alias record pointing to NLB
   # (Use Terraform aws_route53_record resource)
   ```

3. **Enable TLS** (future enhancement):
   - Generate SSL certificate
   - Update transport to "tls"
   - Configure certificate in user data

4. **Deploy to Staging/Production**:
   ```bash
   # Copy dev environment
   cp -r terraform/environments/dev terraform/environments/prod

   # Update terraform.tfvars with production settings
   # Deploy
   cd terraform/environments/prod
   terraform init
   terraform apply
   ```

5. **Set Up CI/CD** (advanced):
   - GitHub Actions for automated deployments
   - Terraform Cloud for remote execution
   - Automated testing before deployment

## Additional Resources

- [Terraform AWS Provider Docs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [AWS EC2 Documentation](https://docs.aws.amazon.com/ec2/)
- [AWS Network Load Balancer Guide](https://docs.aws.amazon.com/elasticloadbalancing/latest/network/)
- [Project README](../../README.md)
- [Troubleshooting Guide](../operations/troubleshooting.md)
- [Terraform Module Documentation](../../terraform/README.md)

## Support

For issues or questions:
- Review this guide and troubleshooting section
- Check CloudWatch Logs for application errors
- Verify AWS Console for resource status
- Open GitHub issue with:
  - Terraform version
  - Error message/logs
  - Steps to reproduce
