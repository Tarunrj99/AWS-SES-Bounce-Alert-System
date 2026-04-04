#!/bin/bash
set -euo pipefail

#=============================================================================
# EC2 Test Alert — Publishes test message to SNS topic
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

echo "=== Publishing EC2 Test Alert ==="

# Get SNS topic ARN
SNS_TOPIC_ARN=$(aws sns list-topics --region "$AWS_REGION" \
    --query "Topics[?TopicArn contains 'ec2-monitoring'].TopicArn" \
    --output text)

if [ -z "$SNS_TOPIC_ARN" ]; then
    echo "Error: SNS topic not found. Run setup.sh first."
    exit 1
fi

echo "SNS Topic: $SNS_TOPIC_ARN"
echo ""

# Publish test message
aws sns publish \
    --topic-arn "$SNS_TOPIC_ARN" \
    --subject "[TEST] EC2 Monitoring Alert" \
    --message "This is a test message from EC2 monitoring system.

Instance Count: $(aws ec2 describe-instances --filters Name=instance-state-name,Values=running --region "$AWS_REGION" --query 'length(Reservations[].Instances[])' --output text)

Average CPU Utilization: $(aws cloudwatch get-metric-statistics --namespace AWS/EC2 --metric-name CPUUtilization --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) --end-time $(date -u +%Y-%m-%dT%H:%M:%S) --period 3600 --statistics Average --region "$AWS_REGION" --query 'Datapoints[0].Average' --output text 2>/dev/null || echo 'N/A')%

This is a test alert to verify the monitoring system is working correctly." \
    --region "$AWS_REGION"

echo ""
echo "✓ Test alert published successfully"
echo ""
echo "Check your subscribed channels for the alert message."
