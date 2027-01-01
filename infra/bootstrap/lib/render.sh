#!/usr/bin/env bash
set -euo pipefail

render_plan_trust_policy() {
    local template_path="$1"
    local out_path="$2"
    local oidc_arn="$3"
    local repo_prefix="$4"
    local env_name="$5"

    jq \
        --arg oidc_arn "$oidc_arn" \
        --arg sub_main "${repo_prefix}:ref:refs/heads/main" \
        --arg sub_env "${repo_prefix}:environment:${env_name}" \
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

render_apply_trust_policy() {
    local template_path="$1"
    local out_path="$2"
    local oidc_arn="$3"
    local repo_prefix="$4"
    local env_name="$5"

    jq \
        --arg oidc_arn "$oidc_arn" \
        --arg sub_main "${repo_prefix}:ref:refs/heads/main" \
        --arg sub_env "${repo_prefix}:environment:${env_name}" \
        '
      .Statement[0].Principal.Federated = $oidc_arn
      | .Statement[0].Condition.StringLike["token.actions.githubusercontent.com:sub"] = [
          $sub_main,
          $sub_env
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

render_plan_policy() {
    local template_path="$1"
    local out_path="$2"
    local bucket_name="$3"
    local state_kms_key_arn="$4"
    local hub_kms_key_arn="$5"
    local account_id="$6"
    local region="$7"
    local name_prefix="$8"

    jq \
        --arg bucket_arn "arn:aws:s3:::${bucket_name}" \
        --arg object_arn "arn:aws:s3:::${bucket_name}/*" \
        --arg lockfile_arn "arn:aws:s3:::${bucket_name}/*.tflock" \
        --arg state_kms_arn "$state_kms_key_arn" \
        --arg hub_kms_arn "$hub_kms_key_arn" \
        --arg region "$region" \
        --arg artifact_bucket_arn "arn:aws:s3:::${name_prefix}-artifacts-*" \
        --arg queue_arn "arn:aws:sqs:${region}:${account_id}:${name_prefix}-${region}-escalations*" \
        --arg log_group_arn "arn:aws:logs:${region}:${account_id}:log-group:/aws/edge-triage-fleet/${name_prefix}/${region}/hub*" \
        '
      (.Statement[] | select(.Sid == "StateBucketList")).Resource = $bucket_arn
      | (.Statement[] | select(.Sid == "StateRead")).Resource = $object_arn
      | (.Statement[] | select(.Sid == "StateLockfileRW")).Resource = $lockfile_arn
      | (.Statement[] | select(.Sid == "StateKMS")).Resource = $state_kms_arn
      | (.Statement[] | select(.Sid == "HubKMSDescribe")).Resource = $hub_kms_arn
      | (.Statement[] | select(.Sid == "ArtifactBucketRead")).Resource = $artifact_bucket_arn
      | (.Statement[] | select(.Sid == "EscalationQueueRead")).Resource = $queue_arn
      | (.Statement[] | select(.Sid == "HubLogsRead")).Condition.StringEquals["aws:RequestedRegion"] = $region
      | (.Statement[] | select(.Sid == "HubLogGroupRead")).Resource = $log_group_arn
    ' "$template_path" >"$out_path"
}

render_hub_apply_policy() {
    local template_path="$1"
    local out_path="$2"
    local account_id="$3"
    local region="$4"
    local name_prefix="$5"
    local hub_kms_key_arn="$6"

    jq \
        --arg hub_kms_arn "$hub_kms_key_arn" \
        --arg region "$region" \
        --arg artifact_bucket_arn "arn:aws:s3:::${name_prefix}-artifacts-*" \
        --arg queue_arn "arn:aws:sqs:${region}:${account_id}:${name_prefix}-${region}-escalations*" \
        --arg log_group_arn "arn:aws:logs:${region}:${account_id}:log-group:/aws/edge-triage-fleet/${name_prefix}/${region}/hub*" \
        '
      (.Statement[] | select(.Sid == "HubKMS")).Resource = $hub_kms_arn
      | (.Statement[] | select(.Sid == "ArtifactBucketManage")).Resource = $artifact_bucket_arn
      | (.Statement[] | select(.Sid == "EscalationQueueManage")).Resource = $queue_arn
      | (.Statement[] | select(.Sid == "HubLogsManage")).Resource = $log_group_arn
      | (.Statement[] | select(.Sid == "HubLogsDescribe")).Condition.StringEquals["aws:RequestedRegion"] = $region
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
        --arg artifact_bucket_arn "arn:aws:s3:::${name_prefix}-artifacts-*" \
        --arg artifact_object_arn "arn:aws:s3:::${name_prefix}-artifacts-*/*" \
        --arg log_group_arn "arn:aws:logs:${region}:${account_id}:log-group:/aws/edge-triage-fleet/${name_prefix}/${region}/hub*" \
        --arg queue_arn "arn:aws:sqs:${region}:${account_id}:${name_prefix}-${region}-escalations*" \
        '
      (.Statement[] | select(.Sid == "StateBucketList")).Resource = $bucket_arn
      | (.Statement[] | select(.Sid == "StateObjectAndLockfileRW")).Resource = $object_arn
      | (.Statement[] | select(.Sid == "StateAndHubKms")).Resource = (
          ([$state_kms_arn] + (if ($hub_kms_arn | length) > 0 then [$hub_kms_arn] else [] end))
          | unique
        )
      | (.Statement[] | select(.Sid == "DestroyArtifactBucket")).Resource = $artifact_bucket_arn
      | (.Statement[] | select(.Sid == "DestroyArtifactObjects")).Resource = $artifact_object_arn
      | (.Statement[] | select(.Sid == "DescribeRegionalHubLogGroups")).Condition.StringEquals["aws:RequestedRegion"] = $region
      | (.Statement[] | select(.Sid == "DestroyRegionalHubLogs")).Resource = $log_group_arn
      | (.Statement[] | select(.Sid == "DestroyRegionalHubQueue")).Resource = $queue_arn
    ' "$template_path" >"$out_path"
}

render_hub_kms_key_policy() {
    local template_path="$1"
    local out_path="$2"
    local account_id="$3"
    local region="$4"
    local log_group_name="$5"

    jq \
        --arg account_root_arn "arn:aws:iam::${account_id}:root" \
        --arg logs_service "logs.${region}.amazonaws.com" \
        --arg hub_log_group_arn "arn:aws:logs:${region}:${account_id}:log-group:${log_group_name}" \
        --arg account_id "$account_id" \
        '
      (.Statement[] | select(.Sid == "AccountRoot")).Principal.AWS = $account_root_arn
      | (.Statement[] | select(.Sid == "CloudWatchLogsUseOfHubKey")).Principal.Service = $logs_service
      | (.Statement[] | select(.Sid == "CloudWatchLogsUseOfHubKey")).Condition.ArnLike["kms:EncryptionContext:aws:logs:arn"] = $hub_log_group_arn
      | (.Statement[] | select(.Sid == "SQSUseOfHubKey")).Condition.StringEquals["aws:SourceAccount"] = $account_id
    ' "$template_path" >"$out_path"
}
