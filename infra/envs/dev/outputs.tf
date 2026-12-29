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
