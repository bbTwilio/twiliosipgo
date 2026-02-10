# SIP Proxy Module

This module deploys a SIP proxy server on AWS EC2 with a Network Load Balancer, CloudWatch monitoring, and automated bootstrapping.

## Architecture

```
                                Internet
                                    |
                                    | (SIP Traffic)
                                    |
                      Network Load Balancer (NLB)
                      - UDP:5060 (SIP)
                      - TCP:5060 (SIP)
                                    |
                                    | (Health checks on :8080/health)
                                    |
                            EC2 Instance (t3.medium)
                            - Docker Container (SIP Proxy)
                            - CloudWatch Agent
                            - Elastic IP
                                    |
                                    | (Logs)
                                    |
                            CloudWatch Logs
```

## Features

- **Network Load Balancer**: Layer 4 load balancing for SIP UDP and TCP traffic
- **Health Checks**: HTTP health checks on `/health` endpoint
- **Auto-Bootstrap**: User data script automatically installs Docker and starts SIP proxy
- **CloudWatch Monitoring**: Application logs and system metrics sent to CloudWatch
- **Elastic IP**: Static public IP for consistent addressing
- **IAM Roles**: Least-privilege IAM roles for CloudWatch and SSM access
- **Security Groups**: Configurable security groups for SIP and SSH access
- **Encrypted Storage**: EBS volumes encrypted at rest

## Usage

```hcl
module "sip_proxy" {
  source = "../../modules/sip-proxy"

  vpc_id                    = module.networking.vpc_id
  subnet_ids                = module.networking.public_subnet_ids
  instance_type             = "t3.medium"
  docker_image              = "twiliosipgo:latest"
  sip_enable_registration   = true
  sip_registration_password = "your-secure-password"
  sip_transport             = "udp"
  sip_log_level             = "info"
  allowed_cidr_blocks       = ["0.0.0.0/0"]
  enable_ssh                = true
  ssh_key_name              = "my-keypair"
  admin_cidr_blocks         = ["203.0.113.0/24"]
  environment               = "dev"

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
| vpc_id | ID of the VPC | string | - | yes |
| subnet_ids | List of subnet IDs (minimum 2) | list(string) | - | yes |
| instance_type | EC2 instance type | string | "t3.medium" | no |
| ami_id | AMI ID (defaults to latest Amazon Linux 2) | string | "" | no |
| docker_image | Docker image name | string | "twiliosipgo:latest" | no |
| docker_registry | Docker registry URL | string | "" | no |
| sip_enable_registration | Enable SIP REGISTER handling | bool | true | no |
| sip_registration_password | Password for registration auth | string | "" | no |
| sip_fallback_destination | Fallback destination SIP URI | string | "" | no |
| sip_transport | Transport protocol (udp/tcp/tls/ws) | string | "udp" | no |
| sip_log_level | Log level (debug/info/warn/error) | string | "info" | no |
| allowed_cidr_blocks | CIDRs allowed for SIP traffic | list(string) | ["0.0.0.0/0"] | no |
| enable_ssh | Enable SSH access | bool | false | no |
| ssh_key_name | SSH key name | string | "" | no |
| admin_cidr_blocks | CIDRs allowed for SSH | list(string) | ["0.0.0.0/0"] | no |
| environment | Environment name | string | - | yes |
| tags | Resource tags | map(string) | {} | no |

## Outputs

| Name | Description |
|------|-------------|
| nlb_dns_name | DNS name of the NLB (use for SIP clients) |
| nlb_arn | ARN of the Network Load Balancer |
| nlb_zone_id | Route53 zone ID for the NLB |
| instance_id | EC2 instance ID |
| instance_private_ip | Private IP of the instance |
| instance_public_ip | Elastic IP of the instance |
| security_group_id | Instance security group ID |
| nlb_security_group_id | NLB security group ID |
| iam_role_arn | IAM role ARN |
| iam_role_name | IAM role name |
| cloudwatch_log_group | CloudWatch log group name |
| target_group_sip_udp_arn | SIP UDP target group ARN |
| target_group_sip_tcp_arn | SIP TCP target group ARN |

## Monitoring

### Health Endpoints

- **Health Check**: `http://<instance-ip>:8080/health` - Returns "Alive"
- **Status**: `http://<instance-ip>:8080/status` - Returns JSON with metrics
- **Registry**: `http://<instance-ip>:8080/registry` - Returns registered users
- **Metrics**: `http://<instance-ip>:8080/metrics` - Prometheus-compatible metrics

### CloudWatch Logs

Application logs are sent to CloudWatch Logs under:
- Log Group: `/aws/sip-proxy/<environment>`
- Log Stream: `<instance-id>`

### CloudWatch Metrics

System metrics are collected:
- CPU usage (idle, iowait)
- Disk usage percentage
- Memory usage percentage
- Network statistics (TCP connections)

## Security Considerations

### Network Security

- Security groups restrict traffic to SIP ports (5060 UDP/TCP) and health check port (8080)
- SSH access is optional and should be disabled in production
- Admin CIDR blocks should be restricted to trusted IPs (not 0.0.0.0/0)
- Allowed CIDR blocks for SIP traffic should be restricted to known sources in production

### IAM Security

- Instance uses least-privilege IAM role
- CloudWatch Logs write permission scoped to specific log group
- SSM Parameter Store read permission scoped to environment prefix

### Data Security

- EBS volumes encrypted at rest using AWS-managed keys
- Registration password marked as sensitive (not logged)
- VPC Flow Logs capture network traffic for audit

## Troubleshooting

### Instance Not Healthy

Check the user data script execution:
```bash
# SSH to instance
ssh -i your-key.pem ec2-user@<instance-ip>

# View cloud-init logs
sudo cat /var/log/cloud-init-output.log

# Check Docker container status
docker ps -a

# View container logs
docker logs sip-proxy
```

### Health Check Failing

```bash
# Test health endpoint directly
curl http://localhost:8080/health

# Check if port 8080 is listening
netstat -tulpn | grep 8080

# Verify container is running
docker ps | grep sip-proxy
```

### No Logs in CloudWatch

```bash
# Check CloudWatch agent status
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a query -m ec2 -c default -s

# View CloudWatch agent logs
sudo cat /opt/aws/amazon-cloudwatch-agent/logs/amazon-cloudwatch-agent.log
```

## Cost Estimation

Estimated monthly costs for dev environment (us-east-1):

- **EC2 Instance** (t3.medium): ~$30/month
- **Network Load Balancer**: ~$16/month + $0.006/LCU-hour
- **Elastic IP**: Free (while attached)
- **EBS Storage** (20GB gp3): ~$2/month
- **CloudWatch Logs** (minimal usage): ~$1-5/month
- **Data Transfer**: Variable (depends on traffic)

**Total Estimated Cost**: ~$50-60/month for low traffic dev environment

## Future Enhancements

- Auto Scaling Group for horizontal scaling
- Application Load Balancer for HTTP endpoints (metrics, registry)
- RDS or DynamoDB for persistent user registry
- Secrets Manager for password storage
- Multi-AZ deployment for high availability
- CloudWatch Dashboard with SIP metrics
- CloudWatch Alarms for critical conditions
