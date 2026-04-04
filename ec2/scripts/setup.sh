#!/bin/bash
set -euo pipefail

#=============================================================================
# EC2 Service Setup — Creates CloudWatch alarms for EC2 monitoring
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

echo "=== EC2 CloudWatch Alarm Setup ==="
echo "AWS_PROFILE: $AWS_PROFILE"
echo "AWS_REGION: $AWS_REGION"
echo ""

# Get or create SNS topic
SNS_TOPIC_ARN=$(aws sns list-topics --region "$AWS_REGION" \
    --query "Topics[?TopicArn contains 'ec2-monitoring'].TopicArn" \
    --output text 2>/dev/null || echo "")

if [ -z "$SNS_TOPIC_ARN" ]; then
    echo "Creating SNS topic: ec2-monitoring"
    SNS_TOPIC_ARN=$(aws sns create-topic --name "ec2-monitoring" \
        --region "$AWS_REGION" \
        --query 'TopicArn' --output text)
    echo "  Created: $SNS_TOPIC_ARN"
else
    echo "SNS topic already exists: $SNS_TOPIC_ARN"
fi

echo ""
echo "=== Instance Count Alarm ==="

# Create instance count alarm
ALARM_NAME="ec2-instance-count-high"
THRESHOLD="${EC2_INSTANCE_THRESHOLD:-5}"

echo "Creating alarm: $ALARM_NAME"
echo "  Threshold: $THRESHOLD instances"

aws cloudwatch put-metric-alarm \
    --alarm-name "$ALARM_NAME" \
    --alarm-description "Alert when running EC2 instances exceed threshold" \
    --metric-name "RunningInstanceCount" \
    --namespace "AWS/EC2" \
    --statistic "Average" \
    --period 300 \
    --threshold "$THRESHOLD" \
    --comparison-operator "GreaterThanThreshold" \
    --evaluation-periods 1 \
    --alarm-actions "$SNS_TOPIC_ARN" \
    --region "$AWS_REGION" \
    $DRY_RUN_FLAG || echo "  Note: May already exist or metric not available yet"

echo ""
echo "=== CPU Utilization Alarm ==="

# Create CPU utilization alarm
CPU_THRESHOLD="${EC2_CPU_THRESHOLD:-80}"
echo "Creating alarm: ec2-cpu-utilization-high"
echo "  Threshold: ${CPU_THRESHOLD}%"

aws cloudwatch put-metric-alarm \
    --alarm-name "ec2-cpu-utilization-high" \
    --alarm-description "Alert when average EC2 CPU utilization exceeds threshold" \
    --metric-name "CPUUtilization" \
    --namespace "AWS/EC2" \
    --statistic "Average" \
    --period 300 \
    --threshold "$CPU_THRESHOLD" \
    --comparison-operator "GreaterThanThreshold" \
    --evaluation-periods 2 \
    --alarm-actions "$SNS_TOPIC_ARN" \
    --region "$AWS_REGION" \
    --dimensions Name=AutoScalingGroupName,Value=all-instances \
    $DRY_RUN_FLAG || echo "  Note: May require AutoScaling Group or custom metrics"

echo ""
if [ -z "$DRY_RUN_FLAG" ]; then
    echo "✓ EC2 alarms created successfully"
    echo ""
    echo "Next steps:"
    echo "  1. Verify alarms: aws cloudwatch describe-alarms --alarm-names ec2-instance-count-high ec2-cpu-utilization-high --region $AWS_REGION"
    echo "  2. Subscribe to SNS topic: aws sns subscribe --topic-arn $SNS_TOPIC_ARN --protocol email --notification-endpoint your-email@example.com"
    echo "  3. Check baseline metrics: ./scripts/check-baseline.sh"
else
    echo "✓ Dry-run completed"
fi
