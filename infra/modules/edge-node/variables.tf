# infra/modules/edge-node/variables.tf
variable "name_prefix" {
  type        = string
  description = "Naming prefix for edge node resources."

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

variable "hub_region" {
  type        = string
  description = "Parent regional-hub AWS region for this edge node."

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.hub_region))
    error_message = "hub_region must be a valid AWS region identifier (for example, us-east-1)."
  }
}

variable "node_id" {
  type        = string
  description = "Logical identifier for the edge triage node."
  default     = "node-01"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,31}$", var.node_id))
    error_message = "node_id must be 1-32 characters, start with a lowercase letter or digit, and contain only lowercase letters, digits, or hyphens."
  }
}

variable "escalation_queue_hint" {
  type        = string
  description = "Target SQS escalation queue name or contract reference from regional-hub."

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,80}$", var.escalation_queue_hint))
    error_message = "escalation_queue_hint must be a valid SQS queue name (1-80 alphanumeric, hyphen, or underscore characters)."
  }
}

variable "artifact_prefix" {
  type        = string
  description = "S3 key prefix for pulling signed triage bundles and policies."

  validation {
    condition     = length(var.artifact_prefix) > 0 && !startswith(var.artifact_prefix, "/")
    error_message = "artifact_prefix must be non-empty and must not start with a leading slash."
  }
}

variable "heartbeat_interval_seconds" {
  type        = number
  description = "Expected node health and heartbeat cadence in seconds."
  default     = 30

  validation {
    condition     = var.heartbeat_interval_seconds >= 1 && var.heartbeat_interval_seconds <= 86400
    error_message = "heartbeat_interval_seconds must be between 1 and 86400."
  }
}

variable "node_role_arn" {
  type        = string
  description = "Scoped IAM role ARN assumed by the edge node identity."

  validation {
    condition     = can(regex("^arn:aws:iam::[^:]+:role/.+$", var.node_role_arn))
    error_message = "node_role_arn must be a valid IAM role ARN."
  }
}

variable "tags" {
  type        = map(string)
  description = "Common tags applied to resources in this module."
  default     = {}
}
