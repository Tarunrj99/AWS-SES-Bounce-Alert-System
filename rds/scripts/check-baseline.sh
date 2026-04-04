#!/bin/bash
set -euo pipefail

#=============================================================================
# RDS Baseline Metrics — Shows current RDS state for threshold configuration
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

echo "=== RDS Instances ==="
aws rds describe-db-instances --region "$AWS_REGION" \
    --query 'DBInstances[].[DBInstanceIdentifier, DBInstanceClass, Engine, DBInstanceStatus]' \
    --output table || echo "No RDS instances found"

echo ""
echo "=== Database Connection Counts — Last 7 Days ==="

DB_INSTANCES=$(aws rds describe-db-instances --region "$AWS_REGION" \
    --query 'DBInstances[].DBInstanceIdentifier' --output text 2>/dev/null || echo "")

if [ -z "$DB_INSTANCES" ]; then
    echo "No RDS instances found"
else
    for DB_ID in $DB_INSTANCES; do
        echo "Database: $DB_ID"
        for DAYS_AGO in 7 6 5 4 3 2 1 0; do
            START=$(date -u -v-${DAYS_AGO}d -v0H -v0M -v0S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT00:00:00)
            END=$(date -u -v-${DAYS_AGO}d -v23H -v59M -v59S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT23:59:59)
            DAY=$(date -u -v-${DAYS_AGO}d +%Y-%m-%d 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%d)

            CONNS=$(aws cloudwatch get-metric-statistics \
                --namespace "AWS/RDS" --metric-name "DatabaseConnections" \
                --start-time "$START" --end-time "$END" \
                --period 86400 --statistics Average \
                --dimensions Name=DBInstanceIdentifier,Value="$DB_ID" \
                --region "$AWS_REGION" \
                --query 'Datapoints[0].Average' --output text 2>/dev/null || echo "None")

            if [ "$CONNS" = "None" ] || [ -z "$CONNS" ]; then
                echo "  $DAY : No data"
            else
                printf "  $DAY : %.0f connections\n" "$CONNS"
            fi
        done
        echo ""
    done
fi

echo "=== CPU Utilization — Last 7 Days ==="

if [ -z "$DB_INSTANCES" ]; then
    echo "No RDS instances found"
else
    for DB_ID in $DB_INSTANCES; do
        echo "Database: $DB_ID"
        for DAYS_AGO in 7 6 5 4 3 2 1 0; do
            START=$(date -u -v-${DAYS_AGO}d -v0H -v0M -v0S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT00:00:00)
            END=$(date -u -v-${DAYS_AGO}d -v23H -v59M -v59S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT23:59:59)
            DAY=$(date -u -v-${DAYS_AGO}d +%Y-%m-%d 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%d)

            CPU=$(aws cloudwatch get-metric-statistics \
                --namespace "AWS/RDS" --metric-name "CPUUtilization" \
                --start-time "$START" --end-time "$END" \
                --period 86400 --statistics Average \
                --dimensions Name=DBInstanceIdentifier,Value="$DB_ID" \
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
    done
fi

echo "=== Free Storage Space — Current ==="

if [ -z "$DB_INSTANCES" ]; then
    echo "No RDS instances found"
else
    for DB_ID in $DB_INSTANCES; do
        STORAGE=$(aws cloudwatch get-metric-statistics \
            --namespace "AWS/RDS" --metric-name "FreeStorageSpace" \
            --start-time "$(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%S)" \
            --end-time "$(date -u +%Y-%m-%dT%H:%M:%S)" \
            --period 300 --statistics Average \
            --dimensions Name=DBInstanceIdentifier,Value="$DB_ID" \
            --region "$AWS_REGION" \
            --query 'Datapoints[0].Average' --output text 2>/dev/null || echo "None")

        if [ "$STORAGE" = "None" ] || [ -z "$STORAGE" ]; then
            echo "  $DB_ID : No data"
        else
            GB=$(echo "$STORAGE" | awk '{printf "%.1f", $1 / 1024 / 1024 / 1024}')
            echo "  $DB_ID : ${GB} GB free"
        fi
    done
fi

echo ""
echo "=== Recommended Thresholds ==="
echo "Based on your current metrics, add to config/config.env:"
echo "  RDS_CONNECTION_THRESHOLD=\"100\"       # Adjust based on peak connections"
echo "  RDS_CPU_THRESHOLD=\"80\"               # Alert at 80% CPU"
echo "  RDS_STORAGE_THRESHOLD_GB=\"10\"        # Alert when free storage drops to 10GB"
