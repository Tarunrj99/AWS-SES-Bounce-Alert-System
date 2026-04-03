#!/bin/bash
set -euo pipefail

#=============================================================================
# Teardown — Remove all SES bounce alert resources
#
# Edit the CONFIGURATION section to match your setup.
#=============================================================================

# ===================== CONFIGURATION — EDIT THESE =====================
REGION="us-east-1"
AWS_PROFILE="your-aws-profile"
# ======================================================================

export AWS_PROFILE
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
SNS_TOPIC_NAME="ses-bounce-alerts"
LAMBDA_FUNCTION_NAME="ses-bounce-to-slack"
LAMBDA_ROLE_NAME="ses-bounce-lambda-role"
CONFIG_SET_NAME="ses-bounce-tracking"
SNS_TOPIC_ARN="arn:aws:sns:${REGION}:${ACCOUNT_ID}:${SNS_TOPIC_NAME}"

echo "This will remove ALL SES bounce alert resources:"
echo "  - SNS Topic: $SNS_TOPIC_NAME"
echo "  - Lambda: $LAMBDA_FUNCTION_NAME"
echo "  - IAM Role: $LAMBDA_ROLE_NAME"
echo "  - SES Config Set: $CONFIG_SET_NAME"
echo "  - CloudWatch Alarms: ses-bounce-rate-*, ses-complaint-rate-*"
echo ""
read -p "Are you sure? (y/N): " CONFIRM
if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
    echo "Aborted."
    exit 0
fi

echo ""
echo "Removing resources ..."

# Remove event destination
echo "  Deleting SES event destination ..."
aws sesv2 delete-configuration-set-event-destination \
    --configuration-set-name "$CONFIG_SET_NAME" \
    --event-destination-name "bounce-to-sns" \
    --region "$REGION" 2>/dev/null || echo "    (not found)"

# Remove configuration set
echo "  Deleting SES configuration set ..."
aws sesv2 delete-configuration-set \
    --configuration-set-name "$CONFIG_SET_NAME" \
    --region "$REGION" 2>/dev/null || echo "    (not found)"

# Remove CloudWatch alarms
echo "  Deleting CloudWatch alarms ..."
aws cloudwatch delete-alarms \
    --alarm-names \
        "ses-bounce-rate-warning" \
        "ses-bounce-rate-critical" \
        "ses-complaint-rate-critical" \
    --region "$REGION" 2>/dev/null || echo "    (not found)"

# Remove Lambda
echo "  Deleting Lambda function ..."
aws lambda delete-function \
    --function-name "$LAMBDA_FUNCTION_NAME" \
    --region "$REGION" 2>/dev/null || echo "    (not found)"

# Remove IAM role
echo "  Deleting IAM role ..."
aws iam detach-role-policy \
    --role-name "$LAMBDA_ROLE_NAME" \
    --policy-arn "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole" 2>/dev/null || true
aws iam delete-role-policy \
    --role-name "$LAMBDA_ROLE_NAME" \
    --policy-name "ses-send-email" 2>/dev/null || true
aws iam delete-role \
    --role-name "$LAMBDA_ROLE_NAME" 2>/dev/null || echo "    (not found)"

# Remove SNS topic
echo "  Deleting SNS topic ..."
aws sns delete-topic \
    --topic-arn "$SNS_TOPIC_ARN" \
    --region "$REGION" 2>/dev/null || echo "    (not found)"

echo ""
echo "All resources removed."
