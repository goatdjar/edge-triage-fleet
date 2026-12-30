# infra/modules/regional-hub/main.tf
locals {
  hub_contract = {
    name_prefix                        = var.name_prefix
    environment                        = var.environment
    region                             = var.region
    kms_key_arn                        = var.kms_key_arn
    escalation_queue_retention_seconds = var.escalation_queue_retention_seconds
    log_retention_days                 = var.log_retention_days
    queue_name_hint                    = "${var.name_prefix}-${var.region}-escalations"
    artifact_prefix                    = "${var.name_prefix}/${var.region}/artifacts/"
    log_group_hint                     = "/aws/edge-triage-fleet/${var.name_prefix}/${var.region}/hub"
    tags                               = var.tags
    topology                           = "single-region-m3-contract"
  }
}
