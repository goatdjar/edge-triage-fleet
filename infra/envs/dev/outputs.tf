output "aws_region" {
  description = "AWS region used by the dev environment."
  value       = var.aws_region
}

output "environment" {
  description = "Active deployment environment."
  value       = var.environment
}

output "name_prefix" {
  description = "Computed resource naming prefix for the environment."
  value       = local.name_prefix
}

output "regional_hub_contract" {
  description = "Non-sensitive M3 contract summary for the dev regional hub."
  value       = module.regional_hub.hub_contract
}

output "regional_hub_kms_key_arn" {
  description = "ARN of the regional hub KMS key (pass to bootstrap.sh as HUB_KMS_KEY_ARN for destroy-role access)."
  value       = module.regional_hub.kms_key_arn
}

output "regional_hub_artifact_bucket_name" {
  description = "Name of the regional hub artifact S3 bucket."
  value       = module.regional_hub.artifact_bucket_name
}

output "regional_hub_escalation_queue_url" {
  description = "URL of the regional hub SQS escalation queue."
  value       = module.regional_hub.escalation_queue_url
}

output "regional_hub_escalation_dlq_url" {
  description = "URL of the regional hub SQS escalation dead-letter queue."
  value       = module.regional_hub.escalation_dlq_url
}

output "regional_hub_log_group_name" {
  description = "Name of the regional hub CloudWatch log group."
  value       = module.regional_hub.log_group_name
}

output "edge_node_contract" {
  description = "Non-sensitive M3 contract summary for node-01 in dev."
  value       = module.edge_node.node_contract
}
