#!/bin/bash
set -euo pipefail

#=============================================================================
# SES Bounce Alert Setup — Email + Slack Notifications
#
# This script creates all AWS resources needed for SES bounce monitoring.
# Edit the configuration section below before running.
#=============================================================================

# ===================== CONFIGURATION — EDIT THESE =====================
REGION="us-east-1"
AWS_PROFILE="your-aws-profile"                  # Your AWS CLI profile name
SLACK_WEBHOOK_URL="https://hooks.slack.com/services/YOUR/WEBHOOK/URL"
ALERT_EMAILS=("alert1@yourdomain.com" "alert2@yourdomain.com")
EMAIL_SENDER="no-reply@yourdomain.com"          # Must be a verified SES identity
# ======================================================================

export AWS_PROFILE
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
SNS_TOPIC_NAME="ses-bounce-alerts"
LAMBDA_FUNCTION_NAME="ses-bounce-to-slack"
LAMBDA_ROLE_NAME="ses-bounce-lambda-role"
CONFIG_SET_NAME="ses-bounce-tracking"

echo "============================================"
echo "  SES Bounce Alert Setup"
echo "  Account: $ACCOUNT_ID | Region: $REGION"
echo "============================================"
echo ""

#-----------------------------------------------------------------------------
# Step 1: Create SNS Topic
#-----------------------------------------------------------------------------
echo "[1/7] Creating SNS Topic: $SNS_TOPIC_NAME ..."

SNS_TOPIC_ARN=$(aws sns create-topic \
    --name "$SNS_TOPIC_NAME" \
    --region "$REGION" \
    --query 'TopicArn' \
    --output text)

echo "  Topic ARN: $SNS_TOPIC_ARN"
echo ""

#-----------------------------------------------------------------------------
# Step 2: Create IAM Role for Lambda
#-----------------------------------------------------------------------------
echo "[2/7] Creating IAM Role: $LAMBDA_ROLE_NAME ..."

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

if aws iam get-role --role-name "$LAMBDA_ROLE_NAME" 2>/dev/null; then
    echo "  Role already exists, skipping."
else
    aws iam create-role \
        --role-name "$LAMBDA_ROLE_NAME" \
        --assume-role-policy-document "$ASSUME_ROLE_POLICY" \
        --description "Lambda role for SES bounce to Slack notifications" \
        --output text > /dev/null
    echo "  Role created."
fi

# Attach CloudWatch Logs permission
aws iam attach-role-policy \
    --role-name "$LAMBDA_ROLE_NAME" \
    --policy-arn "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"

# Add SES send permission (for formatted email alerts)
aws iam put-role-policy \
    --role-name "$LAMBDA_ROLE_NAME" \
    --policy-name "ses-send-email" \
    --policy-document '{
        "Version": "2012-10-17",
        "Statement": [{
            "Effect": "Allow",
            "Action": ["ses:SendEmail", "ses:SendRawEmail"],
            "Resource": "*"
        }]
    }'

LAMBDA_ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${LAMBDA_ROLE_NAME}"
echo "  Role ARN: $LAMBDA_ROLE_ARN"
echo ""

#-----------------------------------------------------------------------------
# Step 3: Package and Create Lambda Function
#-----------------------------------------------------------------------------
echo "[3/7] Creating Lambda Function: $LAMBDA_FUNCTION_NAME ..."

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

zip -j lambda_function.zip lambda_function.py > /dev/null 2>&1

echo "  Waiting 10s for IAM role propagation ..."
sleep 10

ALERT_EMAILS_CSV=$(IFS=,; echo "${ALERT_EMAILS[*]}")

if aws lambda get-function --function-name "$LAMBDA_FUNCTION_NAME" --region "$REGION" 2>/dev/null; then
    echo "  Function exists, updating ..."
    aws lambda update-function-code \
        --function-name "$LAMBDA_FUNCTION_NAME" \
        --zip-file fileb://lambda_function.zip \
        --region "$REGION" \
        --output text > /dev/null

    aws lambda wait function-updated --function-name "$LAMBDA_FUNCTION_NAME" --region "$REGION"

    aws lambda update-function-configuration \
        --function-name "$LAMBDA_FUNCTION_NAME" \
        --environment "Variables={SLACK_WEBHOOK_URL=$SLACK_WEBHOOK_URL,ALERT_EMAILS=$ALERT_EMAILS_CSV,EMAIL_SENDER=$EMAIL_SENDER}" \
        --region "$REGION" \
        --output text > /dev/null
else
    aws lambda create-function \
        --function-name "$LAMBDA_FUNCTION_NAME" \
        --runtime python3.12 \
        --handler lambda_function.lambda_handler \
        --role "$LAMBDA_ROLE_ARN" \
        --zip-file fileb://lambda_function.zip \
        --timeout 30 \
        --memory-size 128 \
        --environment "Variables={SLACK_WEBHOOK_URL=$SLACK_WEBHOOK_URL,ALERT_EMAILS=$ALERT_EMAILS_CSV,EMAIL_SENDER=$EMAIL_SENDER}" \
        --region "$REGION" \
        --output text > /dev/null
fi

LAMBDA_ARN="arn:aws:lambda:${REGION}:${ACCOUNT_ID}:function:${LAMBDA_FUNCTION_NAME}"
echo "  Lambda ARN: $LAMBDA_ARN"

rm -f lambda_function.zip
echo ""

#-----------------------------------------------------------------------------
# Step 4: Allow SNS to invoke Lambda
#-----------------------------------------------------------------------------
echo "[4/7] Adding SNS invoke permission ..."

aws lambda add-permission \
    --function-name "$LAMBDA_FUNCTION_NAME" \
    --statement-id "sns-bounce-invoke" \
    --action "lambda:InvokeFunction" \
    --principal "sns.amazonaws.com" \
    --source-arn "$SNS_TOPIC_ARN" \
    --region "$REGION" \
    --output text > /dev/null 2>&1 || echo "  Permission already exists."

echo "  Done."
echo ""

#-----------------------------------------------------------------------------
# Step 5: Subscribe Lambda to SNS Topic
#-----------------------------------------------------------------------------
echo "[5/7] Subscribing Lambda to SNS ..."

aws sns subscribe \
    --topic-arn "$SNS_TOPIC_ARN" \
    --protocol lambda \
    --notification-endpoint "$LAMBDA_ARN" \
    --region "$REGION" \
    --output text > /dev/null

echo "  Done."
echo ""

#-----------------------------------------------------------------------------
# Step 6: Create SES Configuration Set
#-----------------------------------------------------------------------------
echo "[6/7] Creating SES Configuration Set: $CONFIG_SET_NAME ..."

if aws sesv2 get-configuration-set --configuration-set-name "$CONFIG_SET_NAME" --region "$REGION" 2>/dev/null; then
    echo "  Already exists."
else
    aws sesv2 create-configuration-set \
        --configuration-set-name "$CONFIG_SET_NAME" \
        --region "$REGION" \
        --output text > /dev/null
    echo "  Created."
fi

echo ""

#-----------------------------------------------------------------------------
# Step 7: Create Event Destination (BOUNCE only)
#-----------------------------------------------------------------------------
echo "[7/7] Creating bounce event destination ..."

if aws sesv2 get-configuration-set-event-destinations \
    --configuration-set-name "$CONFIG_SET_NAME" \
    --region "$REGION" \
    --query "EventDestinations[?Name=='bounce-to-sns']" \
    --output text 2>/dev/null | grep -q "bounce-to-sns"; then
    echo "  Already exists."
else
    aws sesv2 create-configuration-set-event-destination \
        --configuration-set-name "$CONFIG_SET_NAME" \
        --event-destination-name "bounce-to-sns" \
        --event-destination '{
            "Enabled": true,
            "MatchingEventTypes": ["BOUNCE"],
            "SnsDestination": {
                "TopicArn": "'"$SNS_TOPIC_ARN"'"
            }
        }' \
        --region "$REGION" \
        --output text > /dev/null
    echo "  Created (BOUNCE events -> SNS)."
fi

echo ""
echo "============================================"
echo "  Setup Complete!"
echo "============================================"
echo ""
echo "Resources created:"
echo "  SNS Topic:       $SNS_TOPIC_ARN"
echo "  Lambda Function: $LAMBDA_ARN"
echo "  IAM Role:        $LAMBDA_ROLE_ARN"
echo "  SES Config Set:  $CONFIG_SET_NAME"
echo ""
echo "Next steps:"
echo "  1. Attach config set to your SES identities:"
echo "     aws sesv2 put-email-identity-configuration-set-attributes \\"
echo "         --email-identity YOUR_DOMAIN \\"
echo "         --configuration-set-name $CONFIG_SET_NAME \\"
echo "         --region $REGION"
echo ""
echo "  2. Set up rate alarms:"
echo "     ./setup-bounce-rate-alarms.sh"
echo ""
echo "  3. Test:"
echo "     ./test-bounce.sh your-verified-sender@yourdomain.com"
echo ""
