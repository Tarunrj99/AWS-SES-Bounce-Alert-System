#!/bin/bash
set -euo pipefail

#=============================================================================
# Billing Teardown — Removes AWS Budget and notifications
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

FORCE="${1:-}"

echo "=== Billing Budget Teardown ==="
echo ""
echo "This will delete:"
echo "  • Budget: aws-alert-billing"
echo "  • All associated notifications and thresholds"
echo ""

if [ "$FORCE" != "--force" ]; then
    read -p "Are you sure? (type 'yes' to confirm): " CONFIRM
    if [ "$CONFIRM" != "yes" ]; then
        echo "Cancelled."
        exit 0
    fi
fi

echo ""
echo "Deleting budget..."

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

# Delete all notifications first
NOTIFICATIONS=$(aws budgets describe-notifications \
    --account-id "$ACCOUNT_ID" \
    --budget-name "aws-alert-billing" \
    --query 'Notifications[*].NotificationArn' \
    --output text 2>/dev/null || echo "")

if [ -n "$NOTIFICATIONS" ]; then
    for NOTIF_ARN in $NOTIFICATIONS; do
        aws budgets delete-notification \
            --account-id "$ACCOUNT_ID" \
            --budget-name "aws-alert-billing" \
            --notification-arn "$NOTIF_ARN" 2>/dev/null || true
    done
fi

# Delete the budget
aws budgets delete-budget \
    --account-id "$ACCOUNT_ID" \
    --budget-name "aws-alert-billing" 2>/dev/null || echo "Budget not found or already deleted"

echo "✓ Budget deleted"
echo ""
echo "Teardown complete. Billing alerts are now disabled."
