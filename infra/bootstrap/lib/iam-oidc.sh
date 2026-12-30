#!/usr/bin/env bash
set -euo pipefail

ensure_github_oidc_and_role() {
    local account_id="$1"
    local project_name="$2"
    local bucket_name="$3"
    local kms_key_arn="$4"
    local repo_prefix="$5"
    local policies_dir="$6"

    local oidc_url="https://token.actions.githubusercontent.com"
    local oidc_arn="arn:aws:iam::${account_id}:oidc-provider/token.actions.githubusercontent.com"
    local role_name="${project_name}-gha-tofu-dev"

    if ! aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$oidc_arn" >/dev/null 2>&1; then
        aws iam create-open-id-connect-provider \
            --url "$oidc_url" \
            --client-id-list "sts.amazonaws.com" \
            --tags "Key=Project,Value=${project_name}" "Key=Env,Value=dev" >/dev/null
    fi

    local trust_tmp state_tmp
    trust_tmp="$(mktemp)"
    state_tmp="$(mktemp)"
    trap 'rm -f "${trust_tmp:-}" "${state_tmp:-}"; trap - RETURN' RETURN

    render_trust_policy "${policies_dir}/bootstrap-trust-policy.json" "$trust_tmp" "$oidc_arn" "$repo_prefix"

    if aws iam get-role --role-name "$role_name" >/dev/null 2>&1; then
        aws iam update-assume-role-policy \
            --role-name "$role_name" \
            --policy-document "file://${trust_tmp}"
    else
        aws iam create-role \
            --role-name "$role_name" \
            --assume-role-policy-document "file://${trust_tmp}" \
            --tags "Key=Project,Value=${project_name}" "Key=Env,Value=dev" >/dev/null
    fi

    render_state_policy "${policies_dir}/bootstrap-state-policy.json" "$state_tmp" "$bucket_name" "$kms_key_arn"

    aws iam put-role-policy \
        --role-name "$role_name" \
        --policy-name "tfstate-s3-native-lock" \
        --policy-document "file://${state_tmp}"

    ROLE_ARN="$(aws iam get-role --role-name "$role_name" --query "Role.Arn" --output text)"
}

ensure_github_destroy_oidc_role() {
    local account_id="$1"
    local project_name="$2"
    local bucket_name="$3"
    local state_kms_key_arn="$4"
    local hub_kms_key_arn="$5"
    local repo_prefix="$6"
    local policies_dir="$7"
    local region="${8:-us-east-1}"
    local env_name="${9:-dev-destroy}"

    local oidc_arn="arn:aws:iam::${account_id}:oidc-provider/token.actions.githubusercontent.com"
    local role_name="${project_name}-gha-tofu-destroy"

    local trust_tmp policy_tmp
    trust_tmp="$(mktemp)"
    policy_tmp="$(mktemp)"
    trap 'rm -f "${trust_tmp:-}" "${policy_tmp:-}"; trap - RETURN' RETURN

    render_destroy_trust_policy \
        "${policies_dir}/destroy-trust-policy.json" \
        "$trust_tmp" \
        "$oidc_arn" \
        "$repo_prefix" \
        "$env_name"

    if aws iam get-role --role-name "$role_name" >/dev/null 2>&1; then
        aws iam update-assume-role-policy \
            --role-name "$role_name" \
            --policy-document "file://${trust_tmp}"
    else
        aws iam create-role \
            --role-name "$role_name" \
            --assume-role-policy-document "file://${trust_tmp}" \
            --tags "Key=Project,Value=${project_name}" "Key=Env,Value=${env_name}" >/dev/null
    fi

    render_destroy_policy \
        "${policies_dir}/destroy-permissions-policy.json" \
        "$policy_tmp" \
        "$account_id" \
        "$region" \
        "$bucket_name" \
        "$state_kms_key_arn" \
        "$hub_kms_key_arn" \
        "${project_name}-dev"

    aws iam put-role-policy \
        --role-name "$role_name" \
        --policy-name "tfstate-destroy-dev" \
        --policy-document "file://${policy_tmp}"

    DESTROY_ROLE_ARN="$(aws iam get-role --role-name "$role_name" --query "Role.Arn" --output text)"
}
