#!/bin/bash
set -euo pipefail

#=============================================================================
# VPC Test Alert — Publishes test message to SNS topic
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

echo "=== Publishing VPC Test Alert ==="

# Get SNS topic ARN
SNS_TOPIC_ARN=$(aws sns list-topics --region "$AWS_REGION" \
    --query "Topics[?TopicArn contains 'vpc-monitoring'].TopicArn" \
    --output text)

if [ -z "$SNS_TOPIC_ARN" ]; then
    echo "Error: SNS topic not found. Run setup.sh first."
    exit 1
fi

echo "SNS Topic: $SNS_TOPIC_ARN"
echo ""

# Get NAT Gateway count
NAT_COUNT=$(aws ec2 describe-nat-gateways --region "$AWS_REGION" \
    --filter "Name=state,Values=available" \
    --query 'length(NatGateways)' --output text 2>/dev/null || echo "0")

# Get VPC count
VPC_COUNT=$(aws ec2 describe-vpcs --region "$AWS_REGION" \
    --query 'length(Vpcs)' --output text 2>/dev/null || echo "0")

# Publish test message
aws sns publish \
    --topic-arn "$SNS_TOPIC_ARN" \
    --subject "[TEST] VPC Monitoring Alert" \
    --message "This is a test message from VPC monitoring system.

Network Resources:
  VPCs: $VPC_COUNT
  NAT Gateways: $NAT_COUNT

NAT Gateway Status:
$(aws ec2 describe-nat-gateways --region "$AWS_REGION" --filter "Name=state,Values=available" --query 'NatGateways[].[NatGatewayId, State, SubnetId]' --output table 2>/dev/null || echo "No NAT Gateways")

This is a test alert to verify the monitoring system is working correctly." \
    --region "$AWS_REGION"

echo ""
echo "✓ Test alert published successfully"
echo ""
echo "Check your subscribed channels for the alert message."
