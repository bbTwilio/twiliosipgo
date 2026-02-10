# Outputs for SIP Proxy Module

output "nlb_dns_name" {
  description = "DNS name of the Network Load Balancer (use this for SIP clients)"
  value       = aws_lb.sip_proxy.dns_name
}

output "nlb_arn" {
  description = "ARN of the Network Load Balancer"
  value       = aws_lb.sip_proxy.arn
}

output "nlb_zone_id" {
  description = "Zone ID of the Network Load Balancer (for Route53)"
  value       = aws_lb.sip_proxy.zone_id
}

output "instance_id" {
  description = "ID of the SIP proxy EC2 instance"
  value       = aws_instance.sip_proxy.id
}

output "instance_private_ip" {
  description = "Private IP address of the SIP proxy instance"
  value       = aws_instance.sip_proxy.private_ip
}

output "instance_public_ip" {
  description = "Public IP address (Elastic IP) of the SIP proxy instance"
  value       = aws_eip.sip_proxy.public_ip
}

output "security_group_id" {
  description = "ID of the instance security group"
  value       = aws_security_group.sip_proxy_instance.id
}

output "nlb_security_group_id" {
  description = "ID of the NLB security group"
  value       = aws_security_group.nlb.id
}

output "iam_role_arn" {
  description = "ARN of the IAM role for the instance"
  value       = aws_iam_role.sip_proxy.arn
}

output "iam_role_name" {
  description = "Name of the IAM role for the instance"
  value       = aws_iam_role.sip_proxy.name
}

output "cloudwatch_log_group" {
  description = "Name of the CloudWatch log group"
  value       = aws_cloudwatch_log_group.sip_proxy.name
}

output "target_group_sip_udp_arn" {
  description = "ARN of the SIP UDP target group"
  value       = aws_lb_target_group.sip_udp.arn
}

output "target_group_sip_tcp_arn" {
  description = "ARN of the SIP TCP target group"
  value       = aws_lb_target_group.sip_tcp.arn
}
