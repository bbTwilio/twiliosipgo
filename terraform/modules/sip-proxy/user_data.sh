#!/bin/bash
# User data script for SIP proxy EC2 instance
# Bootstraps Docker, configures CloudWatch, and starts the SIP proxy container

set -e

# Logging function
log() {
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] $1"
}

log "Starting SIP proxy instance bootstrap"

# Update system packages
log "Updating system packages"
yum update -y

# Install Docker
log "Installing Docker"
amazon-linux-extras install docker -y
systemctl start docker
systemctl enable docker

# Add ec2-user to docker group
usermod -a -G docker ec2-user

# Install Git (for building from source if needed)
log "Installing Git"
yum install -y git

# Pull or build SIP proxy image
log "Setting up Docker image: ${docker_image}"
if [ -n "${docker_registry}" ]; then
    # Try to pull from registry
    log "Attempting to pull image from registry: ${docker_registry}/${docker_image}"
    if docker pull ${docker_registry}/${docker_image}; then
        log "Successfully pulled image from registry"
        DOCKER_IMAGE="${docker_registry}/${docker_image}"
    else
        log "Failed to pull from registry, will build from source"
        DOCKER_IMAGE="twiliosipgo:latest"
    fi
else
    # Build from source (fallback)
    log "No registry specified, building from source"
    cd /opt
    git clone https://github.com/yourusername/twiliosipgo.git || {
        log "WARNING: Failed to clone repository, using placeholder"
        # In production, this should be replaced with your actual repository URL
    }
    if [ -d "twiliosipgo" ]; then
        cd twiliosipgo
        docker build -t twiliosipgo:latest .
    fi
    DOCKER_IMAGE="twiliosipgo:latest"
fi

# Configure environment variables for SIP proxy
log "Configuring SIP proxy environment variables"
export SIP_LISTEN_ADDRESS="${sip_listen_address}"
export SIP_TRANSPORT="${sip_transport}"
export SIP_LOG_LEVEL="${sip_log_level}"
export SIP_ENABLE_REGISTRATION="${sip_enable_registration}"
export SIP_REGISTRATION_PASSWORD="${sip_registration_password}"
export SIP_FALLBACK_DESTINATION="${sip_fallback_destination}"
export SIP_HEALTH_PORT="${sip_health_port}"

# Run SIP proxy container
log "Starting SIP proxy container"
docker run -d \
  --name sip-proxy \
  --restart always \
  -p 5060:5060/udp \
  -p 5060:5060/tcp \
  -p 8080:8080/tcp \
  -e SIP_LISTEN_ADDRESS="$SIP_LISTEN_ADDRESS" \
  -e SIP_TRANSPORT="$SIP_TRANSPORT" \
  -e SIP_LOG_LEVEL="$SIP_LOG_LEVEL" \
  -e SIP_ENABLE_REGISTRATION="$SIP_ENABLE_REGISTRATION" \
  -e SIP_REGISTRATION_PASSWORD="$SIP_REGISTRATION_PASSWORD" \
  -e SIP_FALLBACK_DESTINATION="$SIP_FALLBACK_DESTINATION" \
  $DOCKER_IMAGE

# Wait for container to be healthy
log "Waiting for SIP proxy to be healthy"
sleep 10
for i in {1..30}; do
    if docker ps | grep -q sip-proxy; then
        if curl -f http://localhost:8080/health > /dev/null 2>&1; then
            log "SIP proxy is healthy"
            break
        fi
    fi
    log "Waiting for health check (attempt $i/30)"
    sleep 2
done

# Install CloudWatch agent
log "Installing CloudWatch agent"
wget -q https://s3.amazonaws.com/amazoncloudwatch-agent/amazon_linux/amd64/latest/amazon-cloudwatch-agent.rpm
rpm -U ./amazon-cloudwatch-agent.rpm

# Configure CloudWatch agent to ship Docker logs
log "Configuring CloudWatch agent"
cat > /opt/aws/amazon-cloudwatch-agent/etc/config.json <<EOF
{
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/lib/docker/containers/*/*.log",
            "log_group_name": "${cloudwatch_log_group}",
            "log_stream_name": "{instance_id}",
            "timezone": "UTC"
          }
        ]
      }
    }
  },
  "metrics": {
    "namespace": "SIPProxy/${environment}",
    "metrics_collected": {
      "cpu": {
        "measurement": [
          {"name": "cpu_usage_idle", "rename": "CPU_IDLE", "unit": "Percent"},
          {"name": "cpu_usage_iowait", "rename": "CPU_IOWAIT", "unit": "Percent"}
        ],
        "metrics_collection_interval": 60,
        "totalcpu": false
      },
      "disk": {
        "measurement": [
          {"name": "used_percent", "rename": "DISK_USED", "unit": "Percent"}
        ],
        "metrics_collection_interval": 60,
        "resources": ["*"]
      },
      "mem": {
        "measurement": [
          {"name": "mem_used_percent", "rename": "MEM_USED", "unit": "Percent"}
        ],
        "metrics_collection_interval": 60
      },
      "netstat": {
        "measurement": [
          {"name": "tcp_established", "rename": "TCP_ESTABLISHED", "unit": "Count"},
          {"name": "tcp_time_wait", "rename": "TCP_TIME_WAIT", "unit": "Count"}
        ],
        "metrics_collection_interval": 60
      }
    }
  }
}
EOF

# Start CloudWatch agent
log "Starting CloudWatch agent"
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config \
  -m ec2 \
  -s \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/config.json

log "Bootstrap complete - SIP proxy is running"

# Display container status
docker ps -a | grep sip-proxy
log "Container logs available at: ${cloudwatch_log_group}"
