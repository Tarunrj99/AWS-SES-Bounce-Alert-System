#!/bin/bash
set -euo pipefail

#=============================================================================
# AWS Alert Automation — Shared Infrastructure Setup
#
# This script creates the shared resources needed for multi-service alert
# routing through a single Lambda function.
#
# Services supported: SES, EC2, RDS, Billing, IAM, VPC
#
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/../../config/config.env"
DRY_RUN=false

# Parse arguments
for arg in "$@"; do
    if [ "$arg" = "--dry-run" ]; then
        DRY_RUN=true
    fi
done

if [ ! -f "$CONFIG_FILE" ]; then
    echo "ERROR: config/config.env not found!"
    echo "Run: cp config/config.env.example config/config.env"
    echo "Then fill in your values."
    exit 1
fi
source "$CONFIG_FILE"

export AWS_PROFILE
REGION="$AWS_REGION"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

# Shared resource names (using default from config or custom names)
SHARED_SNS_TOPIC_NAME="${SHARED_SNS_TOPIC_NAME:-shared-alert-routing}"
SHARED_LAMBDA_FUNCTION_NAME="${SHARED_LAMBDA_FUNCTION_NAME:-shared-alert-router}"
SHARED_LAMBDA_ROLE_NAME="${SHARED_LAMBDA_ROLE_NAME:-shared-alert-lambda-role}"

echo "============================================"
if [ "$DRY_RUN" = true ]; then
    echo "  AWS Alert Automation (DRY RUN)"
else
    echo "  AWS Alert Automation — Shared Setup"
fi
echo "  Account: $ACCOUNT_ID | Region: $REGION"
echo "============================================"
echo ""

DRY_RUN_PREFIX=""
if [ "$DRY_RUN" = true ]; then
    DRY_RUN_PREFIX="[DRY RUN] Would execute: "
fi

#-----------------------------------------------------------------------------
# Step 1: Create SNS Topic
#-----------------------------------------------------------------------------
echo "[1/6] Creating SNS Topic: $SHARED_SNS_TOPIC_NAME ..."

if [ "$DRY_RUN" = true ]; then
    echo "  ${DRY_RUN_PREFIX}aws sns create-topic --name $SHARED_SNS_TOPIC_NAME --region $REGION"
    SHARED_SNS_TOPIC_ARN="arn:aws:sns:${REGION}:${ACCOUNT_ID}:${SHARED_SNS_TOPIC_NAME}"
else
    SHARED_SNS_TOPIC_ARN=$(aws sns create-topic \
        --name "$SHARED_SNS_TOPIC_NAME" \
        --region "$REGION" \
        --query 'TopicArn' \
        --output text)
fi

echo "  Topic ARN: $SHARED_SNS_TOPIC_ARN"
echo ""

#-----------------------------------------------------------------------------
# Step 2: Create IAM Role for Lambda
#-----------------------------------------------------------------------------
echo "[2/6] Creating IAM Role: $SHARED_LAMBDA_ROLE_NAME ..."

ASSUME_ROLE_POLICY='{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "lambda.amazonaws.com"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}'

if [ "$DRY_RUN" = true ]; then
    echo "  ${DRY_RUN_PREFIX}Check/create IAM role"
else
    if aws iam get-role --role-name "$SHARED_LAMBDA_ROLE_NAME" 2>/dev/null; then
        echo "  Role already exists, skipping creation."
    else
        aws iam create-role \
            --role-name "$SHARED_LAMBDA_ROLE_NAME" \
            --assume-role-policy-document "$ASSUME_ROLE_POLICY" \
            --description "Lambda role for shared alert routing to Slack and email" \
            --output text > /dev/null
        echo "  Role created."
    fi

    # Attach CloudWatch Logs permission
    aws iam attach-role-policy \
        --role-name "$SHARED_LAMBDA_ROLE_NAME" \
        --policy-arn "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"

    # Add SES send permission (for formatted email alerts)
    aws iam put-role-policy \
        --role-name "$SHARED_LAMBDA_ROLE_NAME" \
        --policy-name "ses-send-email" \
        --policy-document '{
            "Version": "2012-10-17",
            "Statement": [{
                "Effect": "Allow",
                "Action": ["ses:SendEmail", "ses:SendRawEmail"],
                "Resource": "*"
            }]
        }'
fi

SHARED_LAMBDA_ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${SHARED_LAMBDA_ROLE_NAME}"
echo "  Role ARN: $SHARED_LAMBDA_ROLE_ARN"
echo ""

#-----------------------------------------------------------------------------
# Step 3: Package and Create Lambda Function
#-----------------------------------------------------------------------------
echo "[3/6] Creating Lambda Function: $SHARED_LAMBDA_FUNCTION_NAME ..."

LAMBDA_DIR="$SCRIPT_DIR/../lambda"

if [ "$DRY_RUN" = false ]; then
    cd "$LAMBDA_DIR"
    zip -j lambda_function.zip lambda_function.py > /dev/null 2>&1

    echo "  Waiting 10s for IAM role propagation ..."
    sleep 10

    if aws lambda get-function --function-name "$SHARED_LAMBDA_FUNCTION_NAME" --region "$REGION" 2>/dev/null; then
        echo "  Function exists, updating code ..."
        aws lambda update-function-code \
            --function-name "$SHARED_LAMBDA_FUNCTION_NAME" \
            --zip-file fileb://lambda_function.zip \
            --region "$REGION" \
            --output text > /dev/null

        aws lambda wait function-updated --function-name "$SHARED_LAMBDA_FUNCTION_NAME" --region "$REGION"
    else
        aws lambda create-function \
            --function-name "$SHARED_LAMBDA_FUNCTION_NAME" \
            --runtime python3.12 \
            --handler lambda_function.lambda_handler \
            --role "$SHARED_LAMBDA_ROLE_ARN" \
            --zip-file fileb://lambda_function.zip \
            --timeout 30 \
            --memory-size 128 \
            --region "$REGION" \
            --output text > /dev/null
        echo "  Function created."
    fi

    rm -f lambda_function.zip
else
    echo "  ${DRY_RUN_PREFIX}Package and deploy Lambda function"
fi

SHARED_LAMBDA_ARN="arn:aws:lambda:${REGION}:${ACCOUNT_ID}:function:${SHARED_LAMBDA_FUNCTION_NAME}"
echo "  Lambda ARN: $SHARED_LAMBDA_ARN"
echo ""

#-----------------------------------------------------------------------------
# Step 4: Deploy Environment Variables
#-----------------------------------------------------------------------------
echo "[4/6] Deploying per-service environment variables ..."

ENV_VARS="{\"SLACK_WEBHOOK_URL\":\"${SLACK_WEBHOOK_URL:-}\",\"ALERT_EMAILS\":\"${ALERT_EMAILS:-}\",\"EMAIL_SENDER\":\"${EMAIL_SENDER:-no-reply@yourdomain.com}\"}"

# Add service-specific overrides if set
if [ -n "${SES_SLACK_WEBHOOK_URL:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$SES_SLACK_WEBHOOK_URL" '.SES_SLACK_WEBHOOK_URL = $v')
fi
if [ -n "${SES_ALERT_EMAILS:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$SES_ALERT_EMAILS" '.SES_ALERT_EMAILS = $v')
fi
if [ -n "${EC2_SLACK_WEBHOOK_URL:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$EC2_SLACK_WEBHOOK_URL" '.EC2_SLACK_WEBHOOK_URL = $v')
fi
if [ -n "${EC2_ALERT_EMAILS:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$EC2_ALERT_EMAILS" '.EC2_ALERT_EMAILS = $v')
fi
if [ -n "${RDS_SLACK_WEBHOOK_URL:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$RDS_SLACK_WEBHOOK_URL" '.RDS_SLACK_WEBHOOK_URL = $v')
fi
if [ -n "${RDS_ALERT_EMAILS:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$RDS_ALERT_EMAILS" '.RDS_ALERT_EMAILS = $v')
fi
if [ -n "${BILLING_SLACK_WEBHOOK_URL:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$BILLING_SLACK_WEBHOOK_URL" '.BILLING_SLACK_WEBHOOK_URL = $v')
fi
if [ -n "${BILLING_ALERT_EMAILS:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$BILLING_ALERT_EMAILS" '.BILLING_ALERT_EMAILS = $v')
fi
if [ -n "${IAM_SLACK_WEBHOOK_URL:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$IAM_SLACK_WEBHOOK_URL" '.IAM_SLACK_WEBHOOK_URL = $v')
fi
if [ -n "${IAM_ALERT_EMAILS:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$IAM_ALERT_EMAILS" '.IAM_ALERT_EMAILS = $v')
fi
if [ -n "${VPC_SLACK_WEBHOOK_URL:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$VPC_SLACK_WEBHOOK_URL" '.VPC_SLACK_WEBHOOK_URL = $v')
fi
if [ -n "${VPC_ALERT_EMAILS:-}" ]; then
    ENV_VARS=$(echo "$ENV_VARS" | jq --arg v "$VPC_ALERT_EMAILS" '.VPC_ALERT_EMAILS = $v')
fi

if [ "$DRY_RUN" = true ]; then
    echo "  ${DRY_RUN_PREFIX}aws lambda update-function-configuration --function-name $SHARED_LAMBDA_FUNCTION_NAME --environment Variables='$ENV_VARS' --region $REGION"
else
    # Only update if Lambda exists
    if aws lambda get-function --function-name "$SHARED_LAMBDA_FUNCTION_NAME" --region "$REGION" 2>/dev/null; then
        aws lambda update-function-configuration \
            --function-name "$SHARED_LAMBDA_FUNCTION_NAME" \
            --environment "Variables=$ENV_VARS" \
            --region "$REGION" \
            --output text > /dev/null
    fi
fi

echo "  Environment variables deployed."
echo ""

#-----------------------------------------------------------------------------
# Step 5: Allow SNS to invoke Lambda
#-----------------------------------------------------------------------------
echo "[5/6] Adding SNS invoke permission ..."

if [ "$DRY_RUN" = true ]; then
    echo "  ${DRY_RUN_PREFIX}aws lambda add-permission --function-name $SHARED_LAMBDA_FUNCTION_NAME --statement-id sns-alert-invoke --action lambda:InvokeFunction --principal sns.amazonaws.com --source-arn $SHARED_SNS_TOPIC_ARN --region $REGION"
else
    aws lambda add-permission \
        --function-name "$SHARED_LAMBDA_FUNCTION_NAME" \
        --statement-id "sns-alert-invoke" \
        --action "lambda:InvokeFunction" \
        --principal "sns.amazonaws.com" \
        --source-arn "$SHARED_SNS_TOPIC_ARN" \
        --region "$REGION" \
        --output text > /dev/null 2>&1 || echo "  Permission already exists."
fi

echo "  Done."
echo ""

#-----------------------------------------------------------------------------
# Step 6: Subscribe Lambda to SNS Topic
#-----------------------------------------------------------------------------
echo "[6/6] Subscribing Lambda to SNS ..."

if [ "$DRY_RUN" = true ]; then
    echo "  ${DRY_RUN_PREFIX}aws sns subscribe --topic-arn $SHARED_SNS_TOPIC_ARN --protocol lambda --notification-endpoint $SHARED_LAMBDA_ARN --region $REGION"
else
    # Check if already subscribed
    EXISTING_SUB=$(aws sns list-subscriptions-by-topic \
        --topic-arn "$SHARED_SNS_TOPIC_ARN" \
        --region "$REGION" \
        --query "Subscriptions[?Endpoint=='$SHARED_LAMBDA_ARN'].SubscriptionArn" \
        --output text 2>/dev/null || echo "")

    if [ -z "$EXISTING_SUB" ] || [ "$EXISTING_SUB" = "None" ]; then
        aws sns subscribe \
            --topic-arn "$SHARED_SNS_TOPIC_ARN" \
            --protocol lambda \
            --notification-endpoint "$SHARED_LAMBDA_ARN" \
            --region "$REGION" \
            --output text > /dev/null
        echo "  Subscription created."
    else
        echo "  Already subscribed."
    fi
fi

echo "  Done."
echo ""

if [ "$DRY_RUN" = true ]; then
    echo "============================================"
    echo "  Dry Run Complete"
    echo "============================================"
else
    echo "============================================"
    echo "  Setup Complete!"
    echo "============================================"
fi

echo ""
echo "Shared Resources:"
echo "  SNS Topic:       $SHARED_SNS_TOPIC_ARN"
echo "  Lambda Function: $SHARED_LAMBDA_ARN"
echo "  IAM Role:        $SHARED_LAMBDA_ROLE_ARN"
echo ""

if [ "$DRY_RUN" = false ]; then
    echo "Next steps:"
    echo "  1. Configure per-service alert routing:"
    echo "     - Add service-specific env vars to config/config.env"
    echo "     - Examples: SES_SLACK_WEBHOOK_URL, EC2_ALERT_EMAILS, etc."
    echo "     - Rerun this script to deploy"
    echo ""
    echo "  2. For each service (SES, EC2, RDS, etc.), configure:"
    echo "     - SNS topic subscriptions"
    echo "     - EventBridge rules (for CloudWatch alarms)"
    echo "     - Service-specific configuration"
    echo ""
    echo "  3. Test alert routing:"
    echo "     - Publish test message to SNS topic"
    echo "     - Check CloudWatch Logs for Lambda execution"
    echo ""
fi
