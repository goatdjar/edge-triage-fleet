# infra/modules/edge-node/main.tf
locals {
  node_contract = {
    name_prefix                = var.name_prefix
    environment                = var.environment
    hub_region                 = var.hub_region
    node_id                    = var.node_id
    escalation_queue_hint      = var.escalation_queue_hint
    artifact_prefix            = var.artifact_prefix
    heartbeat_interval_seconds = var.heartbeat_interval_seconds
    node_role_arn              = var.node_role_arn
    tags                       = var.tags
    mode                       = "m3-contract"
  }
}
