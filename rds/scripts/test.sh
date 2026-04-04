#!/bin/bash
set -euo pipefail

#=============================================================================
# RDS Test Alert — Publishes test message to SNS topic
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

echo "=== Publishing RDS Test Alert ==="

# Get SNS topic ARN
SNS_TOPIC_ARN=$(aws sns list-topics --region "$AWS_REGION" \
    --query "Topics[?TopicArn contains 'rds-monitoring'].TopicArn" \
    --output text)

if [ -z "$SNS_TOPIC_ARN" ]; then
    echo "Error: SNS topic not found. Run setup.sh first."
    exit 1
fi

echo "SNS Topic: $SNS_TOPIC_ARN"
echo ""

# Get database count
DB_COUNT=$(aws rds describe-db-instances --region "$AWS_REGION" \
    --query 'length(DBInstances)' --output text 2>/dev/null || echo "0")

# Publish test message
aws sns publish \
    --topic-arn "$SNS_TOPIC_ARN" \
    --subject "[TEST] RDS Monitoring Alert" \
    --message "This is a test message from RDS monitoring system.

Database Instances: $DB_COUNT

Database Status:
$(aws rds describe-db-instances --region "$AWS_REGION" --query 'DBInstances[].[DBInstanceIdentifier, DBInstanceStatus, DBInstanceClass]' --output table 2>/dev/null || echo "No instances")

This is a test alert to verify the monitoring system is working correctly." \
    --region "$AWS_REGION"

echo ""
echo "✓ Test alert published successfully"
echo ""
echo "Check your subscribed channels for the alert message."
