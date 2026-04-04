#!/bin/bash
set -euo pipefail

#=============================================================================
# RDS Teardown — Removes RDS CloudWatch alarms
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

FORCE=${1:-}

echo "=== RDS Alarms Teardown ==="
echo ""

# Get RDS instances
DB_INSTANCES=$(aws rds describe-db-instances --region "$AWS_REGION" \
    --query 'DBInstances[].DBInstanceIdentifier' --output text 2>/dev/null || echo "")

if [ -z "$DB_INSTANCES" ]; then
    echo "No RDS instances found."
    exit 0
fi

echo "This will remove alarms for the following databases:"
for DB_ID in $DB_INSTANCES; do
    echo "  - $DB_ID"
    echo "    • rds-${DB_ID}-connection-count-high"
    echo "    • rds-${DB_ID}-cpu-utilization-high"
    echo "    • rds-${DB_ID}-free-storage-low"
done
echo ""

if [ "$FORCE" != "--force" ]; then
    read -p "Are you sure you want to remove RDS alarms? (yes/no): " CONFIRM
    if [ "$CONFIRM" != "yes" ]; then
        echo "Cancelled."
        exit 0
    fi
fi

echo ""
echo "Removing RDS alarms..."

for DB_ID in $DB_INSTANCES; do
    aws cloudwatch delete-alarms \
        --alarm-names "rds-${DB_ID}-connection-count-high" \
                      "rds-${DB_ID}-cpu-utilization-high" \
                      "rds-${DB_ID}-free-storage-low" \
        --region "$AWS_REGION" 2>/dev/null || echo "  Note: Some alarms for $DB_ID not found"
done

echo ""
echo "✓ RDS alarms removed successfully"
echo ""
echo "Note: SNS topic (rds-monitoring) and shared resources remain."
echo "To remove them manually:"
echo "  aws sns delete-topic --topic-arn <topic-arn> --region $AWS_REGION"
