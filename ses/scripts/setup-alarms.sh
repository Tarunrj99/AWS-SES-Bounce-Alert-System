#!/bin/bash
set -euo pipefail

#=============================================================================
# SES Bounce Rate CloudWatch Alarms
#
# AWS SES Bounce Rate Thresholds:
#   - Below 2%  : Healthy
#   - 2% - 5%   : WARNING — review recipient lists
#   - 5% - 10%  : CRITICAL — immediate action needed
#   - Above 10% : AWS will SUSPEND sending
#
# Complaint Rate:
#   - Above 0.1% : AWS will SUSPEND sending
#
# All configuration is read from config/config.env
# Run ./check-baseline.sh first to determine your thresholds.
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/../../config/config.env"

if [ ! -f "$CONFIG_FILE" ]; then
    echo "ERROR: config/config.env not found!"
    echo "Run: cp config/config.env.example config/config.env"
    exit 1
fi
source "$CONFIG_FILE"

export AWS_PROFILE
REGION="$AWS_REGION"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
SNS_TOPIC_ARN="arn:aws:sns:${REGION}:${ACCOUNT_ID}:${SNS_TOPIC_NAME}"

echo "============================================"
echo "  SES Bounce Rate Alarms Setup"
echo "============================================"
echo ""

#-----------------------------------------------------------------------------
# Alarm 1: WARNING — Bounce rate
#-----------------------------------------------------------------------------
echo "[1/3] Creating WARNING alarm (bounce rate >= ${BOUNCE_WARNING_THRESHOLD}) ..."

aws cloudwatch put-metric-alarm \
    --alarm-name "ses-bounce-rate-warning" \
    --alarm-description "WARNING: SES bounce rate has exceeded threshold. Review your recipient lists and email sending practices." \
    --namespace "AWS/SES" \
    --metric-name "Reputation.BounceRate" \
    --statistic "Average" \
    --period 900 \
    --evaluation-periods 3 \
    --datapoints-to-alarm 2 \
    --threshold "$BOUNCE_WARNING_THRESHOLD" \
    --comparison-operator "GreaterThanOrEqualToThreshold" \
    --treat-missing-data "missing" \
    --alarm-actions "$SNS_TOPIC_ARN" \
    --ok-actions "$SNS_TOPIC_ARN" \
    --region "$REGION"

BOUNCE_WARNING_PCT=$(echo "$BOUNCE_WARNING_THRESHOLD" | awk '{printf "%.1f", $1 * 100}')
echo "  Created: >= ${BOUNCE_WARNING_PCT}% (2 of 3 periods @ 15 min)"
echo ""

#-----------------------------------------------------------------------------
# Alarm 2: CRITICAL — Bounce rate
#-----------------------------------------------------------------------------
echo "[2/3] Creating CRITICAL alarm (bounce rate >= ${BOUNCE_CRITICAL_THRESHOLD}) ..."

aws cloudwatch put-metric-alarm \
    --alarm-name "ses-bounce-rate-critical" \
    --alarm-description "CRITICAL: SES bounce rate has exceeded threshold! Take immediate action. AWS will suspend sending if rate reaches 10%." \
    --namespace "AWS/SES" \
    --metric-name "Reputation.BounceRate" \
    --statistic "Average" \
    --period 900 \
    --evaluation-periods 3 \
    --datapoints-to-alarm 2 \
    --threshold "$BOUNCE_CRITICAL_THRESHOLD" \
    --comparison-operator "GreaterThanOrEqualToThreshold" \
    --treat-missing-data "missing" \
    --alarm-actions "$SNS_TOPIC_ARN" \
    --ok-actions "$SNS_TOPIC_ARN" \
    --region "$REGION"

BOUNCE_CRITICAL_PCT=$(echo "$BOUNCE_CRITICAL_THRESHOLD" | awk '{printf "%.1f", $1 * 100}')
echo "  Created: >= ${BOUNCE_CRITICAL_PCT}% (2 of 3 periods @ 15 min)"
echo ""

#-----------------------------------------------------------------------------
# Alarm 3: CRITICAL — Complaint rate
#-----------------------------------------------------------------------------
echo "[3/3] Creating complaint rate alarm (>= ${COMPLAINT_THRESHOLD}) ..."

aws cloudwatch put-metric-alarm \
    --alarm-name "ses-complaint-rate-critical" \
    --alarm-description "CRITICAL: SES complaint rate has exceeded threshold! AWS will suspend sending if complaint rate exceeds 0.1%. Review email content, verify opt-in, check unsubscribe links." \
    --namespace "AWS/SES" \
    --metric-name "Reputation.ComplaintRate" \
    --statistic "Average" \
    --period 900 \
    --evaluation-periods 3 \
    --datapoints-to-alarm 2 \
    --threshold "$COMPLAINT_THRESHOLD" \
    --comparison-operator "GreaterThanOrEqualToThreshold" \
    --treat-missing-data "missing" \
    --alarm-actions "$SNS_TOPIC_ARN" \
    --ok-actions "$SNS_TOPIC_ARN" \
    --region "$REGION"

COMPLAINT_PCT=$(echo "$COMPLAINT_THRESHOLD" | awk '{printf "%.2f", $1 * 100}')
echo "  Created: >= ${COMPLAINT_PCT}% (2 of 3 periods @ 15 min)"
echo ""

echo "============================================"
echo "  Alarms Setup Complete!"
echo "============================================"
echo ""
echo "  All alarms send to SNS topic: ses-bounce-alerts"
echo "  Recovery alerts: enabled (notifies when rate returns to normal)"
echo ""
echo "  AWS SES Limits (for reference):"
echo "    Bounce rate > 10%     -> Account suspension"
echo "    Complaint rate > 0.1% -> Account suspension"
echo ""
