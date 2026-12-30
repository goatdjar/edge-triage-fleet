# infra/modules/regional-hub/variables.tf
variable "name_prefix" {
  type        = string
  description = "Naming prefix for regional hub resources."
}

variable "environment" {
  type        = string
  description = "Deployment environment identifier (e.g., dev)."
}

variable "region" {
  type        = string
  description = "Target AWS region for the regional hub."
}

variable "kms_key_arn" {
  type        = string
  description = "KMS key ARN used for encrypting hub queues, artifacts, and audit logs."
}

variable "escalation_queue_retention_seconds" {
  type        = number
  description = "Retention period in seconds for the SQS escalation queue."
  default     = 86400
}

variable "log_retention_days" {
  type        = number
  description = "Retention period in days for regional hub CloudWatch audit logs."
  default     = 14
}

variable "tags" {
  type        = map(string)
  description = "Common tags applied to resources in this module."
  default     = {}
}
