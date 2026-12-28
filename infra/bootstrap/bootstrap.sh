#!/usr/bin/env bash
set -euo pipefail

for cmd in aws jq; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Error: required command '$cmd' not found in PATH." >&2
        exit 1
    fi
done

: "${AWS_REGION:=us-east-1}"
: "${PROJECT_NAME:=edge-triage-fleet}"
: "${GITHUB_OWNER:=goatdjar}"
: "${GITHUB_REPO:=edge-triage-fleet}"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
echo "Using region=${AWS_REGION} account=${ACCOUNT_ID}"

: "${STATE_BUCKET_NAME:=${PROJECT_NAME}-tfstate-dev-${AWS_REGION}-${ACCOUNT_ID}}"
: "${GITHUB_OWNER_ID:=119997863}"
: "${GITHUB_REPO_ID:=1515026202}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="${SCRIPT_DIR}/lib"
POLICIES_DIR="${SCRIPT_DIR}/policies"

# shellcheck source=lib/render.sh
source "${LIB_DIR}/render.sh"
# shellcheck source=lib/kms-s3.sh
source "${LIB_DIR}/kms-s3.sh"
# shellcheck source=lib/iam-oidc.sh
source "${LIB_DIR}/iam-oidc.sh"

# Repos created/renamed/transferred after July 15, 2026 use immutable IDs in OIDC sub claims
if [[ -n "$GITHUB_OWNER_ID" && -n "$GITHUB_REPO_ID" ]]; then
    REPO_PREFIX="repo:${GITHUB_OWNER}@${GITHUB_OWNER_ID}/${GITHUB_REPO}@${GITHUB_REPO_ID}"
else
    REPO_PREFIX="repo:${GITHUB_OWNER}/${GITHUB_REPO}"
fi

KMS_KEY_ARN=""
ROLE_ARN=""

ensure_tfstate_kms_and_bucket "$AWS_REGION" "$PROJECT_NAME" "$STATE_BUCKET_NAME"
ensure_github_oidc_and_role "$ACCOUNT_ID" "$PROJECT_NAME" "$STATE_BUCKET_NAME" "$KMS_KEY_ARN" "$REPO_PREFIX" "$POLICIES_DIR"

cat <<EOF

Bootstrap complete. Add these to GitHub Environment 'dev':
  AWS_TOFU_DEV_ROLE_ARN=${ROLE_ARN}
  TFSTATE_BUCKET_NAME=${STATE_BUCKET_NAME}
  TFSTATE_KMS_KEY_ARN=${KMS_KEY_ARN}
  OIDC_SUB_PREFIX=${REPO_PREFIX}
EOF
