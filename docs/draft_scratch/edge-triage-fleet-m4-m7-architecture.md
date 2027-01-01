   # edge-triage-fleet M4–M7 architecture

Jan 1, 2027 · @Goat D Jar

## Summary and assumptions

Devices talk only to the edge node. The node scores every reading locally and sends AWS only anomalies, critical events and a small health summary.

This changes the current README and ADR, which send heartbeats and inference logs to CloudWatch. Record it as a new ADR 0002 before M4 code starts.

A health summary is still needed, because a silent node would otherwise look the same as a healthy site.

| Decision | Choice | Basis |
| --- | --- | --- |
| Product | Solar array monitoring, many sites, one region first | Your answer |
| Node | One `t4g.medium` running single-server k3s with SQLite | Your answer |
| Devices | Fewer than 5 simulated, growing to 20–100 | Your answer |
| Lifetime | Create the node for work sessions, then destroy it | Assumed |
| Alerts | Email, no processing platform yet | Assumed |
| Model releases | Signed with AWS KMS, activated by merging a PR | Assumed |
| Repository | Public, so Git reads and images need no credentials | Assumed, please check |

## Evolution from M4 to M7

Each milestone adds one capability, and M4 needs no EC2 instance at all.

| Milestone | Add on AWS | Add at the edge | Leave for later | Done when |
| --- | --- | --- | --- | --- |
| **M4** Local triage | Edge IAM role, Lambda queue consumer, SNS email, heartbeat alarm | Simulator and triage service in local containers, rules plus a small baked-in model, local outbox | EC2, k3s, signing | An injected fault sends an email, and normal readings never leave the machine |
| **M5** Real node | VPC, one EC2 instance, instance profile, SSM access | k3s, FluxCD, images pinned by digest | Model delivery, second node | A Git commit changes the node with no inbound ports |
| **M6** Signed models | KMS signing key, publisher role, more alarms, drift check | Model syncer that verifies before activating | Training in SageMaker, until the stub works end to end | Tampered, unsigned or older bundles are rejected while the current model keeps running |
| **M7** Regions | A second hub stack with its own state, artifacts and queue | Nodes pointed at their regional hub | Active-active, automatic failover | A release reaches one region, passes checks, then reaches the next |

Four choices made in M4 keep M7 open at little cost:

- Every message carries `schema_version`, `event_id`, `region`, `site_id`, `node_id`, `device_id` and `model_version`.
- Region, queue URL and log group are configuration, never code.
- Signed model manifests name a relative key and digest, never a bucket, so the same signature works in every region.
- Names of regional IAM roles include the region, because IAM names are account-wide.

## Target M7 state

Sensor data stays at the site, while decisions, summaries and alerts go to the regional hub.

```mermaid
flowchart TB
  subgraph GH[GitHub]
    CI[Actions with OIDC]
    GIT[gitops pointers]
    REG[GHCR images]
  end
  SIGN[KMS signing key]
  subgraph EDGE[Edge node per site group: k3s]
    DEV[Simulated solar devices]
    TRI[Triage: rules and ONNX model]
    BOX[(SQLite outbox)]
    FLUX[FluxCD]
    SYNC[Model syncer and verifier]
    DEV -->|all readings| TRI
    TRI --> BOX
    SYNC -->|verified model| TRI
  end
  subgraph HUB[Regional hub, repeated per region]
    S3[(S3 model artifacts)]
    SQS[SQS escalations] --> FN[Lambda consumer]
    SQS -->|repeated failures| DLQ[DLQ]
    FN --> SNS[SNS email]
    CW[CloudWatch logs and alarms] --> SNS
  end
  CI -->|sign manifest| SIGN
  CI -->|upload bundle| S3
  CI -->|pull request| GIT
  CI -->|push| REG
  FLUX -->|pull| GIT
  FLUX -->|desired version| SYNC
  REG -->|image by digest| EDGE
  SYNC -->|pull| S3
  BOX -->|critical and anomaly only| SQS
  BOX -->|5 minute summary| CW
```

Every connection from the edge is outbound.

## Edge node, identity and triage

Simulated devices hold no AWS credentials. Only the forwarder and the model syncer on the node talk to AWS.

### Triage

1. Devices post readings (voltage, current, temperature, irradiance, fault code) to the triage service over HTTP.
2. Fixed rules catch critical limits first, whatever the model says.
3. A small anomaly model, such as an Isolation Forest exported to ONNX, scores the rest. It is not a language model.
4. Escalations are written to a SQLite outbox, then sent to SQS. This survives a lost site link.
5. Repeated alerts from one device are grouped and rate-limited, so a fault storm does not become a cost storm.
6. Normal readings stay in a size-capped local buffer. Every 5 minutes the node reports counts of received, suppressed and escalated events, and bytes kept local.

SQS can deliver a message twice, so the consumer deduplicates on `event_id`.

### Node

- Ubuntu LTS arm64, IMDSv2 required, encrypted gp3 disk, no inbound rules, SSM Session Manager for access.
- A public subnet with a public IPv4 address for outbound traffic, and no NAT gateway.
- Single-server k3s with SQLite, with Traefik and ServiceLB disabled. Pin the k3s version.
- Set `cpu_credits = "standard"` explicitly. [T4g starts in unlimited mode by default](https://aws.amazon.com/ec2/instance-types/t4/), and unlimited mode has no spending cap.
- Cloud-init installs k3s and Flux, so CI never needs access to the cluster.
- Add a second node only when you want to test multi-node behavior.

### Identity

Use the EC2 instance profile for M5. It gives short-lived credentials without static keys. IRSA on k3s needs a public OIDC endpoint that you would have to run yourself.

Block the metadata address with a NetworkPolicy for all pods except the forwarder and syncer, and test that the block works. Pods need a metadata hop limit of 2. Physical sites would later move to IAM Roles Anywhere without code changes.

The role needs `sqs:SendMessage`, `logs:CreateLogStream`, `logs:PutLogEvents`, `s3:GetObject` on the model prefix, and KMS `GenerateDataKey` and `Decrypt` on the hub key. It gets no queue receive, S3 write or signing rights.

### Model releases (M6)

- CI signs a manifest with a KMS ECDSA P-256 key. The manifest holds version, sequence number, object key, S3 version ID and SHA-256.
- The node verifies offline with the Python `cryptography` package. The public key is installed at boot, outside the path Flux manages.
- The syncer rejects bad digests, bad signatures and lower sequence numbers. A deliberate rollback is a newly signed manifest with a higher number.
- On failure the current model keeps running and the node escalates. With no verified model, it runs on rules only.

## OpenTofu strategy

Split the long-lived hub from the disposable node into separate states, so you can destroy the node daily without risking the hub.

```text
infra/
  bootstrap/            state bucket, KMS keys, CI roles, permissions boundary
  modules/
    regional-hub/       existing S3, SQS, logs
    escalation/         Lambda, SNS, alarms
    edge-identity/      role, instance profile, policies
    edge-network/       VPC, subnet, egress-only security group
    edge-node/          EC2 and cloud-init
    model-signing/      KMS signing key
  envs/dev/
    hub/                key: edge-triage-fleet/dev/terraform.tfstate
    edge/               key: edge-triage-fleet/dev/edge/terraform.tfstate
gitops/
  clusters/node-01/     Flux sources and model pointer
  apps/                 triage and simulator manifests
```

- The hub keeps its current state key, so moving the directory needs no state migration.
- The hub publishes queue URL, bucket name and ARNs to SSM Parameter Store. The edge stack reads those instead of the whole hub state.
- Create the edge role in M4 in the hub stack, so you can test least privilege by assuming it from your own machine.
- Keep `model-signing` in the hub stack and set a deletion window, because losing the key stops all releases.
- Use `for_each` for nodes within a region.

For M7, run the same hub code once per region with its own variables and state key. This is a change from the README’s `for_each` plan. It keeps a bad apply or a regional outage from touching other regions.

CI will now create IAM roles. Allow `iam:CreateRole` only with a required permissions boundary, and restrict `iam:PassRole` to the named edge and Lambda roles.

## GitHub Actions CI/CD

CI publishes artifacts and opens pull requests, and the node pulls them. Nothing in CI connects to the node.

| Workflow | Trigger | Does | AWS access |
| --- | --- | --- | --- |
| `tofu-dev` (extend) | PR, push to main | Plan and apply per stack, hub before edge | Plan or apply role |
| `app-ci` | Changes in `services/` | Lint, tests, schema checks, arm64 build, Trivy scan, push to GHCR, PR with new digest | None |
| `gitops-validate` | Changes in `gitops/` | Build and validate manifests, Conftest policies | None |
| `model-release` | Manual | Test model, sign, upload, PR with new pointer | Publisher role only |
| `edge-session` | Manual | Create or destroy the edge stack | Edge apply or destroy role |
| `drift` | Daily | `plan -detailed-exitcode` on the hub | Plan role |

- Merging the digest or pointer PR is the promotion step for the dev node.
- In M7, promote region by region, with a health check and an approval between them.
- The publisher role may only sign with one key and write to the model prefix.
- [Arm64 hosted runners are free for public repositories](https://github.blog/changelog/2025-08-07-arm64-hosted-runners-for-public-repositories-are-now-generally-available/), so images build natively.
- On free and paid non-Enterprise plans, [required reviewers work only on public repositories](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments). If yours is public, add yourself to `model-release` and `dev-destroy` with self-review allowed. It gives a deliberate pause, not a second pair of eyes.

Tests grow with the milestones: unit and schema tests and `tofu test` in M4, a k3s-in-CI smoke test in M5, and tamper, unsigned and replay cases in M6.

One limit remains in M6: someone who controls `main` can still publish a validly signed model. Branch protection and the approval step reduce that risk but do not remove it.

## Cost, savings and next issues

At demo size the design proves the method but does not save money.

| Item (us-east-1) | Always on, per month | About 40 hours per month |
| --- | --- | --- |
| `t4g.medium` at [$0.0336/hour](https://instances.vantage.sh/aws/ec2/t4g.medium) | $24.53 | $1.34 |
| Public IPv4 at [$0.005/hour](https://aws.amazon.com/blogs/networking-and-content-delivery/identify-and-optimize-public-ipv4-address-usage-on-aws) | $3.65 | $0.20 |
| Disk and KMS keys (estimate) | about $5 | about $3 |
| Total | about $33 | about $5 |

Assume 1 KB per reading every 10 seconds. Five devices send about 1.3 GB a month and 50 devices about 13 GB. At [about $0.50 per GB of log ingestion](https://signoz.io/guides/cloudwatch-pricing/), that is under $7 even for 50.

The real case for edge triage is limited site links, less noise, and scale. Have the demo report the percentage of bytes kept local. AWS does not publish a saving for you here, so measure it.

### Risks to check first

- Confirm that a pull request cannot assume the apply role through the `dev` environment subject.
- Confirm the destroy role can empty a versioned bucket (`s3:ListBucketVersions`).
- A rebuilt node loses its outbox and highest model sequence. Keep a minimum sequence in Parameter Store.
- Find which package caused the CVE-2024-23342 exclusion. It concerns `ecdsa`, not `boto3`.

### Issues to open now

- [ ] ADR 0002: edge-first triage, with README diagram update
- [ ] Message schemas and the simulator, starting with fewer than 5 devices
- [ ] Triage service: rules, ONNX model, grouping, local outbox
- [ ] SQS and CloudWatch senders, tested with fakes
- [ ] Edge IAM role, Lambda consumer, SNS email, heartbeat alarm
- [ ] Python CI and arm64 image build
- [ ] Hardening: TLS-only bucket policies and the two permission checks above

Open M5 issues once an injected fault reaches your inbox.
