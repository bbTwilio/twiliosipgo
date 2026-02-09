# TwilioSIPGo - SIP Proxy Server

A production-ready SIP proxy server written in Go using the [sipgo](https://github.com/emiago/sipgo) library. This proxy supports user registration, call routing, and handles core SIP methods including REGISTER, INVITE, ACK, BYE, and CANCEL.

## Features

- **Registration Control**: SIP registration disabled by default for security, can be enabled with optional password authentication
- **User Registration**: In-memory registry for SIP user registration (when enabled)
- **Call Routing**: Routes calls between registered users with fallback support
- **Protocol Support**: UDP, TCP, TLS, and WebSocket transports
- **Health Monitoring**: HTTP health check endpoint and Prometheus metrics
- **Graceful Shutdown**: Proper cleanup of resources on termination
- **Structured Logging**: Detailed logging with configurable levels
- **Thread-Safe**: Concurrent request handling with proper synchronization

## Architecture

The proxy follows a modular architecture:

```
twiliosipgo/
├── cmd/proxy/          # Application entry point
├── internal/
│   ├── config/         # Configuration management
│   ├── proxy/          # Core proxy logic
│   ├── registry/       # User registration storage
│   └── monitoring/     # Health checks and metrics
```

## Installation

### Prerequisites

- Go 1.21 or higher
- Git (for dependency management)

### Building from Source

```bash
# Clone the repository
git clone <repository-url>
cd twiliosipgo

# Install dependencies
go mod download

# Build the binary
make build

# Or directly with go
go build -o sipproxy cmd/proxy/main.go
```

## Usage

### Basic Usage

Start the proxy with default settings (UDP on 127.0.0.1:5060):

```bash
./sipproxy
```

### Command-Line Options

```bash
./sipproxy [options]

Options:
  -listen string
        SIP listen address (default "127.0.0.1:5060")
  -dst string
        Fallback destination for unregistered users
  -transport string
        Transport protocol: udp, tcp, tls, ws (default "udp")
  -health-port int
        Port for health check HTTP server (default 8080)
  -log-level string
        Log level: debug, info, warn, error (default "info")
  -enable-registration
        Enable SIP REGISTER method handling (disabled by default)
  -registration-password string
        Optional password for registration authentication
```

### Examples

Run on all interfaces with debug logging:

```bash
./sipproxy -listen 0.0.0.0:5060 -log-level debug
```

Use TCP transport with fallback destination:

```bash
./sipproxy -transport tcp -dst sip.example.com:5060
```

Enable registration without authentication:

```bash
./sipproxy -enable-registration
```

Enable registration with password authentication:

```bash
./sipproxy -enable-registration -registration-password mysecretpass
```

### Environment Variables

Configuration can also be set via environment variables:

- `SIP_LISTEN_ADDRESS` - Override listen address
- `SIP_FALLBACK_DESTINATION` - Override fallback destination
- `SIP_TRANSPORT` - Override transport protocol
- `SIP_LOG_LEVEL` - Override log level
- `SIP_ENABLE_REGISTRATION` - Enable registration (true/false or 1/0)
- `SIP_REGISTRATION_PASSWORD` - Set registration password

## SIP Methods Support

### REGISTER
- **Disabled by default** (enable with `-enable-registration` flag)
- Stores user contact addresses in registry
- Supports registration and unregistration
- Optional password authentication
- Returns 200 OK on success, 403 if disabled, 401 for auth challenge

### INVITE
- Routes calls to registered users
- Falls back to configured destination if user not found
- Sends 100 Trying immediately
- Relays all responses back to caller

### ACK
- Forwards ACK messages to complete call setup
- No transaction creation (per RFC 3261)

### BYE
- Routes termination requests
- Maintains transaction state

### CANCEL
- Cancels pending INVITE transactions
- Sends 200 OK for CANCEL
- Forwards CANCEL to remote party

### OPTIONS
- Used for keepalive and capability discovery
- Returns supported methods

## Health Monitoring

The proxy provides HTTP endpoints for monitoring:

### Health Check
```bash
curl http://localhost:8080/health
# Returns: Alive
```

### Detailed Status
```bash
curl http://localhost:8080/status
# Returns JSON with registered users count
```

### Registry Debug
```bash
curl http://localhost:8080/registry
# Returns JSON with all registered users
```

### Prometheus Metrics
```bash
curl http://localhost:8080/metrics
# Returns Prometheus-formatted metrics
```

Available metrics:
- `sip_proxy_registered_users` - Number of registered users
- `sip_proxy_requests_total` - Total SIP requests by method and status
- `sip_proxy_request_duration_seconds` - Request processing duration

## Testing

### Manual Testing with SIP Clients

1. Start the proxy:
```bash
./sipproxy -listen :5060 -log-level debug
```

2. Configure SIP clients (e.g., Linphone, Zoiper):
   - Server: `127.0.0.1:5060`
   - Transport: UDP (or as configured)
   - No authentication required

3. Register users and make test calls

### Using SIPp for Load Testing

Register a user:
```bash
sipp -sn uac_reg -r 1 -rp 1000 127.0.0.1:5060
```

Make test calls:
```bash
sipp -sn uac -r 10 -rp 1000 127.0.0.1:5060
```

## Docker Support

### Build Docker Image

```bash
# Create Dockerfile first
cat > Dockerfile << 'EOF'
FROM golang:1.21-alpine AS builder
WORKDIR /app
COPY . .
RUN go mod download
RUN go build -o sipproxy cmd/proxy/main.go

FROM alpine:latest
RUN apk --no-cache add ca-certificates
WORKDIR /root/
COPY --from=builder /app/sipproxy .
EXPOSE 5060/udp 5060/tcp 8080
CMD ["./sipproxy", "-listen", "0.0.0.0:5060"]
EOF

# Build image
docker build -t twiliosipgo:latest .
```

### Run in Docker

```bash
docker run -d \
  -p 5060:5060/udp \
  -p 5060:5060/tcp \
  -p 8080:8080 \
  --name sipproxy \
  twiliosipgo:latest
```

## Cloud Deployment

### AWS (Terraform)

Deploy to AWS with automated infrastructure provisioning using Terraform:

```bash
cd terraform/environments/dev
terraform init
terraform apply
```

See [AWS Terraform Deployment Guide](docs/deployment/aws-terraform.md) for detailed instructions.

**Features**:
- Automated VPC and networking setup
- Network Load Balancer for high availability
- CloudWatch monitoring and logging
- Security groups with configurable rules
- Single-command deployment
- Elastic IP for static addressing

**Requirements**:
- Terraform >= 1.5.0
- AWS CLI configured
- AWS account with appropriate permissions

**What Gets Deployed**:
- VPC with public subnets across multiple availability zones
- EC2 instance running SIP proxy in Docker
- Network Load Balancer (UDP + TCP on port 5060)
- CloudWatch Logs and Metrics
- IAM roles with least-privilege permissions
- Security groups for SIP and health check traffic

**Estimated Cost**: ~$50-60/month for dev environment

After deployment, you'll receive outputs including:
- Network Load Balancer DNS name (use this for SIP clients)
- Instance public IP
- Health check URL
- Registry debug URL

For troubleshooting and operations, see:
- [Troubleshooting Guide](docs/operations/troubleshooting.md)
- [Terraform Infrastructure Documentation](terraform/README.md)

## Development

### Project Structure

- `cmd/proxy/main.go` - Application entry point
- `internal/config/` - Configuration parsing and validation
- `internal/proxy/server.go` - Main proxy server logic
- `internal/proxy/handlers.go` - SIP method handlers
- `internal/proxy/router.go` - Request routing and transaction management
- `internal/registry/` - User registration storage
- `internal/monitoring/` - Health checks and metrics

### Adding New Features

1. **New SIP Methods**: Add handler in `handlers.go` and register in `server.go`
2. **Storage Backends**: Implement the `Registry` interface
3. **Metrics**: Add to `monitoring/health.go`

### Running Tests

```bash
make test
```

## Performance

The proxy is designed to handle:
- More than 2000 calls/s rate *2.60 GHz Quad Core
- Peak of more than 12000 calls *2.60 GHz Quad Core
- Thousands of registered users
- Sub-second call setup times

Performance can be tuned by:
- Adjusting Go runtime parameters (GOMAXPROCS)
- Using appropriate transport (UDP for best performance)
- Implementing caching for frequently accessed data

## Troubleshooting

### Common Issues

1. **Port Already in Use**
   ```bash
   # Check what's using the port
   netstat -an | grep 5060
   ```

2. **Permission Denied (Port < 1024)**
   ```bash
   # Use sudo or choose a port > 1024
   sudo ./sipproxy -listen :5060
   ```

3. **No Audio in Calls**
   - The proxy only handles SIP signaling
   - RTP (media) flows directly between endpoints
   - Check firewall rules for RTP ports

### Debug Logging

Enable debug logging to see detailed SIP messages:
```bash
./sipproxy -log-level debug
```

## Security Considerations

- No built-in authentication (add SIP digest auth if needed)
- TLS support for encrypted signaling
- Recommended to run behind a firewall
- Use rate limiting for production deployments

## License

This project is provided as-is for educational and development purposes.

## Contributing

Contributions are welcome! Please ensure:
- Code follows Go conventions
- Tests are included for new features
- Documentation is updated

## Acknowledgments

Built with [sipgo](https://github.com/emiago/sipgo) - a powerful SIP library for Go.