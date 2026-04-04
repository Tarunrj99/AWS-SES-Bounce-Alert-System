# AWS Alert Automation — Shared Infrastructure

This directory contains the shared infrastructure for routing alerts from multiple AWS services (SES, EC2, RDS, Billing, IAM, VPC) through a single SNS topic and Lambda function to Slack and email.

## Overview

The shared infrastructure implements a **centralized alert routing system** where:

1. All service alerts are published to a single **SNS topic** (`shared-alert-routing`)
2. A **single Lambda function** (`shared-alert-router`) subscribes to the topic and routes alerts
3. Per-service webhooks and email addresses are configured via **environment variables**
4. The Lambda function detects the service from the event structure and formats/sends alerts accordingly

This approach provides:
- **Cost efficiency**: One Lambda function instead of one per service
- **Consistency**: Unified formatting and routing logic
- **Flexibility**: Per-service notification destinations
- **Simplicity**: Single configuration point for all services

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    AWS Services                                  │
├────────────────────┬────────────────┬────────────────┬───────────┤
│  SES (bounces)     │  EC2 (alarms)  │  RDS (alarms)  │  Billing  │
│  IAM (CloudTrail)  │  VPC (alarms)  │                │           │
└────────────────────┴────────────────┴────────────────┴───────────┘
          ↓                    ↓                    ↓
┌─────────────────────────────────────────────────────────────────┐
│                      SNS Topic                                    │
│            shared-alert-routing (us-east-1)                      │
└─────────────────────────────────────────────────────────────────┘
          ↓
┌─────────────────────────────────────────────────────────────────┐
│                 Shared Lambda Function                            │
│            shared-alert-router (python3.12)                      │
│                                                                   │
│  • Detects service from event structure                          │
│  • Loads per-service Slack webhook and email addresses           │
│  • Formats alerts (SES bounce, generic CloudWatch, Budget, etc.) │
│  • Routes to Slack and/or email                                  │
└─────────────────────────────────────────────────────────────────┘
         ↙                                          ↘
┌──────────────────────────┐          ┌──────────────────────────┐
│      Slack Channels      │          │     Email Recipients     │
│  (per-service webhooks)  │          │  (per-service addresses) │
│                          │          │                          │
│ - #ses-alerts            │          │ - ops@company.com        │
│ - #ec2-alerts            │          │ - storage-team@company   │
│ - #rds-alerts            │          │ - finance-team@company   │
│ - #billing-alerts        │          │                          │
└──────────────────────────┘          └──────────────────────────┘
```

## Default Architecture: Single Shared Function

This system uses a **single shared Lambda function** that routes alerts from all services. This is the default and recommended approach for most organizations because it:

- Reduces operational complexity
- Lowers Lambda execution costs
- Centralizes alert formatting logic
- Allows easy per-service customization via environment variables

**Alternative:** For organizations that want separate Lambda functions per service with different runtime versions, memory allocation, or execution logic, see [Alternative Architectures](#alternative-architectures) below.

## Resources Created

### SNS Topic
- **Name**: `shared-alert-routing`
- **Purpose**: Central hub for all service alerts
- **Subscriptions**: Single Lambda function

### Lambda Function
- **Name**: `shared-alert-router`
- **Runtime**: Python 3.12
- **Memory**: 128 MB
- **Timeout**: 30 seconds
- **Handler**: `lambda_function.lambda_handler`

### IAM Role
- **Name**: `shared-alert-lambda-role`
- **Permissions**:
  - CloudWatch Logs (for Lambda execution)
  - SES Send Email (for formatted email alerts)

## Per-Service Notification Routing

The Lambda function automatically detects the service from the event and routes to the appropriate Slack webhook and email list. Service-specific configuration uses environment variables.

### Environment Variable Naming

For each service, you can override the global defaults with service-specific configuration:

| Service | Slack Webhook Env Var | Email List Env Var |
|---------|----------------------|-------------------|
| SES | `SES_SLACK_WEBHOOK_URL` | `SES_ALERT_EMAILS` |
| EC2 | `EC2_SLACK_WEBHOOK_URL` | `EC2_ALERT_EMAILS` |
| RDS | `RDS_SLACK_WEBHOOK_URL` | `RDS_ALERT_EMAILS` |
| Billing | `BILLING_SLACK_WEBHOOK_URL` | `BILLING_ALERT_EMAILS` |
| IAM | `IAM_SLACK_WEBHOOK_URL` | `IAM_ALERT_EMAILS` |
| VPC | `VPC_SLACK_WEBHOOK_URL` | `VPC_ALERT_EMAILS` |

### Example Configuration

In `config/config.env`:

```bash
# Global defaults (used if service-specific not set)
SLACK_WEBHOOK_URL="https://hooks.slack.com/services/YOUR/WEBHOOK/URL"
ALERT_EMAILS="ops@company.com,devops@company.com"

# Service-specific overrides (optional)
SES_SLACK_WEBHOOK_URL="https://hooks.slack.com/services/SES/WEBHOOK/URL"
SES_ALERT_EMAILS="email-team@company.com,ops@company.com"

EC2_SLACK_WEBHOOK_URL="https://hooks.slack.com/services/EC2/WEBHOOK/URL"
EC2_ALERT_EMAILS="ops@company.com"

RDS_SLACK_WEBHOOK_URL="https://hooks.slack.com/services/RDS/WEBHOOK/URL"
RDS_ALERT_EMAILS="storage-team@company.com"

BILLING_SLACK_WEBHOOK_URL="https://hooks.slack.com/services/BILLING/WEBHOOK/URL"
BILLING_ALERT_EMAILS="finance@company.com,ops@company.com"
```

### Service Detection Logic

The Lambda function detects services using this priority:

1. **Explicit SNS message attribute** (if `service` attribute is set)
2. **Event structure**:
   - SES bounce events: `notificationType == "Bounce"` or `eventType == "Bounce"`
   - CloudWatch alarms: has `AlarmName` key
   - Billing alerts: has `budgetName` key
   - CloudTrail events: has `detail-type` containing "AWS API Call"
   - SNS generic events: looks for service tag in message attributes
3. **Alarm name pattern matching** (for CloudWatch alarms):
   - Contains "ec2" or "instance" → EC2
   - Contains "rds", "database", or "db-" → RDS
   - Contains "vpc", "network", or "nat" → VPC
   - Contains "ses", "bounce", or "complaint" → SES
   - Otherwise → generic alarm

## Supported Alert Types

### SES (Email Service)
- **Bounce events**: Individual email bounces (Slack only to prevent alert fatigue)
- **Rate alarms**: Bounce/complaint rate thresholds (Slack + Email)
- **Formatting**: Rich details on bounce reason, recipient, diagnostic codes

### EC2 (Compute Instances)
- **CloudWatch alarms**: CPU, status checks, disk, network metrics
- **Formatting**: Service-aware with EC2-specific context
- **Custom routing**: Route EC2 alerts to ops team via `EC2_ALERT_EMAILS`

### RDS (Database Service)
- **CloudWatch alarms**: CPU, storage, connections, replication lag
- **Formatting**: Service-aware with RDS-specific context
- **Custom routing**: Route RDS alerts to database team via `RDS_ALERT_EMAILS`

### Billing (Cost Management)
- **AWS Budget alerts**: Forecasted or actual spending thresholds
- **Formatting**: Budget-specific with current spend and threshold info
- **Custom routing**: Route billing alerts to finance team via `BILLING_ALERT_EMAILS`

### IAM (Access & Security)
- **CloudTrail events**: API calls, configuration changes, permission modifications
- **Formatting**: Audit-focused with caller identity and action details
- **Custom routing**: Route security alerts to security team via `IAM_ALERT_EMAILS`

### VPC (Network)
- **CloudWatch alarms**: NAT gateway metrics, VPN connections, network ACLs
- **Formatting**: Service-aware with network-specific context
- **Custom routing**: Route network alerts to network team via `VPC_ALERT_EMAILS`

## Setup

### Prerequisites
- AWS CLI configured with appropriate credentials
- `jq` installed (for JSON processing in setup scripts)
- Verified SES email addresses (for sending alerts)
- Slack workspace with admin access (to create webhooks)

### Installation Steps

1. **Create config file**:
   ```bash
   cp config/config.env.example config/config.env
   ```

2. **Fill in required values**:
   ```bash
   # Edit config/config.env with your:
   # - AWS_PROFILE and AWS_REGION
   # - SLACK_WEBHOOK_URL (create at https://api.slack.com/apps)
   # - ALERT_EMAILS (verified in SES)
   # - EMAIL_SENDER (verified in SES)
   # - Optional: Service-specific overrides
   ```

3. **Deploy shared infrastructure**:
   ```bash
   ./shared/scripts/setup.sh
   ```

4. **Verify deployment**:
   ```bash
   # Check Lambda function
   aws lambda list-functions --region us-east-1 --query 'Functions[?FunctionName==`shared-alert-router`]'

   # Check SNS topic
   aws sns list-topics --region us-east-1 | grep shared-alert-routing
   ```

5. **Configure service-specific resources**:
   - **For SES**: See `ses/README.md` for bounce event configuration
   - **For EC2**: Create CloudWatch alarms → SNS topic
   - **For RDS**: Create CloudWatch alarms → SNS topic
   - **For Billing**: Create AWS Budget alerts → SNS topic
   - **For IAM**: Configure CloudTrail → EventBridge → SNS topic

## Scripts

| Script | Purpose |
|--------|---------|
| `shared/scripts/setup.sh` | Deploy shared infrastructure |
| `shared/scripts/teardown.sh` | Remove all shared resources |

### Usage

**Deploy with defaults**:
```bash
./shared/scripts/setup.sh
```

**Dry run (preview changes)**:
```bash
./shared/scripts/setup.sh --dry-run
```

**Remove infrastructure**:
```bash
./shared/scripts/teardown.sh
```

**Force removal (skip confirmation)**:
```bash
./shared/scripts/teardown.sh --force
```

## Testing

### Test SNS Publishing

```bash
# Get topic ARN
TOPIC_ARN=$(aws sns list-topics --query "Topics[?TopicArn contains \`shared-alert-routing\`].TopicArn" --output text)

# Test message
aws sns publish \
    --topic-arn "$TOPIC_ARN" \
    --subject "Test Alert" \
    --message '{"AlarmName": "test-ec2-alarm", "NewStateValue": "ALARM", "AWSAccountId": "123456789012", "Region": "us-east-1"}'
```

### Monitor Lambda Execution

```bash
# View recent logs
aws logs tail /aws/lambda/shared-alert-router --follow

# View specific execution
aws logs filter-log-events \
    --log-group-name /aws/lambda/shared-alert-router \
    --filter-pattern "ERROR"
```

## Lambda Function Code

The Lambda function is located in `shared/lambda/lambda_function.py` and includes:

- **Service detection**: Identifies service from event structure
- **Formatting functions**:
  - `format_bounce_slack()` - SES bounce Slack message
  - `format_bounce_email()` - SES bounce HTML email
  - `format_alarm_slack()` - SES rate alarm Slack message
  - `format_alarm_email()` - SES rate alarm HTML email
  - `format_generic_alarm_slack()` - Generic CloudWatch alarm Slack
  - `format_generic_alarm_email()` - Generic CloudWatch alarm email
  - `format_budget_alert_slack()` - Budget alert Slack
  - `format_budget_alert_email()` - Budget alert email
- **Routing functions**:
  - `get_service_slack_webhook()` - Gets service-specific or global webhook
  - `get_service_emails()` - Gets service-specific or global email list
  - `send_to_slack()` - Posts to Slack
  - `send_email()` - Sends via SES

## Alternative Architectures

### Multiple Per-Service Functions

For organizations that want dedicated Lambda functions per service:

```
┌──────────────┐  ┌──────────────┐  ┌──────────────┐
│  SNS (SES)   │  │  SNS (EC2)   │  │  SNS (RDS)   │
└──────┬───────┘  └──────┬───────┘  └──────┬───────┘
       ↓                 ↓                 ↓
┌──────────────┐  ┌──────────────┐  ┌──────────────┐
│ Lambda (SES) │  │Lambda (EC2)  │  │Lambda (RDS)  │
└──────┬───────┘  └──────┬───────┘  └──────┬───────┘
       ↓                 ↓                 ↓
    Slack/Email      Slack/Email      Slack/Email
```

**Trade-offs**:
- Per-function timeout/memory allocation
- Separate code repositories
- Higher Lambda costs
- More operational overhead

For most organizations, the shared function approach is recommended. Contact the team if you need per-service functions.

## Security Considerations

- **Webhook URLs**: Stored in Lambda environment variables (encrypted at rest)
- **Email addresses**: Plain text in environment variables (for SES access)
- **IAM role**: Minimal permissions (CloudWatch Logs + SES Send)
- **SNS topic**: No public access by default
- **Lambda function**: Private, invoked only by SNS

### Secrets Management

For production, consider:
- Storing webhook URLs in AWS Secrets Manager
- Rotating webhooks periodically
- Restricting IAM role to specific SES sending domains
- Enabling CloudTrail logging for Lambda execution

## Troubleshooting

### Alerts not reaching Slack

1. **Check Lambda logs**:
   ```bash
   aws logs tail /aws/lambda/shared-alert-router --follow
   ```

2. **Verify webhook URL**:
   ```bash
   # Test webhook manually
   curl -X POST -H 'Content-type: application/json' \
     --data '{"text":"Test from CLI"}' \
     "YOUR_WEBHOOK_URL"
   ```

3. **Check SNS subscriptions**:
   ```bash
   aws sns list-subscriptions-by-topic --topic-arn "arn:aws:sns:us-east-1:ACCOUNT:shared-alert-routing"
   ```

### Alerts not reaching Email

1. **Verify SES setup**:
   - Email addresses verified in SES
   - Email not in sandbox (unless verified)

2. **Check Lambda environment variables**:
   ```bash
   aws lambda get-function-configuration --function-name shared-alert-router | jq '.Environment'
   ```

3. **Verify IAM permissions**:
   ```bash
   aws iam get-role-policy --role-name shared-alert-lambda-role --policy-name ses-send-email
   ```

## Related Documentation

- [SES Service Setup](../ses/README.md)
- [AWS SES Bounce Handling](https://docs.aws.amazon.com/ses/latest/dg/notification-contents.html)
- [CloudWatch Alarms](https://docs.aws.amazon.com/AmazonCloudWatch/latest/events/WhatIsCloudWatch.html)
- [AWS Budgets Alerts](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/budgets-best-practices.html)
- [CloudTrail Events](https://docs.aws.amazon.com/awscloudtrail/latest/userguide/cloudtrail-aws-service-specific-topics.html)

## Contributing

See [CONTRIBUTING.md](../CONTRIBUTING.md) for development guidelines.

## License

See [LICENSE](../LICENSE) in the project root.
