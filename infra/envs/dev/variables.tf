variable "aws_region" {
  description = "AWS region for the dev environment."
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Deployment environment name."
  type        = string
  default     = "dev"
}

variable "project_name" {
  description = "Project identifier used for naming and tagging."
  type        = string
  default     = "edge-triage-fleet"
}

variable "hub_kms_key_arn" {
  description = "KMS key ARN used by the regional hub for M3 encryption contracts."
  type        = string
  default     = "arn:aws:kms:<region>:<account-id>:key/<kms-key-id>"
}

variable "escalation_queue_retention_seconds" {
  description = "Retention period in seconds for the regional escalation queue."
  type        = number
  default     = 86400
}

variable "log_retention_days" {
  description = "Retention period in days for regional hub audit logs."
  type        = number
  default     = 14
}

variable "node_heartbeat_interval_seconds" {
  description = "Expected edge node heartbeat interval in seconds."
  type        = number
  default     = 30
}

variable "edge_node_role_arn" {
  description = "Scoped IAM role ARN assumed by the dev edge node."
  type        = string
  default     = "arn:aws:iam::<account-id>:role/<edge-node-role-name>"
}
