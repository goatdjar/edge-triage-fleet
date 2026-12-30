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

output "edge_node_contract" {
  description = "Non-sensitive M3 contract summary for node-01 in dev."
  value       = module.edge_node.node_contract
}
