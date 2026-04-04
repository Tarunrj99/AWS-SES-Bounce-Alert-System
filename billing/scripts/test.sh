#!/bin/bash
set -euo pipefail

#=============================================================================
# Test Billing Alert — Publishes simulated budget alert to SNS
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

SNS_TOPIC_ARN="arn:aws:sns:${AWS_REGION}:$(aws sts get-caller-identity --query Account --output text):${SNS_TOPIC_NAME}"

echo "Publishing test budget alert to SNS..."
echo "  Topic: $SNS_TOPIC_ARN"
echo ""

# Create a simulated AWS Budget notification
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
TIMESTAMP=$(date -u +%Y-%m-%dT%H:%M:%SZ)

# Publish test message
aws sns publish \
    --topic-arn "$SNS_TOPIC_ARN" \
    --subject "Test: AWS Budget Alert - Forecasted Cost" \
    --message "This is a test AWS Budget notification.

Budget Name: aws-alert-billing
Budget Limit: \$${BILLING_BUDGET_AMOUNT}
Time Period: Current Month
Threshold: 90% of budget

Estimated Spend: \$$(echo \"$BILLING_BUDGET_AMOUNT * 0.90\" | bc)
Current Trend: Testing

This is a simulation to verify your alert pipeline is working correctly.

Account: $ACCOUNT_ID
Timestamp: $TIMESTAMP" \
    --region "$AWS_REGION"

echo ""
echo "✓ Test alert published!"
echo "Check your Slack channel and email within 1-2 minutes."
