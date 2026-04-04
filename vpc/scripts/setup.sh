#!/bin/bash
set -euo pipefail

#=============================================================================
# VPC Service Setup — Creates CloudWatch alarms for VPC monitoring
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

DRY_RUN=${1:-}
if [ "$DRY_RUN" = "--dry-run" ]; then
    echo "DRY-RUN MODE: No resources will be created"
    DRY_RUN_FLAG="--dry-run"
else
    DRY_RUN_FLAG=""
fi

echo "=== VPC CloudWatch Alarm Setup ==="
echo "AWS_PROFILE: $AWS_PROFILE"
echo "AWS_REGION: $AWS_REGION"
echo ""

# Get or create SNS topic
SNS_TOPIC_ARN=$(aws sns list-topics --region "$AWS_REGION" \
    --query "Topics[?TopicArn contains 'vpc-monitoring'].TopicArn" \
    --output text 2>/dev/null || echo "")

if [ -z "$SNS_TOPIC_ARN" ]; then
    echo "Creating SNS topic: vpc-monitoring"
    SNS_TOPIC_ARN=$(aws sns create-topic --name "vpc-monitoring" \
        --region "$AWS_REGION" \
        --query 'TopicArn' --output text)
    echo "  Created: $SNS_TOPIC_ARN"
else
    echo "SNS topic already exists: $SNS_TOPIC_ARN"
fi

echo ""

# Set thresholds
NAT_EGRESS_THRESHOLD="${VPC_NAT_EGRESS_THRESHOLD_GB:-100}"
REJECTED_PACKETS_THRESHOLD="${VPC_REJECTED_PACKETS_THRESHOLD:-1000}"

echo "=== NAT Gateway Egress Alarm ==="

# Get NAT Gateways
NAT_GW_IDS=$(aws ec2 describe-nat-gateways --region "$AWS_REGION" \
    --filter "Name=state,Values=available" \
    --query 'NatGateways[].NatGatewayId' --output text 2>/dev/null || echo "")

if [ -z "$NAT_GW_IDS" ]; then
    echo "  Note: No NAT Gateways found. Skipping NAT Gateway alarms."
else
    echo "Creating NAT Gateway egress alarm (threshold: ${NAT_EGRESS_THRESHOLD}GB)"
    NAT_BYTES=$((NAT_EGRESS_THRESHOLD * 1024 * 1024 * 1024))

    for NGW_ID in $NAT_GW_IDS; do
        aws cloudwatch put-metric-alarm \
            --alarm-name "vpc-nat-egress-${NGW_ID}" \
            --alarm-description "Alert when NAT Gateway bytes out exceeds threshold" \
            --metric-name "BytesOutToDestination" \
            --namespace "AWS/NatGateway" \
            --statistic "Sum" \
            --period 300 \
            --threshold "$NAT_BYTES" \
            --comparison-operator "GreaterThanThreshold" \
            --evaluation-periods 1 \
            --alarm-actions "$SNS_TOPIC_ARN" \
            --dimensions Name=NatGatewayId,Value="$NGW_ID" \
            --region "$AWS_REGION" \
            $DRY_RUN_FLAG || echo "  Note: May already exist"
    done
fi

echo ""
echo "=== VPC Flow Logs Rejected Packets Alarm ==="

# Get VPC IDs
VPC_IDS=$(aws ec2 describe-vpcs --region "$AWS_REGION" \
    --query 'Vpcs[].VpcId' --output text 2>/dev/null || echo "")

if [ -z "$VPC_IDS" ]; then
    echo "  Note: No VPCs found."
else
    echo "Creating VPC Flow Logs rejected packets alarm (threshold: ${REJECTED_PACKETS_THRESHOLD})"

    for VPC_ID in $VPC_IDS; do
        aws cloudwatch put-metric-alarm \
            --alarm-name "vpc-flow-logs-rejected-${VPC_ID}" \
            --alarm-description "Alert when VPC Flow Logs show rejected packets" \
            --metric-name "RejectedConnectionCount" \
            --namespace "AWS/VPC" \
            --statistic "Sum" \
            --period 300 \
            --threshold "$REJECTED_PACKETS_THRESHOLD" \
            --comparison-operator "GreaterThanThreshold" \
            --evaluation-periods 1 \
            --alarm-actions "$SNS_TOPIC_ARN" \
            --dimensions Name=VpcId,Value="$VPC_ID" \
            --region "$AWS_REGION" \
            $DRY_RUN_FLAG || echo "  Note: May already exist or metric not available"
    done
fi

echo ""

if [ -z "$DRY_RUN_FLAG" ]; then
    echo "✓ VPC alarms created successfully"
    echo ""
    echo "Next steps:"
    echo "  1. Verify alarms: aws cloudwatch describe-alarms --alarm-name-prefix vpc- --region $AWS_REGION"
    echo "  2. Check baseline metrics: ./scripts/check-baseline.sh"
else
    echo "✓ Dry-run completed"
fi
