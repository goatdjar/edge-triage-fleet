# infra/modules/edge-node/variables.tf
variable "name_prefix" {
  type        = string
  description = "Naming prefix for edge node resources."
}

variable "environment" {
  type        = string
  description = "Deployment environment identifier (e.g., dev)."
}

variable "hub_region" {
  type        = string
  description = "Parent regional-hub AWS region for this edge node."
}

variable "node_id" {
  type        = string
  description = "Logical identifier for the edge triage node."
  default     = "node-01"
}

variable "escalation_queue_hint" {
  type        = string
  description = "Target SQS escalation queue name or contract reference from regional-hub."
}

variable "artifact_prefix" {
  type        = string
  description = "S3 key prefix for pulling signed triage bundles and policies."
}

variable "heartbeat_interval_seconds" {
  type        = number
  description = "Expected node health and heartbeat cadence in seconds."
  default     = 30
}

variable "node_role_arn" {
  type        = string
  description = "Scoped IAM role ARN assumed by the edge node identity."
}

variable "tags" {
  type        = map(string)
  description = "Common tags applied to resources in this module."
  default     = {}
}
