#!/usr/bin/env bash
set -euo pipefail

ensure_tfstate_kms_and_bucket() {
    local region="$1"
    local project_name="$2"
    local bucket_name="$3"

    local kms_alias="alias/${project_name}-dev-tfstate"
    local kms_key_id
    kms_key_id="$(aws kms list-aliases --region "$region" \
        --query "Aliases[?AliasName=='${kms_alias}'].TargetKeyId | [0]" --output text)"

    if [[ -z "$kms_key_id" || "$kms_key_id" == "None" ]]; then
        kms_key_id="$(aws kms create-key --region "$region" \
            --description "KMS key for ${project_name} dev OpenTofu state" \
            --tags "TagKey=Project,TagValue=${project_name}" "TagKey=Env,TagValue=dev" \
            --query "KeyMetadata.KeyId" --output text)"
        aws kms enable-key-rotation --region "$region" --key-id "$kms_key_id"
        aws kms create-alias --region "$region" --alias-name "$kms_alias" --target-key-id "$kms_key_id"
    fi

    KMS_KEY_ARN="$(aws kms describe-key --region "$region" --key-id "$kms_key_id" \
        --query "KeyMetadata.Arn" --output text)"

    if ! aws s3api head-bucket --bucket "$bucket_name" 2>/dev/null; then
        if [[ "$region" == "us-east-1" ]]; then
            aws s3api create-bucket --bucket "$bucket_name"
        else
            aws s3api create-bucket --bucket "$bucket_name" --region "$region" \
                --create-bucket-configuration "LocationConstraint=${region}"
        fi
    fi

    aws s3api put-bucket-tagging --bucket "$bucket_name" \
        --tagging "TagSet=[{Key=Project,Value=${project_name}},{Key=Env,Value=dev}]"
    aws s3api put-bucket-versioning --bucket "$bucket_name" \
        --versioning-configuration Status=Enabled
    aws s3api put-bucket-encryption --bucket "$bucket_name" \
        --server-side-encryption-configuration "{
      \"Rules\": [{
        \"ApplyServerSideEncryptionByDefault\": {
          \"SSEAlgorithm\": \"aws:kms\",
          \"KMSMasterKeyID\": \"${KMS_KEY_ARN}\"
        }
      }]
    }"
    aws s3api put-public-access-block --bucket "$bucket_name" \
        --public-access-block-configuration \
        BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
}
