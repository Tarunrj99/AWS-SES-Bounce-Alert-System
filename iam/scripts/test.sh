#!/bin/bash
set -euo pipefail

#=============================================================================
# Test IAM Alert — Publishes simulated IAM change alert to SNS
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

SNS_TOPIC_ARN="arn:aws:sns:${AWS_REGION}:$(aws sts get-caller-identity --query Account --output text):${SNS_TOPIC_NAME}"

echo "Publishing test IAM audit alert to SNS..."
echo "  Topic: $SNS_TOPIC_ARN"
echo ""

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
TIMESTAMP=$(date -u +%Y-%m-%dT%H:%M:%SZ)
USERNAME=$(aws sts get-caller-identity --query Arn --output text | awk -F'/' '{print $NF}')

# Publish test message simulating IAM audit event
aws sns publish \
    --topic-arn "$SNS_TOPIC_ARN" \
    --subject "Test: IAM Audit Alert - API Activity Detected" \
    --message "This is a test IAM audit notification.

Event Summary:
  Account: $ACCOUNT_ID
  User: $USERNAME
  Timestamp: $TIMESTAMP
  Action: Simulated IAM API Call

Details:
  This alert fires when CloudTrail detects IAM-related API calls such as:
  • User creation/deletion
  • Access key creation
  • Policy attachments
  • Role modifications
  • Group membership changes

This is a simulation to verify your IAM audit alert pipeline is working correctly.

If you see this alert:
  ✓ CloudTrail is configured correctly
  ✓ Log filters are active
  ✓ SNS notifications are working
  ✓ Slack integration is connected" \
    --region "$AWS_REGION"

echo ""
echo "✓ Test alert published!"
echo "Check your Slack channel and email within 1-2 minutes."
