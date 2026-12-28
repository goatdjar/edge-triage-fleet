export AWS_REGION="us-east-1"
export ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
export ROLE_NAME="edge-triage-fleet-gha-tofu-dev"
export BUCKET="edge-triage-fleet-tfstate-dev-${AWS_REGION}-${ACCOUNT_ID}"
export KMS_KEY_ID="87a862d1-5988-4587-b7f1-ecfe16fae601"

# 1. IAM role policies & role
for p in $(aws iam list-role-policies --role-name "$ROLE_NAME" --query 'PolicyNames[]' --output text); do
    aws iam delete-role-policy --role-name "$ROLE_NAME" --policy-name "$p"
done
for arn in $(aws iam list-attached-role-policies --role-name "$ROLE_NAME" --query 'AttachedPolicies[].PolicyArn' --output text); do
    aws iam detach-role-policy --role-name "$ROLE_NAME" --policy-arn "$arn"
done
aws iam delete-role --role-name "$ROLE_NAME"

# 2. OIDC provider (only if no other roles use it)
OIDC_ARN="arn:aws:iam::${ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com"
aws iam delete-open-id-connect-provider --open-id-connect-provider-arn "$OIDC_ARN"

# 3. Empty versions + delete markers, then delete bucket
aws s3api list-object-versions --bucket "$BUCKET" --region "$AWS_REGION" --output json |
    jq '{Objects: ([.Versions[]?, .DeleteMarkers[]?] | map({Key: .Key, VersionId: .VersionId})), Quiet: true}' |
    tee /tmp/s3-delete.json >/dev/null
if [[ "$(jq '.Objects | length' /tmp/s3-delete.json)" -gt 0 ]]; then
    aws s3api delete-objects --bucket "$BUCKET" --region "$AWS_REGION" --delete file:///tmp/s3-delete.json
fi
rm -f /tmp/s3-delete.json
aws s3api delete-bucket --bucket "$BUCKET" --region "$AWS_REGION"

# 4. KMS alias (if present) + scheduled deletion (min 7 days)
aws kms delete-alias --alias-name "alias/edge-triage-fleet-tfstate-dev" --region "$AWS_REGION" 2>/dev/null || true
aws kms schedule-key-deletion --key-id "$KMS_KEY_ID" --pending-window-in-days 7 --region "$AWS_REGION"
