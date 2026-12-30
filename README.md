# `edge-triage-fleet` — Architecture & Operations Notes

**`edge-triage-fleet`** is an AI edge compute DevSecOps and Infrastructure-as-Code reference project designed to provision, harden, and operate distributed edge-inference and triage workloads across regional hubs and edge nodes on AWS. It pairs short-lived OIDC-authenticated GitHub Actions pipelines and strict pre-commit/CI checks with OpenTofu-managed environments, KMS-encrypted S3 remote state, a least-privilege destroy workflow, and reusable `regional-hub` and `edge-node` modules so AI fleet rollouts stay reproducible, auditable, and low-blast-radius.

> **Documentation note:** All account-specific and environment-specific identifiers in this README are replaced with angle-bracket placeholders (for example `<account-id>` and `<kms-key-uuid>`). Do not commit real AWS account IDs, KMS key ARNs, role ARNs, or bucket names to public documentation.

## Milestone Overview

| Milestone | Scope | Status |
| :--- | :--- | :--- |
| **M1** | GitHub Actions OIDC auth, Nix dev shell, `tflint` / `gitleaks` / secret guardrails, bootstrap & teardown scripts, log sanitization | Verified |
| **M2** | S3 + KMS + native `use_lockfile` remote state backend, `infra/envs/dev/` scaffolding, baseline `apply` | Verified |
| **M3** | Contract-first `regional-hub` and `edge-node` module stubs, dedicated `dev-destroy` OIDC role, manual `tofu-destroy` workflow | In progress (contracts & destroy workflow wired; AWS resources pending) |

---

## Placeholder Reference

| Placeholder | Meaning |
| :--- | :--- |
| `<account-id>` | 12-digit AWS account ID |
| `<region>` | Target AWS region (default: `us-east-1`) |
| `<project-name>` | Naming prefix root (default: `edge-triage-fleet`) |
| `<name-prefix>` | Environment naming prefix (`<project-name>-<environment>`, e.g., `edge-triage-fleet-dev`) |
| `<tfstate-bucket-name>` | Versioned, KMS-encrypted S3 bucket for OpenTofu state (`<project-name>-tfstate-dev-<region>-<account-id>`) |
| `<kms-key-uuid>` | UUID of a customer-managed AWS KMS key |
| `<tfstate-kms-key-arn>` | `arn:aws:kms:<region>:<account-id>:key/<kms-key-uuid>` for state encryption |
| `<hub-kms-key-arn>` | Optional KMS key ARN for future `regional-hub` resource encryption |
| `<edge-node-role-arn>` | `arn:aws:iam::<account-id>:role/<edge-node-role-name>` for edge node identity |
| `<github-owner>` / `<github-repo>` | GitHub organization/user and repository name |
| `<owner-id>` / `<repo-id>` | Immutable numeric GitHub owner and repository IDs used in OIDC `sub` claims |

---

## Repository Structure

```text
.
├── .github/
│   └── workflows/
│       ├── tofu-dev.yaml          # OIDC plan (PR) and apply (push to main) for dev
│       └── tofu-destroy.yaml      # Manual workflow_dispatch destroy workflow for dev
├── .pre-commit-config.yaml        # fmt, validate, tflint, gitleaks, infra-no-hardcoded-aws-ids
├── .tflint.hcl                    # Local module + AWS ruleset config (unused declarations enabled)
├── flake.nix                      # Reproducible Nix dev shell + `toolversions` helper
├── scripts/
│   └── check-infra-secrets.sh     # Blocks hardcoded ARN account IDs, KMS ARNs, and AKIA/ASIA keys
└── infra/
    ├── bootstrap/
    │   ├── bootstrap.sh           # Creates KMS CMK, S3 state bucket, OIDC roles; syncs GH envs via gh
    │   ├── teardown.sh            # Deletes OIDC roles, S3 bucket, GH env vars (preserves KMS CMK)
    │   ├── lib/
    │   │   ├── iam-oidc.sh        # Ensures OIDC provider, dev role, and destroy role
    │   │   ├── kms-s3.sh          # Ensures state KMS key and hardened S3 bucket
    │   │   └── render.sh          # jq-based IAM policy template renderers
    │   └── policies/
    │       ├── bootstrap-state-policy.json
    │       ├── bootstrap-trust-policy.json
    │       ├── destroy-permissions-policy.json
    │       └── destroy-trust-policy.json
    ├── envs/
    │   └── dev/
    │       ├── .terraform.lock.hcl
    │       ├── backend.hcl.example
    │       ├── main.tf
    │       ├── outputs.tf
    │       ├── providers.tf
    │       └── variables.tf
    └── modules/
        ├── edge-node/             # M3 contract-only stub (locals & outputs; no AWS resources yet)
        └── regional-hub/          # M3 contract-only stub (locals & outputs; no AWS resources yet)
```

---

## Local Dev Shell & Pre-Commit

[`flake.nix`](flake.nix) pins the local toolchain (`opentofu`, `tflint`, `trivy`, `gitleaks`, `open-policy-agent`, `conftest`, `awscli2`, `gh`, `jq`, `yq-go`, `yamlfmt`, `yaml-language-server`, `terraform-ls`, `pre-commit`).

```bash
# Enter via direnv (cached) or Nix directly
direnv exec . nix run .#toolversions
pre-commit install
```

*(Note: `checkov`, `python`, and `boto3` are intentionally commented out in `flake.nix` to avoid CVE-2024-23342.)*

---

## M1: Pipeline Security, Bootstrap & Linting Hygiene

- **OIDC AWS Role Assumption:** GitHub Actions authenticates via short-lived OIDC tokens rather than static IAM keys. Repos created, renamed, or transferred after July 15, 2026 include immutable numeric IDs in the `sub` claim:
  ```text
  repo:<github-owner>@<owner-id>/<github-repo>@<repo-id>:<claim-suffix>
  ```
- **Log Sanitization:** Workflows enable `mask-aws-account-id: true`, use descriptive `role-session-name` values, and avoid exposing `AWS_*` session values, `AROA...` session identifiers, or raw credentials.
- **Static Analysis & Secret Guardrails:**
  - `tflint` runs with `terraform_unused_declarations` enabled — declarations in `infra/envs/dev/` must be wired into active locals, modules, provider blocks, or outputs.
  - `gitleaks` runs via pre-commit to block committed secrets.
  - [`scripts/check-infra-secrets.sh`](scripts/check-infra-secrets.sh) blocks hardcoded 12-digit AWS account IDs inside ARNs, hardcoded KMS ARNs, and `AKIA`/`ASIA` access keys under `infra/`.
- **Bootstrap & Teardown:**
  - [`infra/bootstrap/bootstrap.sh`](infra/bootstrap/bootstrap.sh) provisions the state KMS CMK, hardened S3 bucket, GitHub OIDC provider, `dev` IAM role, and `dev-destroy` IAM role, then syncs variables to the `dev` and `dev-destroy` GitHub Environments via `gh`.
  - [`infra/bootstrap/teardown.sh`](infra/bootstrap/teardown.sh) deletes both IAM roles, empties and deletes the S3 state bucket, and clears synced variables from both GitHub Environments (preserving the environments and leaving the KMS CMK enabled to avoid 7-day `PendingDeletion` lockouts).

### Running Bootstrap Locally

Authenticate AWS and `gh` locally, then run:

```bash
# Omit HUB_KMS_KEY_ARN while regional-hub is still contract-only, or set it to grant KMS access
direnv exec . ./infra/bootstrap/bootstrap.sh

# Verify synced GitHub Environment variables
direnv exec . gh variable list -R <github-owner>/<github-repo> --env dev
direnv exec . gh variable list -R <github-owner>/<github-repo> --env dev-destroy
```

Optional overrides accepted by `bootstrap.sh` / `teardown.sh`: `AWS_REGION`, `PROJECT_NAME`, `STATE_BUCKET_NAME`, `GITHUB_OWNER`, `GITHUB_REPO`, `GITHUB_OWNER_ID`, `GITHUB_REPO_ID`, `GITHUB_ENV_NAME`, `GITHUB_DESTROY_ENV_NAME`, `HUB_KMS_KEY_ARN`, and `SYNC_GITHUB` (`1` or `0`).

### Synced GitHub Environment Variables

| Environment | Variable | Value Shape |
| :--- | :--- | :--- |
| `dev` | `AWS_TOFU_DEV_ROLE_ARN` | `arn:aws:iam::<account-id>:role/<project-name>-gha-tofu-dev` |
| `dev` | `TFSTATE_BUCKET_NAME` | `<tfstate-bucket-name>` |
| `dev` | `TFSTATE_KMS_KEY_ARN` | `<tfstate-kms-key-arn>` |
| `dev` | `OIDC_SUB_PREFIX` | `repo:<github-owner>@<owner-id>/<github-repo>@<repo-id>` |
| `dev-destroy` | `AWS_TOFU_DESTROY_ROLE_ARN` | `arn:aws:iam::<account-id>:role/<project-name>-gha-tofu-destroy` |
| `dev-destroy` | `TFSTATE_BUCKET_NAME` | `<tfstate-bucket-name>` |
| `dev-destroy` | `TFSTATE_KMS_KEY_ARN` | `<tfstate-kms-key-arn>` |
| `dev-destroy` | `OIDC_SUB_PREFIX` | `repo:<github-owner>@<owner-id>/<github-repo>@<repo-id>` |

*(Secrets passed to `tofu-dev.yaml`: `HUB_KMS_KEY_ARN` and `EDGE_NODE_ROLE_ARN`, mapped to `TF_VAR_hub_kms_key_arn` and `TF_VAR_edge_node_role_arn`.)*

---

## M2: Remote State Backend & `dev` Scaffolding

- **Backend Configuration:** OpenTofu `>= 1.13.0` (`1.13.x` in CI) uses the S3 backend with `use_lockfile = true` for native state locking (no DynamoDB lock table required).
- **Storage Controls:** The state bucket enforces versioning, all four Public Access Blocks, and default SSE-KMS encryption using a customer-managed key (`arn:aws:kms:<region>:<account-id>:key/<kms-key-uuid>`).
- **Provider Pinning:** `hashicorp/aws` is pinned to `~> 6.75.0`, with `.terraform.lock.hcl` tracked in Git for deterministic local and CI runs.
- **Local Overrides:** Keep `**/backend.hcl` gitignored (while retaining `infra/envs/dev/backend.hcl.example`) and pass backend values at `init` time:

```bash
export TFSTATE_BUCKET_NAME="<tfstate-bucket-name>"
export TFSTATE_KMS_KEY_ARN="<tfstate-kms-key-arn>"

tofu -chdir=infra/envs/dev init -reconfigure \
  -backend-config="bucket=$TFSTATE_BUCKET_NAME" \
  -backend-config="key=edge-triage-fleet/dev/terraform.tfstate" \
  -backend-config="region=<region>" \
  -backend-config="encrypt=true" \
  -backend-config="kms_key_id=$TFSTATE_KMS_KEY_ARN"
```

- **Naming & Tagging Wiring:** `var.project_name` and `var.environment` feed `local.name_prefix` (`<name-prefix>`) and `local.common_tags` in `infra/envs/dev/main.tf`, consumed by `providers.tf` (`default_tags`), module inputs, and `outputs.tf` (`aws_region`, `environment`, `name_prefix`, `regional_hub_contract`, `edge_node_contract`).
- **Verified Baseline:** `tofu-dev` completed `plan` and `apply` (`0 added, 0 changed, 0 destroyed`), writing `s3://<tfstate-bucket-name>/edge-triage-fleet/dev/terraform.tfstate` with no leftover lock artifacts.

---

## M3: Contract-First Modules & Manual Destroy Workflow

### Module Contracts (no AWS resources provisioned yet)

- **`infra/modules/regional-hub/`:** Contract-only definition for regional ingestion, artifact sync, escalation queues, and audit logging. Outputs `hub_contract` (`name_prefix`, `environment`, `region`, `queue_name_hint`, `artifact_prefix`, `log_group_hint`, `topology`) and `kms_key_arn`.
- **`infra/modules/edge-node/`:** Contract-only definition for edge compute/triage nodes wired to a parent `regional-hub`. Outputs `node_contract` and `node_role_arn`, shaped for future `for_each` expansion.
- `infra/envs/dev/variables.tf` uses placeholder defaults for `hub_kms_key_arn` and `edge_node_role_arn` until real M3 resources and validation rules are added.

### Dedicated `dev-destroy` OIDC Role & Policy Rendering

To avoid granting destructive permissions to the standard `tofu-dev` role, `infra/bootstrap/lib/iam-oidc.sh` manages a separate `<project-name>-gha-tofu-destroy` role rendered via `jq` in [`infra/bootstrap/lib/render.sh`](infra/bootstrap/lib/render.sh):

- **Trust policy ([`destroy-trust-policy.json`](infra/bootstrap/policies/destroy-trust-policy.json)):** Uses `StringEquals` for both `token.actions.githubusercontent.com:aud` (`sts.amazonaws.com`) and exact `token.actions.githubusercontent.com:sub`:
  ```text
  repo:<github-owner>@<owner-id>/<github-repo>@<repo-id>:environment:dev-destroy
  ```
- **Permissions policy ([`destroy-permissions-policy.json`](infra/bootstrap/policies/destroy-permissions-policy.json)):**
  - `StateBucketList` — `s3:ListBucket` on `arn:aws:s3:::<tfstate-bucket-name>`
  - `StateObjectAndLockfileRW` — `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject` on `arn:aws:s3:::<tfstate-bucket-name>/*`
  - `StateAndHubKms` — `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey`, `kms:DescribeKey` on `<tfstate-kms-key-arn>` (plus optional `<hub-kms-key-arn>`, omitted when unset and deduplicated)
  - `DescribeRegionalHubLogGroups` — `logs:DescribeLogGroups` on `*` restricted with `aws:RequestedRegion: <region>` (CloudWatch Logs requires `*` for `DescribeLogGroups`)
  - `DestroyRegionalHubLogs` — `logs:DeleteLogGroup`, `logs:ListTagsForResource`, `logs:UntagResource` on `arn:aws:logs:<region>:<account-id>:log-group:/aws/edge-triage-fleet/<name-prefix>/<region>/hub*` (no trailing `:*`, required by the tagging actions)
  - `DestroyRegionalHubQueue` — `sqs:GetQueueAttributes`, `sqs:GetQueueUrl`, `sqs:DeleteQueue`, `sqs:ListQueueTags`, `sqs:UntagQueue` on `arn:aws:sqs:<region>:<account-id>:<name-prefix>-<region>-escalations`

*(The dev policy templates were renamed to `bootstrap-trust-policy.json` and `bootstrap-state-policy.json` to distinguish them from the `destroy-*.json` templates.)*

### Manual Destroy Workflow (`.github/workflows/tofu-destroy.yaml`)

- Triggered solely via `workflow_dispatch` with:
  - `confirm` (required) — must equal `DESTROY`
  - `target_address` (optional) — single resource/module address for targeted destroys
- Both inputs are bound via step `env:` variables (`CONFIRM_INPUT`, `TARGET_ADDRESS`) instead of inline shell interpolation.
- Aligned with `tofu-dev.yaml`: `actions/checkout@v7`, `aws-actions/configure-aws-credentials@v6.3.3`, `opentofu/setup-opentofu@v1` (`1.13.x`), `role-session-name`, `mask-aws-account-id: true`, `cancel-in-progress: false`, and S3 + KMS `-backend-config` flags on `tofu init`.
- Runs in GitHub Environment `dev-destroy`, assuming `vars.AWS_TOFU_DESTROY_ROLE_ARN`.

### Planned Follow-Ups

- Add environment protection / trust hardening on `dev-destroy` (required reviewers, `main`-only deployment branch restriction, optional `event_name: "workflow_dispatch"` condition).
- Align `infra/envs/dev/backend.hcl.example` state key (`dev/terraform.tfstate` → `edge-triage-fleet/dev/terraform.tfstate`).
- Provision real M3 AWS resources (SQS, CloudWatch log groups, S3 artifacts, IAM) in `regional-hub` and `edge-node`, pass `HUB_KMS_KEY_ARN` to `bootstrap.sh`, and add matching `TF_VAR_*` secrets to `dev-destroy` / `tofu-destroy.yaml`.
