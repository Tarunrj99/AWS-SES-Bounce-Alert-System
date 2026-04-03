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
# Edit the CONFIGURATION section below before running.
# Thresholds should be set relative to your account's baseline.
# Run this to check your baseline:
#   aws cloudwatch get-metric-statistics \
#       --namespace "AWS/SES" --metric-name "Reputation.BounceRate" \
#       --start-time "$(date -u -d '7 days ago' +%Y-%m-%dT%H:%M:%S)" \
#       --end-time "$(date -u +%Y-%m-%dT%H:%M:%S)" \
#       --period 86400 --statistics Average --region us-east-1
#=============================================================================

# ===================== CONFIGURATION — EDIT THESE =====================
REGION="us-east-1"
AWS_PROFILE="your-aws-profile"

# Thresholds (decimal: 0.01 = 1%, 0.03 = 3%, 0.0035 = 0.35%)
BOUNCE_WARNING_THRESHOLD=0.01      # 1% — set to ~1.5x your baseline
BOUNCE_CRITICAL_THRESHOLD=0.03     # 3% — set to ~4x your baseline
COMPLAINT_THRESHOLD=0.0035         # 0.35% — set above current baseline
# ======================================================================

export AWS_PROFILE
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
SNS_TOPIC_ARN="arn:aws:sns:${REGION}:${ACCOUNT_ID}:ses-bounce-alerts"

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
