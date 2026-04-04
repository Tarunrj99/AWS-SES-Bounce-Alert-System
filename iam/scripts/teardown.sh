#!/bin/bash
set -euo pipefail

#=============================================================================
# IAM Teardown — Removes CloudWatch metric filters and alarms
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

FORCE="${1:-}"

CLOUDTRAIL_LOG_GROUP="/aws/cloudtrail/iam-events"
METRIC_FILTER_NAME="iam-api-calls"
ALARM_NAME="iam-audit-alarm"

echo "=== IAM Audit Teardown ==="
echo ""
echo "This will delete:"
echo "  • CloudWatch metric filter: $METRIC_FILTER_NAME"
echo "  • CloudWatch alarm: $ALARM_NAME"
echo "  • Log group: $CLOUDTRAIL_LOG_GROUP"
echo ""
echo "Note: CloudTrail configuration is NOT deleted (must be done separately)"
echo ""

if [ "$FORCE" != "--force" ]; then
    read -p "Are you sure? (type 'yes' to confirm): " CONFIRM
    if [ "$CONFIRM" != "yes" ]; then
        echo "Cancelled."
        exit 0
    fi
fi

echo ""
echo "Deleting IAM audit resources..."

# Delete alarm
echo "Deleting CloudWatch alarm..."
aws cloudwatch delete-alarms \
    --alarm-names "$ALARM_NAME" \
    --region "$AWS_REGION" 2>/dev/null || echo "Alarm not found or already deleted"

# Delete metric filter
echo "Deleting metric filter..."
aws logs delete-metric-filter \
    --log-group-name "$CLOUDTRAIL_LOG_GROUP" \
    --filter-name "$METRIC_FILTER_NAME" \
    --region "$AWS_REGION" 2>/dev/null || echo "Metric filter not found or already deleted"

# Optionally delete log group
echo "Keeping log group $CLOUDTRAIL_LOG_GROUP (contains event history)"
echo "To delete: aws logs delete-log-group --log-group-name '$CLOUDTRAIL_LOG_GROUP' --region $AWS_REGION"

echo ""
echo "✓ Teardown complete"
echo ""
echo "IAM audit alerts are now disabled."
echo "CloudTrail logging is still active (must be disabled separately if needed)."
