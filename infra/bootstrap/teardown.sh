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
: "${SYNC_GITHUB:=1}"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
echo "Using region=${AWS_REGION} account=${ACCOUNT_ID}"

: "${STATE_BUCKET_NAME:=${PROJECT_NAME}-tfstate-dev-${AWS_REGION}-${ACCOUNT_ID}}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="${SCRIPT_DIR}/lib"

# shellcheck source=lib/kms-s3.sh
source "${LIB_DIR}/kms-s3.sh"
# shellcheck source=lib/iam-oidc.sh
source "${LIB_DIR}/iam-oidc.sh"

teardown_github_oidc_and_role() {
    local account_id="$1"
    local project_name="$2"
    local bucket_name="$3"
    local plan_role_name="${project_name}-gha-tofu-plan"
    local apply_role_name="${project_name}-gha-tofu-apply"
    local destroy_role_name="${project_name}-gha-tofu-destroy"
    local legacy_dev_role_name="${project_name}-gha-tofu-${GITHUB_ENV_NAME}"
    local oidc_arn="arn:aws:iam::${account_id}:oidc-provider/token.actions.githubusercontent.com"

    delete_iam_role_if_exists "$plan_role_name"
    delete_iam_role_if_exists "$apply_role_name"
    delete_iam_role_if_exists "$destroy_role_name"
    delete_iam_role_if_exists "$legacy_dev_role_name"

    echo "Note: OIDC provider ${oidc_arn} left intact unless no other roles use it (bucket=${bucket_name})."
}

teardown_tfstate_bucket() {
    local region="$1"
    local project_name="$2"
    local bucket_name="$3"

    if aws s3api head-bucket --bucket "$bucket_name" --region "$region" 2>/dev/null; then
        # Remove versioned objects if versioning is enabled
        aws s3api list-object-versions --bucket "$bucket_name" --region "$region" \
            --query '{Objects: Versions[].{Key:Key,VersionId:VersionId}}' --output json 2>/dev/null |
            jq -e '.Objects | length > 0' >/dev/null 2>&1 &&
            aws s3api delete-objects --bucket "$bucket_name" --region "$region" \
                --delete "$(aws s3api list-object-versions --bucket "$bucket_name" --region "$region" \
                    --query '{Objects: Versions[].{Key:Key,VersionId:VersionId}}' --output json)" >/dev/null || true

        # Remove delete markers
        aws s3api list-object-versions --bucket "$bucket_name" --region "$region" \
            --query '{Objects: DeleteMarkers[].{Key:Key,VersionId:VersionId}}' --output json 2>/dev/null |
            jq -e '.Objects | length > 0' >/dev/null 2>&1 &&
            aws s3api delete-objects --bucket "$bucket_name" --region "$region" \
                --delete "$(aws s3api list-object-versions --bucket "$bucket_name" --region "$region" \
                    --query '{Objects: DeleteMarkers[].{Key:Key,VersionId:VersionId}}' --output json)" >/dev/null || true

        aws s3 rm "s3://${bucket_name}" --recursive --region "$region" 2>/dev/null || true
        aws s3api delete-bucket --bucket "$bucket_name" --region "$region"
        echo "Deleted S3 state bucket for project=${project_name} in ${region}."
    else
        echo "Bucket ${bucket_name} not found; skipping."
    fi
}

cleanup_github_dev_env() {
    local repo="${GITHUB_OWNER}/${GITHUB_REPO}"
    local env_name="${GITHUB_ENV_NAME}"
    local vars=(
        AWS_TOFU_PLAN_ROLE_ARN
        AWS_TOFU_APPLY_ROLE_ARN
        AWS_TOFU_DEV_ROLE_ARN
        TFSTATE_BUCKET_NAME
        TFSTATE_KMS_KEY_ARN
        OIDC_SUB_PREFIX
    )
    local secrets=(
        HUB_KMS_KEY_ARN
    )

    if [[ "${SYNC_GITHUB}" != "1" ]]; then
        echo "Skipping GitHub env cleanup (SYNC_GITHUB=${SYNC_GITHUB})."
        return 0
    fi

    if ! command -v gh >/dev/null 2>&1; then
        echo "Skipping GitHub env cleanup: gh not found in PATH."
        return 0
    fi

    if ! gh auth status >/dev/null 2>&1; then
        echo "Skipping GitHub env cleanup: gh is not authenticated."
        return 0
    fi

    if ! gh api "repos/${repo}/environments/${env_name}" >/dev/null 2>&1; then
        echo "GitHub environment '${env_name}' not found on ${repo}; skipping variable cleanup."
        return 0
    fi

    echo "Removing dev variables/secrets from GitHub environment '${env_name}' on ${repo}..."
    for var in "${vars[@]}"; do
        gh variable delete "$var" -R "$repo" --env "$env_name" 2>/dev/null || true
    done
    for secret in "${secrets[@]}"; do
        gh secret delete "$secret" -R "$repo" --env "$env_name" 2>/dev/null || true
    done
}

cleanup_github_destroy_env() {
    local repo="${GITHUB_OWNER}/${GITHUB_REPO}"
    local env_name="${GITHUB_DESTROY_ENV_NAME}"
    local vars=(
        AWS_TOFU_DESTROY_ROLE_ARN
        TFSTATE_BUCKET_NAME
        TFSTATE_KMS_KEY_ARN
        OIDC_SUB_PREFIX
    )
    local secrets=(
        HUB_KMS_KEY_ARN
    )

    if [[ "${SYNC_GITHUB}" != "1" ]]; then
        echo "Skipping GitHub destroy env cleanup (SYNC_GITHUB=${SYNC_GITHUB})."
        return 0
    fi

    if ! command -v gh >/dev/null 2>&1; then
        echo "Skipping GitHub destroy env cleanup: gh not found in PATH."
        return 0
    fi

    if ! gh auth status >/dev/null 2>&1; then
        echo "Skipping GitHub destroy env cleanup: gh is not authenticated."
        return 0
    fi

    if ! gh api "repos/${repo}/environments/${env_name}" >/dev/null 2>&1; then
        echo "GitHub environment '${env_name}' not found on ${repo}; skipping variable cleanup."
        return 0
    fi

    echo "Removing destroy variables/secrets from GitHub environment '${env_name}' on ${repo}..."
    for var in "${vars[@]}"; do
        gh variable delete "$var" -R "$repo" --env "$env_name" 2>/dev/null || true
    done
    for secret in "${secrets[@]}"; do
        gh secret delete "$secret" -R "$repo" --env "$env_name" 2>/dev/null || true
    done
}

# Tear down IAM role / OIDC resources and S3 bucket while intentionally leaving
# the state and regional-hub KMS CMKs Enabled to avoid 7-day PendingDeletion
# friction during iteration.
teardown_github_oidc_and_role "$ACCOUNT_ID" "$PROJECT_NAME" "$STATE_BUCKET_NAME"
teardown_tfstate_bucket "$AWS_REGION" "$PROJECT_NAME" "$STATE_BUCKET_NAME"

cleanup_github_dev_env
cleanup_github_destroy_env

if [[ "${SYNC_GITHUB}" == "1" ]] && command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    CLEANUP_STATUS="variables removed via gh CLI (environments preserved)"
else
    CLEANUP_STATUS="NOT cleaned (skipped or gh unavailable/unauthenticated)"
fi

cat <<EOF

Teardown complete (envs=${GITHUB_ENV_NAME},${GITHUB_DESTROY_ENV_NAME}, status=${CLEANUP_STATUS}):
  Removed ${GITHUB_ENV_NAME} vars: AWS_TOFU_PLAN_ROLE_ARN, AWS_TOFU_APPLY_ROLE_ARN, AWS_TOFU_DEV_ROLE_ARN, TFSTATE_BUCKET_NAME, TFSTATE_KMS_KEY_ARN, OIDC_SUB_PREFIX
  Removed ${GITHUB_DESTROY_ENV_NAME} vars: AWS_TOFU_DESTROY_ROLE_ARN, TFSTATE_BUCKET_NAME, TFSTATE_KMS_KEY_ARN, OIDC_SUB_PREFIX
  Removed ${GITHUB_ENV_NAME}/${GITHUB_DESTROY_ENV_NAME} secret: HUB_KMS_KEY_ARN
  AWS resources: roles=${PROJECT_NAME}-gha-tofu-plan,${PROJECT_NAME}-gha-tofu-apply,${PROJECT_NAME}-gha-tofu-destroy,${PROJECT_NAME}-gha-tofu-${GITHUB_ENV_NAME} (legacy), bucket=${PROJECT_NAME}-tfstate-${GITHUB_ENV_NAME}-${AWS_REGION}-<account-id>, kms=arn:aws:kms:${AWS_REGION}:<account-id>:key/<key-uuid>

Manual cleanup required (KMS CMKs):
  The state and regional-hub KMS keys are intentionally left intact (avoids 7-day PendingDeletion lockouts during iteration).
  If you are completely done with this demo, schedule deletion yourself:
    aws kms schedule-key-deletion --region ${AWS_REGION} --key-id <key-uuid> --pending-window-in-days 7

Verify GitHub Environments '${GITHUB_ENV_NAME}' and '${GITHUB_DESTROY_ENV_NAME}' are clear:
  gh variable list -R ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_ENV_NAME}
  gh variable list -R ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_DESTROY_ENV_NAME}
  gh secret list -R ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_ENV_NAME}
  gh secret list -R ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_DESTROY_ENV_NAME}
EOF
