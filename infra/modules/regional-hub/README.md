# `regional-hub` Module (M3b)

Single-region control, ingestion, artifact-sync, and audit-logging layer for `edge-triage-fleet`.

The regional-hub KMS key is created and managed by `infra/bootstrap/bootstrap.sh` (or supplied through `HUB_KMS_KEY_ARN`); this module consumes its ARN via the `kms_key_arn` input and does not destroy it.

Provisioned resources:

- Versioned S3 artifact bucket with SSE-KMS, public-access blocks, and bucket-owner-enforced ownership.
- SQS escalation queue with a dead-letter queue and redrive policy, encrypted with the hub CMK.
- KMS-encrypted CloudWatch log group for hub audit logs.

Downstream consumers should use the module outputs (`hub_contract`, `kms_key_arn`, `artifact_bucket_name`, queue URLs/ARNs, and log group name/ARN) rather than hardcoding resource names.
