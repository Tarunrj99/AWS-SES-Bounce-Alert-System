#!/bin/bash
set -euo pipefail

#=============================================================================
# Test SES Bounce Alert — sends a test email to AWS bounce simulator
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

SENDER="${1:-$EMAIL_SENDER}"

echo "Sending test bounce email ..."
echo "  From:    $SENDER"
echo "  To:      bounce@simulator.amazonses.com"
echo "  Config:  $CONFIG_SET_NAME"
echo ""

aws sesv2 send-email \
    --from-email-address "$SENDER" \
    --destination 'ToAddresses=bounce@simulator.amazonses.com' \
    --content 'Simple={Subject={Data="Bounce Test - SES Alert Verification"},Body={Text={Data="This email tests the SES bounce alert pipeline."}}}' \
    --configuration-set-name "$CONFIG_SET_NAME" \
    --region "$AWS_REGION"

echo ""
echo "Test email sent!"
echo "Check Slack and email within 1-2 minutes for the bounce alert."
