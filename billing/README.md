# Billing Alert Setup

Monitor AWS monthly spending with budget alerts and cost forecasting.

> **New here?** Start with the [main README](../README.md) for an overview of the full system.

---

## Prerequisites

Before setting up Billing alerts, make sure you have:

- [ ] **Configuration done** — fill in [`config/config.env`](../config/config.env.example) (see [config README](../config/README.md) for instructions)
- [ ] **AWS CLI configured** — your profile must be set in config.env
- [ ] **AWS Budgets API access** — enabled in your AWS account
- [ ] **Cost budget defined** — set BILLING_BUDGET_AMOUNT in config.env (e.g., `100` for $100/month)
- [ ] **Alert thresholds set** — set BILLING_THRESHOLDS in config.env (e.g., `50,90,100` for alerts at 50%, 90%, 100%)

> **First time?** If you haven't filled in `config/config.env` yet, do that first:
> ```bash
> cp config/config.env.example config/config.env
> nano config/config.env
> ```
> See the [Configuration Guide](../config/README.md) for what each variable means.

---

## Quick Setup

```bash
# 1. Check your current month's spending baseline
./scripts/check-baseline.sh

# 2. Update thresholds in config/config.env based on the baseline output
#    → See "Default Thresholds" below

# 3. Run setup (creates AWS Budget with notifications)
./scripts/setup.sh

# 4. Test it
./scripts/test.sh
```

---

## Overview: How AWS Budgets Work

AWS Budgets is a **cost management service** that monitors your AWS spending. Unlike CloudWatch alarms (which are event-based), budgets are **amount-based**:

| Aspect | Description |
|--------|-------------|
| **Budget Type** | Fixed monthly dollar amount (you set it) |
| **Triggers** | Percentage of budget spent (e.g., 50%, 90%, 100%) |
| **Timing** | Daily updates (can be delayed up to 24 hours) |
| **Notifications** | Email (native) or SNS (routed to Slack) |
| **Max subscribers** | 10 per budget (email) + SNS topic |

### How Billing Alerts Differ from CloudWatch

| Feature | Billing (Budgets) | CloudWatch |
|---------|-------------------|-----------|
| **What it tracks** | Total monthly spend | Log events, metrics |
| **Trigger type** | Budget percentage | Threshold metric value |
| **Delay** | 1-24 hours | Real-time |
| **Native email** | Yes, built-in | No, via SNS |
| **Scope** | Account-wide or service | Any CloudWatch metric |
| **Use case** | Cost control | Application monitoring |

---

## Architecture

```
┌─────────────────────┐
│  Your AWS Account   │
│   (accumulates      │
│    daily costs)     │
└──────────┬──────────┘
           │
           v
┌──────────────────────────────────────┐
│      AWS Budgets                     │
│  "aws-alert-billing"                 │
│  • Monthly limit: $BILLING_BUDGET_*  │
│  • Thresholds: $BILLING_THRESHOLDS   │
└──────────┬───────────────────────────┘
           │
           v
┌──────────────────────────────────────┐
│  Budget Alert (daily check)          │
│  If spend >= threshold:              │
└──────┬───────────────────────────────┘
       │
       ├─────────────┬──────────────────┐
       │             │                  │
       v             v                  v
   ┌──────┐    ┌─────────┐        ┌────────────┐
   │Email │    │SNS Topic│        │CloudWatch  │
   │(native)   │(shared) │        │Logs        │
   └──────┘    └────┬────┘        └────────────┘
                    │
                    v
              ┌────────────┐
              │   Lambda   │
              │(optional)  │
              └────┬───────┘
                   │
                   v
              ┌──────────┐
              │  Slack   │
              └──────────┘
```

---

## Default Thresholds

AWS Budgets uses **percentage-based thresholds**. Common configurations:

| Config | Percentage | Use Case |
|--------|-----------|----------|
| Conservative | 50%, 75%, 100% | Early warning, tight budget |
| Standard | 50%, 90%, 100% | Good balance (recommended) |
| Relaxed | 80%, 100% | Stable spending, less noise |

**Example:** If your budget is $100/month:
- **50%** alert triggers at $50 spent
- **90%** alert triggers at $90 spent
- **100%** alert triggers at $100 spent (critical)

---

## Scripts

| Script | Purpose | Details |
|--------|---------|---------|
| [`scripts/setup.sh`](scripts/setup.sh) | Main setup | Creates AWS Budget with threshold notifications linked to SNS |
| [`scripts/check-baseline.sh`](scripts/check-baseline.sh) | Check metrics | Shows current month's cost forecast and service breakdown |
| [`scripts/test.sh`](scripts/test.sh) | Test pipeline | Publishes simulated budget alert to SNS |
| [`scripts/teardown.sh`](scripts/teardown.sh) | Remove all | Deletes budget and all notifications (asks for confirmation) |

All scripts read from [`config/config.env`](../config/config.env.example) automatically — no need to edit them.

---

## How It Works

1. **AWS tracks daily costs** — Each day, AWS Budgets calculates your month-to-date spend
2. **Thresholds trigger notifications** — When spend reaches (50%, 90%, 100%), a notification is sent
3. **Email subscribers notified** — All addresses in `ALERT_EMAILS` receive native email notifications
4. **SNS publishes event** — Notification also published to shared SNS topic
5. **Lambda processes alert** — Shared Lambda function formats and sends to Slack
6. **You get Slack message** — See spending status in your Slack channel

---

## Benefits & Limitations

### Benefits

- No cost to use AWS Budgets (free tier)
- Native email notifications (doesn't require Lambda)
- Account-wide visibility of spending
- Can set different budgets per service (advanced)
- Forecasting helps predict overspend before month-end

### Limitations

1. **No current spend reporting** — Budgets don't tell you "you've spent $X right now"; they only alert when thresholds cross
2. **Data delay** — Billing data can lag 1-24 hours; you may not see spikes immediately
3. **Fixed amount only** — Budget is a static monthly dollar amount; no scaling per-service
4. **No per-service budgets in this system** — This setup is account-wide (advanced configs available in AWS)
5. **No forecasted spend alerts by default** — Must set FORECASTED notification type (setup.sh does this)
6. **Email-only without shared infra** — To get Slack notifications, requires SNS + Lambda (included in this system)
7. **Percentage-based only** — Can't alert on "spend increased $X more than yesterday"

---

## Troubleshooting

### Budget not created
```bash
# Verify AWS Budgets API is accessible
aws budgets describe-budgets --account-id $(aws sts get-caller-identity --query Account --output text)

# Check IAM permissions (need: budgets:*, sns:Publish)
```

### No notifications being sent
```bash
# 1. Check budget exists
aws budgets describe-budgets --account-id $(aws sts get-caller-identity --query Account --output text) --query 'Budgets[*].BudgetName'

# 2. Check SNS topic has subscribers
aws sns list-subscriptions-by-topic --topic-arn "arn:aws:sns:${AWS_REGION}:ACCOUNT_ID:${SNS_TOPIC_NAME}"

# 3. Check shared Lambda is running
aws lambda get-function --function-name "${LAMBDA_FUNCTION_NAME}"
```

### Billing data shows "not available"
```bash
# First 24 hours of the month often have no data
# Check again tomorrow, or run:
./scripts/check-baseline.sh  # Shows what data is available
```

---

## Related Services

- **[SES Bounce Alerts](../ses/README.md)** — Monitor email delivery failures
- **[EC2 Alerts](../ec2/README.md)** — Monitor running instances
- **[RDS Alerts](../rds/README.md)** — Monitor database health
- **[IAM Audit](../iam/README.md)** — Monitor security changes

---

## Breadcrumb

[Home](../README.md) > Billing
