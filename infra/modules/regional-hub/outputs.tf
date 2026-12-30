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
  value       = local.hub_contract.kms_key_arn
  description = "KMS key ARN bound to the regional hub encryption contract."
}
