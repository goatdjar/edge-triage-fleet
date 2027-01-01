variable "aws_region" {
  description = "AWS region for the dev environment."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.aws_region))
    error_message = "aws_region must be a valid AWS region identifier (for example, us-east-1)."
  }
}

variable "environment" {
  description = "Deployment environment name."
  type        = string
  default     = "dev"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,15}$", var.environment))
    error_message = "environment must be 1-16 characters, start with a lowercase letter, and contain only lowercase letters, digits, or hyphens."
  }
}

variable "project_name" {
  description = "Project identifier used for naming and tagging."
  type        = string
  default     = "edge-triage-fleet"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,18}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 2-20 characters, start with a lowercase letter, end with a letter or digit, and contain only lowercase letters, digits, or hyphens."
  }
}

variable "hub_kms_key_arn" {
  description = "KMS key ARN used by the regional hub for S3, SQS, and CloudWatch log encryption."
  type        = string
  default     = "arn:aws:kms:<region>:<account-id>:key/<kms-key-id>"

  validation {
    condition     = can(regex("^arn:aws(-[a-z]+)?:kms:([a-z0-9-]+|<region>):([0-9]{12}|<account-id>):key/([0-9a-fA-F-]{36}|<kms-key-id>)$", var.hub_kms_key_arn))
    error_message = "hub_kms_key_arn must be a KMS key ARN (or the documented placeholder when running offline checks)."
  }
}

variable "escalation_queue_retention_seconds" {
  description = "Retention period in seconds for the regional escalation queue."
  type        = number
  default     = 86400

  validation {
    condition     = var.escalation_queue_retention_seconds >= 60 && var.escalation_queue_retention_seconds <= 1209600
    error_message = "escalation_queue_retention_seconds must be between 60 and 1209600 (14 days)."
  }
}

variable "log_retention_days" {
  description = "Retention period in days for regional hub audit logs."
  type        = number
  default     = 14

  validation {
    condition = contains(
      [0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653],
      var.log_retention_days
    )
    error_message = "log_retention_days must be one of the CloudWatch Logs supported values: 0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, or 3653."
  }
}

variable "node_heartbeat_interval_seconds" {
  description = "Expected edge node heartbeat interval in seconds."
  type        = number
  default     = 30

  validation {
    condition     = var.node_heartbeat_interval_seconds >= 1 && var.node_heartbeat_interval_seconds <= 86400
    error_message = "node_heartbeat_interval_seconds must be between 1 and 86400."
  }
}

variable "edge_node_role_arn" {
  description = "Scoped IAM role ARN assumed by the dev edge node."
  type        = string
  default     = "arn:aws:iam::<account-id>:role/<edge-node-role-name>"

  validation {
    condition     = can(regex("^arn:aws:iam::[^:]+:role/.+$", var.edge_node_role_arn))
    error_message = "edge_node_role_arn must be a valid IAM role ARN."
  }
}
