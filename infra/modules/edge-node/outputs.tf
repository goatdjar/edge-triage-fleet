# infra/modules/edge-node/outputs.tf
output "node_contract" {
  value = {
    name_prefix                = local.node_contract.name_prefix
    environment                = local.node_contract.environment
    hub_region                 = local.node_contract.hub_region
    node_id                    = local.node_contract.node_id
    escalation_queue_hint      = local.node_contract.escalation_queue_hint
    artifact_prefix            = local.node_contract.artifact_prefix
    heartbeat_interval_seconds = local.node_contract.heartbeat_interval_seconds
    mode                       = local.node_contract.mode
  }
  description = "Non-sensitive edge node contract metadata and wiring targets."
}

output "node_role_arn" {
  value       = local.node_contract.node_role_arn
  description = "Scoped IAM role ARN associated with this edge node."
}
