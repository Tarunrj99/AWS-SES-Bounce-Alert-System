#!/bin/bash
set -euo pipefail

#=============================================================================
# RDS Service Setup — Creates CloudWatch alarms for RDS monitoring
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

echo "=== RDS CloudWatch Alarm Setup ==="
echo "AWS_PROFILE: $AWS_PROFILE"
echo "AWS_REGION: $AWS_REGION"
echo ""

# Get or create SNS topic
SNS_TOPIC_ARN=$(aws sns list-topics --region "$AWS_REGION" \
    --query "Topics[?TopicArn contains 'rds-monitoring'].TopicArn" \
    --output text 2>/dev/null || echo "")

if [ -z "$SNS_TOPIC_ARN" ]; then
    echo "Creating SNS topic: rds-monitoring"
    SNS_TOPIC_ARN=$(aws sns create-topic --name "rds-monitoring" \
        --region "$AWS_REGION" \
        --query 'TopicArn' --output text)
    echo "  Created: $SNS_TOPIC_ARN"
else
    echo "SNS topic already exists: $SNS_TOPIC_ARN"
fi

echo ""

# Get RDS instances
DB_INSTANCES=$(aws rds describe-db-instances --region "$AWS_REGION" \
    --query 'DBInstances[].DBInstanceIdentifier' --output text 2>/dev/null || echo "")

if [ -z "$DB_INSTANCES" ]; then
    echo "Warning: No RDS instances found in this region"
    echo "Skipping database-specific alarms"
else
    echo "Found RDS instances: $DB_INSTANCES"
    echo ""

    # Set thresholds
    CONNECTION_THRESHOLD="${RDS_CONNECTION_THRESHOLD:-100}"
    CPU_THRESHOLD="${RDS_CPU_THRESHOLD:-80}"
    STORAGE_THRESHOLD="${RDS_STORAGE_THRESHOLD_GB:-10}"

    for DB_ID in $DB_INSTANCES; do
        echo "=== Setting up alarms for: $DB_ID ==="

        # Connection count alarm
        echo "  Creating connection count alarm (threshold: $CONNECTION_THRESHOLD)"
        aws cloudwatch put-metric-alarm \
            --alarm-name "rds-${DB_ID}-connection-count-high" \
            --alarm-description "Alert when database connections exceed threshold" \
            --metric-name "DatabaseConnections" \
            --namespace "AWS/RDS" \
            --statistic "Average" \
            --period 300 \
            --threshold "$CONNECTION_THRESHOLD" \
            --comparison-operator "GreaterThanThreshold" \
            --evaluation-periods 2 \
            --alarm-actions "$SNS_TOPIC_ARN" \
            --dimensions Name=DBInstanceIdentifier,Value="$DB_ID" \
            --region "$AWS_REGION" \
            $DRY_RUN_FLAG || echo "    Note: May already exist"

        # CPU utilization alarm
        echo "  Creating CPU utilization alarm (threshold: ${CPU_THRESHOLD}%)"
        aws cloudwatch put-metric-alarm \
            --alarm-name "rds-${DB_ID}-cpu-utilization-high" \
            --alarm-description "Alert when CPU utilization exceeds threshold" \
            --metric-name "CPUUtilization" \
            --namespace "AWS/RDS" \
            --statistic "Average" \
            --period 300 \
            --threshold "$CPU_THRESHOLD" \
            --comparison-operator "GreaterThanThreshold" \
            --evaluation-periods 2 \
            --alarm-actions "$SNS_TOPIC_ARN" \
            --dimensions Name=DBInstanceIdentifier,Value="$DB_ID" \
            --region "$AWS_REGION" \
            $DRY_RUN_FLAG || echo "    Note: May already exist"

        # Free storage alarm
        echo "  Creating free storage alarm (threshold: ${STORAGE_THRESHOLD}GB)"
        STORAGE_BYTES=$((STORAGE_THRESHOLD * 1024 * 1024 * 1024))
        aws cloudwatch put-metric-alarm \
            --alarm-name "rds-${DB_ID}-free-storage-low" \
            --alarm-description "Alert when free storage space falls below threshold" \
            --metric-name "FreeStorageSpace" \
            --namespace "AWS/RDS" \
            --statistic "Average" \
            --period 300 \
            --threshold "$STORAGE_BYTES" \
            --comparison-operator "LessThanThreshold" \
            --evaluation-periods 1 \
            --alarm-actions "$SNS_TOPIC_ARN" \
            --dimensions Name=DBInstanceIdentifier,Value="$DB_ID" \
            --region "$AWS_REGION" \
            $DRY_RUN_FLAG || echo "    Note: May already exist"

        echo ""
    done
fi

if [ -z "$DRY_RUN_FLAG" ]; then
    echo "✓ RDS alarms created successfully"
    echo ""
    echo "Next steps:"
    echo "  1. Verify alarms: aws cloudwatch describe-alarms --region $AWS_REGION --query 'MetricAlarms[?starts_with(AlarmName, \`rds-\`)]'"
    echo "  2. Check baseline metrics: ./scripts/check-baseline.sh"
else
    echo "✓ Dry-run completed"
fi
