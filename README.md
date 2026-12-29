# `edge-triage-fleet` — M1 & M2 Architecture and Operations Notes

**`edge-triage-fleet`** is an AI edge compute DevSecOps and Infrastructure-as-Code reference project designed to provision, harden, and operate distributed edge-inference and triage workloads across regional hubs and edge nodes on AWS. In its final form, it pairs short-lived OIDC-authenticated GitHub Actions pipelines and strict pre-commit/CI linting with OpenTofu-managed environments, KMS-encrypted S3 remote state, and reusable `regional-hub` and `edge-node` modules so AI fleet rollouts stay reproducible, auditable, and low-blast-radius.

Concise reference covering Milestone 1 (CI/OIDC pipeline and linting hygiene) and Milestone 2 (S3 + KMS remote state backend and `dev` OpenTofu scaffolding).

## Overview

| Milestone | Scope | Status |
| :--- | :--- | :--- |
| **M1** | GitHub Actions OIDC auth, `tflint` checks, log sanitization | Verified |
| **M2** | S3 + KMS + `use_lockfile` backend, `infra/envs/dev/` scaffolding, baseline `apply` | Verified |

---

## M1: Pipeline Security & Linting Hygiene

- **OIDC AWS Role Assumption:** GitHub Actions authenticates via short-lived OIDC tokens rather than static IAM keys.
- **Log Sanitization:** Workflow output masks `AWS_*` session values and avoids leaking `AROA...` role session identifiers or raw credentials.
- **Static Analysis & Pre-Commit:** `tflint` runs alongside formatting and validation hooks (including `terraform_unused_declarations`). Declarations in `infra/envs/dev/` must be wired into active locals, provider blocks, or outputs before commits pass.

---

## M2: Remote State Backend & Storage Posture

- **Backend Configuration:** OpenTofu `1.13.x` uses the S3 backend with `use_lockfile = true` for native state locking (no DynamoDB lock table required).
- **Storage Controls:** Bucket enforces versioning, Public Access Blocks, and default SSE-KMS encryption using CMK `87a862d1-5988-4587-b7f1-ecfe16fae601`.
- **Provider Pinning:** `hashicorp/aws` is pinned to `~> 6.75.0`, with `.terraform.lock.hcl` tracked in Git for deterministic local and CI runs.
- **Local Overrides:** Keep `**/backend.hcl` gitignored (while retaining any `*.example` templates) and pass backend values at `init` time:

```bash
export TFSTATE_BUCKET_NAME=$(
  aws s3api list-buckets \
    --query "Buckets[?contains(Name, 'tfstate') || starts_with(Name, 'edge-triage-fleet')].Name | [0]" \
    --output text
)
export TFSTATE_KMS_KEY_ARN=$(
  aws s3api get-bucket-encryption \
    --bucket "$TFSTATE_BUCKET_NAME" \
    --region us-east-1 \
    --query 'ServerSideEncryptionConfiguration.Rules[0].ApplyServerSideEncryptionByDefault.KMSMasterKeyID' \
    --output text
)

tofu -chdir=infra/envs/dev init -reconfigure \
  -backend-config="bucket=$TFSTATE_BUCKET_NAME" \
  -backend-config="key=edge-triage-fleet/dev/terraform.tfstate" \
  -backend-config="region=us-east-1" \
  -backend-config="encrypt=true" \
  -backend-config="kms_key_id=$TFSTATE_KMS_KEY_ARN"
```

## M2: `dev` Scaffolding & Verification

```text
infra/
├── envs/
│   └── dev/
│       ├── .terraform.lock.hcl
│       ├── main.tf
│       ├── outputs.tf
│       ├── providers.tf
│       └── variables.tf
└── modules/
    ├── edge-node/      # Planned stub
    └── regional-hub/   # Planned stub
```
* **Naming & Tagging Wiring**: var.project_name feeds local.name_prefix (edge-triage-fleet-dev) and local.common_tags in main.tf, consumed by providers.tf (default_tags) and outputs.tf (aws_region, environment, name_prefix).

* **Verified Baseline**: tofu-dev completed plan and apply (0 added, 0 changed, 0 destroyed), writing s3://$TFSTATE_BUCKET_NAME/edge-triage-fleet/dev/terraform.tfstate with no leftover lock artifacts.
