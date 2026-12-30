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

render_destroy_trust_policy() {
    local template_path="$1"
    local out_path="$2"
    local oidc_arn="$3"
    local repo_prefix="$4"
    local env_name="$5"

    jq \
        --arg oidc_arn "$oidc_arn" \
        --arg sub_env "${repo_prefix}:environment:${env_name}" \
        '
      .Statement[0].Principal.Federated = $oidc_arn
      | .Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] = [$sub_env]
    ' "$template_path" >"$out_path"
}

render_destroy_policy() {
    local template_path="$1"
    local out_path="$2"
    local account_id="$3"
    local region="$4"
    local bucket_name="$5"
    local state_kms_key_arn="$6"
    local hub_kms_key_arn="$7"
    local name_prefix="$8"

    jq \
        --arg bucket_arn "arn:aws:s3:::${bucket_name}" \
        --arg object_arn "arn:aws:s3:::${bucket_name}/*" \
        --arg state_kms_arn "$state_kms_key_arn" \
        --arg hub_kms_arn "$hub_kms_key_arn" \
        --arg region "$region" \
        --arg log_group_arn "arn:aws:logs:${region}:${account_id}:log-group:/aws/edge-triage-fleet/${name_prefix}/${region}/hub*" \
        --arg queue_arn "arn:aws:sqs:${region}:${account_id}:${name_prefix}-${region}-escalations" \
        '
      (.Statement[] | select(.Sid == "StateBucketList")).Resource = $bucket_arn
      | (.Statement[] | select(.Sid == "StateObjectAndLockfileRW")).Resource = $object_arn
      | (.Statement[] | select(.Sid == "StateAndHubKms")).Resource = (
          ([$state_kms_arn] + (if ($hub_kms_arn | length) > 0 then [$hub_kms_arn] else [] end))
          | unique
        )
      | (.Statement[] | select(.Sid == "DescribeRegionalHubLogGroups")).Condition.StringEquals["aws:RequestedRegion"] = $region
      | (.Statement[] | select(.Sid == "DestroyRegionalHubLogs")).Resource = $log_group_arn
      | (.Statement[] | select(.Sid == "DestroyRegionalHubQueue")).Resource = $queue_arn
    ' "$template_path" >"$out_path"
}
