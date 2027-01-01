# `edge-triage-fleet` — Architecture & Operations Notes

**`edge-triage-fleet`** is an AI edge compute DevSecOps and Infrastructure-as-Code reference project designed to provision, harden, and operate distributed edge-inference and triage workloads across regional hubs and edge nodes on AWS. It pairs short-lived OIDC-authenticated GitHub Actions pipelines and strict pre-commit/CI checks with OpenTofu-managed environments, KMS-encrypted S3 remote state, a least-privilege destroy workflow, and reusable `regional-hub` and `edge-node` modules so AI fleet rollouts stay reproducible, auditable, and low-blast-radius.

> **Documentation note:** All account-specific and environment-specific identifiers in this README are replaced with angle-bracket placeholders (for example `<account-id>` and `<kms-key-uuid>`). Do not commit real AWS account IDs, KMS key ARNs, role ARNs, or bucket names to public documentation.

> **Scope note:** M1–M6 target a **single region** (`<region>`, default `us-east-1`) and one logical edge node (`node-01`) first to prove the full edge-to-hub loop end-to-end. Multi-region expansion is explicitly deferred to **M7**.

## Milestone Overview

| Milestone | Scope | Status |
| :--- | :--- | :--- |
| **M1** | GitHub Actions OIDC auth, Nix dev shell, `tflint` / `gitleaks` / secret guardrails, bootstrap & teardown scripts, log sanitization | Verified |
| **M2** | S3 + KMS + native `use_lockfile` remote state backend, `infra/envs/dev/` scaffolding, baseline `apply` | Verified |
| **M3** | Contract-first `regional-hub` and `edge-node` module stubs, dedicated `dev-destroy` OIDC role, manual `tofu-destroy` workflow | Verified |
| **M3a** | Hygiene & guardrails (`backend.hcl.example` key fix, remove stray `call_module_type`, guard script path/globs, `dev-destroy` protection rules, branch cleanup) | Complete (code hygiene merged; `dev-destroy` main-only deployment branch configured; required reviewers deferred for solo maintainer) |
| **M3b** | Single-region `regional-hub` AWS resources (KMS CMK/alias, versioned S3 artifact bucket, SQS escalation queue + DLQ, CloudWatch log group), `validation {}` blocks, split plan/apply OIDC roles, `trivy` / `gitleaks` / `tofu test` in CI | Complete (resources, validation blocks, plan/apply roles, apply/outputs/destroy verification, and CI gates for gitleaks, trivy, and tofu test) |
| **M4** | Local triage: `services/edge-log-sim/` simulator, critical rules + ONNX Isolation Forest, SQLite outbox, SQS/CloudWatch forwarders, Lambda → DynamoDB TTL dedupe → SNS email, heartbeat alarm; no EC2 | In progress (ADR 0002 accepted; issues #34–#41 open) |
| **M5** | Real node: single `t4g.medium` running k3s + FluxCD, ECR Public images pinned by digest, instance profile + SSM access, hub/edge state split; no inbound management ports | Planned |
| **M6** | Signed model delivery: single KMS ECDSA P-256 trust root, content-only manifest, digest/signature + sequence-floor verification, alarms and drift checks (CI stub before SageMaker) | Planned |
| **M7** | Multi-region expansion: per-region hub stacks with separate state/artifacts/queues and staged regional rollouts; active-active and automatic failover deferred | Deferred / Planned |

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
| `<hub-kms-key-arn>` | Bootstrap-managed KMS key ARN for regional-hub S3, SQS, and CloudWatch encryption |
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
│       ├── tofu-destroy.yaml      # Manual workflow_dispatch destroy workflow for dev
│       ├── gitleaks.yaml          # Secret scan on PRs and pushes to main
│       ├── trivy.yaml             # Trivy config scan on infra changes
│       └── tofu-test.yaml         # Offline OpenTofu module tests
├── docs/
│   └── adr/
│       ├── 0001-k3s-gitops-model-delivery.md
│       └── 0002-edge-first-triage.md
├── .pre-commit-config.yaml        # fmt, validate, tflint, gitleaks, infra-no-hardcoded-aws-ids
├── .tflint.hcl                    # Local module + AWS ruleset config (unused declarations enabled)
├── flake.nix                      # Reproducible Nix dev shell + `toolversions` helper
├── scripts/
│   └── check-infra-secrets.sh     # Blocks hardcoded ARN account IDs, KMS ARNs, and AKIA/ASIA keys
└── infra/
    ├── bootstrap/
    │   ├── bootstrap.sh           # Ensures state/hub KMS keys, S3 state bucket, plan/apply/destroy roles; syncs GH envs
    │   ├── teardown.sh            # Deletes OIDC roles, S3 bucket, GH env vars/secrets (preserves KMS CMKs)
    │   ├── lib/
    │   │   ├── iam-oidc.sh        # Ensures OIDC provider, plan/apply roles, and destroy role
    │   │   ├── kms-s3.sh          # Ensures state/hub KMS keys and hardened S3 state bucket
    │   │   └── render.sh          # jq-based IAM policy template renderers
    │   └── policies/
    │       ├── bootstrap-hub-apply-policy.json
    │       ├── bootstrap-plan-policy.json
    │       ├── bootstrap-state-policy.json
    │       ├── bootstrap-trust-policy.json
    │       ├── destroy-permissions-policy.json
    │       ├── destroy-trust-policy.json
    │       └── hub-kms-key-policy.json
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
        └── regional-hub/          # S3, SQS, CloudWatch resources + contract outputs (uses bootstrap-managed KMS key)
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
  - `gitleaks` runs via pre-commit and the [gitleaks CI workflow](.github/workflows/gitleaks.yaml) to block committed secrets.
  - [`scripts/check-infra-secrets.sh`](scripts/check-infra-secrets.sh) blocks hardcoded 12-digit AWS account IDs inside ARNs, hardcoded KMS ARNs, and `AKIA`/`ASIA` access keys under `infra/`.
- **Bootstrap & Teardown:**
  - [`infra/bootstrap/bootstrap.sh`](infra/bootstrap/bootstrap.sh) ensures the state and regional-hub KMS keys, hardened S3 state bucket, GitHub OIDC provider, plan/apply roles, and destroy role, then syncs variables and the `HUB_KMS_KEY_ARN` secret to the `dev` and `dev-destroy` GitHub Environments via `gh`. It also removes the legacy single dev role and variable.
  - [`infra/bootstrap/teardown.sh`](infra/bootstrap/teardown.sh) deletes the plan/apply/destroy (and legacy dev) IAM roles, empties and deletes the S3 state bucket, and clears synced variables/secrets from both GitHub Environments (preserving the environments and leaving both KMS CMKs enabled to avoid 7-day `PendingDeletion` lockouts).

### Running Bootstrap Locally

Authenticate AWS and `gh` locally, then run:

```bash
# By default bootstrap creates/ensures both the state and regional-hub KMS keys.
# Set HUB_KMS_KEY_ARN to reuse an existing hub key instead.
direnv exec . ./infra/bootstrap/bootstrap.sh

# Verify synced GitHub Environment variables
direnv exec . gh variable list -R <github-owner>/<github-repo> --env dev
direnv exec . gh variable list -R <github-owner>/<github-repo> --env dev-destroy
```

Optional overrides accepted by `bootstrap.sh` / `teardown.sh`: `AWS_REGION`, `PROJECT_NAME`, `STATE_BUCKET_NAME`, `GITHUB_OWNER`, `GITHUB_REPO`, `GITHUB_OWNER_ID`, `GITHUB_REPO_ID`, `GITHUB_ENV_NAME`, `GITHUB_DESTROY_ENV_NAME`, `HUB_KMS_KEY_ARN`, and `SYNC_GITHUB` (`1` or `0`).

### Synced GitHub Environment Variables

| Environment | Variable | Value Shape |
| :--- | :--- | :--- |
| `dev` | `AWS_TOFU_PLAN_ROLE_ARN` | `arn:aws:iam::<account-id>:role/<project-name>-gha-tofu-plan` |
| `dev` | `AWS_TOFU_APPLY_ROLE_ARN` | `arn:aws:iam::<account-id>:role/<project-name>-gha-tofu-apply` |
| `dev` | `TFSTATE_BUCKET_NAME` | `<tfstate-bucket-name>` |
| `dev` | `TFSTATE_KMS_KEY_ARN` | `<tfstate-kms-key-arn>` |
| `dev` | `OIDC_SUB_PREFIX` | `repo:<github-owner>@<owner-id>/<github-repo>@<repo-id>` |
| `dev-destroy` | `AWS_TOFU_DESTROY_ROLE_ARN` | `arn:aws:iam::<project-name>-gha-tofu-destroy` |
| `dev-destroy` | `TFSTATE_BUCKET_NAME` | `<tfstate-bucket-name>` |
| `dev-destroy` | `TFSTATE_KMS_KEY_ARN` | `<tfstate-kms-key-arn>` |
| `dev-destroy` | `OIDC_SUB_PREFIX` | `repo:<github-owner>@<owner-id>/<github-repo>@<repo-id>` |

### Synced GitHub Environment Secrets

| Environment | Secret | Value Shape |
| :--- | :--- | :--- |
| `dev` | `HUB_KMS_KEY_ARN` | `<hub-kms-key-arn>` |
| `dev-destroy` | `HUB_KMS_KEY_ARN` | `<hub-kms-key-arn>` |
| `dev` | `EDGE_NODE_ROLE_ARN` | `<edge-node-role-arn>` (set manually until the edge-node role exists) |

*(`tofu-dev.yaml` and `tofu-destroy.yaml` export `TF_VAR_hub_kms_key_arn` and `TF_VAR_edge_node_role_arn` only when the corresponding secret is non-empty, so unset secrets fall back to variable defaults. The regional-hub KMS key is bootstrap-managed and preserved by teardown.)*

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

- **Naming & Tagging Wiring:** `var.project_name` and `var.environment` feed `local.name_prefix` (`<name-prefix>`) and `local.common_tags` in `infra/envs/dev/main.tf`, consumed by `providers.tf` (`default_tags`), module inputs, and `outputs.tf` (`aws_region`, `environment`, `name_prefix`, `regional_hub_contract`, `regional_hub_kms_key_arn`, `regional_hub_artifact_bucket_name`, `regional_hub_escalation_queue_url`, `regional_hub_escalation_dlq_url`, `regional_hub_log_group_name`, `edge_node_contract`).
- **Verified Baseline:** `tofu-dev` completed `plan` and `apply` (`0 added, 0 changed, 0 destroyed`), writing `s3://<tfstate-bucket-name>/edge-triage-fleet/dev/terraform.tfstate` with no leftover lock artifacts.

---

## M3: Single-Region Modules, OIDC Roles & Manual Destroy Workflow

### Module Contracts & M3b Resources

- **`infra/modules/regional-hub/`:** Provisions the single-region hub: versioned S3 artifact bucket, SQS escalation queue + DLQ, and CloudWatch log group. It consumes a bootstrap-managed hub KMS key via `kms_key_arn` rather than creating or destroying the key. Outputs `hub_contract`, the hub KMS key ARN, artifact bucket name/ARN, queue D/LQ URLs/ARNs, and log group name/ARN.
- **`infra/modules/edge-node/`:** Contract-only definition for edge compute/triage nodes wired to a parent `regional-hub`. Outputs `node_contract` and `node_role_arn`, shaped for future `for_each` expansion.
- `infra/envs/dev/variables.tf` validates region, naming, retention, and IAM ARN inputs; `edge_node_role_arn` still has a placeholder default until the edge-node role is provisioned.

### Plan vs. Apply OIDC Roles

- **`<project-name>-gha-tofu-plan`:** assumed for PR and `workflow_dispatch` plans. Read-only on hub resources, with state read plus native lockfile write/delete (`*.tflock`) and state KMS access. It can describe the hub KMS key and read hub S3/SQS/CloudWatch metadata but cannot mutate hub resources.
- **`<project-name>-gha-tofu-apply`:** assumed only on push to `main`. Has state read/write plus scoped KMS, S3 artifact-bucket, SQS queue/DLQ, and CloudWatch Logs management permissions.
- [`tofu-dev.yaml`](.github/workflows/tofu-dev.yaml) selects the plan role for non-push runs and the apply role for push-to-`main` runs. The legacy `<project-name>-gha-tofu-dev` role and `AWS_TOFU_DEV_ROLE_ARN` variable are removed; bootstrap deletes the legacy role if present.

### Dedicated `dev-destroy` OIDC Role & Policy Rendering

To avoid granting destructive permissions to the plan/apply roles, `infra/bootstrap/lib/iam-oidc.sh` manages a separate `<project-name>-gha-tofu-destroy` role rendered via `jq` in [`infra/bootstrap/lib/render.sh`](infra/bootstrap/lib/render.sh):

- **Trust policy ([`destroy-trust-policy.json`](infra/bootstrap/policies/destroy-trust-policy.json)):** Uses `StringEquals` for both `token.actions.githubusercontent.com:aud` (`sts.amazonaws.com`) and exact `token.actions.githubusercontent.com:sub`:
  ```text
  repo:<github-owner>@<owner-id>/<github-repo>@<repo-id>:environment:dev-destroy
  ```
- **Permissions policy ([`destroy-permissions-policy.json`](infra/bootstrap/policies/destroy-permissions-policy.json)):**
  - `StateBucketList` — `s3:ListBucket` on `arn:aws:s3:::<tfstate-bucket-name>`
  - `StateObjectAndLockfileRW` — `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject` on `arn:aws:s3:::<tfstate-bucket-name>/*`
  - `StateAndHubKms` — `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey`, `kms:DescribeKey` on `<tfstate-kms-key-arn>` (plus optional `<hub-kms-key-arn>`, omitted when unset and deduplicated)
  - `DestroyArtifactBucket` — `s3:ListBucket`, `s3:Get*`, `s3:PutBucket*`, `s3:PutEncryptionConfiguration`, `s3:DeleteBucket` on `arn:aws:s3:::<name-prefix>-artifacts-*`
  - `DestroyArtifactObjects` — `s3:DeleteObject`, `s3:DeleteObjectVersion` on `arn:aws:s3:::<name-prefix>-artifacts-*/*`
  - `DescribeRegionalHubLogGroups` — `logs:DescribeLogGroups` on `*` restricted with `aws:RequestedRegion: <region>` (CloudWatch Logs requires `*` for `DescribeLogGroups`)
  - `DestroyRegionalHubLogs` — `logs:DeleteLogGroup`, `logs:ListTagsForResource`, `logs:UntagResource` on `arn:aws:logs:<region>:<account-id>:log-group:/aws/edge-triage-fleet/<name-prefix>/<region>/hub*` (no trailing `:*`, required by the tagging actions)
  - `DestroyRegionalHubQueue` — `sqs:GetQueueAttributes`, `sqs:GetQueueUrl`, `sqs:SetQueueAttributes`, `sqs:DeleteQueue`, `sqs:ListQueueTags`, `sqs:UntagQueue` on `arn:aws:sqs:<region>:<account-id>:<name-prefix>-<region>-escalations*` (covers both the escalation queue and DLQ)

*(`bootstrap-trust-policy.json` and `bootstrap-state-policy.json` remain the dev trust/state templates; `bootstrap-plan-policy.json` and `bootstrap-hub-apply-policy.json` provide the split plan/apply permissions, and `hub-kms-key-policy.json` is applied to the bootstrap-managed hub KMS key.)*

### Manual Destroy Workflow (`.github/workflows/tofu-destroy.yaml`)

- Triggered solely via `workflow_dispatch` with:
  - `confirm` (required) — must equal `DESTROY`
  - `target_address` (optional) — single resource/module address for targeted destroys
- Both inputs are bound via step `env:` variables (`CONFIRM_INPUT`, `TARGET_ADDRESS`) instead of inline shell interpolation.
- Aligned with `tofu-dev.yaml`: `actions/checkout@v7`, `aws-actions/configure-aws-credentials@v6.3.3`, `opentofu/setup-opentofu@v1` (`1.13.x`), `role-session-name`, `mask-aws-account-id: true`, `cancel-in-progress: false`, and S3 + KMS `-backend-config` flags on `tofu init`.
- Runs in GitHub Environment `dev-destroy`, assuming `vars.AWS_TOFU_DESTROY_ROLE_ARN`.
- Exports optional `TF_VAR_hub_kms_key_arn` and `TF_VAR_edge_node_role_arn` values when the corresponding secrets are non-empty, falling back to variable defaults otherwise.
- Verified in `dev`: the apply created the regional-hub resources and emitted the S3/SQS/CloudWatch/KMS outputs; the destroy workflow removed the resources while preserving the bootstrap-managed hub KMS key and the state bucket.

---

## Target Single-Region Architecture (M4–M6)

The design rationale and trade-offs are documented in [ADR 0001](docs/adr/0001-k3s-gitops-model-delivery.md) and [ADR 0002](docs/adr/0002-edge-first-triage.md).

```mermaid
flowchart TB
  subgraph GH[GitHub]
    CI[Actions with OIDC]
    GIT[GitOps pointers]
  end

  subgraph AWS[AWS us-east-1 single region]
    ECR[ECR Public images]
    SIGN[KMS signing key]
    S3[(S3 model artifacts)]
    SQS[SQS escalations] --> DLQ[DLQ]
    SQS --> FN[Lambda consumer]
    FN --> DDB[(DynamoDB TTL dedupe)]
    FN --> SNS[SNS email]
    CW[CloudWatch logs and alarms] --> SNS
  end

  subgraph EDGE[Edge node node-01 k3s]
    DEV[Simulated solar devices]
    TRI["Triage: rules then ONNX Isolation Forest"]
    BOX[(SQLite outbox)]
    FLUX[FluxCD]
    SYNC[Model syncer and verifier]
    DEV -->|readings over HTTP| TRI
    TRI -->|escalations| BOX
    SYNC -->|verified model| TRI
    SYNC -->|verification failure| BOX
  end

  CI -->|sign manifest| SIGN
  CI -->|upload bundle| S3
  CI -->|pointer PR| GIT
  CI -->|push image by digest| ECR
  FLUX -->|pull| GIT
  FLUX -->|desired version| SYNC
  ECR -->|k3s pulls image by digest| EDGE
  SYNC -->|pull| S3
  BOX -->|critical and anomaly only| SQS
  BOX -->|5-minute summary| CW
```

- **Edge-first triage:** Raw readings stay in a size-capped local buffer; only escalations and the 5-minute health summary leave the node. Critical rules run before the ONNX Isolation Forest. M4 runs the simulator and triage service in local containers; M5 moves them to `node-01`.
- **Hub alerting:** SQS feeds a Lambda consumer that deduplicates on `event_id` in DynamoDB with TTL, then sends email through SNS. A CloudWatch alarm treats missing health summaries as breaching.
- **No model weights in Git:** Git stores only immutable pointers (version, URI, SHA-256 digest, signature reference); binaries stay in KMS-encrypted S3 artifacts.
- **ECR Public for the demo:** CI pushes arm64 images through an OIDC role; the node pulls them by digest without registry credentials. Private ECR is a later hardening option.
- **Single trust root:** One KMS ECDSA P-256 key signs a content-only manifest (`version`, `sequence`, `object_key`, `sha256`); the node verifies the digest, signature, and minimum sequence before activation.
- **FluxCD over ArgoCD:** Chosen for its lighter memory/CPU footprint on single-node edge k3s clusters and pull-based reconciliation across outbound-only egress boundaries.
- **Python-first → Go-later edge services:** Start in Python to validate telemetry and rollout loops quickly, then migrate to Go for a minimal static binary. Keep `flake.nix`'s CVE-2024-23342 exclusion intact (do not re-enable `python3`/`boto3` overrides in the Nix shell; use an isolated venv/container for AWS SDK tests before the Go rewrite).
- **State separation:** The hub stack stays long-lived; the edge stack is disposable in M5. `tofu-dev` applies the hub only, while `edge-session` creates and destroys the edge stack. M7 repeats the hub per region with separate state.

---

## Follow-Up Status

### M3a (Hygiene & guardrails)

Implemented:

- Aligned `infra/envs/dev/backend.hcl.example` state key (`edge-triage-fleet/dev/terraform.tfstate`).
- Removed stray `call_module_type` in `tofu-dev.yaml`.
- Added `scripts/check-infra-secrets.sh` to workflow `paths`.
- Ignored `*.tfplan` in the secret guard.
- Deleted the merged `feat/dev-destroy-workflow` branch.
- Configured `dev-destroy` deployment branch policy for `main` only.

Deferred:

- Required reviewers for `dev-destroy` until a second maintainer is available.

### M3b (Single-region `regional-hub` & CI gates)

Implemented:

- Bootstrap-managed hub KMS CMK/alias with CloudWatch Logs and SQS key-policy grants.
- Versioned S3 artifact bucket, SQS escalation queue + DLQ, and CloudWatch log group.
- Added `validation {}` blocks.
- Split read-only plan vs. apply OIDC roles with scoped hub permissions, legacy dev-role cleanup, and destroy-role updates.
- Added optional `TF_VAR_*` handling to `tofu-destroy.yaml`.
- Verified single-region dev apply, outputs, and destroy loop (#18); bootstrap-managed KMS key and state bucket survive destroy.
- Wired `gitleaks` secret scanning into CI (#27).
- Wired `trivy` config scanning into CI (#26).
- Added offline `tofu test` coverage for `regional-hub` validation/contracts and `edge-node` contract, wired into CI (#28).

### M4–M7 (Edge-first triage, k3s + FluxCD, signed rollouts, multi-region)

- M4: implement message schemas and simulator, local triage, SQLite outbox, SQS/CloudWatch forwarders, Lambda → SNS alerting with DynamoDB dedupe, heartbeat alarm, and Python CI/ECR Public images (issues #34–#41).
- M5: run `node-01` on k3s with FluxCD, ECR Public images by digest, instance-profile SSM access, and no inbound management ports.
- M6: wire KMS-signed model delivery with digest/signature and sequence-floor verification; add alarms and drift checks.
- M7: repeat the hub per region with separate state; defer active-active and automatic failover.
