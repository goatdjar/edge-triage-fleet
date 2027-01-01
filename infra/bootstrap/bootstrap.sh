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
: "${GITHUB_ENV_NAME:=dev}"
: "${GITHUB_DESTROY_ENV_NAME:=dev-destroy}"
: "${HUB_KMS_KEY_ARN:=}"
: "${SYNC_GITHUB:=1}"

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

sync_github_dev_env() {
    local repo="${GITHUB_OWNER}/${GITHUB_REPO}"
    local env_name="${GITHUB_ENV_NAME}"

    if [[ "${SYNC_GITHUB}" != "1" ]]; then
        echo "Skipping GitHub env sync (SYNC_GITHUB=${SYNC_GITHUB})."
        return 0
    fi

    if ! command -v gh >/dev/null 2>&1; then
        echo "Skipping GitHub env sync: gh not found in PATH."
        return 0
    fi

    if ! gh auth status >/dev/null 2>&1; then
        echo "Skipping GitHub env sync: gh is not authenticated."
        return 0
    fi

    echo "Ensuring GitHub environment '${env_name}' exists on ${repo}..."
    gh api --method PUT -H "Accept: application/vnd.github+json" \
        "repos/${repo}/environments/${env_name}" >/dev/null

    echo "Syncing dev variables to GitHub environment '${env_name}'..."
    gh variable set AWS_TOFU_PLAN_ROLE_ARN -R "$repo" --env "$env_name" --body "$PLAN_ROLE_ARN"
    gh variable set AWS_TOFU_APPLY_ROLE_ARN -R "$repo" --env "$env_name" --body "$APPLY_ROLE_ARN"
    gh variable delete AWS_TOFU_DEV_ROLE_ARN -R "$repo" --env "$env_name" 2>/dev/null || true
    gh variable set TFSTATE_BUCKET_NAME -R "$repo" --env "$env_name" --body "$STATE_BUCKET_NAME"
    gh variable set TFSTATE_KMS_KEY_ARN -R "$repo" --env "$env_name" --body "$KMS_KEY_ARN"
    gh variable set OIDC_SUB_PREFIX -R "$repo" --env "$env_name" --body "$REPO_PREFIX"
    gh secret set HUB_KMS_KEY_ARN -R "$repo" --env "$env_name" --body "$HUB_KMS_KEY_ARN"
}

sync_github_destroy_env() {
    local repo="${GITHUB_OWNER}/${GITHUB_REPO}"
    local env_name="${GITHUB_DESTROY_ENV_NAME}"

    if [[ "${SYNC_GITHUB}" != "1" ]]; then
        echo "Skipping GitHub destroy env sync (SYNC_GITHUB=${SYNC_GITHUB})."
        return 0
    fi

    if ! command -v gh >/dev/null 2>&1; then
        echo "Skipping GitHub destroy env sync: gh not found in PATH."
        return 0
    fi

    if ! gh auth status >/dev/null 2>&1; then
        echo "Skipping GitHub destroy env sync: gh is not authenticated."
        return 0
    fi

    echo "Ensuring GitHub environment '${env_name}' exists on ${repo}..."
    gh api --method PUT -H "Accept: application/vnd.github+json" \
        "repos/${repo}/environments/${env_name}" >/dev/null

    echo "Syncing destroy variables to GitHub environment '${env_name}'..."
    gh variable set AWS_TOFU_DESTROY_ROLE_ARN -R "$repo" --env "$env_name" --body "$DESTROY_ROLE_ARN"
    gh variable set TFSTATE_BUCKET_NAME -R "$repo" --env "$env_name" --body "$STATE_BUCKET_NAME"
    gh variable set TFSTATE_KMS_KEY_ARN -R "$repo" --env "$env_name" --body "$KMS_KEY_ARN"
    gh variable set OIDC_SUB_PREFIX -R "$repo" --env "$env_name" --body "$REPO_PREFIX"
    gh secret set HUB_KMS_KEY_ARN -R "$repo" --env "$env_name" --body "$HUB_KMS_KEY_ARN"
}

# Repos created/renamed/transferred after July 15, 2026 use immutable IDs in OIDC sub claims
if [[ -n "$GITHUB_OWNER_ID" && -n "$GITHUB_REPO_ID" ]]; then
    REPO_PREFIX="repo:${GITHUB_OWNER}@${GITHUB_OWNER_ID}/${GITHUB_REPO}@${GITHUB_REPO_ID}"
else
    REPO_PREFIX="repo:${GITHUB_OWNER}/${GITHUB_REPO}"
fi

KMS_KEY_ARN=""
PLAN_ROLE_ARN=""
APPLY_ROLE_ARN=""
DESTROY_ROLE_ARN=""

ensure_tfstate_kms_and_bucket "$AWS_REGION" "$PROJECT_NAME" "$STATE_BUCKET_NAME"
ensure_regional_hub_kms_key \
    "$AWS_REGION" \
    "$PROJECT_NAME" \
    "$GITHUB_ENV_NAME" \
    "$ACCOUNT_ID" \
    "$POLICIES_DIR" \
    "$HUB_KMS_KEY_ARN"
ensure_github_oidc_provider "$ACCOUNT_ID" "$PROJECT_NAME" "$GITHUB_ENV_NAME"
ensure_github_plan_oidc_role \
    "$ACCOUNT_ID" \
    "$PROJECT_NAME" \
    "$STATE_BUCKET_NAME" \
    "$KMS_KEY_ARN" \
    "$HUB_KMS_KEY_ARN" \
    "$REPO_PREFIX" \
    "$POLICIES_DIR" \
    "$AWS_REGION" \
    "$GITHUB_ENV_NAME"
ensure_github_apply_oidc_role \
    "$ACCOUNT_ID" \
    "$PROJECT_NAME" \
    "$STATE_BUCKET_NAME" \
    "$KMS_KEY_ARN" \
    "$HUB_KMS_KEY_ARN" \
    "$REPO_PREFIX" \
    "$POLICIES_DIR" \
    "$AWS_REGION" \
    "$GITHUB_ENV_NAME"
ensure_github_destroy_oidc_role \
    "$ACCOUNT_ID" \
    "$PROJECT_NAME" \
    "$STATE_BUCKET_NAME" \
    "$KMS_KEY_ARN" \
    "$HUB_KMS_KEY_ARN" \
    "$REPO_PREFIX" \
    "$POLICIES_DIR" \
    "$AWS_REGION" \
    "$GITHUB_DESTROY_ENV_NAME"

# Remove the legacy single dev role after the split roles are in place.
delete_iam_role_if_exists "${PROJECT_NAME}-gha-tofu-${GITHUB_ENV_NAME}"

sync_github_dev_env
sync_github_destroy_env

if [[ "${SYNC_GITHUB}" == "1" ]] && command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    SYNC_STATUS="automatically synced via gh CLI"
    MANUAL_NOTE=""
else
    SYNC_STATUS="NOT synced (skipped or gh unavailable/unauthenticated)"
    MANUAL_NOTE=$'\nAdd these manually to GitHub Environments '\'"${GITHUB_ENV_NAME}"\'' and '\'"${GITHUB_DESTROY_ENV_NAME}"\'':'
fi

cat <<EOF

Bootstrap complete (envs=${GITHUB_ENV_NAME},${GITHUB_DESTROY_ENV_NAME}, status=${SYNC_STATUS}):${MANUAL_NOTE}
  ${GITHUB_ENV_NAME}:
    AWS_TOFU_PLAN_ROLE_ARN=arn:aws:iam::<account-id>:role/${PROJECT_NAME}-gha-tofu-plan
    AWS_TOFU_APPLY_ROLE_ARN=arn:aws:iam::<account-id>:role/${PROJECT_NAME}-gha-tofu-apply
    TFSTATE_BUCKET_NAME=${PROJECT_NAME}-tfstate-${GITHUB_ENV_NAME}-${AWS_REGION}-<account-id>
    TFSTATE_KMS_KEY_ARN=arn:aws:kms:${AWS_REGION}:<account-id>:key/<key-uuid>
    OIDC_SUB_PREFIX=repo:${GITHUB_OWNER}@<owner-id>/${GITHUB_REPO}@<repo-id>
    HUB_KMS_KEY_ARN=arn:aws:kms:${AWS_REGION}:<account-id>:key/<key-uuid> (secret)
  ${GITHUB_DESTROY_ENV_NAME}:
    AWS_TOFU_DESTROY_ROLE_ARN=arn:aws:iam::<account-id>:role/${PROJECT_NAME}-gha-tofu-destroy
    TFSTATE_BUCKET_NAME=${PROJECT_NAME}-tfstate-${GITHUB_ENV_NAME}-${AWS_REGION}-<account-id>
    TFSTATE_KMS_KEY_ARN=arn:aws:kms:${AWS_REGION}:<account-id>:key/<key-uuid>
    OIDC_SUB_PREFIX=repo:${GITHUB_OWNER}@<owner-id>/${GITHUB_REPO}@<repo-id>
    HUB_KMS_KEY_ARN=arn:aws:kms:${AWS_REGION}:<account-id>:key/<key-uuid> (secret)

Verify in GitHub Environments '${GITHUB_ENV_NAME}' and '${GITHUB_DESTROY_ENV_NAME}':
  gh variable list -R ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_ENV_NAME}
  gh variable list -R ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_DESTROY_ENV_NAME}

EOF
