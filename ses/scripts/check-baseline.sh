#!/bin/bash
set -euo pipefail

#=============================================================================
# Check your SES baseline metrics before setting thresholds
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE

echo "=== SES Account Status ==="
aws sesv2 get-account --region "$AWS_REGION" \
    --query '{SendingEnabled:SendingEnabled,Status:EnforcementStatus,Quota:SendQuota}' \
    --output json

echo ""
echo "=== Bounce Rate — Last 7 Days ==="
for DAYS_AGO in 7 6 5 4 3 2 1 0; do
    START=$(date -u -v-${DAYS_AGO}d -v0H -v0M -v0S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT00:00:00)
    END=$(date -u -v-${DAYS_AGO}d -v23H -v59M -v59S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT23:59:59)
    DAY=$(date -u -v-${DAYS_AGO}d +%Y-%m-%d 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%d)

    RATE=$(aws cloudwatch get-metric-statistics \
        --namespace "AWS/SES" --metric-name "Reputation.BounceRate" \
        --start-time "$START" --end-time "$END" \
        --period 86400 --statistics Average \
        --region "$AWS_REGION" \
        --query 'Datapoints[0].Average' --output text 2>/dev/null)

    if [ "$RATE" = "None" ] || [ -z "$RATE" ]; then
        echo "  $DAY : No data"
    else
        PCT=$(echo "$RATE" | awk '{printf "%.2f%%", $1 * 100}')
        echo "  $DAY : $PCT"
    fi
done

echo ""
echo "=== Complaint Rate — Last 7 Days ==="
for DAYS_AGO in 7 6 5 4 3 2 1 0; do
    START=$(date -u -v-${DAYS_AGO}d -v0H -v0M -v0S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT00:00:00)
    END=$(date -u -v-${DAYS_AGO}d -v23H -v59M -v59S +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%dT23:59:59)
    DAY=$(date -u -v-${DAYS_AGO}d +%Y-%m-%d 2>/dev/null || date -u -d "${DAYS_AGO} days ago" +%Y-%m-%d)

    RATE=$(aws cloudwatch get-metric-statistics \
        --namespace "AWS/SES" --metric-name "Reputation.ComplaintRate" \
        --start-time "$START" --end-time "$END" \
        --period 86400 --statistics Average \
        --region "$AWS_REGION" \
        --query 'Datapoints[0].Average' --output text 2>/dev/null)

    if [ "$RATE" = "None" ] || [ -z "$RATE" ]; then
        echo "  $DAY : No data"
    else
        PCT=$(echo "$RATE" | awk '{printf "%.4f%%", $1 * 100}')
        echo "  $DAY : $PCT"
    fi
done

echo ""
echo "=== Recommended Thresholds ==="
echo "  Based on your data above, set in config/config.env:"
echo "  BOUNCE_WARNING_THRESHOLD  = 1.5x your average bounce rate"
echo "  BOUNCE_CRITICAL_THRESHOLD = 4x your average bounce rate"
echo "  COMPLAINT_THRESHOLD       = slightly above your current complaint rate"
