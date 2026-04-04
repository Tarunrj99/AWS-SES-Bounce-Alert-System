#!/bin/bash
set -euo pipefail

#=============================================================================
# Check Billing Baseline — Shows current month costs and active budgets
# Author: Tarun Saini
# Date: 2026-04-05
#=============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
export AWS_PROFILE
export AWS_REGION

echo "=== AWS Billing Status ==="
echo ""

#=============================================================================
# Show Active Budgets
#=============================================================================

echo "Active Budgets:"
BUDGETS=$(aws budgets describe-budgets \
    --account-id "$(aws sts get-caller-identity --query Account --output text)" \
    --query 'Budgets[*].[BudgetName,BudgetLimit.Amount,TimeUnit]' \
    --output text 2>/dev/null || echo "")

if [ -z "$BUDGETS" ]; then
    echo "  (No budgets found)"
else
    echo "$BUDGETS" | while read -r NAME AMOUNT TIMEUNIT; do
        echo "  • $NAME: \$$AMOUNT ($TIMEUNIT)"
    done
fi

echo ""

#=============================================================================
# Show Current Month Cost Forecast
#=============================================================================

echo "Current Month Cost Forecast:"
TODAY=$(date +%Y-%m-%d)
MONTH_START=$(date -d "$(date +%Y-%m)-01" +%Y-%m-%d)

# Get cost forecast for the current month
FORECAST=$(aws ce get-cost-forecast \
    --time-period Start="$MONTH_START",End="$TODAY" \
    --metric BLENDED_COST \
    --granularity MONTHLY \
    --prediction-interval_confidence_level 95 \
    --query 'ForecastResultsByTime[0]' \
    --output json 2>/dev/null || echo '{}')

ESTIMATED=$(echo "$FORECAST" | jq -r '.MeanValue' 2>/dev/null || echo "N/A")
HIGH=$(echo "$FORECAST" | jq -r '.ForecastedMaxValue' 2>/dev/null || echo "N/A")

if [ "$ESTIMATED" != "N/A" ]; then
    printf "  Estimated (Mean):  \$%.2f\n" "$ESTIMATED"
    printf "  Estimated (95%% CI): \$%.2f\n" "$HIGH"
else
    echo "  (Cost forecast not available yet - wait 24 hours for billing data)"
fi

echo ""

#=============================================================================
# Show Cost Breakdown by Service (Last 7 Days)
#=============================================================================

echo "Service Cost Breakdown (Last 7 Days):"
WEEK_AGO=$(date -d "7 days ago" +%Y-%m-%d)
TODAY=$(date +%Y-%m-%d)

COSTS=$(aws ce get-cost-and-usage \
    --time-period Start="$WEEK_AGO",End="$TODAY" \
    --granularity DAILY \
    --metrics "BlendedCost" \
    --group-by Type=DIMENSION,Key=SERVICE \
    --query 'ResultsByTime[0].Groups[*].[Keys[0],Metrics.BlendedCost.Amount]' \
    --output text 2>/dev/null || echo "")

if [ -z "$COSTS" ]; then
    echo "  (No cost data available)"
else
    echo "$COSTS" | awk '{if ($2 > 0) printf "  %-40s \$%.2f\n", $1, $2}' | sort -k3 -rn | head -10
fi

echo ""

#=============================================================================
# Show Budget Recommendations
#=============================================================================

echo "Budget Recommendations:"
echo "  If not yet configured, set BILLING_BUDGET_AMOUNT in config/config.env to:"
echo "  • 110% of your monthly average (conservative)"
echo "  • 150% of your monthly peak (comfortable)"
echo "  • Set BILLING_THRESHOLDS to \"50,90,100\" for early warnings"
echo ""
echo "  Note: Billing data is delayed by up to 24 hours"
