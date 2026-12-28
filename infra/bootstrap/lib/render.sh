#!/usr/bin/env bash
set -euo pipefail

render_trust_policy() {
    local template_path="$1"
    local out_path="$2"
    local oidc_arn="$3"
    local repo_prefix="$4"

    jq \
        --arg oidc_arn "$oidc_arn" \
        --arg sub_main "${repo_prefix}:ref:refs/heads/main" \
        --arg sub_env "${repo_prefix}:environment:dev" \
        --arg sub_pr "${repo_prefix}:pull_request" \
        '
      .Statement[0].Principal.Federated = $oidc_arn
      | .Statement[0].Condition.StringLike["token.actions.githubusercontent.com:sub"] = [
          $sub_main,
          $sub_env,
          $sub_pr
        ]
    ' "$template_path" >"$out_path"
}

render_state_policy() {
    local template_path="$1"
    local out_path="$2"
    local bucket_name="$3"
    local kms_key_arn="$4"

    jq \
        --arg bucket_arn "arn:aws:s3:::${bucket_name}" \
        --arg object_arn "arn:aws:s3:::${bucket_name}/*" \
        --arg kms_arn "$kms_key_arn" \
        '
      (.Statement[] | select(.Sid == "StateBucketList")).Resource = $bucket_arn
      | (.Statement[] | select(.Sid == "StateObjectAndLockfileRW")).Resource = $object_arn
      | (.Statement[] | select(.Sid == "StateKMS")).Resource = $kms_arn
    ' "$template_path" >"$out_path"
}
