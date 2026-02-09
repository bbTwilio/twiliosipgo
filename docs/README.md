# TwilioSIPGo Documentation

This directory contains comprehensive documentation for deploying, operating, and troubleshooting the TwilioSIPGo SIP proxy server.

## Documentation Index

### Deployment Guides

- **[AWS Terraform Deployment](deployment/aws-terraform.md)** - Deploy to AWS using Terraform infrastructure-as-code

### Operations Guides

- **[Troubleshooting](operations/troubleshooting.md)** - Common issues and solutions

## Quick Links

### For Developers

- [Project README](../README.md) - Project overview and Docker deployment
- [Terraform Infrastructure](../terraform/README.md) - Infrastructure-as-code overview
- [Development Environment](../terraform/environments/dev/README.md) - Dev deployment guide

### For Operators

- [AWS Deployment Guide](deployment/aws-terraform.md) - Production deployment on AWS
- [Troubleshooting Guide](operations/troubleshooting.md) - Debugging and problem resolution

## Getting Started

### Local Development

Run locally with Docker:

```bash
docker build -t twiliosipgo .
docker run -p 5060:5060/udp -p 8080:8080 twiliosipgo
```

See [Project README](../README.md) for details.

### Cloud Deployment

Deploy to AWS with Terraform:

```bash
cd terraform/environments/dev
terraform init
terraform apply
```

See [AWS Deployment Guide](deployment/aws-terraform.md) for details.

## Architecture Overview

```
SIP Clients
    |
    | (SIP UDP/TCP on port 5060)
    |
Network Load Balancer (AWS)
    |
    | (Health checks on port 8080)
    |
SIP Proxy (EC2 Instance)
    |
    +--- Registration Module (in-memory registry)
    +--- Routing Module (forwards to registered users or fallback)
    +--- Health Module (HTTP endpoints: /health, /status, /registry, /metrics)
    |
CloudWatch Logs & Metrics
```

## Key Features

- **SIP Proxy**: RFC 3261 compliant proxy server
- **Registration Support**: In-memory user registry with optional authentication
- **Health Monitoring**: HTTP endpoints for health checks and metrics
- **Cloud-Ready**: Terraform modules for AWS deployment
- **Logging**: Structured logging with configurable levels
- **Metrics**: Prometheus-compatible metrics export

## Configuration

The SIP proxy is configured via environment variables:

| Variable | Description | Default |
|----------|-------------|---------|
| `SIP_LISTEN_ADDRESS` | Listen address and port | `127.0.0.1:5060` |
| `SIP_TRANSPORT` | Transport protocol (udp/tcp/tls/ws) | `udp` |
| `SIP_LOG_LEVEL` | Log level (debug/info/warn/error) | `info` |
| `SIP_ENABLE_REGISTRATION` | Enable REGISTER handling | `false` |
| `SIP_REGISTRATION_PASSWORD` | Optional auth password | (empty) |
| `SIP_FALLBACK_DESTINATION` | Fallback for unregistered users | (empty) |

See [Project README](../README.md) for command-line flag equivalents.

## Health Endpoints

The SIP proxy exposes HTTP endpoints on port 8080:

- **`/health`** - Simple health check (returns "Alive")
- **`/status`** - Detailed status with metrics (JSON)
- **`/registry`** - List of registered users (JSON)
- **`/metrics`** - Prometheus-compatible metrics

Example:
```bash
curl http://localhost:8080/health
# Output: Alive

curl http://localhost:8080/status
# Output: {"registered_users":2,"uptime_seconds":3600,...}
```

## Monitoring

### CloudWatch (AWS)

When deployed on AWS, the SIP proxy automatically sends:

- **Logs**: Docker container logs to CloudWatch Logs
- **Metrics**: System metrics (CPU, memory, disk, network) to CloudWatch

Log Group: `/aws/sip-proxy/{environment}`

### Prometheus

Scrape metrics from the `/metrics` endpoint:

```yaml
scrape_configs:
  - job_name: 'sip-proxy'
    static_configs:
      - targets: ['sip-proxy:8080']
```

## Security

### Network Security

- Security groups restrict access to SIP ports (5060 UDP/TCP)
- Health endpoint (8080) only accessible from VPC or trusted IPs
- SSH access optional and should be restricted to admin IPs

### Application Security

- Optional password authentication for SIP REGISTER
- IAM roles with least-privilege permissions
- Encrypted EBS volumes
- VPC Flow Logs for network auditing

### Best Practices

1. Restrict CIDR blocks in production (not 0.0.0.0/0)
2. Use strong registration passwords
3. Enable SSH only when needed
4. Regularly update Docker images and AMIs
5. Monitor CloudWatch logs for suspicious activity
6. Use AWS Secrets Manager for passwords (future enhancement)

## Cost Estimation

### AWS Deployment (Dev Environment)

| Resource | Monthly Cost |
|----------|--------------|
| EC2 Instance (t3.medium) | ~$30 |
| Network Load Balancer | ~$16 + traffic |
| EBS Storage (20GB gp3) | ~$2 |
| CloudWatch Logs | ~$1-5 |
| Data Transfer | Variable |
| **Total** | **~$50-60** |

Cost optimization:
- Use t3.small for lower traffic (~$15/month for instance)
- Destroy dev resources when not in use
- Use Reserved Instances for production (up to 75% savings)

## Contributing

Contributions are welcome! Please:

1. Read the [Project README](../README.md)
2. Check existing documentation for gaps
3. Follow existing structure and formatting
4. Test all code examples before submitting
5. Update this index when adding new docs

## Support

For help:

1. **Read the docs**: Check deployment and troubleshooting guides
2. **Review logs**: CloudWatch Logs (AWS) or Docker logs (local)
3. **Check health endpoints**: `/health`, `/status`, `/registry`
4. **GitHub Issues**: Open an issue for bugs or questions
5. **AWS Console**: Verify resource status and configuration

## Additional Resources

- **Terraform Documentation**: https://www.terraform.io/docs
- **AWS Documentation**: https://docs.aws.amazon.com
- **SIP RFC 3261**: https://tools.ietf.org/html/rfc3261
- **Docker Documentation**: https://docs.docker.com
- **Go Documentation**: https://golang.org/doc/

## License

See [LICENSE](../LICENSE) file in project root.
