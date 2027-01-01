# infra/modules/regional-hub/main.tf
locals {
  escalation_queue_name  = "${var.name_prefix}-${var.region}-escalations"
  escalation_dlq_name    = "${var.name_prefix}-${var.region}-escalations-dlq"
  artifact_bucket_prefix = "${var.name_prefix}-artifacts-"
  log_group_name         = "/aws/edge-triage-fleet/${var.name_prefix}/${var.region}/hub"
  hub_contract = {
    name_prefix                        = var.name_prefix
    environment                        = var.environment
    region                             = var.region
    escalation_queue_retention_seconds = var.escalation_queue_retention_seconds
    log_retention_days                 = var.log_retention_days
    queue_name_hint                    = local.escalation_queue_name
    artifact_prefix                    = "${var.name_prefix}/${var.region}/artifacts/"
    log_group_hint                     = local.log_group_name
    tags                               = var.tags
    topology                           = "single-region-m3"
  }
}

resource "aws_s3_bucket" "artifacts" {
  bucket_prefix = local.artifact_bucket_prefix
  tags          = var.tags
}

resource "aws_s3_bucket_versioning" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_sqs_queue" "escalation_dlq" {
  name                              = local.escalation_dlq_name
  message_retention_seconds         = 1209600
  kms_master_key_id                 = var.kms_key_arn
  kms_data_key_reuse_period_seconds = 300
  tags                              = var.tags
}

resource "aws_sqs_queue" "escalation" {
  name                              = local.escalation_queue_name
  message_retention_seconds         = var.escalation_queue_retention_seconds
  visibility_timeout_seconds        = 60
  kms_master_key_id                 = var.kms_key_arn
  kms_data_key_reuse_period_seconds = 300
  tags                              = var.tags
}

resource "aws_sqs_queue_redrive_policy" "escalation" {
  queue_url = aws_sqs_queue.escalation.id
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.escalation_dlq.arn
    maxReceiveCount     = 5
  })
}

resource "aws_sqs_queue_redrive_allow_policy" "escalation_dlq" {
  queue_url = aws_sqs_queue.escalation_dlq.id
  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.escalation.arn]
  })
}

resource "aws_cloudwatch_log_group" "hub" {
  name              = local.log_group_name
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
  tags              = var.tags
}
