#!/bin/bash
set -euo pipefail

#=============================================================================
# AWS Alert Automation — Shared Infrastructure Teardown
#
# This script removes all shared resources created by setup.sh.
# Includes confirmation prompt (or --force flag to skip).
#
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG_FILE="$SCRIPT_DIR/../../config/config.env"
DRY_RUN=false
FORCE=false

# Parse arguments
for arg in "$@"; do
    if [ "$arg" = "--dry-run" ]; then
        DRY_RUN=true
    elif [ "$arg" = "--force" ]; then
        FORCE=true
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

# Shared resource names (must match setup.sh)
SHARED_SNS_TOPIC_NAME="${SHARED_SNS_TOPIC_NAME:-shared-alert-routing}"
SHARED_LAMBDA_FUNCTION_NAME="${SHARED_LAMBDA_FUNCTION_NAME:-shared-alert-router}"
SHARED_LAMBDA_ROLE_NAME="${SHARED_LAMBDA_ROLE_NAME:-shared-alert-lambda-role}"

echo "============================================"
if [ "$DRY_RUN" = true ]; then
    echo "  AWS Alert Automation (DRY RUN TEARDOWN)"
else
    echo "  AWS Alert Automation — Shared Teardown"
fi
echo "  Account: $ACCOUNT_ID | Region: $REGION"
echo "============================================"
echo ""

# Confirmation unless --force
if [ "$FORCE" = false ] && [ "$DRY_RUN" = false ]; then
    echo "WARNING: This will delete the following shared resources:"
    echo "  - SNS Topic:       $SHARED_SNS_TOPIC_NAME"
    echo "  - Lambda Function: $SHARED_LAMBDA_FUNCTION_NAME"
    echo "  - IAM Role:        $SHARED_LAMBDA_ROLE_NAME"
    echo ""
    echo "This action CANNOT be undone."
    echo ""
    read -p "Are you sure? Type 'yes' to confirm: " confirm
    if [ "$confirm" != "yes" ]; then
        echo "Cancelled."
        exit 0
    fi
fi

echo ""

DRY_RUN_PREFIX=""
if [ "$DRY_RUN" = true ]; then
    DRY_RUN_PREFIX="[DRY RUN] Would execute: "
fi

#-----------------------------------------------------------------------------
# Step 1: Remove Lambda subscriptions from SNS topic
#-----------------------------------------------------------------------------
echo "[1/4] Removing Lambda subscriptions from SNS ..."

SHARED_SNS_TOPIC_ARN="arn:aws:sns:${REGION}:${ACCOUNT_ID}:${SHARED_SNS_TOPIC_NAME}"

if [ "$DRY_RUN" = true ]; then
    echo "  ${DRY_RUN_PREFIX}Unsubscribe Lambda from SNS topic"
else
    # Get all subscriptions for this topic
    SUBSCRIPTIONS=$(aws sns list-subscriptions-by-topic \
        --topic-arn "$SHARED_SNS_TOPIC_ARN" \
        --region "$REGION" \
        --query "Subscriptions[].SubscriptionArn" \
        --output text 2>/dev/null || echo "")

    if [ -n "$SUBSCRIPTIONS" ] && [ "$SUBSCRIPTIONS" != "None" ]; then
        for sub in $SUBSCRIPTIONS; do
            if [ "$sub" != "PendingConfirmation" ]; then
                aws sns unsubscribe \
                    --subscription-arn "$sub" \
                    --region "$REGION" \
                    --output text > /dev/null 2>&1 || true
            fi
        done
        echo "  Subscriptions removed."
    else
        echo "  No subscriptions found."
    fi
fi

echo ""

#-----------------------------------------------------------------------------
# Step 2: Delete Lambda Function
#-----------------------------------------------------------------------------
echo "[2/4] Deleting Lambda Function: $SHARED_LAMBDA_FUNCTION_NAME ..."

if [ "$DRY_RUN" = true ]; then
    echo "  ${DRY_RUN_PREFIX}aws lambda delete-function --function-name $SHARED_LAMBDA_FUNCTION_NAME --region $REGION"
else
    if aws lambda get-function --function-name "$SHARED_LAMBDA_FUNCTION_NAME" --region "$REGION" 2>/dev/null; then
        aws lambda delete-function \
            --function-name "$SHARED_LAMBDA_FUNCTION_NAME" \
            --region "$REGION" \
            --output text > /dev/null
        echo "  Function deleted."
    else
        echo "  Function not found (already deleted)."
    fi
fi

echo ""

#-----------------------------------------------------------------------------
# Step 3: Delete SNS Topic
#-----------------------------------------------------------------------------
echo "[3/4] Deleting SNS Topic: $SHARED_SNS_TOPIC_NAME ..."

if [ "$DRY_RUN" = true ]; then
    echo "  ${DRY_RUN_PREFIX}aws sns delete-topic --topic-arn $SHARED_SNS_TOPIC_ARN --region $REGION"
else
    if aws sns get-topic-attributes --topic-arn "$SHARED_SNS_TOPIC_ARN" --region "$REGION" 2>/dev/null; then
        aws sns delete-topic \
            --topic-arn "$SHARED_SNS_TOPIC_ARN" \
            --region "$REGION" \
            --output text > /dev/null
        echo "  Topic deleted."
    else
        echo "  Topic not found (already deleted)."
    fi
fi

echo ""

#-----------------------------------------------------------------------------
# Step 4: Delete IAM Role and Policies
#-----------------------------------------------------------------------------
echo "[4/4] Deleting IAM Role: $SHARED_LAMBDA_ROLE_NAME ..."

if [ "$DRY_RUN" = true ]; then
    echo "  ${DRY_RUN_PREFIX}Detach managed policy and delete inline policies"
    echo "  ${DRY_RUN_PREFIX}aws iam delete-role --role-name $SHARED_LAMBDA_ROLE_NAME"
else
    if aws iam get-role --role-name "$SHARED_LAMBDA_ROLE_NAME" 2>/dev/null; then
        # Detach managed policy
        aws iam detach-role-policy \
            --role-name "$SHARED_LAMBDA_ROLE_NAME" \
            --policy-arn "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole" \
            --output text > /dev/null 2>&1 || true

        # Delete inline policies
        INLINE_POLICIES=$(aws iam list-role-policies \
            --role-name "$SHARED_LAMBDA_ROLE_NAME" \
            --query "PolicyNames[]" \
            --output text 2>/dev/null || echo "")

        if [ -n "$INLINE_POLICIES" ] && [ "$INLINE_POLICIES" != "None" ]; then
            for policy in $INLINE_POLICIES; do
                aws iam delete-role-policy \
                    --role-name "$SHARED_LAMBDA_ROLE_NAME" \
                    --policy-name "$policy" \
                    --output text > /dev/null 2>&1 || true
            done
        fi

        # Delete the role
        aws iam delete-role \
            --role-name "$SHARED_LAMBDA_ROLE_NAME" \
            --output text > /dev/null
        echo "  Role deleted."
    else
        echo "  Role not found (already deleted)."
    fi
fi

echo ""

if [ "$DRY_RUN" = true ]; then
    echo "============================================"
    echo "  Dry Run Complete"
    echo "============================================"
else
    echo "============================================"
    echo "  Teardown Complete!"
    echo "============================================"
fi

echo ""
echo "Deleted Resources:"
echo "  SNS Topic:       $SHARED_SNS_TOPIC_ARN"
echo "  Lambda Function: $SHARED_LAMBDA_FUNCTION_NAME"
echo "  IAM Role:        $SHARED_LAMBDA_ROLE_NAME"
echo ""

if [ "$DRY_RUN" = false ]; then
    echo "The shared alert routing infrastructure has been removed."
    echo "Service-specific resources (Config Sets, alarms, etc.) were NOT deleted."
    echo ""
fi
