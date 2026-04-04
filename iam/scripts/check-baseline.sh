#!/bin/bash
set -euo pipefail

#=============================================================================
# Check IAM Baseline — Shows recent IAM events and current account state
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

echo "=== IAM Account Status ==="
echo ""

#=============================================================================
# CloudTrail Status
#=============================================================================

echo "CloudTrail Configuration:"
TRAILS=$(aws cloudtrail describe-trails \
    --region "$AWS_REGION" \
    --query 'trailList[*].[Name,IsLogging]' \
    --output text 2>/dev/null || echo "")

if [ -z "$TRAILS" ]; then
    echo "  ⚠️  No CloudTrail configured"
    echo "  (IAM audit alerts require CloudTrail logging to CloudWatch Logs)"
else
    echo "$TRAILS" | while read -r NAME LOGGING; do
        STATUS="$([ "$LOGGING" = "True" ] && echo "✓" || echo "✗")"
        echo "  $STATUS $NAME (Logging: $LOGGING)"
    done
fi

echo ""

#=============================================================================
# Recent IAM Events (Last 24 Hours)
#=============================================================================

echo "Recent IAM Events (Last 24 Hours):"
CUTOFF_TIME=$(date -u -d "24 hours ago" +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -v-24H +%Y-%m-%dT%H:%M:%S)

EVENTS=$(aws cloudtrail lookup-events \
    --lookup-attributes AttributeKey=EventName,AttributeValue="IAM*" \
    --start-time "$CUTOFF_TIME" \
    --max-results 50 \
    --region "$AWS_REGION" \
    --query 'Events[*].[EventTime,EventName,Username]' \
    --output text 2>/dev/null || echo "")

if [ -z "$EVENTS" ]; then
    echo "  (No IAM events in last 24 hours)"
else
    echo "$EVENTS" | awk -F'\t' '{printf "  %s  %-30s  %s\n", $1, $2, $3}' | head -20
fi

echo ""

#=============================================================================
# Current IAM Resources
#=============================================================================

echo "Current IAM Resources:"

# Count users
USER_COUNT=$(aws iam list-users --query 'Users | length(@)' --output text 2>/dev/null || echo "0")
echo "  Users:        $USER_COUNT"

# Count roles
ROLE_COUNT=$(aws iam list-roles --query 'Roles | length(@)' --output text 2>/dev/null || echo "0")
echo "  Roles:        $ROLE_COUNT"

# Count policies
POLICY_COUNT=$(aws iam list-policies --query 'Policies[?!AttachmentCount] | length(@)' --output text 2>/dev/null || echo "0")
echo "  Policies:     $POLICY_COUNT (unattached)"

# Count groups
GROUP_COUNT=$(aws iam list-groups --query 'Groups | length(@)' --output text 2>/dev/null || echo "0")
echo "  Groups:       $GROUP_COUNT"

echo ""

#=============================================================================
# Users with Console Access
#=============================================================================

echo "Users with Console Access:"
CONSOLE_USERS=$(aws iam get-credential-report \
    --query 'Content' \
    --output text 2>/dev/null | base64 -d | awk -F',' '$2 == "true" {print "  • " $1}' | head -10 || echo "  (Unable to retrieve credential report)")

if [ -z "$CONSOLE_USERS" ]; then
    echo "  (None or unable to retrieve)"
else
    echo "$CONSOLE_USERS"
fi

echo ""

#=============================================================================
# Root Account Status
#=============================================================================

echo "Root Account Security:"
ROOT_MFA=$(aws iam get-account-summary --query 'SummaryMap.AccountAccessKeysPresent' --output text 2>/dev/null || echo "unknown")
echo "  MFA Enabled:  $([ "$ROOT_MFA" = "0" ] && echo "✓ Yes" || echo "⚠️  No or check manually")"

echo ""
echo "Recommendation: Monitor changes to:"
echo "  • User creation/deletion"
echo "  • Access key creation"
echo "  • Permission changes (policy attachments)"
echo "  • Role assumption changes"
