#!/bin/bash
set -euo pipefail

#=============================================================================
# Test SES Bounce Alert — sends a test email to AWS bounce simulator
#=============================================================================

REGION="us-east-1"
CONFIG_SET_NAME="ses-bounce-tracking"

if [ -z "${1:-}" ]; then
    echo "Usage: ./test-bounce.sh <your-verified-sender@domain.com>"
    echo ""
    echo "Sends a test email to AWS's bounce simulator to trigger the alert pipeline."
    echo "You should see a Slack alert within 1-2 minutes."
    exit 1
fi

SENDER="$1"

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
    --region "$REGION"

echo ""
echo "Test email sent!"
echo "Check Slack and email within 1-2 minutes for the bounce alert."
