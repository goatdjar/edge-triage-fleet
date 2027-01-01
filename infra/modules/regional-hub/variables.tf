# infra/modules/regional-hub/variables.tf
variable "name_prefix" {
  type        = string
  description = "Naming prefix for regional hub resources."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,24}[a-z0-9]$", var.name_prefix))
    error_message = "name_prefix must be 2-26 characters, start with a lowercase letter, end with a letter or digit, and contain only lowercase letters, digits, or hyphens."
  }
}

variable "environment" {
  type        = string
  description = "Deployment environment identifier (e.g., dev)."

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,15}$", var.environment))
    error_message = "environment must be 1-16 characters, start with a lowercase letter, and contain only lowercase letters, digits, or hyphens."
  }
}

variable "region" {
  type        = string
  description = "Target AWS region for the regional hub."

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.region))
    error_message = "region must be a valid AWS region identifier (for example, us-east-1)."
  }
}

variable "kms_key_arn" {
  type        = string
  description = "ARN of the bootstrap-managed KMS key used for hub S3, SQS, and CloudWatch log encryption."

  validation {
    condition     = can(regex("^arn:aws(-[a-z]+)?:kms:([a-z0-9-]+|<region>):([0-9]{12}|<account-id>):key/([0-9a-fA-F-]{36}|<kms-key-id>)$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (or the documented placeholder when running offline checks)."
  }
}

variable "escalation_queue_retention_seconds" {
  type        = number
  description = "Retention period in seconds for the SQS escalation queue."
  default     = 86400

  validation {
    condition     = var.escalation_queue_retention_seconds >= 60 && var.escalation_queue_retention_seconds <= 1209600
    error_message = "escalation_queue_retention_seconds must be between 60 and 1209600 (14 days)."
  }
}

variable "log_retention_days" {
  type        = number
  description = "Retention period in days for regional hub CloudWatch audit logs."
  default     = 14

  validation {
    condition = contains(
      [0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653],
      var.log_retention_days
    )
    error_message = "log_retention_days must be one of the CloudWatch Logs supported values: 0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, or 3653."
  }
}

variable "tags" {
  type        = map(string)
  description = "Common tags applied to resources in this module."
  default     = {}
}
