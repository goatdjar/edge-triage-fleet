# ADR 0002: Edge-First Triage for Solar Array Monitoring

* **Status:** Accepted
* **Date:** 2027-01-01
* **Owners:** @goatdjar
* **Related Milestones:** M4 (Local Triage), M5 (Real Node), M6 (Signed Model Delivery), M7 (Multi-Region Expansion)

## Context

The current M4 design and ADR 0001 assume the edge node sends raw heartbeats and inference logs to CloudWatch Logs. For a solar monitoring product, devices should talk only to the edge node, and the node should score readings locally.

Sending every reading to AWS wastes limited site bandwidth, turns normal noise into log cost, and makes the alert path depend on a site link. A silent node must still be detectable, so a small health summary remains necessary.

This ADR starts with one region (`us-east-1`) and one logical node (`node-01`). Multi-region hub fan-out is deferred to M7.

## Decision

### 1. Edge-first triage (M4)

- Simulated solar devices post readings (voltage, current, temperature, irradiance, fault code) to the triage service over HTTP.
- Fixed rules catch critical limits first, regardless of the model.
- A small Isolation Forest model exported to ONNX scores the remaining readings. It is not a language model.
- Escalations are written to a local SQLite outbox. The forwarder sends only anomalies and critical events to SQS.
- Normal readings stay in a size-capped local buffer. Every reporting interval, the node reports counts of received, suppressed and escalated events plus bytes kept local.
- Repeated alerts per device are grouped and rate-limited at the edge.
- Raw readings never leave the node; only escalations and the health summary do.

For the M4 demo, devices run in local containers on the developer machine; no EC2 node is needed.

### 2. Hub alerting (M4)

- The existing SQS escalation queue and DLQ receive escalations.
- A Lambda consumer deduplicates on `event_id` using a DynamoDB table with TTL, then sends email through SNS. Standard SQS is at-least-once.
- The 5-minute health summary goes to the existing CloudWatch log group. A CloudWatch alarm treats missing summary data as breaching so a silent node is visible.

### 3. Identity and node runtime (M5)

- The edge node is a single `t4g.medium` running single-server k3s with SQLite, in `us-east-1`.
- It has no inbound management rules; access is through SSM Session Manager. Egress uses a public IPv4 address and no NAT gateway.
- Cloud-init installs k3s and FluxCD. Images are pinned by digest.
- The EC2 instance profile supplies short-lived AWS credentials. No static keys are stored on the node.
- A separate `edge-test` IAM role with the same permissions is used for local M4 testing; human trust is never added to the EC2 role.
- Metadata access is blocked by NetworkPolicy for all pods except the forwarder and model syncer. Pods need an IMDS hop limit of 2.
- Permissions are staged: SQS send, CloudWatch Logs write, and KMS `GenerateDataKey`/`Decrypt` scoped to SQS for M4; SSM Session Manager for M5; S3 `GetObject`, KMS `Decrypt` scoped to S3, and SSM parameter read for M6.
- ECR Public is used for the demo images: CI pushes through an OIDC role, the node pulls anonymously, and deployments pin the digest. Private ECR is a later hardening option.

### 4. Signed model delivery (M6)

- A single KMS asymmetric signing key (ECC P-256) in the hub stack is the trust root.
- The signed manifest is a canonical JSON payload containing `schema_version`, `model_version`, `sequence`, `object_key`, and `sha256`. It deliberately excludes bucket, region, and S3 version ID.
- CI signs the manifest, uploads the model bundle to the configured artifact prefix, and opens a PR updating the Git pointer.
- The public key is stored outside the Flux-managed path and installed at boot. The node verifies the signature and the downloaded object's digest before activation.
- The release workflow writes a monotonically increasing minimum sequence to SSM Parameter Store. The node reads it and rejects lower sequence numbers, including after a rebuild.
- Unsigned, tampered, or older bundles fail closed; the current model keeps running and the node escalates. With no verified model, triage runs on rules only.

### 5. State and lifecycle separation

- Hub and edge stacks use separate state keys, apply roles, and destroy paths.
- `tofu-dev` plans and applies the hub stack only. It may validate or plan the edge stack on PRs, but never applies it.
- The edge stack is created and destroyed only through a manual `edge-session` workflow. It reads hub outputs from SSM Parameter Store rather than the hub state.
- The edge node is disposable. Its SQLite outbox is lost when the node is destroyed; the model sequence floor is not.
- One region and one node are in scope now. Per-region hub stacks and staged regional rollouts are deferred to M7.

## Consequences

### Positive

- Raw site data stays local; only alerts and summaries leave the site.
- Local triage keeps working through a lost site link and reduces log volume and cost.
- An explicit health summary distinguishes a healthy site from a silent node.
- Short-lived EC2 credentials, staged least privilege, and SSM access avoid static keys and inbound management ports.
- A single trust root and content-only signed manifest keep the door open for future regions.
- ECR Public and DynamoDB add relevant AWS services without complicating the image pull path or changing the existing SQS queue.

### Negative / Trade-offs

- The demo is a single region and one node; multi-region behavior is unproven.
- The SQLite outbox and local buffer are not durable across node destruction. The sequence floor is persisted, but unsent events are not.
- SQS is at-least-once; the DynamoDB dedupe reduces duplicate emails but cannot make email exactly once.
- Public ECR images are visible to anyone; the source repository is also public. Private ECR is deferred.
- Local M4 testing needs a separate test role, adding one more IAM object.
- The demo does not yet cover physical device ingress or device authentication. Simulated devices are co-located for now.
- The apply-role trust, destroy-role version listing, TLS-only bucket policies, and EBS encryption key still need follow-up fixes.

## Alternatives Considered

- **Keep sending every heartbeat and inference log to CloudWatch:** rejected because it costs more, exposes normal site data, and depends on the site link.
- **Use GHCR instead of ECR:** rejected for an AWS capstone; ECR Public keeps image delivery AWS-native.
- **FIFO SQS instead of DynamoDB dedupe:** deferred; DynamoDB TTL avoids changing the existing standard queue and adds a useful AWS service.
- **Multiple signing keys per region:** deferred; one content-only trust root is enough for the single-region demo.
- **Multi-region active-active from day one:** rejected in favor of a working single-region end-to-end loop first.

## Verification & Exit Criteria

- **M4:** An injected fault reaches SNS email; duplicate `event_id` messages produce one email; a missing 5-minute summary alarms; raw readings never leave the machine; schema/unit tests and `tofu test` pass.
- **M5:** A Git change reconciles `node-01` via FluxCD with no inbound management ports; images are pulled from ECR Public by digest.
- **M6:** Unsigned, tampered, and lower-sequence bundles are rejected while the current model keeps running; a new signed manifest activates.
- **M7:** Deferred.
