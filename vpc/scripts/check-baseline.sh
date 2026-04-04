#!/bin/bash
set -euo pipefail

#=============================================================================
# VPC Baseline Metrics — Shows current VPC state for threshold configuration
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

echo "=== VPCs ==="
aws ec2 describe-vpcs --region "$AWS_REGION" \
    --query 'Vpcs[].[VpcId, CidrBlock, State]' \
    --output table || echo "No VPCs found"

echo ""
echo "=== NAT Gateways ==="
aws ec2 describe-nat-gateways --region "$AWS_REGION" \
    --filter "Name=state,Values=available" \
    --query 'NatGateways[].[NatGatewayId, SubnetId, State]' \
    --output table || echo "No NAT Gateways found"

echo ""
echo "=== NAT Gateway Egress — Last 7 Days ==="

NAT_GW_IDS=$(aws ec2 describe-nat-gateways --region "$AWS_REGION" \
    --filter "Name=state,Values=available" \
    --query 'NatGateways[].NatGatewayId' --output text 2>/dev/null || echo "")

if [ -z "$NAT_GW_IDS" ]; then
    echo "No NAT Gateways found"
else
    for NGW_ID in $NAT_GW_IDS; do
        echo "NAT Gateway: $NGW_ID"
        for DAYS_AGO in 7 6 5 4 3 2 1 0; do
            START=$(date -u -v-${DAYS_AGO}d -v0H -v0M -v0S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT00:00:00)
            END=$(date -u -v-${DAYS_AGO}d -v23H -v59M -v59S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT23:59:59)
            DAY=$(date -u -v-${DAYS_AGO}d +%Y-%m-%d 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%d)

            BYTES=$(aws cloudwatch get-metric-statistics \
                --namespace "AWS/NatGateway" --metric-name "BytesOutToDestination" \
                --start-time "$START" --end-time "$END" \
                --period 86400 --statistics Sum \
                --dimensions Name=NatGatewayId,Value="$NGW_ID" \
                --region "$AWS_REGION" \
                --query 'Datapoints[0].Sum' --output text 2>/dev/null || echo "None")

            if [ "$BYTES" = "None" ] || [ -z "$BYTES" ]; then
                echo "  $DAY : No data"
            else
                GB=$(echo "$BYTES" | awk '{printf "%.2f", $1 / 1024 / 1024 / 1024}')
                echo "  $DAY : ${GB} GB out"
            fi
        done
        echo ""
    done
fi

echo "=== VPC Flow Logs Status ==="
VPC_IDS=$(aws ec2 describe-vpcs --region "$AWS_REGION" \
    --query 'Vpcs[].VpcId' --output text 2>/dev/null || echo "")

if [ -z "$VPC_IDS" ]; then
    echo "No VPCs found"
else
    for VPC_ID in $VPC_IDS; do
        FLOW_LOGS=$(aws ec2 describe-flow-logs \
            --filter "Name=resource-id,Values=$VPC_ID" \
            --region "$AWS_REGION" \
            --query 'FlowLogs[].FlowLogStatus' --output text 2>/dev/null || echo "None")

        if [ -z "$FLOW_LOGS" ] || [ "$FLOW_LOGS" = "None" ]; then
            echo "  $VPC_ID : No Flow Logs enabled"
        else
            echo "  $VPC_ID : Flow Logs enabled ($FLOW_LOGS)"
        fi
    done
fi

echo ""
echo "=== Recommended Thresholds ==="
echo "Based on your current metrics, add to config/config.env:"
echo "  VPC_NAT_EGRESS_THRESHOLD_GB=\"100\"            # Alert at 100GB egress per 5 minutes"
echo "  VPC_REJECTED_PACKETS_THRESHOLD=\"1000\"        # Alert at 1000 rejected packets per 5 minutes"
echo ""
echo "Note: Enable VPC Flow Logs for rejected packet monitoring:"
echo "  aws ec2 create-flow-logs --resource-type VPC --resource-ids <vpc-id> \\"
echo "    --traffic-type REJECT --log-destination-type cloud-watch-logs \\"
echo "    --log-group-name /aws/vpc/flowlogs --deliver-logs-permission-iam-role-arn <role-arn>"
