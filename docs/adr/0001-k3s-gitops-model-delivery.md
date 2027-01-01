# ADR 0001: k3s + FluxCD Pull-Based Model Delivery (Pointer-Only GitOps)

* **Status:** Accepted (amended by [ADR 0002](0002-edge-first-triage.md))
* **Date:** 2027-01-01
* **Owners:** @goatdjar
* **Related Milestones:** M3b (Single-Region Hub), M4 (Edge Log Sim), M5 (k3s + FluxCD), M6 (Signed Model Delivery), M7 (Multi-Region Expansion)

## Context

`edge-triage-fleet` needs a secure, reproducible way to deliver ML model bundles and runtime configuration to edge compute nodes without exposing inbound management ports, checking large binary artifacts into Git, or granting edge nodes broad AWS permissions.

To keep blast radius small as a solo operator, the platform is intentionally sequenced single-region first (`us-east-1` in M3b) before introducing multi-region `for_each` expansion in M7.

## Decision

We will deliver models to edge nodes using **single-node k3s clusters reconciled by FluxCD** in a **pull-based, pointer-only GitOps** model:

1. **Outbound-Only Edge Control Loop (M5):**
   * Edge nodes run k3s with FluxCD pulling manifests from Git over outbound HTTPS. No inbound SSH or Kubernetes API exposure is required on the edge.

2. **Pointer-Only Git Manifests:**
   * Git repositories store **lightweight pointers** (model version, S3 artifact URI/key, expected SHA-256 digest, and signature reference)—never raw model weights or `.tar.gz` bundles.

3. **Versioned, KMS-Encrypted Regional Artifact Hub (M3b):**
   * The hub KMS key, alias, rotation, and key policy (service-scoped grants with account-root administration) are managed by `infra/bootstrap/bootstrap.sh`; the `regional-hub` module consumes the key ARN via `kms_key_arn` and does not create or destroy it.
   * A **versioned, SSE-KMS S3 artifact bucket** with full public-access blocks and bucket-owner-enforced ownership.
   * An **SQS escalation queue + DLQ** for edge triage escalations (SSE-KMS + redrive policy).
   * A **CloudWatch Logs group** with KMS encryption and explicit retention for structured JSON telemetry (fed by `services/edge-log-sim/` in M4).

4. **Least-Privilege CI/CD & OIDC Separation (M3a / M3b):**
   * GitHub Actions uses OIDC with separated read-only PR `plan` vs. scoped `main` `apply` roles.
   * Secret/plan guards (`check-infra-secrets.sh`), `tflint`, and `tofu fmt`/`validate` run on paths-filtered PRs; `gitleaks`, Trivy config scanning, and offline `tofu test` run in AWS-free workflows. Test-only changes under `infra/modules/**/tests/**` are excluded from `tofu-dev` and covered by `tofu-test`.
   * `dev-destroy` remains strictly `workflow_dispatch` with an explicit `DESTROY` confirmation guard and `main`-only environment branch restriction. Required reviewers are deferred for the solo maintainer.

5. **Cryptographic Verification Before Activation (M6):**
   * Before swapping the active model on an edge node, FluxCD/edge runtime components verify the artifact's **digest and cryptographic signature** produced by CI. Unsigned or mismatched bundles fail closed and trigger alerting/escalation rather than silent rollback or partial load.

## Consequences

### Positive
* **Zero inbound attack surface** on edge nodes; Git acts as the auditable desired-state source of truth.
* **Small, fast Git history** because large model binaries stay in versioned S3.
* **Strong supply-chain guarantees** once M6 digest/signature verification is wired.
* **Low operational overhead** while operating single-region (`us-east-1`) as a solo developer.

### Negative / Trade-offs
* **Eventual consistency:** FluxCD reconciliation intervals introduce a small propagation delay compared to direct push deploys.
* **Extra bootstrap plumbing:** Requires maintaining KMS policies, S3 versioning/lifecycle rules, and separate OIDC IAM roles before the first live model lands.
* **Deferred multi-region complexity:** Cross-region replication, per-region state isolation, and staged rollouts are explicitly deferred to **M7**.
* **Current hardening gaps:** the artifact bucket is versioned but not object-locked, and a TLS-only bucket policy has not yet been applied.
* **Deferred destroy approval:** required reviewers for `dev-destroy` are postponed until a second maintainer is available; the `main`-only branch restriction and `DESTROY` guard remain in force.

## Alternatives Considered

* **Direct SSH / push-based CI deploys to edge nodes:** Rejected due to inbound port exposure, credential sprawl, and poor drift recovery.
* **Storing model bundles directly in Git (or Git LFS):** Rejected to avoid repo bloat, slow clones on constrained edge links, and weak IAM/KMS boundary enforcement.
* **Multi-region active-active from day one:** Rejected in favor of validating the complete single-region M3b–M6 loop first.
* **ArgoCD instead of FluxCD:** Rejected in favor of FluxCD's lighter memory/CPU footprint on single-node edge k3s clusters and pull-based reconciliation across outbound-only egress boundaries.

## Verification & Exit Criteria

* **M3b:** Implementation PRs `#19`–`#25` and CI gate issues `#26`–`#28` (plus the test-only path-filter follow-up) are complete; `regional-hub` applies cleanly in `us-east-1` with green `fmt`, `validate`, `tflint`, secret guard, `gitleaks`, Trivy config, and `tofu test` checks.
* **M4:** `services/edge-log-sim/` emits schema-valid JSON heartbeats to the hub CloudWatch log group and escalations to the SQS queue/DLQ, with offline tests.
* **M5:** Single-node k3s reconciles pointer-only manifests via FluxCD with zero inbound management ports.
* **M6:** Tampered or unsigned model bundles are rejected before activation, with structured JSON errors visible in CloudWatch Logs and escalated to SQS.
* **M7:** Deferred; cross-region expansion remains out of scope for this ADR's acceptance.

