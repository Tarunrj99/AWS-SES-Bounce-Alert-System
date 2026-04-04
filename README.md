<p align="center">
  <img src="https://img.shields.io/badge/AWS-Services-FF9900?style=for-the-badge&logo=amazonaws&logoColor=white" alt="AWS">
  <img src="https://img.shields.io/badge/Lambda-Python_3.12-3776AB?style=for-the-badge&logo=python&logoColor=white" alt="Python">
  <img src="https://img.shields.io/badge/Slack-Alerts-4A154B?style=for-the-badge&logo=slack&logoColor=white" alt="Slack">
  <img src="https://img.shields.io/badge/CloudWatch-Monitoring-FF4F8B?style=for-the-badge&logo=amazoncloudwatch&logoColor=white" alt="CloudWatch">
  <img src="https://img.shields.io/badge/License-MIT-green?style=for-the-badge" alt="MIT License">
  <img src="https://img.shields.io/badge/Cost-$0.00-brightgreen?style=for-the-badge" alt="Free">
</p>

# AWS Alert Automation

> A production-ready, zero-cost real-time alert system for AWS services with automated Slack and email notifications. Monitor SES bounces, EC2 instances, RDS databases, billing, IAM activity, and network health. Deploy in under 10 minutes.

---

## Table of Contents

- [The Problem](#the-problem)
- [The Solution](#the-solution)
- [Architecture](#architecture)
- [Available Service Alerts](#available-service-alerts)
- [Directory Structure](#directory-structure)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [Per-Service Notification Routing](#per-service-notification-routing)
- [Architecture Pattern: Single Function vs. Multiple Functions](#architecture-pattern-single-function-vs-multiple-functions)
- [How Notifications Look](#how-notifications-look)
- [Stopping / Pausing Alerts](#stopping--pausing-alerts)
- [Alert Strategy](#alert-strategy)
- [Error & Event Type Reference](#error--event-type-reference)
- [AWS Service Limits](#aws-service-limits)
- [Cost](#cost)
- [Troubleshooting](#troubleshooting)
- [FAQ](#faq)
- [Contributing](#contributing)
- [License](#license)

---

## The Problem

AWS services can silently cause damage if you're not monitoring them closely:

- **SES suspends** your sending ability when bounce rate exceeds 10% or complaint rate exceeds 0.1%
- **EC2 instances** can be compromised or rack up costs before you notice via dashboard alerts
- **RDS databases** can run out of storage or experience performance issues with no real-time notification
- **Billing** can spiral due to unexpected usage spikes — you only find out in next month's invoice
- **IAM activity** like unauthorized access attempts or privilege escalations are hidden in CloudTrail logs
- **VPC/Network** issues like failed connections or DDoS-like patterns aren't visible until traffic drops

By the time you check the AWS console, the damage is already done. Reputation is destroyed, databases are locked, budgets are exceeded, and security breaches go undetected.

---

## The Solution

**AWS Alert Automation** gives you **instant visibility across all critical AWS services**:

| What You Get | How |
|------------|-----|
| Real-time SES bounce alerts in Slack | Per-bounce details with SMTP codes + rate thresholds |
| EC2 instance monitoring | Status checks, CPU/disk alerts, cost anomalies |
| RDS database alerts | Storage capacity, performance insights, replication lag |
| Billing alerts | Budget overruns, unusual spending patterns, forecasted costs |
| IAM security monitoring | Failed login attempts, privilege escalations, API anomalies |
| VPC/Network visibility | Connection failures, DNS issues, flow log anomalies |
| Unified dashboard | All services in one Slack channel or multiple by service |
| Zero ongoing cost | Runs within AWS Free Tier for most accounts |
| Production-ready | Battle-tested, extensible, fully documented |

---

## Architecture

```
┌──────────────────────────────────────────────────────────────────┐
│                      AWS Services Layer                         │
├──────────────┬─────────────┬──────────┬─────────┬────────┬──────┤
│    SES       │     EC2     │   RDS    │ Budgets │ IAM    │  VPC │
│  (Bounces)   │ (Instances) │(Database)│(Billing)│(Audit) │(Flow)│
└──┬───────────┴────┬────────┴────┬────┴────┬────┴───┬────┴──┬───┘
   │                │             │        │       │      │
   └────────────────┴─────────────┴────────┴───────┴──────┘
                        │
        ┌───────────────┴───────────────┐
        │   CloudWatch / SNS / Budgets  │
        │   (Event aggregation layer)   │
        └───────────┬───────────────────┘
                    │
        ┌───────────▼────────────┐
        │   SNS Topic            │
        │  (alert-automation)    │
        └───────────┬────────────┘
                    │
        ┌───────────▼────────────┐
        │   Lambda Function      │
        │  (alert-dispatcher)    │
        │   - SES → Slack        │
        │   - EC2 → Slack/Email  │
        │   - RDS → Slack/Email  │
        │   - etc...             │
        └───────────┬────────────┘
                    │
        ┌───────────┴──────────────┐
        │                          │
        ▼                          ▼
    ┌────────┐              ┌──────────┐
    │ Slack  │              │  Email   │
    │Channels│              │(Verified)│
    └────────┘              └──────────┘
```

### AWS Resources Created

| Resource | Name | Purpose | Services Used |
|----------|------|---------|----------------|
| SNS Topic | `alert-automation-topic` | Routes events from all services | All |
| Lambda | `alert-dispatcher` | Parses events, formats, sends notifications | All |
| IAM Role | `alert-lambda-role` | Lambda permissions (CloudWatch, Logs, SES) | All |
| SES Config Set | `alert-tracking` | Captures bounce events from SES | SES |
| CloudWatch Alarms | Various | Per-service thresholds (EC2, RDS, Billing) | EC2, RDS, Budgets |
| SNS Subscriptions | Various | Connects service events to Lambda | All |

---

## Available Service Alerts

Pick the services you need. Each has its own directory with setup scripts and documentation. **You can set up one, some, or all — they are independent.**

| Service | Directory | What It Monitors | Documentation | Status |
|---------|-----------|------------------|----------------|--------|
| **SES Bounce Alerts** | [`ses/`](ses/) | Email bounces, bounce rate %, complaint rate % | [ses/README.md](ses/README.md) | Available |
| **EC2 Instance Monitoring** | [`ec2/`](ec2/) | Instance status, CPU, disk, termination, cost anomalies | [ec2/README.md](ec2/README.md) | Available |
| **RDS Database Monitoring** | [`rds/`](rds/) | Storage capacity, performance, replication lag, failures | [rds/README.md](rds/README.md) | Available |
| **Billing Alerts** | [`billing/`](billing/) | Budget overruns, spending forecasts, unusual patterns | [billing/README.md](billing/README.md) | Available |
| **IAM Security Monitoring** | [`iam/`](iam/) | Failed logins, privilege escalations, API anomalies | [iam/README.md](iam/README.md) | Available |
| **VPC/Network Monitoring** | [`vpc/`](vpc/) | Connection failures, flow log anomalies, DNS issues | [vpc/README.md](vpc/README.md) | Available |

> **Before setting up any service:** Fill in your [`config/config.env`](config/config.env.example) first — see the [Configuration Guide](config/README.md).

> **Shared infrastructure:** All services use a single SNS topic and Lambda function. This avoids duplicate resources and routes alerts based on event type. See [Single Function vs. Multiple Functions](#architecture-pattern-single-function-vs-multiple-functions) for alternatives.

---

## Directory Structure

```
AWS-Alert-Automation/
├── README.md                          # This file — start here
├── LICENSE                            # MIT License
├── CONTRIBUTING.md                    # Contribution guidelines
├── CHANGELOG.md                       # Version history
├── .gitignore                         # Git ignore rules
│
├── config/                            # ONE-TIME Configuration (all services read this)
│   ├── README.md                      # How to configure
│   ├── config.env.example             # Template — copy to config.env
│   └── config.env                     # YOUR values (gitignored, never committed)
│
├── shared/                            # Shared infrastructure (created once)
│   ├── README.md                      # Shared setup guide
│   ├── scripts/
│   │   ├── setup-shared.sh            # Creates SNS topic, IAM role, Lambda
│   │   └── teardown-shared.sh         # Removes all shared resources
│   └── lambda/
│       └── lambda_function.py         # Alert dispatcher (Python 3.12)
│
├── ses/                               # SES Bounce Alerts
│   ├── README.md                      # SES-specific setup guide
│   ├── scripts/
│   │   ├── setup.sh                   # Configures SES for bounce tracking
│   │   ├── setup-alarms.sh            # Creates CloudWatch alarms
│   │   ├── check-baseline.sh          # Check current bounce rates
│   │   ├── test.sh                    # Test bounce alerts
│   │   └── teardown.sh                # Remove SES resources
│   └── docs/
│       └── bounce-codes.md            # SMTP diagnostic codes reference
│
├── ec2/                               # EC2 Instance Monitoring
│   ├── README.md                      # EC2-specific setup guide
│   ├── scripts/
│   │   ├── setup.sh                   # Configure EC2 monitoring
│   │   ├── test.sh                    # Test EC2 alerts
│   │   └── teardown.sh                # Remove EC2 resources
│   └── docs/
│       └── metrics.md                 # EC2 metrics reference
│
├── rds/                               # RDS Database Monitoring
│   ├── README.md                      # RDS-specific setup guide
│   ├── scripts/
│   │   ├── setup.sh                   # Configure RDS monitoring
│   │   ├── test.sh                    # Test RDS alerts
│   │   └── teardown.sh                # Remove RDS resources
│   └── docs/
│       └── metrics.md                 # RDS metrics reference
│
├── billing/                           # Billing & Budget Monitoring
│   ├── README.md                      # Billing-specific setup guide
│   ├── scripts/
│   │   ├── setup.sh                   # Configure billing alerts
│   │   ├── test.sh                    # Test billing alerts
│   │   └── teardown.sh                # Remove billing resources
│   └── docs/
│       └── budget-actions.md          # Budget action types
│
├── iam/                               # IAM Security Monitoring
│   ├── README.md                      # IAM-specific setup guide
│   ├── scripts/
│   │   ├── setup.sh                   # Configure IAM/CloudTrail monitoring
│   │   ├── test.sh                    # Test IAM alerts
│   │   └── teardown.sh                # Remove IAM resources
│   └── docs/
│       └── events.md                  # CloudTrail event types
│
└── vpc/                               # VPC/Network Monitoring
    ├── README.md                      # VPC-specific setup guide
    ├── scripts/
    │   ├── setup.sh                   # Configure VPC monitoring
    │   ├── test.sh                    # Test VPC alerts
    │   └── teardown.sh                # Remove VPC resources
    └── docs/
        └── flow-logs.md               # VPC Flow Log format reference
```

---

## Prerequisites

**Quick check:** Run the prerequisites script to verify your system is ready:

```bash
./prerequisites.sh              # Check only — reports what's missing
./prerequisites.sh --install    # Check and auto-install missing packages
```

Before you begin, ensure you have:

- [ ] **AWS CLI v2** installed ([install guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html))
- [ ] **AWS profile configured** (`aws configure` or SSO)
- [ ] **Appropriate IAM permissions:**
  - [ ] `sns:*` — SNS topic and subscriptions
  - [ ] `lambda:*` — Lambda functions
  - [ ] `iam:*` — IAM roles and policies
  - [ ] `logs:*` — CloudWatch Logs
  - [ ] `ses:*` — SES (if using SES alerts)
  - [ ] `ec2:*` — EC2 (if using EC2 alerts)
  - [ ] `rds:*` — RDS (if using RDS alerts)
  - [ ] `budgets:*` — AWS Budgets (if using billing alerts)
  - [ ] `cloudtrail:*` — CloudTrail (if using IAM alerts)
  - [ ] `ec2:*` — VPC Flow Logs (if using VPC alerts)
- [ ] **Service-specific prerequisites:**
  - SES: Domain/email verified in SES (production mode)
  - EC2: At least one EC2 instance
  - RDS: At least one RDS database
  - Billing: AWS Budgets access
  - IAM: CloudTrail enabled and logging to S3
  - VPC: At least one VPC with Flow Logs enabled
- [ ] **Slack Incoming Webhook URL** ([create here](https://api.slack.com/messaging/webhooks)) — optional but recommended
- [ ] **Alert email addresses** — verified SES identities (optional)

---

## Quick Start

### Step 1: Clone & Configure (One Time Only)

```bash
git clone https://github.com/your-org/aws-alert-automation.git
cd aws-alert-automation

# Copy the config template
cp config/config.env.example config/config.env

# Fill in your values (only need to do this once)
nano config/config.env
```

See the [Configuration Guide](config/README.md) for what each variable means. All scripts automatically read from `config/config.env`.

### Step 2: Deploy Shared Infrastructure

```bash
chmod +x shared/scripts/*.sh
./shared/scripts/setup-shared.sh
```

This creates:
- SNS topic for alert routing
- IAM role with necessary permissions
- Lambda function for dispatching alerts

### Step 3: Deploy Service-Specific Resources

Deploy only the services you need:

```bash
# SES bounce alerts
chmod +x ses/scripts/*.sh
./ses/scripts/setup.sh

# EC2 instance monitoring
chmod +x ec2/scripts/*.sh
./ec2/scripts/setup.sh

# (Repeat for other services: rds/, billing/, iam/, vpc/)
```

Each service's setup script:
- Creates CloudWatch alarms
- Configures SNS subscriptions
- Sets up service-specific resources

### Step 4: Configure Service-Specific Thresholds

Each service has a setup-alarms.sh script for threshold configuration:

```bash
./ses/scripts/setup-alarms.sh      # SES bounce rate thresholds
./ec2/scripts/setup.sh              # EC2 CPU/disk/cost thresholds
./rds/scripts/setup.sh              # RDS storage/performance thresholds
# ... etc
```

### Step 5: Test Your Alerts

```bash
# Test SES bounce alerts
./ses/scripts/test.sh

# Test EC2 alerts
./ec2/scripts/test.sh

# (Test all services you deployed)
```

Check Slack within 1-2 minutes for test alerts.

---

## Configuration

> **Full setup guide:** See [config/README.md](config/README.md)

### Environment Variables

All environment variables are stored in `config/config.env` (create from `config.env.example`):

| Variable | Description | Example |
|----------|-------------|---------|
| `AWS_PROFILE` | AWS CLI profile to use | `default` |
| `AWS_REGION` | AWS region for resources | `us-east-1` |
| `SLACK_WEBHOOK_URL` | Slack Incoming Webhook | `https://hooks.slack.com/services/...` |
| `ALERT_EMAILS` | Alert email recipients (comma-separated) | `ops@company.com,team@company.com` |
| `EMAIL_SENDER` | From address (must be verified in SES) | `alerts@company.com` |
| `SLACK_CHANNEL_DEFAULT` | Default Slack channel | `#aws-alerts` |
| `SES_BOUNCE_WARNING_THRESHOLD` | SES bounce rate warning % | `1.0` |
| `SES_BOUNCE_CRITICAL_THRESHOLD` | SES bounce rate critical % | `3.0` |
| `EC2_CPU_THRESHOLD_PERCENT` | EC2 average CPU % | `80` |
| `RDS_STORAGE_THRESHOLD_PERCENT` | RDS storage utilization % | `85` |
| `BILLING_BUDGET_THRESHOLD_PERCENT` | Budget alert threshold % | `80` |

### Threshold Selection Guide

**For SES bounce rates:**
- Check your 7-day baseline: `aws cloudwatch get-metric-statistics --namespace "AWS/SES" --metric-name "Reputation.BounceRate" ...`
- Set WARNING = ~1.5x your baseline
- Set CRITICAL = ~4x your baseline (keep below 5%)

**For EC2/RDS:**
- WARNING = 70% of capacity/threshold
- CRITICAL = 85% of capacity/threshold

**For Billing:**
- Set budget limits in AWS Budgets console
- Configure alert thresholds (30%, 50%, 80%, 100%)

---

## Per-Service Notification Routing

By default, all alerts go to one Slack webhook and one email list. You can configure per-service routing:

### Option 1: One Slack Webhook (Default)

All services → one `#aws-alerts` channel:

```bash
SLACK_WEBHOOK_URL=https://hooks.slack.com/services/YOUR_WEBHOOK
SLACK_CHANNEL_DEFAULT=#aws-alerts
```

### Option 2: Per-Service Slack Channels

Add service-specific webhook variables:

```bash
SLACK_WEBHOOK_SES=https://hooks.slack.com/services/SES_WEBHOOK
SLACK_WEBHOOK_EC2=https://hooks.slack.com/services/EC2_WEBHOOK
SLACK_WEBHOOK_RDS=https://hooks.slack.com/services/RDS_WEBHOOK
```

Then update Lambda environment variables:

```bash
aws lambda update-function-configuration \
    --function-name alert-dispatcher \
    --environment 'Variables={
        SLACK_WEBHOOK_SES=...,
        SLACK_WEBHOOK_EC2=...,
        SLACK_WEBHOOK_RDS=...
    }' \
    --region us-east-1
```

### Option 3: Per-Service Email Recipients

```bash
ALERT_EMAILS_SES=ses-team@company.com
ALERT_EMAILS_EC2=ops-team@company.com
ALERT_EMAILS_RDS=dba-team@company.com
```

Configure in Lambda:

```bash
aws lambda update-function-configuration \
    --function-name alert-dispatcher \
    --environment 'Variables={
        ALERT_EMAILS_SES=ses-team@company.com,
        ALERT_EMAILS_EC2=ops-team@company.com
    }' \
    --region us-east-1
```

| Routing Type | Slack | Email | Use Case |
|--------------|-------|-------|----------|
| **Default** | 1 webhook | 1 list | Small teams, all-in-one channel |
| **Per-Service Slack** | N webhooks | 1 list | Distributed teams, service ownership |
| **Per-Service Email** | 1 webhook | N lists | Escalation to specialists |
| **Hybrid** | N webhooks | N lists | Large orgs, multiple escalation paths |

---

## Architecture Pattern: Single Function vs. Multiple Functions

### Pattern 1: Single Function (Default - Recommended)

One Lambda processes all alerts:

```
SES Events  ┐
EC2 Events  ├─→ SNS Topic ─→ Lambda Function ─→ Slack/Email
RDS Events  │
etc...      ┘
```

**Pros:**
- Single code base to maintain
- Shared dependencies and utilities
- Easy to route alerts (just read event type)
- Simplest deployment
- Lowest cost (one Lambda concurrent limit)

**Cons:**
- One Lambda timeout affects all services
- Harder to scale individual services
- All services share memory allocation

**Use when:**
- Small to medium deployments (< 1000 alerts/day)
- All services have similar SLAs
- Team prefers centralized code

---

### Pattern 2: Multiple Functions (Advanced)

One Lambda per service:

```
SES Events ─→ SNS Sub 1 ─→ Lambda: SES Handler ─┐
EC2 Events ─→ SNS Sub 2 ─→ Lambda: EC2 Handler  ├─→ Slack/Email
RDS Events ─→ SNS Sub 3 ─→ Lambda: RDS Handler ─┘
etc...
```

**Pros:**
- Independent scaling per service
- Separate code bases (easier for teams)
- Isolated timeouts and errors
- Can use different runtimes per function
- Easier to disable one service

**Cons:**
- More Lambda functions to manage (higher cost)
- More IAM roles to configure
- Code duplication
- Harder to route cross-service alerts
- More CloudWatch Logs streams

**Use when:**
- High volume (> 5000 alerts/day)
- Services have different SLAs
- Teams prefer service ownership
- Using Infrastructure-as-Code (Terraform/CDK)

---

### Comparison Table

| Aspect | Single Function | Multiple Functions |
|--------|-----------------|-------------------|
| **Deployment** | 1 setup | 6 setups |
| **Code maintenance** | 1 file | 6 files |
| **Cost** | Lower (~$0/month) | Slightly higher (~$1-5/month) |
| **Scaling** | Shared resources | Per-service scaling |
| **Failure impact** | All services affected | One service affected |
| **Best for** | < 1000 alerts/day | > 5000 alerts/day |
| **Recommended** | ✓ (default) | For large deployments |

---

## How Notifications Look

### Slack: SES Bounce Alert (Per-Bounce)

```
┌─────────────────────────────────────────────────┐
│ 🔴 SES Bounce Alert — HARD BOUNCE               │
│                                                 │
│ Bounce Type: Permanent (NoEmail)                │
│ Reason: The recipient address does not exist    │
│         on the remote mail server.              │
│ Action: Remove this address immediately.        │
│                                                 │
│ ─────────────────────────────────────────────── │
│ Email Details                                   │
│                                                 │
│ From: no-reply@yourdomain.com                   │
│ To: invalid-user@example.com                    │
│ Subject: Welcome to Our Platform                │
│ Domain: yourdomain.com                          │
│ Time: Apr 03, 2026 at 02:00:52 PM UTC          │
│                                                 │
│ ─────────────────────────────────────────────── │
│ Bounce Diagnostic Details                       │
│                                                 │
│ Recipient: invalid-user@example.com             │
│ SMTP Status: 5.1.1                              │
│ Action: failed                                  │
│ Diagnostic:                                     │
│   smtp; 550 5.1.1 user unknown                  │
│                                                 │
│ ─────────────────────────────────────────────── │
│ Technical Details                               │
│                                                 │
│ Message ID: 0100019d53a58f7b-8344bbd1          │
│ Remote MTA: 44.194.89.148                       │
│ Config Set: alert-tracking                      │
└─────────────────────────────────────────────────┘
```

### Slack: SES Rate Alarm (Threshold Alert)

```
┌─────────────────────────────────────────────────┐
│ ⚠️ SES Bounce Rate Alert — WARNING               │
│                                                 │
│ Bounce rate exceeded 1%!                        │
│ AWS suspends sending at 10%.                    │
│                                                 │
│ Alarm: ses-bounce-rate-warning                  │
│ State: OK → ALARM                               │
│ Bounce Rate: 1.42%                              │
│ Threshold: 1.0%                                 │
│ Time: Apr 03, 2026 at 02:15:00 PM UTC          │
│                                                 │
│ ACTION REQUIRED:                                │
│ • Review recipient lists for invalid addresses  │
│ • Check if app is sending to old data           │
│ • Pause bulk campaigns                          │
│ • Check SES reputation dashboard                │
└─────────────────────────────────────────────────┘
```

### Email: Rate Alarm (HTML Formatted)

```
CRITICAL: SES Bounce Rate Alert

Bounce rate exceeded 3%!

AWS will suspend your sending ability if the bounce
rate reaches 10%. You have limited time to act.

Alarm:          ses-bounce-rate-critical
State Change:   OK → ALARM
Bounce Rate:    3.42%
Threshold:      3.0%
Time:           Apr 03, 2026 at 02:15:00 PM UTC
Region:         us-east-1

IMMEDIATE ACTION REQUIRED:

1. Review and clean your recipient lists
2. Check if any application is sending to invalid addresses
3. Consider pausing bulk email campaigns
4. Check SES suppression list and reputation dashboard
5. View bounce details in Slack channel #aws-alerts

Questions? Check: https://docs.aws.amazon.com/ses/
```

### Slack: EC2 Alert Example

```
┌─────────────────────────────────────────────────┐
│ 🟠 EC2 Alert — High CPU Usage                   │
│                                                 │
│ Instance: prod-web-server-1                     │
│ Instance ID: i-0a1b2c3d4e5f6g7h8                │
│ Average CPU: 92% (threshold: 80%)                │
│ Time Period: 5 minutes                          │
│                                                 │
│ ACTION REQUIRED:                                │
│ • Check application logs for high load          │
│ • Review auto-scaling group settings            │
│ • Consider scaling horizontally                 │
│ • Monitor memory and network usage              │
└─────────────────────────────────────────────────┘
```

---

## Stopping / Pausing Alerts

All actions are reversible. No data is lost — services continue being monitored.

| I want to stop... | Command |
|------------------|---------|
| **Everything** | `aws lambda put-function-concurrency --function-name alert-dispatcher --reserved-concurrent-executions 0` |
| **Email alerts** | `aws lambda update-function-configuration --function-name alert-dispatcher --environment 'Variables={ALERT_EMAILS=}'` |
| **Slack alerts** | `aws lambda update-function-configuration --function-name alert-dispatcher --environment 'Variables={SLACK_WEBHOOK_URL=https://disabled}'` |
| **SES rate alarms** | `aws cloudwatch disable-alarm-actions --alarm-names ses-bounce-rate-warning ses-bounce-rate-critical ses-complaint-rate-critical` |
| **EC2 monitoring** | Disable each CloudWatch alarm: `aws cloudwatch disable-alarm-actions --alarm-names ...` |
| **RDS monitoring** | Same as EC2 — disable each alarm |
| **One specific service** | Disable SNS subscription: `aws sns unsubscribe --subscription-arn arn:aws:sns:...` |

### Resume Alerts

```bash
# Resume everything
aws lambda delete-function-concurrency --function-name alert-dispatcher

# Resume rate alarms
aws cloudwatch enable-alarm-actions --alarm-names ses-bounce-rate-warning ...

# Resume SNS subscription
aws sns subscribe --topic-arn arn:aws:sns:... --protocol lambda --notification-endpoint arn:aws:lambda:...
```

---

## Alert Strategy

This system uses a **hybrid approach** — per-event for visibility, rate-based for escalation:

```
Normal day (1-5 events):
  Each event → Slack alert (easy to scan)
  No email noise

Spike day (100+ events):
  Each event → Slack alert (scroll in channel)
  Rate crosses WARNING → Slack + Email to team
  Rate crosses CRITICAL → Slack + Email to team (urgent)

Recovery:
  Rate drops back → RESOLVED alert in Slack + Email
```

| Alert Type | Channel | When | Why |
|-----------|---------|------|-----|
| Per-event | Slack | Every event | High volume handled in Slack. Email would flood inboxes. |
| WARNING | Slack + Email | Threshold 1 breached | Email escalation — something changed. Team investigates. |
| CRITICAL | Slack + Email | Threshold 2 breached | Urgent — email ensures someone sees it immediately. |
| Complaint | Slack + Email | SES complaint rate high | AWS suspends at 0.1% — catch early. |
| Recovery | Slack + Email | Rate returns to OK | Confirmation — stand down. |

---

## Error & Event Type Reference

### SES Event Types

| Event Type | Severity | When It Occurs | Action |
|-----------|----------|----------------|--------|
| **Bounce - Permanent** | High | Address confirmed non-existent | Remove from all lists immediately |
| **Bounce - Transient** | Medium | Temporary issue (mailbox full, etc) | SES retries. Monitor if persistent. |
| **Complaint** | Critical | Recipient marked email as spam | Remove address. Review email content. |
| **Delivery** | Info | Email delivered successfully | No action (informational only) |
| **Send** | Debug | Email successfully queued | No action (debug only) |
| **Reject** | High | Email rejected before sending | Check recipient address and content |

### EC2 Event Types

| Event Type | Severity | When It Occurs | Action |
|-----------|----------|----------------|--------|
| **Status Check Failed** | High | Instance or system check failed | Investigate instance health. May need restart. |
| **High CPU** | Medium | CPU > threshold for 5 minutes | Check application load. Consider scaling. |
| **High Network In/Out** | Medium | Network exceeds threshold | Check for DDoS or unexpected traffic. |
| **Termination** | Critical | Instance was terminated | Check if intentional. Review auto-scaling rules. |
| **State Change** | Info | Running → Stopped/Terminated | Informational for tracking. |

### RDS Event Types

| Event Type | Severity | When It Occurs | Action |
|-----------|----------|----------------|--------|
| **Storage** | Critical | Disk usage > 85% | Add storage immediately. Database becomes read-only at 100%. |
| **CPU** | High | CPU > threshold | Check slow queries. Consider instance upgrade. |
| **Replication Lag** | High | Replica lag > threshold | Check network and replica instance health. |
| **Failover** | Critical | Database failed over | Verify application connections. Check Multi-AZ status. |
| **Maintenance** | Info | AWS patching scheduled | No action (informational). |

### Billing Event Types

| Event Type | Severity | When It Occurs | Action |
|-----------|----------|----------------|--------|
| **Forecasted** | Medium | Projected spending > 80% of budget | Review likely cost drivers. Adjust forecast or usage. |
| **Actual** | High | Actual spending > 80% of budget | Investigate unexpected charges immediately. |
| **Budget Exceeded** | Critical | Spending exceeded 100% of budget | Take immediate action. Set up spending limits. |

### IAM Event Types (from CloudTrail)

| Event Type | Severity | When It Occurs | Action |
|-----------|----------|----------------|--------|
| **Failed Login** | High | Console login failed 3+ times | Check for brute force. Reset credentials if compromised. |
| **Privilege Escalation** | Critical | User assumed higher-privilege role | Was this intentional? Audit the assumption. |
| **API Anomaly** | High | Unusual API call pattern | Check for unauthorized access or script errors. |
| **Root Account** | Critical | Root credentials used | Never use root. Investigate immediately. |

### VPC Event Types

| Event Type | Severity | When It Occurs | Action |
|-----------|----------|----------------|--------|
| **Connection Failed** | High | Attempted connection rejected | Check security groups and network ACLs. |
| **DNS Failure** | Medium | DNS resolution failed | Check Route 53 health. Verify resolver settings. |
| **Flow Rate Anomaly** | High | Unusual network traffic pattern | Could indicate DDoS or data exfiltration. |

---

## AWS Service Limits

Know the danger zones for each service:

### SES Limits

| Metric | Warning Zone | Danger Zone | Impact |
|--------|-------------|------------|--------|
| Bounce Rate | > 2% | **> 5%** | AWS monitors your account |
| Bounce Rate | > 5% | **> 10%** | AWS **suspends all sending** |
| Complaint Rate | — | **> 0.1%** | AWS **suspends all sending** |
| Sending Rate | — | Near limit | Emails queued or rejected |

**Check your limits:**
```bash
aws ses describe-configuration-set \
    --configuration-set-name alert-tracking
```

### EC2 Limits

| Resource | Default Limit | Impact |
|----------|-------------|--------|
| Running On-Demand instances | 20 (per region) | Cannot launch more |
| EBS volume size | 16 TB | Cannot expand beyond |
| Network interfaces | 350 | Cannot add more NICs |
| Elastic IPs | 5 | Cannot allocate more |

### RDS Limits

| Resource | Default Limit | Impact |
|----------|-------------|--------|
| DB instance storage | 65 TB | Cannot grow database |
| Backup retention | 35 days | Older backups deleted |
| DB snapshots | 100 | Cannot create more |
| DB parameter groups | 50 | Cannot create more |

### Billing Limits

| Item | Limit | Impact |
|------|-------|--------|
| AWS Budgets | 20,000 per account | Cannot create more |
| Budget notifications | 100 per budget | Limited escalation |

---

## Cost

This system runs almost entirely within AWS Free Tier:

| Service | Free Tier (monthly) | Typical Usage | Cost |
|---------|-------------------|----------------|------|
| Lambda | 1,000,000 requests | 100-5,000 | Included |
| SNS | 1,000,000 publishes | 100-5,000 | Included |
| CloudWatch | 10 alarms free | 20-50 alarms | ~$0.10 per alarm |
| CloudWatch Logs | 5 GB ingested free | < 100 MB | Included |
| SES (outbound) | 62,000 from Lambda | 10-50 alerts | Included |
| CloudTrail | 1 trail free | Included | Included |
| VPC Flow Logs | First 25 GB free | Varies | Usually included |

**Estimated monthly cost: `$0.00`** for most accounts (< 50 CloudWatch alarms).

**If you exceed free tier:**
- Lambda: $0.0000002 per request
- SNS: $0.50 per million publishes
- CloudWatch Alarms: $0.10 per alarm per month

**Cost optimization:**
- Use composite alarms to combine multiple metrics (counts as 1 alarm)
- Set longer evaluation periods to reduce false positives
- Filter events before publishing to SNS

---

## Troubleshooting

<details>
<summary><strong>Alerts not coming through</strong></summary>

1. **Check Lambda logs:**
   ```bash
   aws logs tail /aws/lambda/alert-dispatcher --follow --region us-east-1
   ```
   Look for permission errors or JSON parsing issues.

2. **Verify SNS subscription:**
   ```bash
   aws sns list-subscriptions-by-topic \
       --topic-arn arn:aws:sns:us-east-1:ACCOUNT_ID:alert-automation-topic
   ```
   Lambda should be listed as a subscriber with protocol `lambda`.

3. **Test SNS directly:**
   ```bash
   aws sns publish \
       --topic-arn arn:aws:sns:us-east-1:ACCOUNT_ID:alert-automation-topic \
       --message '{"service":"ses","bounce_type":"Permanent"}'
   ```
   Check Lambda logs for the test message.

4. **Test Slack webhook directly:**
   ```bash
   curl -X POST -H "Content-Type: application/json" \
       -d '{"text":"Test alert from AWS"}' \
       YOUR_SLACK_WEBHOOK_URL
   ```
   You should see the message immediately in Slack.

5. **Verify Lambda has SES permission:**
   ```bash
   aws iam get-role-policy \
       --role-name alert-lambda-role \
       --policy-name ses-send-email
   ```
   If missing, the setup script should have added it. Rerun setup.
</details>

<details>
<summary><strong>Alarms flapping (toggling between ALARM and OK)</strong></summary>

Flapping happens when:
1. Threshold too close to baseline — increase threshold
2. Evaluation period too short — increase period (5 min → 15 min)
3. Missing data treated as breach — set `--treat-missing-data` to `missing`

Update alarm:
```bash
aws cloudwatch put-metric-alarm \
    --alarm-name ses-bounce-rate-warning \
    --threshold 0.01 \
    --period 900 \
    --treat-missing-data missing
```
</details>

<details>
<summary><strong>Lambda timeout (alerts delayed by > 1 minute)</strong></summary>

```bash
aws lambda update-function-configuration \
    --function-name alert-dispatcher \
    --timeout 60  # Increase from default 30
```

Check CloudWatch Logs for which step is slow (Slack API calls, email sending, etc).
</details>

<details>
<summary><strong>"Access Denied" errors in Lambda</strong></summary>

Check Lambda IAM role:
```bash
aws iam get-role --role-name alert-lambda-role
aws iam list-role-policies --role-name alert-lambda-role
aws iam get-role-policy --role-name alert-lambda-role --policy-name alert-policy
```

Missing permissions? Rerun the setup script, which adds all required policies.
</details>

<details>
<summary><strong>Slack webhook returns 400/401 errors</strong></summary>

1. Check the webhook URL format: `https://hooks.slack.com/services/T00000000/B00000000/XXXXXXXXXXXXXXXXXXXXXXXX`
2. Test the webhook directly: `curl -X POST https://hooks.slack.com/services/... -d '{"text":"test"}'`
3. Check if the webhook is still valid (expired webhooks return 400)
4. Regenerate webhook if needed in Slack admin panel

Update Lambda environment:
```bash
aws lambda update-function-configuration \
    --function-name alert-dispatcher \
    --environment 'Variables={SLACK_WEBHOOK_URL=YOUR_NEW_URL}'
```
</details>

---

## FAQ

<details>
<summary><strong>Q: Do I need all six services?</strong></summary>

No. Each service is independent. Set up only what you need:
- SES only: Email-focused apps
- EC2 + RDS: Traditional infrastructure
- Billing: Cost control
- IAM + VPC: Security and compliance

You can add services anytime without affecting existing ones.
</details>

<details>
<summary><strong>Q: Can I use different emails/Slack for different services?</strong></summary>

Yes. See Per-Service Notification Routing. You can route:
- SES alerts → #email-team in Slack
- EC2 alerts → #ops-team in Slack
- RDS alerts → DBA email list
- etc.

Configure service-specific SLACK_WEBHOOK_* and ALERT_EMAILS_* variables.
</details>

<details>
<summary><strong>Q: How do billing alerts work?</strong></summary>

AWS Budgets monitors spending against your set limits. When spending crosses thresholds (e.g., 80%, 100%), Budget sends events to SNS, which triggers the Lambda. The Lambda sends alerts to Slack/email.

Set budgets in AWS Budgets console: https://console.aws.amazon.com/billing/home#/budgets
</details>

<details>
<summary><strong>Q: Do billing alerts show monthly billing info?</strong></summary>

Billing alerts show:
- Current month spending vs. budget
- Forecasted month-end total
- Which service is driving costs (if configured)

Full detailed bill still comes via email on the 1st of the month.
</details>

<details>
<summary><strong>Q: Should I use Single Function or Multiple Functions?</strong></summary>

**Single Function (recommended):**
- Better for small/medium deployments
- Simplest to maintain
- Lowest cost
- Our default setup

**Multiple Functions:**
- Better for large teams (> 1000 alerts/day)
- Easier to scale individual services
- Better team ownership
- Slightly higher cost

See Architecture Pattern for detailed comparison.
</details>

<details>
<summary><strong>Q: What if I already have CloudWatch alarms?</strong></summary>

No problem. You can use existing alarms by pointing them to the SNS topic:

```bash
aws cloudwatch put-metric-alarm \
    --alarm-name my-existing-alarm \
    --alarm-actions arn:aws:sns:us-east-1:ACCOUNT_ID:alert-automation-topic
```

The Lambda will format and route the alert to Slack/email.
</details>

<details>
<summary><strong>Q: Can I test without sending real alerts?</strong></summary>

Yes, each service has a test script:
```bash
./ses/scripts/test.sh
./ec2/scripts/test.sh
./rds/scripts/test.sh
```

These use AWS's built-in test tools without affecting production.
</details>

<details>
<summary><strong>Q: Will this affect my existing SES setup?</strong></summary>

No. The Configuration Set is additive — it doesn't modify how emails are sent. If you have existing SES notifications, they continue working independently.
</details>

<details>
<summary><strong>Q: Can I use this in multiple regions?</strong></summary>

Yes. Run setup for each region, changing the AWS_REGION variable:

```bash
AWS_REGION=us-east-1 ./shared/scripts/setup-shared.sh
AWS_REGION=eu-west-1 ./shared/scripts/setup-shared.sh
```

All regions can point to the same Slack webhook.
</details>

<details>
<summary><strong>Q: Can I integrate with Microsoft Teams instead of Slack?</strong></summary>

Yes. Modify the Lambda function to format alerts as Teams Adaptive Cards and POST to a Teams webhook URL instead of Slack. See shared/lambda/lambda_function.py for the Slack formatting code.
</details>

<details>
<summary><strong>Q: How do I stop alerts without deleting resources?</strong></summary>

See Stopping / Pausing Alerts. You can:
- Disable alarm actions
- Set empty webhook URL
- Stop Lambda concurrent executions
- Disable SNS subscriptions

All are reversible with no data loss.
</details>

<details>
<summary><strong>Q: What if my organization blocks Slack webhooks?</strong></summary>

Use email notifications instead. Set SLACK_WEBHOOK_URL="" and configure ALERT_EMAILS with your team's email addresses. Alerts will be sent via SES.
</details>

<details>
<summary><strong>Q: How do I report a bug or request a feature?</strong></summary>

1. Check CONTRIBUTING.md for guidelines
2. Open an issue on GitHub
3. Include: AWS region, service affected, exact error message, steps to reproduce
</details>

---

## Contributing

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines.

**Ideas for contributions:**
- Terraform / CloudFormation / CDK versions
- Microsoft Teams / PagerDuty / Discord support
- Daily digest email with statistics
- Web dashboard for trends
- Multi-region deployment script
- Custom metric alerting

---

## License

MIT License — see [LICENSE](LICENSE) for details.

**Author:** [Tarun Saini](mailto:tarunrj99@gmail.com)

---

<p align="center">
  <strong>Made with care for AWS operators everywhere</strong>
  <br>
  If this helped you monitor your infrastructure better, consider giving it a star!
  <br>
  <a href="https://github.com/your-org/aws-alert-automation">Star on GitHub</a>
</p>
