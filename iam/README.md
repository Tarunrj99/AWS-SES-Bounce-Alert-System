# IAM Audit Alert Setup

Monitor AWS IAM changes with real-time Slack alerts for security-relevant events.

> **New here?** Start with the [main README](../README.md) for an overview of the full system.

---

## Prerequisites

Before setting up IAM audit alerts, make sure you have:

- [ ] **Configuration done** — fill in [`config/config.env`](../config/config.env.example) (see [config README](../config/README.md) for instructions)
- [ ] **AWS CLI configured** — your profile must be set in config.env
- [ ] **CloudTrail enabled** — must log to CloudWatch Logs (see setup notes below)
- [ ] **Slack webhook ready** — set in config.env (see [how to create one](https://api.slack.com/messaging/webhooks))
- [ ] **SNS topic exists** — shared topic from SES setup (or create manually)

> **First time?** If you haven't filled in `config/config.env` yet, do that first:
> ```bash
> cp config/config.env.example config/config.env
> nano config/config.env
> ```
> See the [Configuration Guide](../config/README.md) for what each variable means.

---

## Quick Setup

```bash
# 1. Check your CloudTrail and IAM baseline
./scripts/check-baseline.sh

# 2. Ensure CloudTrail is logging to CloudWatch Logs
#    If not, create a trail or update existing one:
aws cloudtrail create-trail \
    --name iam-audit-trail \
    --s3-bucket-name your-s3-bucket \
    --region us-east-1

# 3. Run setup (creates metric filters and alarms)
./scripts/setup.sh

# 4. Test it
./scripts/test.sh
```

---

## Overview: Event-Based IAM Monitoring

IAM audit alerts use **CloudTrail + CloudWatch Logs** to detect security-relevant changes. Unlike budgets (amount-based) or email (trigger-based), IAM monitoring is **event-based**:

| Aspect | Description |
|--------|-------------|
| **Source** | CloudTrail API event logs |
| **Detection** | CloudWatch log metric filter (pattern matching) |
| **Trigger** | Any matching IAM API call |
| **Timing** | Near real-time (1-5 minutes typical) |
| **Action** | Publish to SNS, then Lambda → Slack |

### What Gets Monitored

This system alerts on IAM API calls matching these patterns:

| Category | Events |
|----------|--------|
| **User Management** | CreateUser, DeleteUser, UpdateUser, UpdateAccessKey |
| **Policy Changes** | PutUserPolicy, DeleteUserPolicy, AttachUserPolicy, DetachUserPolicy |
| **Role Management** | CreateRole, DeleteRole, UpdateAssumeRolePolicy, AttachRolePolicy, DetachRolePolicy |
| **Access Keys** | CreateAccessKey, DeleteAccessKey, UpdateAccessKey |
| **Group Management** | CreateGroup, DeleteGroup, AddUserToGroup, RemoveUserFromGroup |
| **Credential Changes** | UpdateLoginProfile, CreateVirtualMFADevice |

---

## Architecture

```
┌──────────────────────────────────┐
│  IAM API Call                    │
│ (CreateUser, AttachPolicy, etc.) │
└──────────────┬───────────────────┘
               │
               v
┌──────────────────────────────────┐
│  CloudTrail                      │
│  (captures all API calls)        │
└──────────────┬───────────────────┘
               │
               v
┌──────────────────────────────────┐
│  CloudWatch Logs                 │
│ (stores CloudTrail events)       │
└──────────────┬───────────────────┘
               │
               v
┌──────────────────────────────────┐
│  CloudWatch Metric Filter        │
│  (pattern matches IAM events)    │
└──────────────┬───────────────────┘
               │
               v
┌──────────────────────────────────┐
│  CloudWatch Alarm                │
│  (fires when metric > 0)         │
└──────────────┬───────────────────┘
               │
               v
┌──────────────────────────────────┐
│  SNS Topic                       │
│  (shared alert topic)            │
└──────────────┬───────────────────┘
               │
               v
┌──────────────────────────────────┐
│  Lambda (shared)                 │
│  (formats and sends to Slack)    │
└──────────────┬───────────────────┘
               │
               v
┌──────────────────────────────────┐
│  Slack                           │
│  (receives notification)         │
└──────────────────────────────────┘
```

---

## How It Works

1. **API call is made** — Any IAM operation (e.g., CreateUser, AttachPolicy)
2. **CloudTrail logs it** — Event written to CloudTrail event history
3. **Logs sent to CloudWatch** — CloudTrail forwards event to CloudWatch Logs group
4. **Metric filter evaluates** — Pattern matcher checks if event matches IAM patterns
5. **Metric incremented** — If match found, CloudWatch metric increments
6. **Alarm fires** — CloudWatch alarm sees metric > 0, publishes to SNS
7. **Lambda processes** — Shared Lambda function receives SNS message
8. **Slack notified** — Lambda formats and posts to Slack channel

---

## Benefits & Limitations

### Benefits

- Near real-time detection of IAM changes
- Catches unauthorized or accidental modifications
- Audit trail for compliance (CloudTrail history)
- No additional cost (uses CloudTrail you likely already have)
- Integrates with shared Slack notification system

### Limitations

1. **No risk scoring** — Can't distinguish critical vs. routine changes
2. **Alert fatigue in active environments** — Every API call generates alert (may be high volume)
3. **CloudTrail must be configured** — System requires existing CloudTrail logging to CloudWatch Logs
4. **No automatic rollback** — Alerts detect changes but don't undo them
5. **No cross-account visibility** — Only monitors changes in current AWS account
6. **No identity analytics** — Can't detect unusual patterns (e.g., "CreateAccessKey at 3 AM from unusual IP")

---

## Scripts

| Script | Purpose | Details |
|--------|---------|---------|
| [`scripts/setup.sh`](scripts/setup.sh) | Main setup | Creates CloudWatch metric filter and alarm for IAM changes |
| [`scripts/check-baseline.sh`](scripts/check-baseline.sh) | Check status | Shows recent IAM events, CloudTrail config, user/role counts |
| [`scripts/test.sh`](scripts/test.sh) | Test pipeline | Publishes simulated IAM alert to SNS |
| [`scripts/teardown.sh`](scripts/teardown.sh) | Remove alerts | Deletes metric filter and alarm (keeps CloudTrail active) |

All scripts read from [`config/config.env`](../config/config.env.example) automatically — no need to edit them.

---

## CloudTrail Setup

If CloudTrail is not yet configured to log to CloudWatch Logs:

```bash
# 1. Create an S3 bucket for CloudTrail logs (required)
aws s3 mb s3://my-cloudtrail-logs

# 2. Create a CloudWatch Logs group
aws logs create-log-group --log-group-name /aws/cloudtrail/iam-events

# 3. Create an IAM role for CloudTrail to write to CloudWatch Logs
aws iam create-role --role-name cloudtrail-cloudwatch-role \
    --assume-policy-document '{...}'

# 4. Create the trail
aws cloudtrail create-trail \
    --name iam-audit-trail \
    --s3-bucket-name my-cloudtrail-logs \
    --cloud-watch-logs-log-group-arn /aws/cloudtrail/iam-events \
    --cloud-watch-logs-role-arn arn:aws:iam::ACCOUNT:role/cloudtrail-cloudwatch-role

# 5. Start logging
aws cloudtrail start-logging --trail-name iam-audit-trail
```

See [AWS CloudTrail documentation](https://docs.aws.amazon.com/awscloudtrail/latest/userguide/send-cloudtrail-events-to-cloudwatch-logs.html) for complete setup.

---

## Troubleshooting

### "No CloudTrail found logging to CloudWatch Logs"

```bash
# Check existing trails
aws cloudtrail describe-trails --query 'trailList[*].[Name,CloudWatchLogsLogGroupArn]'

# If no output, CloudTrail is not configured for CloudWatch Logs
# See "CloudTrail Setup" section above
```

### Alerts not firing

```bash
# 1. Verify metric filter exists
aws logs describe-metric-filters --log-group-name /aws/cloudtrail/iam-events

# 2. Verify alarm is configured
aws cloudwatch describe-alarms --alarm-names iam-audit-alarm

# 3. Check CloudWatch Logs for recent events
aws logs tail /aws/cloudtrail/iam-events --follow

# 4. Make a test IAM change and watch logs
aws iam list-users  # (This won't trigger; try: aws iam create-user --user-name test)
```

### Too many alerts (alert fatigue)

This is expected in environments with frequent IAM activity (e.g., auto-scaling, CI/CD). Options:

1. Increase the alarm threshold (edit CloudWatch alarm to require multiple events)
2. Add additional filters to exclude certain API calls
3. Create separate alarms for specific events (not included in this system)

### CloudTrail not sending logs to CloudWatch Logs

```bash
# Check CloudTrail logging status
aws cloudtrail get-trail-status --name iam-audit-trail

# Check IAM role permissions (CloudTrail needs PutLogEvents)
aws iam get-role-policy --role-name cloudtrail-cloudwatch-role \
    --policy-name cloudtrail-policy
```

---

## Related Services

- **[SES Bounce Alerts](../ses/README.md)** — Monitor email delivery failures
- **[Billing Alerts](../billing/README.md)** — Monitor AWS spending
- **[EC2 Alerts](../ec2/README.md)** — Monitor instance health
- **[RDS Alerts](../rds/README.md)** — Monitor database availability

---

## Breadcrumb

[Home](../README.md) > IAM Audit
