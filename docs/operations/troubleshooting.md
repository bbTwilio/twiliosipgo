# Troubleshooting Guide

This guide covers common issues and solutions for operating the TwilioSIPGo SIP proxy server.

## Table of Contents

1. [Health Check Failures](#health-check-failures)
2. [SIP Registration Failures](#sip-registration-failures)
3. [Call Setup Issues](#call-setup-issues)
4. [High Latency](#high-latency)
5. [Port Conflicts](#port-conflicts)
6. [CloudWatch Logs Not Appearing](#cloudwatch-logs-not-appearing)
7. [Terraform Apply Failures](#terraform-apply-failures)
8. [Debugging Tools and Techniques](#debugging-tools-and-techniques)

---

## Health Check Failures

### Symptoms

- Network Load Balancer shows target as "unhealthy"
- Health check endpoint returns errors or times out
- Cannot access `http://<instance-ip>:8080/health`

### Common Causes

1. **Application not started**
2. **Port 8080 blocked by security group or firewall**
3. **Health endpoint failing**
4. **Docker container crashed**

### Solutions

#### 1. Verify Container Status

```bash
# SSH to instance
ssh -i ~/.ssh/key.pem ec2-user@<instance-ip>

# Check if container is running
docker ps -a

# Expected output:
# CONTAINER ID   IMAGE              STATUS          PORTS
# abc123def456   twiliosipgo:latest Up 10 minutes   0.0.0.0:5060->5060/udp, 0.0.0.0:8080->8080/tcp
```

**If container is not running:**

```bash
# View container logs
docker logs sip-proxy

# Common errors:
# - "bind: address already in use" → Port conflict (see Port Conflicts section)
# - "configuration error" → Invalid environment variables
# - "panic" → Application crash (check logs for stack trace)

# Restart container
docker restart sip-proxy

# If restart fails, check bootstrap logs
sudo cat /var/log/cloud-init-output.log
```

#### 2. Test Health Endpoint Directly

```bash
# From instance (SSH)
curl http://localhost:8080/health

# Expected: "Alive"

# If fails with "Connection refused":
# - Port 8080 not listening
# - Application crashed

# Check listening ports
sudo netstat -tulpn | grep 8080

# Should show:
# tcp6  0  0 :::8080  :::*  LISTEN  <pid>/docker-proxy
```

#### 3. Verify Security Groups

```bash
# Check security group rules (from local machine)
aws ec2 describe-security-groups \
  --group-ids <sg-id> \
  --query 'SecurityGroups[*].IpPermissions[]'

# Ensure port 8080 is open from VPC CIDR
# Ingress rule should allow:
# - Port: 8080
# - Protocol: TCP
# - Source: VPC CIDR (10.0.0.0/16)
```

**Fix in Terraform:**

```hcl
# In security_groups.tf
ingress {
  from_port   = 8080
  to_port     = 8080
  protocol    = "tcp"
  cidr_blocks = [data.aws_vpc.selected.cidr_block]
}
```

#### 4. Check NLB Target Group Health

```bash
# Get target group health
aws elbv2 describe-target-health \
  --target-group-arn <target-group-arn>

# Look for "Reason" field:
# - "Target.Timeout" → Health check timing out
# - "Target.FailedHealthChecks" → Health endpoint returning errors
# - "Target.ResponseCodeMismatch" → Wrong HTTP response code
```

**Adjust health check settings:**

```hcl
# In sip-proxy module main.tf
health_check {
  enabled             = true
  protocol            = "HTTP"
  path                = "/health"
  port                = "8080"
  interval            = 30           # Increase if needed
  healthy_threshold   = 2
  unhealthy_threshold = 2
  timeout             = 10           # Increase if slow to respond
}
```

---

## SIP Registration Failures

### Symptoms

- SIP client shows "Registration failed"
- SIP 401 Unauthorized or 403 Forbidden responses
- Registry endpoint shows no users: `curl http://<ip>:8080/registry` returns `[]`

### Common Causes

1. **Incorrect password**
2. **Registration disabled in configuration**
3. **Network connectivity issues**
4. **SIP server address wrong**

### Solutions

#### 1. Verify Registration is Enabled

```bash
# Check status endpoint
curl http://<instance-ip>:8080/status | jq .

# Look for "registration_enabled": true

# If false, registration is disabled
```

**Enable registration in Terraform:**

```hcl
# In terraform.tfvars
sip_enable_registration = true
```

Then apply:
```bash
terraform apply
```

#### 2. Verify Password Configuration

```bash
# SSH to instance
ssh -i ~/.ssh/key.pem ec2-user@<instance-ip>

# Check environment variables in container
docker inspect sip-proxy | jq '.[0].Config.Env'

# Look for:
# "SIP_ENABLE_REGISTRATION=true"
# "SIP_REGISTRATION_PASSWORD=<password>"

# If password is missing or wrong, update terraform.tfvars
# sip_registration_password = "correct-password"
# Then: terraform apply
```

#### 3. Test SIP Registration with SIPp

```bash
# Install SIPp
brew install sipp  # macOS
apt-get install sipp  # Linux

# Create simple REGISTER scenario
cat > register.xml <<'EOF'
<?xml version="1.0" encoding="ISO-8859-1" ?>
<scenario name="SIP REGISTER">
  <send retrans="500">
    <![CDATA[
      REGISTER sip:[remote_ip]:[remote_port] SIP/2.0
      Via: SIP/2.0/UDP [local_ip]:[local_port];branch=[branch]
      From: <sip:alice@[remote_ip]>;tag=[call_number]
      To: <sip:alice@[remote_ip]>
      Call-ID: [call_id]
      CSeq: 1 REGISTER
      Contact: <sip:alice@[local_ip]:[local_port]>
      Expires: 3600
      Content-Length: 0
    ]]>
  </send>
  <recv response="200" />
</scenario>
EOF

# Test REGISTER
NLB_DNS=$(terraform output -raw nlb_dns_name)
sipp -sf register.xml -s alice $NLB_DNS:5060 -m 1

# Expected: "Successful call"
# If fails, check response code in output
```

#### 4. Check Application Logs

```bash
# View Docker logs for REGISTER messages
docker logs sip-proxy | grep REGISTER

# Look for:
# - "REGISTER received from <user>"
# - "Authentication successful"
# - "Registration stored"

# If authentication errors:
# - "Authentication failed: invalid password"
# - "Registration rejected: authentication required"
```

#### 5. Verify Network Connectivity

```bash
# Test UDP connectivity from client machine
nc -vuz <nlb-dns> 5060

# Test TCP connectivity
nc -vz <nlb-dns> 5060

# If fails:
# - Check security group allows port 5060 UDP/TCP
# - Check allowed_cidr_blocks includes your client IP
# - Check NLB listeners are configured
```

---

## Call Setup Issues

### Symptoms

- Calls don't connect
- SIP INVITE times out or returns 404 Not Found
- Calls connect but no audio (RTP issues, out of scope for proxy)

### Common Causes

1. **Destination user not registered**
2. **Fallback destination not configured**
3. **Routing logic issues**
4. **SIP syntax errors**

### Solutions

#### 1. Check User Registry

```bash
# View registered users
curl http://<instance-ip>:8080/registry | jq .

# Expected output:
# [
#   {
#     "username": "alice",
#     "contact": "sip:alice@client-ip:port",
#     "expires": "2024-01-01T12:00:00Z"
#   }
# ]

# If destination user not in registry:
# - User must REGISTER first
# - Or configure fallback destination
```

#### 2. Configure Fallback Destination

```hcl
# In terraform.tfvars
sip_fallback_destination = "sip:fallback@example.com:5060"
```

Apply:
```bash
terraform apply
```

#### 3. Test Call Routing

```bash
# Send SIP OPTIONS to test routing
sipp -sn uac -s alice $NLB_DNS:5060

# If 404 Not Found:
# - User "alice" not registered
# - No fallback destination configured

# If 200 OK:
# - Routing working correctly
```

#### 4. Review Application Logs

```bash
# View call routing logs
docker logs sip-proxy | grep INVITE

# Look for:
# - "INVITE received for user <username>"
# - "User found in registry: <contact>"
# - "Forwarding to: <destination>"

# Or:
# - "User not found: <username>"
# - "Using fallback destination: <uri>"
```

---

## High Latency

### Symptoms

- Slow call setup (> 500ms)
- Delayed REGISTER responses
- High response times in `/metrics` endpoint

### Common Causes

1. **Instance overloaded (CPU/memory)**
2. **Network latency**
3. **DNS resolution delays**
4. **Insufficient instance size**

### Solutions

#### 1. Check Instance Metrics

```bash
# View CloudWatch metrics
aws cloudwatch get-metric-statistics \
  --namespace AWS/EC2 \
  --metric-name CPUUtilization \
  --dimensions Name=InstanceId,Value=<instance-id> \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Average

# If CPU > 80%: Scale up instance size
```

**Scale up instance:**

```hcl
# In terraform.tfvars
instance_type = "t3.large"  # Or larger
```

#### 2. Check Application Metrics

```bash
# View Prometheus metrics
curl http://<instance-ip>:8080/metrics | grep duration

# Look for high percentiles:
# sip_request_duration_seconds_bucket{le="0.1"} 50   # 50 requests < 100ms
# sip_request_duration_seconds_bucket{le="0.5"} 95   # 95 requests < 500ms
# sip_request_duration_seconds_bucket{le="1.0"} 100  # All requests < 1s

# If many requests > 500ms, investigate bottlenecks
```

#### 3. Test Network Latency

```bash
# Ping NLB
ping <nlb-dns>

# Expected: < 50ms for same region

# Traceroute to identify hops
traceroute <nlb-dns>

# If high latency:
# - Deploy in region closer to clients
# - Use CloudFront or Global Accelerator (advanced)
```

#### 4. Review Logging Overhead

```bash
# Check if debug logging is enabled
curl http://<instance-ip>:8080/status | jq .log_level

# If "debug", switch to "info" or "warn"
```

```hcl
# In terraform.tfvars
sip_log_level = "info"  # Or "warn" for production
```

---

## Port Conflicts

### Symptoms

- Container fails to start
- Error: "bind: address already in use"
- Docker logs show port binding errors

### Common Causes

1. **Port 5060 or 8080 already in use**
2. **Multiple instances of application running**
3. **Other services using SIP ports**

### Solutions

#### 1. Check Which Process is Using Port

```bash
# SSH to instance
ssh -i ~/.ssh/key.pem ec2-user@<instance-ip>

# Check port 5060
sudo lsof -i :5060
# Or
sudo netstat -tulpn | grep 5060

# Check port 8080
sudo lsof -i :8080

# If another process is using the port, stop it
sudo kill <pid>
```

#### 2. Check for Multiple Containers

```bash
# List all containers (including stopped)
docker ps -a | grep sip

# If multiple containers exist:
# Remove old containers
docker rm $(docker ps -a -q -f name=sip-proxy)

# Restart
docker run -d --name sip-proxy ...
```

#### 3. Modify Port Configuration

If port conflict persists, use different ports:

```hcl
# In user_data.sh template (advanced)
# Change exposed ports
docker run -d \
  --name sip-proxy \
  -p 5061:5060/udp \
  -p 8081:8080/tcp \
  ...
```

**Note**: Requires updating security groups and NLB listeners.

---

## CloudWatch Logs Not Appearing

### Symptoms

- No logs in CloudWatch Logs console
- Log group exists but no log streams
- Logs appear locally but not in CloudWatch

### Common Causes

1. **CloudWatch agent not running**
2. **IAM permissions insufficient**
3. **Incorrect log group configuration**
4. **Agent configuration errors**

### Solutions

#### 1. Check CloudWatch Agent Status

```bash
# SSH to instance
ssh -i ~/.ssh/key.pem ec2-user@<instance-ip>

# Query agent status
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a query -m ec2 -c default -s

# Expected output:
# {
#   "status": "running",
#   "starttime": "...",
#   "version": "..."
# }

# If not running:
# "status": "stopped"
```

**Start CloudWatch agent:**

```bash
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config \
  -m ec2 \
  -s \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/config.json
```

#### 2. Check Agent Logs

```bash
# View agent logs
sudo cat /opt/aws/amazon-cloudwatch-agent/logs/amazon-cloudwatch-agent.log

# Look for errors:
# - "AccessDeniedException" → IAM permission issue
# - "ResourceNotFoundException" → Log group doesn't exist
# - "InvalidParameterException" → Configuration error
```

#### 3. Verify IAM Permissions

```bash
# Check instance profile
aws iam list-instance-profiles-for-role \
  --role-name <role-name>

# Check attached policies
aws iam list-role-policies --role-name <role-name>
aws iam get-role-policy --role-name <role-name> --policy-name cloudwatch-logs

# Ensure policy includes:
# - logs:CreateLogGroup
# - logs:CreateLogStream
# - logs:PutLogEvents
```

**Fix in Terraform** (already included in module):

```hcl
resource "aws_iam_role_policy" "cloudwatch_logs" {
  name = "${var.environment}-sip-proxy-cloudwatch-logs"
  role = aws_iam_role.sip_proxy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${aws_cloudwatch_log_group.sip_proxy.arn}:*"
      }
    ]
  })
}
```

#### 4. Verify Log Group Configuration

```bash
# Check if log group exists
aws logs describe-log-groups \
  --log-group-name-prefix "/aws/sip-proxy"

# Create manually if missing
aws logs create-log-group \
  --log-group-name /aws/sip-proxy/dev
```

#### 5. Manual Log Shipping (Workaround)

```bash
# If CloudWatch agent fails, use AWS CLI
# Install AWS CLI on instance (if not installed)
sudo yum install -y awscli

# Ship Docker logs manually
docker logs sip-proxy 2>&1 | \
  aws logs put-log-events \
  --log-group-name /aws/sip-proxy/dev \
  --log-stream-name manual-$(date +%s) \
  --log-events timestamp=$(date +%s000),message="$(cat)"
```

---

## Terraform Apply Failures

### Symptoms

- `terraform apply` fails with errors
- Resources partially created
- State file out of sync with reality

### Common Errors

#### 1. Resource Already Exists

**Error:**
```
Error: creating EC2 Instance: InvalidGroup.Duplicate: The security group 'dev-sip-proxy-instance-sg' already exists
```

**Solution:**

```bash
# Option 1: Import existing resource
terraform import aws_security_group.sip_proxy_instance sg-1234567890

# Option 2: Delete existing resource manually
aws ec2 delete-security-group --group-id sg-1234567890

# Option 3: Rename in Terraform
# Edit main.tf to use different name
name = "${var.environment}-sip-proxy-instance-sg-v2"
```

#### 2. Insufficient IAM Permissions

**Error:**
```
Error: creating EC2 Instance: UnauthorizedOperation: You are not authorized to perform this operation
```

**Solution:**

```bash
# Check IAM user permissions
aws iam get-user
aws sts get-caller-identity

# Add required policies to user/role
aws iam attach-user-policy \
  --user-name terraform-user \
  --policy-arn arn:aws:iam::aws:policy/AmazonEC2FullAccess
```

#### 3. Invalid Configuration

**Error:**
```
Error: Unsupported argument
```

**Solution:**

```bash
# Validate configuration
terraform validate

# Format code
terraform fmt -recursive

# Check provider version
terraform version

# Update providers
terraform init -upgrade
```

#### 4. State Lock Errors

**Error:**
```
Error: Error locking state: resource temporarily unavailable
```

**Solution:**

```bash
# Force unlock (use carefully!)
terraform force-unlock <lock-id>

# Or delete DynamoDB lock item
aws dynamodb delete-item \
  --table-name twiliosipgo-terraform-locks \
  --key '{"LockID":{"S":"twiliosipgo-terraform-state/environments/dev/terraform.tfstate"}}'
```

#### 5. Timeout Errors

**Error:**
```
Error: timeout while waiting for resource to be created
```

**Solution:**

```bash
# Increase timeout in provider configuration
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = var.tags
  }

  # Increase timeout
  http_timeout = "10m"
}

# Or retry
terraform apply
```

---

## Debugging Tools and Techniques

### 1. Health Endpoints

Use built-in health endpoints for debugging:

```bash
# Simple health check
curl http://<instance-ip>:8080/health

# Detailed status
curl http://<instance-ip>:8080/status | jq .

# Output:
# {
#   "status": "healthy",
#   "registered_users": 5,
#   "uptime_seconds": 3600,
#   "version": "1.0.0"
# }

# Registry contents
curl http://<instance-ip>:8080/registry | jq .

# Prometheus metrics
curl http://<instance-ip>:8080/metrics
```

### 2. Docker Container Inspection

```bash
# SSH to instance
ssh -i ~/.ssh/key.pem ec2-user@<instance-ip>

# View running containers
docker ps

# View container details
docker inspect sip-proxy

# View container logs
docker logs sip-proxy

# Follow logs in real-time
docker logs -f sip-proxy

# View last 100 lines
docker logs --tail 100 sip-proxy

# Execute commands in container
docker exec -it sip-proxy sh
# (Container may not have shell, depending on Dockerfile)
```

### 3. Network Packet Capture

```bash
# SSH to instance
ssh -i ~/.ssh/key.pem ec2-user@<instance-ip>

# Install tcpdump
sudo yum install -y tcpdump

# Capture SIP traffic on port 5060
sudo tcpdump -i any -n port 5060 -A

# Save to file
sudo tcpdump -i any -n port 5060 -w /tmp/sip-capture.pcap

# Download capture file
exit
scp -i ~/.ssh/key.pem ec2-user@<instance-ip>:/tmp/sip-capture.pcap .

# Analyze with Wireshark
wireshark sip-capture.pcap
```

### 4. CloudWatch Logs Insights

```bash
# Query logs with Logs Insights (AWS Console)
# Navigate to CloudWatch > Logs Insights

# Example queries:

# 1. Find all errors
fields @timestamp, @message
| filter @message like /error|ERROR/
| sort @timestamp desc
| limit 100

# 2. Count registrations by user
fields @timestamp, @message
| filter @message like /REGISTER/
| parse @message /from user: (?<user>\w+)/
| stats count() by user

# 3. Track response times
fields @timestamp, @message
| filter @message like /request completed/
| parse @message /duration: (?<duration>\d+)ms/
| stats avg(duration), max(duration), p50(duration), p99(duration)
```

### 5. AWS CloudWatch Metrics

```bash
# View EC2 instance metrics
aws cloudwatch get-metric-statistics \
  --namespace AWS/EC2 \
  --metric-name CPUUtilization \
  --dimensions Name=InstanceId,Value=<instance-id> \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Average Maximum

# View NLB metrics
aws cloudwatch get-metric-statistics \
  --namespace AWS/NetworkELB \
  --metric-name HealthyHostCount \
  --dimensions Name=LoadBalancer,Value=<nlb-name> \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Average
```

### 6. SIP Testing Tools

**SIPp** (load testing):
```bash
# Install
brew install sipp

# Send REGISTER
sipp -sf register.xml -s alice <nlb-dns>:5060 -m 1

# Send INVITE
sipp -sn uac -s bob <nlb-dns>:5060 -m 1

# Load test (100 calls per second)
sipp -sn uac -s test <nlb-dns>:5060 -r 100 -m 10000
```

**netcat** (basic connectivity):
```bash
# Test UDP port
nc -vuz <nlb-dns> 5060

# Test TCP port
nc -vz <nlb-dns> 5060

# Send raw SIP message
echo -e "OPTIONS sip:test@<nlb-dns> SIP/2.0\r\nVia: SIP/2.0/UDP client:5060\r\n\r\n" | nc -u <nlb-dns> 5060
```

**dig/nslookup** (DNS resolution):
```bash
# Resolve NLB DNS
dig <nlb-dns>
nslookup <nlb-dns>

# Check A records
aws elbv2 describe-load-balancers \
  --names dev-sip-proxy-nlb \
  --query 'LoadBalancers[0].DNSName'
```

### 7. Enable Debug Logging

Increase logging verbosity for troubleshooting:

```hcl
# In terraform.tfvars
sip_log_level = "debug"
```

Apply and restart:
```bash
terraform apply

# Or restart container manually
docker restart sip-proxy
```

---

## Getting More Help

If you've tried these solutions and still have issues:

1. **Gather diagnostic information**:
   ```bash
   # Instance details
   terraform output

   # Docker status
   docker ps -a
   docker logs sip-proxy > sip-proxy-logs.txt

   # Bootstrap logs
   sudo cat /var/log/cloud-init-output.log > cloud-init.txt

   # System logs
   sudo journalctl -u docker > docker-service.txt

   # CloudWatch agent status
   sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
     -a query -m ec2 -c default -s > cw-agent-status.txt
   ```

2. **Create GitHub issue** with:
   - Problem description
   - Steps to reproduce
   - Terraform version: `terraform version`
   - AWS region
   - Relevant logs (sanitize sensitive data!)
   - Error messages

3. **Check existing issues**:
   - GitHub Issues: https://github.com/yourusername/twiliosipgo/issues
   - Search for similar problems

4. **Review AWS Service Health**:
   - AWS Personal Health Dashboard
   - Check for regional outages

## Additional Resources

- [AWS Deployment Guide](../deployment/aws-terraform.md)
- [Terraform Documentation](../../terraform/README.md)
- [Project README](../../README.md)
- [AWS Support](https://aws.amazon.com/support/)
- [Terraform Registry](https://registry.terraform.io/)
