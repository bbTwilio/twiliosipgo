# Outputs for Development Environment

output "nlb_dns_name" {
  description = "DNS name of the Network Load Balancer - use this for SIP clients"
  value       = module.sip_proxy.nlb_dns_name
}

output "instance_public_ip" {
  description = "Public IP of the SIP proxy instance"
  value       = module.sip_proxy.instance_public_ip
}

output "instance_id" {
  description = "EC2 instance ID"
  value       = module.sip_proxy.instance_id
}

output "vpc_id" {
  description = "VPC ID"
  value       = module.networking.vpc_id
}

output "health_check_url" {
  description = "Health check URL - should return 'Alive'"
  value       = "http://${module.sip_proxy.instance_public_ip}:8080/health"
}

output "status_url" {
  description = "Status endpoint URL - returns JSON with metrics"
  value       = "http://${module.sip_proxy.instance_public_ip}:8080/status"
}

output "registry_debug_url" {
  description = "Registry debug endpoint - shows registered users"
  value       = "http://${module.sip_proxy.instance_public_ip}:8080/registry"
}

output "metrics_url" {
  description = "Prometheus metrics endpoint"
  value       = "http://${module.sip_proxy.instance_public_ip}:8080/metrics"
}

output "cloudwatch_log_group" {
  description = "CloudWatch log group for application logs"
  value       = module.sip_proxy.cloudwatch_log_group
}

output "ssh_command" {
  description = "SSH command to connect to instance (if SSH is enabled)"
  value       = var.enable_ssh && var.ssh_key_name != "" ? "ssh -i ~/.ssh/${var.ssh_key_name}.pem ec2-user@${module.sip_proxy.instance_public_ip}" : "SSH not enabled or key not specified"
}
