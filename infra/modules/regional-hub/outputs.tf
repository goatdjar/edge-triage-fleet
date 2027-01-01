# infra/modules/regional-hub/outputs.tf
output "hub_contract" {
  value = {
    name_prefix     = local.hub_contract.name_prefix
    environment     = local.hub_contract.environment
    region          = local.hub_contract.region
    queue_name_hint = local.hub_contract.queue_name_hint
    artifact_prefix = local.hub_contract.artifact_prefix
    log_group_hint  = local.hub_contract.log_group_hint
    topology        = local.hub_contract.topology
  }
  description = "Non-sensitive regional hub contract identifiers for downstream wiring."
}

output "kms_key_arn" {
  value       = var.kms_key_arn
  description = "ARN of the bootstrap-managed KMS key used by the regional hub."
}

output "artifact_bucket_name" {
  value       = aws_s3_bucket.artifacts.bucket
  description = "Name of the versioned S3 bucket that stores regional hub artifacts."
}

output "artifact_bucket_arn" {
  value       = aws_s3_bucket.artifacts.arn
  description = "ARN of the versioned S3 bucket that stores regional hub artifacts."
}

output "escalation_queue_url" {
  value       = aws_sqs_queue.escalation.id
  description = "URL of the SQS escalation queue."
}

output "escalation_queue_arn" {
  value       = aws_sqs_queue.escalation.arn
  description = "ARN of the SQS escalation queue."
}

output "escalation_dlq_url" {
  value       = aws_sqs_queue.escalation_dlq.id
  description = "URL of the SQS escalation dead-letter queue."
}

output "escalation_dlq_arn" {
  value       = aws_sqs_queue.escalation_dlq.arn
  description = "ARN of the SQS escalation dead-letter queue."
}

output "log_group_name" {
  value       = aws_cloudwatch_log_group.hub.name
  description = "Name of the regional hub CloudWatch log group."
}

output "log_group_arn" {
  value       = aws_cloudwatch_log_group.hub.arn
  description = "ARN of the regional hub CloudWatch log group."
}
