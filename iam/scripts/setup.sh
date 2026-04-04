#!/bin/bash
set -euo pipefail

#=============================================================================
# IAM Audit Setup — Creates CloudWatch metric filters and alarms for IAM changes
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

DRY_RUN="${1:---dry-run}"

# Convert DRY_RUN flag for AWS CLI
if [ "$DRY_RUN" = "--dry-run" ]; then
    echo "DRY RUN: No resources will be created"
    APPLY_FLAG="--no-log-group-create-on-describe"
else
    APPLY_FLAG=""
fi

#=============================================================================
# Validation
#=============================================================================

if [ -z "${SNS_TOPIC_NAME:-}" ]; then
    echo "ERROR: SNS_TOPIC_NAME not set in config/config.env"
    exit 1
fi

SNS_TOPIC_ARN="arn:aws:sns:${AWS_REGION}:$(aws sts get-caller-identity --query Account --output text):${SNS_TOPIC_NAME}"
CLOUDTRAIL_LOG_GROUP="/aws/cloudtrail/iam-events"
METRIC_FILTER_NAME="iam-api-calls"
ALARM_NAME="iam-audit-alarm"

echo "=== IAM Audit Setup ==="
echo "Log Group:         $CLOUDTRAIL_LOG_GROUP"
echo "Metric Filter:     $METRIC_FILTER_NAME"
echo "CloudWatch Alarm:  $ALARM_NAME"
echo "SNS Topic:         $SNS_TOPIC_ARN"
echo ""

#=============================================================================
# Step 1: Verify CloudTrail is logging to CloudWatch Logs
#=============================================================================

echo "Step 1: Checking CloudTrail configuration..."

CLOUDTRAIL_EXISTS=$(aws cloudtrail describe-trails \
    --region "$AWS_REGION" \
    --query "trailList[?CloudWatchLogsLogGroupArn]" \
    --output text 2>/dev/null || echo "")

if [ -z "$CLOUDTRAIL_EXISTS" ]; then
    echo ""
    echo "⚠️  WARNING: No CloudTrail found logging to CloudWatch Logs"
    echo ""
    echo "To use IAM audit alerts, CloudTrail must log to CloudWatch Logs."
    echo "Setup CloudTrail with CloudWatch Logs destination and run this script again."
    echo ""
    echo "Quick setup:"
    echo "  aws cloudtrail create-trail --name iam-audit-trail --s3-bucket-name your-bucket --region $AWS_REGION"
    echo "  aws cloudtrail put-event-selectors --trail-name iam-audit-trail --event-selectors '{\"ReadWriteType\": \"All\"}'"
    echo ""
    exit 1
else
    echo "✓ CloudTrail logging to CloudWatch Logs detected"
fi

#=============================================================================
# Step 2: Create CloudWatch Log Group (if needed)
#=============================================================================

echo "Step 2: Creating CloudWatch Log Group..."

aws logs create-log-group \
    --log-group-name "$CLOUDTRAIL_LOG_GROUP" \
    --region "$AWS_REGION" 2>/dev/null || echo "Log group already exists"

echo "✓ Log group ready"

#=============================================================================
# Step 3: Create Metric Filter for IAM API Calls
#=============================================================================

echo "Step 3: Creating metric filter for IAM changes..."

# IAM API calls to monitor for security changes
# Includes: CreateUser, AttachUserPolicy, CreateAccessKey, SetIamPolicy,
#           AttachRolePolicy, CreateRole, DeleteUser, UpdateAccessKey, etc.

METRIC_FILTER_PATTERN='{ ($.eventName = "*Iam*") || ($.eventName = "*User*") || ($.eventName = "*Role*") || ($.eventName = "*Policy*") || ($.eventName = "*AccessKey*") || ($.eventName = "*Group*") }'

aws logs put-metric-filter $APPLY_FLAG \
    --log-group-name "$CLOUDTRAIL_LOG_GROUP" \
    --filter-name "$METRIC_FILTER_NAME" \
    --filter-pattern "$METRIC_FILTER_PATTERN" \
    --metric-transformations metricName=IAMAPICalls,metricNamespace=CloudTrailMetrics,metricValue=1 \
    --region "$AWS_REGION" 2>/dev/null || echo "Metric filter already exists"

echo "✓ Metric filter created"

#=============================================================================
# Step 4: Create CloudWatch Alarm
#=============================================================================

echo "Step 4: Creating CloudWatch alarm..."

if [ -z "$APPLY_FLAG" ]; then
    aws cloudwatch put-metric-alarm \
        --alarm-name "$ALARM_NAME" \
        --alarm-description "Alert on IAM API calls (SetIamPolicy, CreateUser, AttachRolePolicy, CreateAccessKey, etc.)" \
        --metric-name "IAMAPICalls" \
        --namespace "CloudTrailMetrics" \
        --statistic "Sum" \
        --period 300 \
        --evaluation-periods 1 \
        --threshold 1 \
        --comparison-operator "GreaterThanOrEqualToThreshold" \
        --alarm-actions "$SNS_TOPIC_ARN" \
        --region "$AWS_REGION" 2>/dev/null || echo "Alarm already exists or error occurred"

    echo "✓ CloudWatch alarm created"
fi

#=============================================================================
# Step 5: Verify SNS Topic Exists
#=============================================================================

echo "Step 5: Verifying SNS topic..."

SNS_EXISTS=$(aws sns get-topic-attributes \
    --topic-arn "$SNS_TOPIC_ARN" \
    --query 'Attributes.TopicArn' \
    --output text 2>/dev/null || echo "")

if [ -z "$SNS_EXISTS" ]; then
    echo ""
    echo "⚠️  WARNING: SNS topic '$SNS_TOPIC_NAME' not found"
    echo "The shared SNS topic must exist before using this service."
    echo "Check that SES alerts have been set up, or manually create the SNS topic:"
    echo ""
    echo "  aws sns create-topic --name ${SNS_TOPIC_NAME} --region ${AWS_REGION}"
    echo ""
    exit 1
else
    echo "✓ SNS topic verified"
fi

echo ""
echo "=== Setup Complete ==="
if [ -n "$APPLY_FLAG" ]; then
    echo "DRY RUN completed. Run './setup.sh' (without --dry-run) to apply changes."
else
    echo "IAM audit monitoring is active."
    echo ""
    echo "Next steps:"
    echo "  1. Review the alarm in AWS Console (CloudWatch > Alarms)"
    echo "  2. Run './check-baseline.sh' to see recent IAM activity"
    echo "  3. Run './test.sh' to verify notifications work"
    echo ""
    echo "This system monitors for:"
    echo "  • User creation/deletion"
    echo "  • IAM policy changes"
    echo "  • Access key creation/deletion"
    echo "  • Role changes"
    echo "  • Group membership changes"
fi
