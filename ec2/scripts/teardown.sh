#!/bin/bash
set -euo pipefail

#=============================================================================
# EC2 Teardown — Removes EC2 CloudWatch alarms
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

FORCE=${1:-}

echo "=== EC2 Alarms Teardown ==="
echo ""
echo "This will remove the following alarms:"
echo "  - ec2-instance-count-high"
echo "  - ec2-cpu-utilization-high"
echo ""

if [ "$FORCE" != "--force" ]; then
    read -p "Are you sure you want to remove EC2 alarms? (yes/no): " CONFIRM
    if [ "$CONFIRM" != "yes" ]; then
        echo "Cancelled."
        exit 0
    fi
fi

echo ""
echo "Removing EC2 alarms..."

# Remove instance count alarm
aws cloudwatch delete-alarms \
    --alarm-names "ec2-instance-count-high" \
    --region "$AWS_REGION" 2>/dev/null || echo "  Note: ec2-instance-count-high not found"

# Remove CPU utilization alarm
aws cloudwatch delete-alarms \
    --alarm-names "ec2-cpu-utilization-high" \
    --region "$AWS_REGION" 2>/dev/null || echo "  Note: ec2-cpu-utilization-high not found"

echo ""
echo "✓ EC2 alarms removed successfully"
echo ""
echo "Note: SNS topic (ec2-monitoring) and shared resources remain."
echo "To remove them manually:"
echo "  aws sns delete-topic --topic-arn <topic-arn> --region $AWS_REGION"
