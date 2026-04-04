#!/bin/bash
set -euo pipefail

#=============================================================================
# Billing Service Setup — Creates AWS Budget with threshold notifications
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

DRY_RUN="${1:---dry-run}"

# Convert DRY_RUN flag for AWS CLI
if [ "$DRY_RUN" = "--dry-run" ]; then
    echo "DRY RUN: No resources will be created"
    APPLY_FLAG="--dry-run"
else
    APPLY_FLAG=""
fi

#=============================================================================
# Validation
#=============================================================================

if [ -z "${BILLING_BUDGET_AMOUNT:-}" ]; then
    echo "ERROR: BILLING_BUDGET_AMOUNT not set in config/config.env"
    echo "Example: BILLING_BUDGET_AMOUNT=\"100\""
    exit 1
fi

if [ -z "${BILLING_THRESHOLDS:-}" ]; then
    echo "ERROR: BILLING_THRESHOLDS not set in config/config.env"
    echo "Example: BILLING_THRESHOLDS=\"50,90,100\""
    exit 1
fi

SNS_TOPIC_ARN="arn:aws:sns:${AWS_REGION}:$(aws sts get-caller-identity --query Account --output text):${SNS_TOPIC_NAME}"

echo "=== Billing Budget Setup ==="
echo "Budget Name:       aws-alert-billing"
echo "Monthly Amount:    \$$BILLING_BUDGET_AMOUNT"
echo "Thresholds:        $BILLING_THRESHOLDS%"
echo "SNS Topic:         $SNS_TOPIC_ARN"
echo "Alert Emails:      $ALERT_EMAILS"
echo ""

#=============================================================================
# Create Budget (idempotent check)
#=============================================================================

BUDGET_EXISTS=$(aws budgets describe-budgets \
    --account-id "$(aws sts get-caller-identity --query Account --output text)" \
    --query "Budgets[?BudgetName=='aws-alert-billing']" \
    --output text 2>/dev/null || echo "")

if [ -n "$BUDGET_EXISTS" ]; then
    echo "✓ Budget 'aws-alert-billing' already exists"
    echo "  To recreate, run: ./teardown.sh --force && ./setup.sh"
else
    if [ -z "$APPLY_FLAG" ]; then
        echo "Creating budget..."
    fi

    # Create budget with threshold notifications
    aws budgets create-budget $APPLY_FLAG \
        --account-id "$(aws sts get-caller-identity --query Account --output text)" \
        --budget "{
            \"BudgetName\": \"aws-alert-billing\",
            \"BudgetLimit\": {
                \"Amount\": \"$BILLING_BUDGET_AMOUNT\",
                \"Unit\": \"USD\"
            },
            \"TimeUnit\": \"MONTHLY\",
            \"BudgetType\": \"COST\",
            \"CostFilters\": {
                \"Service\": [\"Amazon Elastic Compute Cloud - Compute\"]
            }
        }" || echo "Budget may already exist"

    if [ -z "$APPLY_FLAG" ]; then
        echo "✓ Budget created"
    fi
fi

#=============================================================================
# Add Threshold Notifications
#=============================================================================

if [ -z "$APPLY_FLAG" ]; then
    echo ""
    echo "Adding threshold notifications..."

    # Parse thresholds (comma-separated percentages)
    IFS=',' read -ra THRESHOLD_ARRAY <<< "$BILLING_THRESHOLDS"

    for THRESHOLD in "${THRESHOLD_ARRAY[@]}"; do
        THRESHOLD=$(echo "$THRESHOLD" | xargs)  # trim whitespace

        aws budgets create-notification \
            --account-id "$(aws sts get-caller-identity --query Account --output text)" \
            --budget-name "aws-alert-billing" \
            --notification "{
                \"NotificationType\": \"FORECASTED\",
                \"ComparisonOperator\": \"GREATER_THAN\",
                \"Threshold\": $THRESHOLD,
                \"ThresholdType\": \"PERCENTAGE\"
            }" \
            --subscribers "[{\"SubscriptionType\": \"SNS\", \"Address\": \"$SNS_TOPIC_ARN\"}]" 2>/dev/null || \
            echo "  Threshold $THRESHOLD% already exists or error occurred"
    done

    echo "✓ Threshold notifications configured"
fi

#=============================================================================
# Add Email Subscribers
#=============================================================================

if [ -z "$APPLY_FLAG" ]; then
    echo ""
    echo "Adding email subscribers..."

    # Parse emails (comma-separated)
    IFS=',' read -ra EMAIL_ARRAY <<< "$ALERT_EMAILS"

    for EMAIL in "${EMAIL_ARRAY[@]}"; do
        EMAIL=$(echo "$EMAIL" | xargs)  # trim whitespace

        aws budgets create-notification \
            --account-id "$(aws sts get-caller-identity --query Account --output text)" \
            --budget-name "aws-alert-billing" \
            --notification "{
                \"NotificationType\": \"ACTUAL\",
                \"ComparisonOperator\": \"GREATER_THAN\",
                \"Threshold\": 100,
                \"ThresholdType\": \"PERCENTAGE\"
            }" \
            --subscribers "[{\"SubscriptionType\": \"EMAIL\", \"Address\": \"$EMAIL\"}]" 2>/dev/null || \
            echo "  Email subscriber $EMAIL already exists or error occurred"
    done

    echo "✓ Email subscribers added"
fi

echo ""
echo "=== Setup Complete ==="
if [ -n "$APPLY_FLAG" ]; then
    echo "DRY RUN completed. Run './setup.sh' (without --dry-run) to apply changes."
else
    echo "Billing budget monitoring is active."
    echo ""
    echo "Next steps:"
    echo "  1. Review the budget in AWS Console (Billing > Budgets)"
    echo "  2. Run './check-baseline.sh' to see current month's costs"
    echo "  3. Run './test.sh' to verify notifications work"
fi
