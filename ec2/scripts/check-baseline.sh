#!/bin/bash
set -euo pipefail

#=============================================================================
# EC2 Baseline Metrics — Shows current EC2 state for threshold configuration
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

echo "=== EC2 Running Instances ==="
RUNNING_COUNT=$(aws ec2 describe-instances \
    --filters "Name=instance-state-name,Values=running" \
    --region "$AWS_REGION" \
    --query 'length(Reservations[].Instances[])' --output text)

echo "Running instances: $RUNNING_COUNT"
echo ""

echo "=== Instance Types Distribution ==="
aws ec2 describe-instances \
    --filters "Name=instance-state-name,Values=running" \
    --region "$AWS_REGION" \
    --query 'Reservations[].Instances[].[InstanceType, State.Name]' \
    --output table || echo "No instances running"

echo ""
echo "=== Average CPU Utilization — Last 7 Days ==="
for DAYS_AGO in 7 6 5 4 3 2 1 0; do
    START=$(date -u -v-${DAYS_AGO}d -v0H -v0M -v0S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT00:00:00)
    END=$(date -u -v-${DAYS_AGO}d -v23H -v59M -v59S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT23:59:59)
    DAY=$(date -u -v-${DAYS_AGO}d +%Y-%m-%d 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%d)

    CPU=$(aws cloudwatch get-metric-statistics \
        --namespace "AWS/EC2" --metric-name "CPUUtilization" \
        --start-time "$START" --end-time "$END" \
        --period 86400 --statistics Average \
        --region "$AWS_REGION" \
        --query 'Datapoints[0].Average' --output text 2>/dev/null || echo "None")

    if [ "$CPU" = "None" ] || [ -z "$CPU" ]; then
        echo "  $DAY : No data"
    else
        PCT=$(echo "$CPU" | awk '{printf "%.1f%%", $1}')
        echo "  $DAY : $PCT"
    fi
done

echo ""
echo "=== EBS Volumes ==="
VOLUME_COUNT=$(aws ec2 describe-volumes \
    --region "$AWS_REGION" \
    --query 'length(Volumes)' --output text)

TOTAL_SIZE=$(aws ec2 describe-volumes \
    --region "$AWS_REGION" \
    --query 'Volumes[].Size' --output text | \
    awk '{sum=0; for(i=1;i<=NF;i++) sum+=$i; print sum}')

echo "Total volumes: $VOLUME_COUNT"
echo "Total size: ${TOTAL_SIZE} GiB"

echo ""
echo "=== Recommended Thresholds ==="
echo "Based on your current metrics:"
echo "  EC2_INSTANCE_THRESHOLD = ${RUNNING_COUNT} (current) + buffer"
echo "  EC2_CPU_THRESHOLD = 75-85% (adjust based on workload pattern above)"
echo ""
echo "Add these to config/config.env:"
echo "  EC2_INSTANCE_THRESHOLD=\"$((RUNNING_COUNT + 2))\""
echo "  EC2_CPU_THRESHOLD=\"80\""
