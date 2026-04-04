<p align="center">
  <img src="https://img.shields.io/badge/AWS-SES-FF9900?style=for-the-badge&logo=amazonaws&logoColor=white" alt="AWS SES">
  <img src="https://img.shields.io/badge/Lambda-Python_3.12-3776AB?style=for-the-badge&logo=python&logoColor=white" alt="Python">
  <img src="https://img.shields.io/badge/Slack-Alerts-4A154B?style=for-the-badge&logo=slack&logoColor=white" alt="Slack">
  <img src="https://img.shields.io/badge/CloudWatch-Alarms-FF4F8B?style=for-the-badge&logo=amazoncloudwatch&logoColor=white" alt="CloudWatch">
  <img src="https://img.shields.io/badge/License-MIT-green?style=for-the-badge" alt="MIT License">
  <img src="https://img.shields.io/badge/Cost-$0.00-brightgreen?style=for-the-badge" alt="Free">
</p>

# AWS SES Bounce Alert System

> A production-ready, zero-cost monitoring system for AWS SES email bounces with real-time Slack alerts and HTML email notifications. Deploy in under 5 minutes.

---

## The Problem

AWS SES will **suspend your sending ability** if:
- **Bounce rate exceeds 10%** — your emails stop going out
- **Complaint rate exceeds 0.1%** — same result

By the time you notice in the AWS console, damage is already done. Recipient lists get stale, applications send to invalid addresses, and one bad bulk campaign can tank your reputation overnight.

## The Solution

This system gives you **instant visibility** before it's too late:

| What You Get | How |
|-------------|-----|
| Every bounce details in Slack | Real-time, per-bounce, with SMTP diagnostic codes |
| Rate threshold alerts via email | WARNING at 1%, CRITICAL at 3% — you pick the thresholds |
| Recovery notifications | Know when things are back to normal |
| Zero ongoing cost | Runs within AWS Free Tier |

---

## Table of Contents

- [Architecture](#architecture)
- [Directory Structure](#directory-structure)
- [What the Alerts Look Like](#what-the-alerts-look-like)
- [Quick Start (5 minutes)](#quick-start-5-minutes)
- [Available Service Alerts](#available-service-alerts)
- [Configuration](#configuration)
- [Stopping / Pausing Alerts](#stopping--pausing-alerts)
- [Alert Strategy Explained](#alert-strategy-explained)
- [Bounce Type Reference](#bounce-type-reference)
- [AWS SES Limits](#aws-ses-limits)
- [Cost](#cost)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Files](#files)
- [Contributing](#contributing)
- [License](#license)

---

## Architecture

```
                          +-----------------------+
                          |   Your Application    |
                          |  (sends email via SES)|
                          +-----------+-----------+
                                      |
                                      v
                          +-----------+-----------+
                          |       AWS SES         |
                          |  (attempts delivery)  |
                          +-----------+-----------+
                                      |
                               Email bounces
                                      |
                                      v
                    +-----------------+-----------------+
                    |   SES Configuration Set           |
                    |   "ses-bounce-tracking"            |
                    |   (captures BOUNCE events only)    |
                    +-----------------+-----------------+
                                      |
                                      v
                    +-----------------+-----------------+
                    |        SNS Topic                  |
                    |    "ses-bounce-alerts"             |
                    +---------+-----------+-------------+
                              |           |
                    +---------+    +------+-------+
                    |              |              |
                    v              v              v
          +---------+---+  +------+-------+  +---+-----------+
          |   Lambda    |  |  CloudWatch  |  |  CloudWatch   |
          | (per-bounce)|  |   Alarm 1    |  |   Alarm 2     |
          |             |  | bounce >= 1% |  | bounce >= 3%  |
          +------+------+  +------+-------+  +-------+-------+
                 |                |                    |
                 v                v                    v
          +------+------+  +-----+--------+   +------+-------+
          |    Slack    |  | SNS -> Lambda |   | SNS -> Lambda|
          | (per-bounce |  | -> Slack      |   | -> Slack     |
          |  alert)     |  | -> HTML Email |   | -> HTML Email|
          +-------------+  +--------------+   +--------------+
```

### AWS Resources Created

| Resource | Name | Purpose |
|----------|------|---------|
| SNS Topic | `ses-bounce-alerts` | Routes bounce events + alarm notifications |
| Lambda | `ses-bounce-to-slack` | Parses events, formats & sends Slack + email |
| IAM Role | `ses-bounce-lambda-role` | Lambda permissions (CloudWatch Logs + SES Send) |
| SES Config Set | `ses-bounce-tracking` | Captures bounce events from SES |
| CloudWatch Alarm | `ses-bounce-rate-warning` | Triggers at bounce rate >= 1% |
| CloudWatch Alarm | `ses-bounce-rate-critical` | Triggers at bounce rate >= 3% |
| CloudWatch Alarm | `ses-complaint-rate-critical` | Triggers at complaint rate >= 0.35% |

---

## What the Alerts Look Like

### Slack — Per-Bounce Alert (every bounce, real-time)

```
+----------------------------------------------------------+
|  RED CIRCLE  SES Bounce Alert — HARD BOUNCE              |
|                                                          |
|  Bounce Type: Permanent — NoEmail                        |
|  Reason: The recipient address does not exist on the     |
|          remote mail server.                             |
|  Action: Remove this address from your mailing list      |
|          immediately.                                    |
|                                                          |
|  -------------------------------------------------------+
|  ENVELOPE  Email Details                                 |
|                                                          |
|  From:     no-reply@yourdomain.com                       |
|  To:       invalid-user@example.com                      |
|  Subject:  Welcome to Our Platform                       |
|  Domain:   yourdomain.com                                |
|  Time:     Apr 03, 2026 at 02:00:52 PM UTC              |
|                                                          |
|  -------------------------------------------------------+
|  MAG  Bounce Diagnostic Details                          |
|                                                          |
|  Recipient 1: invalid-user@example.com                   |
|    SMTP Status: 5.1.1                                    |
|    Action: failed                                        |
|    Diagnostic:                                           |
|    smtp; 550 5.1.1 user unknown <invalid-user@...>       |
|                                                          |
|  -------------------------------------------------------+
|  GEAR  Technical Details                                 |
|                                                          |
|  Message ID:    0100019d53a58f7b-8344bbd1-...            |
|  Remote MTA IP: 44.194.89.148                            |
|  Config Set:    ses-bounce-tracking                      |
+----------------------------------------------------------+
```

### Email — Rate Alarm (formatted HTML)

```
+----------------------------------------------------------+
|  [RED HEADER BAR]                                        |
|  CRITICAL: SES Bounce Rate Alert                         |
+----------------------------------------------------------+
|                                                          |
|  [RED BANNER] Bounce rate exceeded 3%!                   |
|  AWS will suspend sending if rate reaches 10%.           |
|                                                          |
|  Alarm:          ses-bounce-rate-critical                |
|  State Change:   OK -> ALARM                             |
|  Bounce Rate:    3.42%                                   |
|  Threshold:      3.0%                                    |
|  Time:           Apr 03, 2026 at 02:15:00 PM UTC        |
|                                                          |
|  IMMEDIATE ACTION REQUIRED:                              |
|  - Review and clean your recipient lists                 |
|  - Check if any app is sending to invalid addresses      |
|  - Consider pausing bulk email campaigns                 |
|  - Check SES suppression list and reputation dashboard   |
|                                                          |
+----------------------------------------------------------+
```

---

## Directory Structure

```
AWS-SES-Bounce-Alert-System/
├── README.md                          # This file — start here
├── LICENSE
├── CONTRIBUTING.md
├── CHANGELOG.md
├── .gitignore
│
├── config/                            # One-time configuration (fill once, use everywhere)
│   ├── README.md                      # How to configure
│   ├── config.env.example             # Template — copy to config.env
│   └── config.env                     # YOUR values (gitignored, never committed)
│
└── ses/                               # SES Bounce Alerts
    ├── README.md                      # SES-specific setup guide
    ├── scripts/
    │   ├── setup.sh                   # Creates SNS, IAM, Lambda, SES Config Set
    │   ├── setup-alarms.sh            # Creates CloudWatch alarms
    │   ├── check-baseline.sh          # Check your current bounce/complaint rates
    │   ├── test.sh                    # Test using AWS bounce simulator
    │   └── teardown.sh               # Remove all SES alert resources
    └── lambda/
        └── lambda_function.py         # Lambda function (Python 3.12)
```

---

## Available Service Alerts

Pick the services you need. Each has its own directory with a README and setup scripts. **You can set up one, some, or all — they are independent.**

| Service | Directory | What It Monitors | Setup Guide | Status |
|---------|-----------|-----------------|-------------|--------|
| **SES Bounce Alerts** | [`ses/`](ses/) | Email bounces, bounce rate, complaint rate | [ses/README.md](ses/README.md) | Available |
| More services | Coming soon | CloudWatch, RDS, EC2, etc. | — | Planned |

> **Before setting up any service:** Fill in your [`config/config.env`](config/config.env.example) first — see the [Configuration Guide](config/README.md).

> **Shared infrastructure:** All services use a single SNS topic and Lambda function. This avoids creating unnecessary duplicate resources. The Lambda routes alerts based on event type.

---

## Quick Start (5 minutes)

### Prerequisites

- [ ] AWS CLI v2 installed ([install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html))
- [ ] AWS profile configured (`aws configure` or SSO)
- [ ] SES in production mode (not sandbox)
- [ ] At least one verified SES domain or email identity
- [ ] Slack Incoming Webhook URL ([create one here](https://api.slack.com/messaging/webhooks))

### Step 1: Download & Configure (One Time Only)

```bash
git clone https://github.com/your-username/aws-ses-bounce-alerts.git
cd aws-ses-bounce-alerts

# Copy the config template
cp config/config.env.example config/config.env

# Fill in your values (only need to do this once)
nano config/config.env
```

All scripts read from `config/config.env` — **you never need to edit individual scripts.** See the [Configuration Guide](config/README.md) for what each variable means.

### Step 2: Check Your Baseline

```bash
chmod +x ses/scripts/*.sh
./ses/scripts/check-baseline.sh
```

This shows your current bounce/complaint rates. Update thresholds in `config/config.env` based on results.

### Step 3: Run Setup

```bash
./ses/scripts/setup.sh
```

### Step 4: Attach to Your SES Identities

```bash
# Run for EACH domain/email identity:
aws sesv2 put-email-identity-configuration-set-attributes \
    --email-identity "yourdomain.com" \
    --configuration-set-name "ses-bounce-tracking" \
    --region us-east-1
```

### Step 5: Set Up Rate Alarms

```bash
./ses/scripts/setup-alarms.sh
```

### Step 6: Test It

```bash
./ses/scripts/test.sh
```

Check Slack within 1-2 minutes for the bounce alert.

---

## Configuration

> **Full config setup:** See the [Configuration Guide](config/README.md) for first-time setup.

### Environment Variables (Lambda)

| Variable | Description | Example |
|----------|------------|---------|
| `SLACK_WEBHOOK_URL` | Slack Incoming Webhook URL | `https://hooks.slack.com/services/...` |
| `ALERT_EMAILS` | Comma-separated email recipients | `you@domain.com,team@domain.com` |
| `EMAIL_SENDER` | From address for alert emails (must be verified SES identity) | `no-reply@yourdomain.com` |

**To update any variable:**

```bash
aws lambda update-function-configuration \
    --function-name "ses-bounce-to-slack" \
    --environment 'Variables={
        SLACK_WEBHOOK_URL=your-webhook-url,
        ALERT_EMAILS=email1@domain.com,email2@domain.com,
        EMAIL_SENDER=no-reply@yourdomain.com
    }' \
    --region us-east-1 \
    --profile your-aws-profile
```

> **Important:** Include ALL variables when updating — omitting one removes it.

### Alarm Thresholds

Edit `setup-bounce-rate-alarms.sh` and change these values:

```bash
BOUNCE_WARNING_THRESHOLD=0.01      # 1%
BOUNCE_CRITICAL_THRESHOLD=0.03     # 3%
COMPLAINT_THRESHOLD=0.0035         # 0.35%
```

Then re-run `./setup-bounce-rate-alarms.sh` — it updates existing alarms automatically.

**Percentage to decimal reference:**

| Percentage | Decimal |
|-----------|---------|
| 0.05% | `0.0005` |
| 0.1% | `0.001` |
| 0.5% | `0.005` |
| 1% | `0.01` |
| 2% | `0.02` |
| 3% | `0.03` |
| 5% | `0.05` |
| 10% | `0.10` |

**How to choose thresholds for your account:**

```bash
# Check your 7-day baseline:
aws cloudwatch get-metric-statistics \
    --namespace "AWS/SES" \
    --metric-name "Reputation.BounceRate" \
    --start-time "$(date -u -v-7d +%Y-%m-%dT%H:%M:%S)" \
    --end-time "$(date -u +%Y-%m-%dT%H:%M:%S)" \
    --period 86400 \
    --statistics Average \
    --region us-east-1 \
    --profile your-aws-profile
```

Then set:
- **WARNING** = ~1.5x your baseline (early heads-up)
- **CRITICAL** = ~4x your baseline (something is seriously wrong)
- Keep CRITICAL **below 5%** (AWS starts watching at 5%)

### Adding / Removing Monitored Domains

```bash
# Add a domain:
aws sesv2 put-email-identity-configuration-set-attributes \
    --email-identity "newdomain.com" \
    --configuration-set-name "ses-bounce-tracking" \
    --region us-east-1

# Remove a domain (omit --configuration-set-name):
aws sesv2 put-email-identity-configuration-set-attributes \
    --email-identity "domain-to-remove.com" \
    --region us-east-1
```

---

## Stopping / Pausing Alerts

Every stop action is reversible. No data is lost — SES still tracks bounces.

### Quick Reference

| I want to stop... | Stop | Resume |
|-------------------|------|--------|
| **Everything** | `aws lambda put-function-concurrency --function-name ses-bounce-to-slack --reserved-concurrent-executions 0` | `aws lambda delete-function-concurrency --function-name ses-bounce-to-slack` |
| **Email alerts only** | Set `ALERT_EMAILS=` (empty) in Lambda env | Set `ALERT_EMAILS=email1,email2` in Lambda env |
| **Slack alerts only** | Set `SLACK_WEBHOOK_URL=https://disabled` in Lambda env | Set `SLACK_WEBHOOK_URL` to real URL in Lambda env |
| **Rate alarms only** | `aws cloudwatch disable-alarm-actions --alarm-names ses-bounce-rate-warning ses-bounce-rate-critical ses-complaint-rate-critical` | `aws cloudwatch enable-alarm-actions --alarm-names ...` |
| **Per-bounce alerts** | `aws sesv2 delete-configuration-set-event-destination --configuration-set-name ses-bounce-tracking --event-destination-name bounce-to-sns` | Re-run `setup-ses-bounce-alerts.sh` (Step 7) |
| **One specific domain** | `aws sesv2 put-email-identity-configuration-set-attributes --email-identity domain.com` | Add `--configuration-set-name ses-bounce-tracking` |

> **Note:** Stopping alerts does NOT stop bounce tracking. SES still records bounces and they still affect your reputation. Alerts only control whether YOU are notified.

---

## Alert Strategy Explained

This system uses a **hybrid approach** — per-bounce for visibility, rate-based for escalation:

```
Normal day (1-5 bounces):
  Each bounce -> Slack alert (easy to scan)
  No email noise

Spike day (100+ bounces):
  Each bounce -> Slack alert (scroll through in channel)
  Rate crosses 1% -> WARNING: Slack + Email to team
  Rate crosses 3% -> CRITICAL: Slack + Email to team

Recovery:
  Rate drops back below threshold -> RESOLVED: Slack + Email
```

| Alert | Channel | When | Why This Channel |
|-------|---------|------|-----------------|
| Per-bounce | Slack only | Every single bounce | Slack handles volume. Email would flood on bad days. |
| WARNING | Slack + Email | Rate >= 1% | Email escalation — something changed. |
| CRITICAL | Slack + Email | Rate >= 3% | Urgent — email ensures someone sees it. |
| Complaint | Slack + Email | Rate >= 0.35% | AWS suspends at 0.1% — catch early. |
| Recovery | Slack + Email | Rate returns to OK | Confirmation — stand down. |

---

## Bounce Type Reference

### Permanent Bounces (Hard) — Remove address immediately

| Sub-Type | What Happened | What To Do |
|----------|--------------|-----------|
| `General` | Server rejected — address may not exist or domain is invalid | Remove from all mailing lists |
| `NoEmail` | Address confirmed to not exist | Remove from all mailing lists |
| `Suppressed` | Address is on SES suppression list from a previous bounce | SES already blocks it — clean your list |
| `OnAccountSuppressionList` | On your account-level suppression list | Same as above |

### Transient Bounces (Soft) — Usually temporary

| Sub-Type | What Happened | What To Do |
|----------|--------------|-----------|
| `MailboxFull` | Recipient's inbox is full | SES retries. Remove if persistent. |
| `ContentRejected` | Spam/virus/policy filter blocked it | Review email content |
| `MessageTooLarge` | Email exceeds recipient server's size limit | Reduce attachment sizes |
| `AttachmentRejected` | Attachment blocked by policy | Remove or change attachment type |

---

## AWS SES Limits

| Metric | Warning Zone | Danger Zone | What Happens |
|--------|-------------|-------------|-------------|
| Bounce Rate | > 2% | **> 5%** | AWS monitors your account |
| Bounce Rate | > 5% | **> 10%** | AWS **suspends sending** |
| Complaint Rate | — | **> 0.1%** | AWS **suspends sending** |

---

## Cost

This runs almost entirely within AWS Free Tier:

| Service | Free Tier (monthly) | Your Usage |
|---------|-------------------|-----------|
| Lambda | 1,000,000 requests | ~100-5,000 |
| SNS | 1,000,000 publishes | ~100-5,000 |
| CloudWatch Alarms | 10 free | 3 |
| SES (alert emails) | 62,000 from Lambda | ~10-50 |
| CloudWatch Logs | 5 GB | < 100 MB |

**Estimated monthly cost: `$0.00`** for most accounts.

---

## Troubleshooting

### Alerts not coming through

1. **Check Lambda logs:**
   ```bash
   aws logs tail /aws/lambda/ses-bounce-to-slack --region us-east-1 --follow
   ```

2. **Verify SNS subscription:**
   ```bash
   aws sns list-subscriptions-by-topic \
       --topic-arn "arn:aws:sns:REGION:ACCOUNT_ID:ses-bounce-alerts"
   ```
   Lambda subscription should show as `lambda` protocol.

3. **Verify config set is attached:**
   ```bash
   aws sesv2 get-email-identity \
       --email-identity "yourdomain.com" \
       --query 'ConfigurationSetName'
   ```
   Should return `ses-bounce-tracking`.

4. **Test Slack webhook directly:**
   ```bash
   curl -X POST -H "Content-Type: application/json" \
       -d '{"text":"test from ses-bounce-alerts"}' \
       YOUR_WEBHOOK_URL
   ```

### Alarms keep flipping between ALARM and RESOLVED

This is called "flapping" and happens when:
- Threshold is too close to your baseline — increase it
- Data points are sparse — increase `--period` (e.g., 900 → 1800)
- Missing data treated as breaching — set `--treat-missing-data missing`

All three fixes are already applied in the default setup.

### Lambda permission error sending emails

The Lambda role needs `ses:SendEmail` permission. This is added automatically by the setup script. If missing:

```bash
aws iam put-role-policy \
    --role-name "ses-bounce-lambda-role" \
    --policy-name "ses-send-email" \
    --policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["ses:SendEmail","ses:SendRawEmail"],"Resource":"*"}]}'
```

---

## FAQ

<details>
<summary><strong>Will this affect my existing SES setup?</strong></summary>

No. The SES Configuration Set is an **additive** layer. It doesn't modify how emails are sent or how existing notifications work. If you already have SESv1 notifications (via `set-identity-notification-topic`), they continue working independently.
</details>

<details>
<summary><strong>Can I use this in multiple regions?</strong></summary>

Yes. Run the setup script once per region, changing the `REGION` variable. Each region gets its own set of resources. You can point them all to the same Slack webhook.
</details>

<details>
<summary><strong>What if I already have a configuration set on my identity?</strong></summary>

Each SES identity can only have **one** configuration set. Attaching a new one replaces the old one. Check what's currently assigned first:

```bash
aws sesv2 get-email-identity --email-identity "yourdomain.com" --query 'ConfigurationSetName'
```

If you have an existing one, you may need to add the bounce event destination to your existing configuration set instead of creating a new one.
</details>

<details>
<summary><strong>Does this work with SES v1 API?</strong></summary>

Yes. The Lambda handles both SESv1 (`notificationType` field) and SESv2 (`eventType` field) bounce notification formats.
</details>

<details>
<summary><strong>How do I send alerts to multiple Slack channels?</strong></summary>

The current setup supports one Slack webhook. To send to multiple channels, either:
1. Create a Slack workflow that forwards messages to other channels
2. Modify [`ses/lambda/lambda_function.py`](ses/lambda/lambda_function.py) to call multiple webhook URLs (add a `SLACK_WEBHOOK_URL_2` env var)
</details>

<details>
<summary><strong>Can I add Microsoft Teams instead of Slack?</strong></summary>

Yes — modify the `send_to_slack()` function in [`ses/lambda/lambda_function.py`](ses/lambda/lambda_function.py) to format and POST to a Teams webhook URL instead. The message format will need to change from Slack Blocks to Teams Adaptive Cards.
</details>

<details>
<summary><strong>Where do I configure everything?</strong></summary>

One file: [`config/config.env`](config/config.env.example). Copy the example, fill it in once, and every script reads from it automatically. See the [Configuration Guide](config/README.md).
</details>

---

## Files

> Click any file or directory to go to its README or source.

```
AWS-SES-Bounce-Alert-System/
│
├── README.md                          ← You are here
├── LICENSE                            # MIT License
├── CONTRIBUTING.md                    # How to contribute
├── CHANGELOG.md                       # Version history
├── .gitignore                         # Git ignore rules
│
├── config/                            # ★ One-time configuration
│   ├── README.md                      # → How to fill in config
│   ├── config.env.example             # Template (tracked in git)
│   └── config.env                     # Your values (gitignored)
│
└── ses/                               # ★ SES Bounce Alerts
    ├── README.md                      # → SES setup guide
    ├── scripts/
    │   ├── setup.sh                   # Creates SNS, IAM, Lambda, Config Set
    │   ├── setup-alarms.sh            # Creates CloudWatch alarms
    │   ├── check-baseline.sh          # Check current rates before picking thresholds
    │   ├── test.sh                    # Test using AWS bounce simulator
    │   └── teardown.sh               # Remove all SES resources
    └── lambda/
        └── lambda_function.py         # Lambda function (Python 3.12)
```

| Start Here | What It Covers |
|-----------|---------------|
| [config/README.md](config/README.md) | Fill in credentials and thresholds (one time) |
| [ses/README.md](ses/README.md) | Set up SES bounce alerts (step by step) |

---

## Contributing

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines.

**Ideas for contributions:**
- Terraform / CloudFormation / CDK versions
- Microsoft Teams / PagerDuty / Discord support
- Daily digest email with bounce statistics
- Web dashboard for bounce trends
- Multi-region deployment script

---

## License

MIT License — see [LICENSE](LICENSE) for details.

---

<p align="center">
  <strong>Made by <a href="mailto:tarunrj99@gmail.com">Tarun Saini</a></strong>
  <br>
  If this helped you, consider giving it a star!
</p>
