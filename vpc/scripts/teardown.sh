#!/bin/bash
set -euo pipefail

#=============================================================================
# VPC Teardown — Removes VPC CloudWatch alarms
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

FORCE=${1:-}

echo "=== VPC Alarms Teardown ==="
echo ""

# Get NAT Gateway IDs
NAT_GW_IDS=$(aws ec2 describe-nat-gateways --region "$AWS_REGION" \
    --filter "Name=state,Values=available" \
    --query 'NatGateways[].NatGatewayId' --output text 2>/dev/null || echo "")

# Get VPC IDs
VPC_IDS=$(aws ec2 describe-vpcs --region "$AWS_REGION" \
    --query 'Vpcs[].VpcId' --output text 2>/dev/null || echo "")

if [ -z "$NAT_GW_IDS" ] && [ -z "$VPC_IDS" ]; then
    echo "No NAT Gateways or VPCs found."
    exit 0
fi

echo "This will remove alarms for:"
if [ -n "$NAT_GW_IDS" ]; then
    echo "NAT Gateways:"
    for NGW_ID in $NAT_GW_IDS; do
        echo "  - vpc-nat-egress-${NGW_ID}"
    done
fi

if [ -n "$VPC_IDS" ]; then
    echo "VPCs:"
    for VPC_ID in $VPC_IDS; do
        echo "  - vpc-flow-logs-rejected-${VPC_ID}"
    done
fi
echo ""

if [ "$FORCE" != "--force" ]; then
    read -p "Are you sure you want to remove VPC alarms? (yes/no): " CONFIRM
    if [ "$CONFIRM" != "yes" ]; then
        echo "Cancelled."
        exit 0
    fi
fi

echo ""
echo "Removing VPC alarms..."

# Remove NAT Gateway alarms
for NGW_ID in $NAT_GW_IDS; do
    aws cloudwatch delete-alarms \
        --alarm-names "vpc-nat-egress-${NGW_ID}" \
        --region "$AWS_REGION" 2>/dev/null || echo "  Note: NAT alarm for $NGW_ID not found"
done

# Remove VPC Flow Logs alarms
for VPC_ID in $VPC_IDS; do
    aws cloudwatch delete-alarms \
        --alarm-names "vpc-flow-logs-rejected-${VPC_ID}" \
        --region "$AWS_REGION" 2>/dev/null || echo "  Note: Flow Logs alarm for $VPC_ID not found"
done

echo ""
echo "✓ VPC alarms removed successfully"
echo ""
echo "Note: SNS topic (vpc-monitoring) and shared resources remain."
echo "To remove them manually:"
echo "  aws sns delete-topic --topic-arn <topic-arn> --region $AWS_REGION"
