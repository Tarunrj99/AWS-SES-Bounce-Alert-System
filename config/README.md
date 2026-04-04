# AWS Alert Automation — Configuration

All scripts in this repository read from a single configuration file. You fill it in **once**, and every script uses it automatically.

> **New here?** Start with the [main README](../README.md) for an overview, then come back here to configure.

---

## Setup (One Time Only)

```bash
# 1. Copy the example config
cp config.env.example config.env

# 2. Open and fill in your values
nano config.env    # or use any editor (vim, code, etc.)
```

> **Next step after filling config:** Set up the shared infrastructure, then pick the services you need:
> - [Shared Infrastructure](../shared/README.md) — Deploy shared SNS topic and Lambda function
> - [SES Bounce Alerts](../ses/README.md) — Email bounce monitoring
> - [EC2 Monitoring](../ec2/README.md) — Instance count and CPU utilization
> - [RDS Monitoring](../rds/README.md) — Database metrics and performance
> - [Billing Alerts](../billing/README.md) — AWS cost control
> - [IAM Monitoring](../iam/README.md) — Security event logging
> - [VPC Monitoring](../vpc/README.md) — Network traffic monitoring

---

## What to Fill In

| Variable | What It Is | Where to Get It | Example |
|----------|-----------|-----------------|---------|
| `AWS_PROFILE` | Your AWS CLI profile | `aws configure list-profiles` | `my-admin-profile` |
| `AWS_REGION` | Region where services run | Your primary region | `us-east-1` |
| `SLACK_WEBHOOK_URL` | Slack Incoming Webhook (global) | [Create here](https://api.slack.com/messaging/webhooks) | `https://hooks.slack.com/services/T.../B.../x...` |
| `ALERT_EMAILS` | Who gets email alerts (global) | Comma-separated, no spaces | `you@domain.com,team@domain.com` |
| `EMAIL_SENDER` | From address for alerts | Must be a [verified SES identity](https://docs.aws.amazon.com/ses/latest/dg/creating-identities.html) | `no-reply@yourdomain.com` |
| **SES Configuration** | | | |
| `BOUNCE_WARNING_THRESHOLD` | SES bounce warning | Run [`ses/scripts/check-baseline.sh`](../ses/scripts/check-baseline.sh) first | `0.01` (1%) |
| `BOUNCE_CRITICAL_THRESHOLD` | SES bounce critical | Set to ~4x your baseline | `0.03` (3%) |
| `COMPLAINT_THRESHOLD` | SES complaint threshold | Set above your current rate | `0.0035` (0.35%) |
| **EC2 Configuration** | | | |
| `EC2_INSTANCE_THRESHOLD` | Max running instances | Based on your infrastructure | `5` |
| `EC2_CPU_THRESHOLD` | Max CPU utilization | Based on workload tolerance | `80` (percent) |
| `EC2_ALERT_EMAILS` | EC2 alerts recipient (optional) | Override global if needed | `ops@domain.com` |
| **RDS Configuration** | | | |
| `RDS_CPU_THRESHOLD` | Max RDS CPU utilization | Based on database workload | `80` (percent) |
| `RDS_STORAGE_THRESHOLD` | Max storage utilization | Based on database size | `90` (percent) |
| `RDS_ALERT_EMAILS` | RDS alerts recipient (optional) | Override global if needed | `dba@domain.com` |
| **Billing Configuration** | | | |
| `BILLING_BUDGET_THRESHOLD` | AWS spending limit | Your monthly budget | `1000` (dollars) |
| `BILLING_ALERT_EMAILS` | Billing alerts recipient (optional) | Override global if needed | `finance@domain.com` |
| **IAM Configuration** | | | |
| `IAM_ALERT_EMAILS` | IAM alerts recipient (optional) | Override global if needed | `security@domain.com` |
| **VPC Configuration** | | | |
| `VPC_EGRESS_THRESHOLD` | Max network egress | Based on expected traffic | `100` (GB) |
| `VPC_ALERT_EMAILS` | VPC alerts recipient (optional) | Override global if needed | `network-team@domain.com` |

### Per-Service Notification Routing

By default, all alerts go to the global `SLACK_WEBHOOK_URL` and `ALERT_EMAILS`. You can override these per service by setting service-specific environment variables:

```bash
# Global defaults
SLACK_WEBHOOK_URL="https://hooks.slack.com/services/YOUR/WEBHOOK/URL"
ALERT_EMAILS="ops@company.com"

# Service-specific overrides (optional)
SES_SLACK_WEBHOOK_URL="https://hooks.slack.com/services/SES/WEBHOOK/URL"
SES_ALERT_EMAILS="email-team@company.com"

EC2_SLACK_WEBHOOK_URL="https://hooks.slack.com/services/EC2/WEBHOOK/URL"
EC2_ALERT_EMAILS="ops@company.com"

RDS_ALERT_EMAILS="dba@company.com"

BILLING_SLACK_WEBHOOK_URL="https://hooks.slack.com/services/BILLING/WEBHOOK/URL"
BILLING_ALERT_EMAILS="finance@company.com"
```

See [shared/README.md](../shared/README.md#per-service-notification-routing) for the complete list of service-specific variables.

### How to Choose Thresholds

Don't guess — check your actual data first:

```bash
./ses/scripts/check-baseline.sh
```

Then set:
- **WARNING** = ~1.5x your average bounce rate
- **CRITICAL** = ~4x your average bounce rate
- **COMPLAINT** = slightly above your current complaint rate

> See the [main README → Configuration](../README.md#configuration) for the full % to decimal conversion table.

---

## How It Works

Every script starts with:
```bash
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/../../config/config.env"
```

This loads all your values. **You never need to edit individual scripts.**

---

## Security

| File | Tracked in Git? | Contains Secrets? |
|------|----------------|-------------------|
| `config.env.example` | Yes (placeholder values) | No |
| `config.env` | **No** (gitignored) | **Yes** — your real credentials |

- `config.env` is in [`.gitignore`](../.gitignore) — it will **never** be committed
- Never share your `config.env` file
- If you accidentally commit it, rotate your Slack webhook immediately

---

## Related Documentation

| Topic | Where |
|-------|-------|
| Project overview | [Main README](../README.md) |
| Shared infrastructure & routing | [shared/README.md](../shared/README.md) |
| SES bounce alert setup | [ses/README.md](../ses/README.md) |
| EC2 monitoring setup | [ec2/README.md](../ec2/README.md) |
| RDS monitoring setup | [rds/README.md](../rds/README.md) |
| Billing alerts setup | [billing/README.md](../billing/README.md) |
| IAM monitoring setup | [iam/README.md](../iam/README.md) |
| VPC monitoring setup | [vpc/README.md](../vpc/README.md) |
| Threshold configuration | [Main README → Configuration](../README.md#configuration) |
| Stop/pause alerts | [Main README → Stopping / Pausing Alerts](../README.md#stopping--pausing-alerts) |
