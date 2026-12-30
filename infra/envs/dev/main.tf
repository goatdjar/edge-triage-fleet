module "regional_hub" {
  source = "../../modules/regional-hub"

  name_prefix                        = local.name_prefix
  environment                        = var.environment
  region                             = var.aws_region
  kms_key_arn                        = var.hub_kms_key_arn
  escalation_queue_retention_seconds = var.escalation_queue_retention_seconds
  log_retention_days                 = var.log_retention_days
  tags                               = local.common_tags
}

module "edge_node" {
  source = "../../modules/edge-node"

  name_prefix                = local.name_prefix
  environment                = var.environment
  hub_region                 = module.regional_hub.hub_contract.region
  node_id                    = "node-01"
  escalation_queue_hint      = module.regional_hub.hub_contract.queue_name_hint
  artifact_prefix            = module.regional_hub.hub_contract.artifact_prefix
  heartbeat_interval_seconds = var.node_heartbeat_interval_seconds
  node_role_arn              = var.edge_node_role_arn
  tags                       = local.common_tags
}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "opentofu"
  }
}
