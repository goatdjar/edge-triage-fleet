#!/usr/bin/env bash
set -euo pipefail

TARGET_DIR="${1:-infra}"

if [ ! -d "$TARGET_DIR" ]; then
    echo "Directory not found: $TARGET_DIR" >&2
    exit 1
fi

# Collect tracked or non-cache files under infra/
mapfile -t files < <(
    find "$TARGET_DIR" -type f \
        ! -path '*/.terraform/*' \
        ! -name '*.tfstate*' \
        ! -name '*.tfplan'
)

if [ "${#files[@]}" -eq 0 ]; then
    exit 0
fi

fail=0

check_pattern() {
    local label="$1"
    local pattern="$2"
    local matches
    matches=$(grep -rnE -- "$pattern" "${files[@]}" 2>/dev/null || true)
    if [ -n "$matches" ]; then
        echo "FAIL [$label]:" >&2
        echo "$matches" >&2
        fail=1
    fi
}

# 1. Hardcoded 12-digit AWS account ID inside ARN (blocks real account segments)
check_pattern "arn-account-id" 'arn:(aws|aws-cn|aws-us-gov):[a-z0-9-]+:[a-z0-9-]*:[0-9]{12}:'

# 2. Hardcoded KMS key ARNs (key UUID or alias)
check_pattern "kms-arn" 'arn:(aws|aws-cn|aws-us-gov):kms:[a-z0-9-]+:[0-9a-zA-Z-]+:(key/[0-9a-fA-F-]{36}|alias/[^"[:space:]]+)'

# 3. Static AWS access key IDs
check_pattern "aws-access-key" '(AKIA|ASIA)[0-9A-Z]{16}'

if [ "$fail" -ne 0 ]; then
    echo "Blocked hardcoded AWS identifiers in $TARGET_DIR." >&2
    exit 1
fi

echo "OK: no hardcoded AWS account IDs, KMS ARNs, or access keys in $TARGET_DIR."
