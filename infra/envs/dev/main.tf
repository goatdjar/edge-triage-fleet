# Baseline M2 entrypoint for dev.
# Uncomment module blocks once infra/modules/regional-hub and infra/modules/edge-node
# have their initial .tf resources defined.

# module "regional_hub" {
#   source = "../../modules/regional-hub"
#
#   project_name = var.project_name
#   environment  = var.environment
# }
#
# module "edge_node" {
#   source = "../../modules/edge-node"
#
#   project_name = var.project_name
#   environment  = var.environment
# }
locals {
  name_prefix = "${var.project_name}-${var.environment}"
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "opentofu"
  }
}
